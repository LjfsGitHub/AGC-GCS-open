package com.agc.groundcontrol.uvc

import android.content.Context
import android.hardware.usb.UsbConstants
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbManager
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.Surface
import com.agc.groundcontrol.gstreamer.RtspGstreamerAndroid
import com.herohan.uvcapp.CameraHelper
import com.herohan.uvcapp.ICameraHelper
import com.serenegiant.usb.Size
import com.serenegiant.usb.UVCCamera
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong

/**
 * Android USB 视频直采（libuvc / UVCAndroid），用于 Camera HAL 未暴露 EXTERNAL 的采集卡。
 * 渲染到与 GStreamer 相同的 Flutter SurfaceTexture。
 *
 * 权限与生命周期对齐 UVCAndroid 官方示例：selectDevice → openCamera → startPreview。
 * 禁止在主线程 CountDownLatch.await（会导致 ANR）。
 */
object UvcDirectCaptureManager {
    private const val TAG = "UvcDirectCapture"
    const val PLAYBACK_PREFIX = "usb-direct:"

    private val lock = Any()
    private var cameraHelper: ICameraHelper? = null
    private var targetSurface: Surface? = null
    private var targetDeviceName: String? = null
    private var frameCallback: (() -> Unit)? = null
    private val frameCount = AtomicLong(0)
    private val mainHandler = Handler(Looper.getMainLooper())
    private val frameNotifyHandler = Handler(Looper.getMainLooper())
    private var frameNotifyRunnable: Runnable? = null

    fun isDirectPlaybackId(deviceId: String?): Boolean {
        return deviceId?.startsWith(PLAYBACK_PREFIX) == true
    }

    fun isDirectUvcUrl(url: String?): Boolean {
        if (url.isNullOrBlank()) return false
        val lower = url.lowercase()
        if (!lower.startsWith("uvc://")) return false
        val device = url.substring(6)
        return device.startsWith(PLAYBACK_PREFIX) ||
            java.net.URLDecoder.decode(device, Charsets.UTF_8.name())
                .startsWith(PLAYBACK_PREFIX)
    }

    fun parseUsbDeviceNameFromUrl(url: String): String? {
        if (!isDirectUvcUrl(url)) return null
        val encoded = url.substring(6)
        val decoded = try {
            java.net.URLDecoder.decode(encoded, Charsets.UTF_8.name())
        } catch (_: Exception) {
            encoded
        }
        if (!decoded.startsWith(PLAYBACK_PREFIX)) return null
        return decoded.substring(PLAYBACK_PREFIX.length)
    }

    fun parseUsbDeviceNameFromPlaybackId(playbackId: String): String? {
        if (!isDirectPlaybackId(playbackId)) return null
        return playbackId.substring(PLAYBACK_PREFIX.length)
    }

    fun buildDirectPlaybackId(usbDeviceName: String): String =
        PLAYBACK_PREFIX + usbDeviceName

    fun pullFrameCount(): Int = frameCount.get().toInt()

    fun start(
        context: Context,
        usbDeviceName: String,
        surface: Surface,
        onFramePresented: () -> Unit,
        onError: (String) -> Unit,
    ): Boolean {
        synchronized(lock) {
            stopLocked()
            targetSurface = surface
            targetDeviceName = usbDeviceName
            frameCallback = onFramePresented
            frameCount.set(0)
        }

        val usbManager = context.getSystemService(Context.USB_SERVICE) as? UsbManager
        if (usbManager == null) {
            onError("USB Manager not initialized")
            return false
        }
        val device = resolveCaptureDevice(usbManager, usbDeviceName)
        if (device == null) {
            onError(
                "未找到 USB 采集卡（$usbDeviceName）。请重新插拔后在视频设置中点刷新，再连接 USB 视频。",
            )
            return false
        }
        // 只允许真正的 UVC 采集卡进入 libuvc。把内置相机/串口设备交给 UVC 库
        // 会在 native 层直接崩溃（现场表现为点「连接」后闪退）。
        if (!isLikelyUvcCapture(device)) {
            onError(
                "该设备不是 UVC 采集卡（${device.productName ?: device.deviceName}），无法用 USB 直采打开。",
            )
            return false
        }
        val activeName = device.deviceName
        synchronized(lock) {
            targetDeviceName = activeName
        }
        if (!usbManager.hasPermission(device)) {
            onError(
                "尚未授权 USB 采集卡。请到视频设置点击「连接 USB 视频」，在系统弹窗中允许 AGC 访问 USB 设备。",
            )
            return false
        }

        val opened = CountDownLatch(1)
        val success = AtomicBoolean(false)
        val failed = AtomicBoolean(false)

        mainHandler.post {
            beginOpenOnMain(
                device = device,
                activeDeviceName = activeName,
                opened = opened,
                success = success,
                failed = failed,
                onError = onError,
            )
        }

        return try {
            if (!opened.await(35, TimeUnit.SECONDS)) {
                onError("UVC 打开超时，请确认 HDMI 有信号并重试连接")
                stop()
                false
            } else if (failed.get() || !success.get()) {
                stop()
                false
            } else {
                true
            }
        } catch (e: InterruptedException) {
            onError(e.message ?: "UVC start interrupted")
            stop()
            false
        }
    }

    /** 路径变化时按 UVC 类 / 唯一采集卡 / 产品名回退匹配。 */
    internal fun resolveCaptureDevice(usbManager: UsbManager, requestedId: String): UsbDevice? {
        val devices = usbManager.deviceList.values.toList()
        devices.firstOrNull { it.deviceName == requestedId }?.let { return it }

        val uvcCandidates = devices.filter { isLikelyUvcCapture(it) }
        if (uvcCandidates.size == 1) {
            Log.i(
                TAG,
                "resolveCaptureDevice: remap $requestedId -> ${uvcCandidates[0].deviceName}",
            )
            return uvcCandidates[0]
        }

        val tail = requestedId.substringAfterLast('/')
        uvcCandidates.firstOrNull { it.deviceName.endsWith(tail) }?.let { return it }

        val hint = requestedId.substringAfter("usb-direct:", requestedId)
        if (hint.isNotBlank()) {
            uvcCandidates.firstOrNull { dev ->
                val product = try {
                    dev.productName ?: ""
                } catch (_: Exception) {
                    ""
                }
                product.contains(hint, ignoreCase = true) ||
                    hint.contains(product, ignoreCase = true)
            }?.let { return it }
        }

        return null
    }

    private fun isLikelyUvcCapture(device: UsbDevice): Boolean {
        if (device.deviceClass == UsbConstants.USB_CLASS_VIDEO) return true
        if ((0 until device.interfaceCount).any {
                device.getInterface(it).interfaceClass == UsbConstants.USB_CLASS_VIDEO
            }
        ) {
            return true
        }
        if (device.vendorId in KNOWN_CAPTURE_VIDS) return true
        val product = try {
            device.productName ?: ""
        } catch (_: Exception) {
            ""
        }
        return listOf("hdmi", "uvc", "video", "capture", "ugreen", "绿联", "25854")
            .any { product.contains(it, ignoreCase = true) }
    }

    private val KNOWN_CAPTURE_VIDS = setOf(0x534D, 0xEB1A, 0x1B3F, 0x0AC8, 0x345F)

    private fun beginOpenOnMain(
        device: UsbDevice,
        activeDeviceName: String,
        opened: CountDownLatch,
        success: AtomicBoolean,
        failed: AtomicBoolean,
        onError: (String) -> Unit,
    ) {
        fun fail(message: String) {
            if (failed.compareAndSet(false, true)) {
                Log.e(TAG, message)
                onError(message)
            }
            opened.countDown()
        }

        fun completeOk() {
            if (success.compareAndSet(false, true)) {
                opened.countDown()
            }
        }

        try {
            val helper = CameraHelper()
            val selected = AtomicBoolean(false)
            fun selectOnce(dev: UsbDevice) {
                if (dev.deviceName != activeDeviceName) return
                if (!selected.compareAndSet(false, true)) return
                Log.i(TAG, "selectDevice ${dev.deviceName}")
                helper.selectDevice(dev)
            }
            helper.setStateCallback(object : ICameraHelper.StateCallback {
                override fun onAttach(dev: UsbDevice) {
                    Log.d(TAG, "onAttach ${dev.deviceName}")
                    selectOnce(dev)
                }

                override fun onDeviceOpen(dev: UsbDevice, isFirstOpen: Boolean) {
                    Log.d(TAG, "onDeviceOpen ${dev.deviceName} first=$isFirstOpen")
                    if (dev.deviceName != activeDeviceName) return
                    val candidates = buildPreviewSizeCandidates(helper)
                    var lastErr: String? = null
                    var syncOk = false
                    for (size in candidates) {
                        try {
                            if (size != null) {
                                Log.i(
                                    TAG,
                                    "openCamera attempt ${size.width}x${size.height} type=${size.type}",
                                )
                                helper.openCamera(size)
                            } else {
                                Log.i(TAG, "openCamera attempt default")
                                helper.openCamera()
                            }
                            syncOk = true
                            break
                        } catch (e: Throwable) {
                            lastErr = e.message ?: e.javaClass.simpleName
                            Log.w(TAG, "openCamera attempt failed: $lastErr")
                        }
                    }
                    if (!syncOk) {
                        fail(formatOpenCameraUserMessage(lastErr, candidates.size))
                    }
                }

                override fun onCameraOpen(dev: UsbDevice) {
                    Log.d(TAG, "onCameraOpen ${dev.deviceName}")
                    if (dev.deviceName != activeDeviceName) return
                    val surf = synchronized(lock) { targetSurface }
                    val cb = synchronized(lock) { frameCallback }
                    if (surf == null || !surf.isValid) {
                        fail("Preview surface is not valid")
                        return
                    }
                    try {
                        val size = helper.previewSize
                        if (size != null && size.width > 0 && size.height > 0) {
                            RtspGstreamerAndroid.onNativeVideoSizeChanged(size.width, size.height)
                        }
                        helper.startPreview()
                        helper.addSurface(surf, false)
                        cb?.let { startFrameNotifyLoop(it) }
                        completeOk()
                    } catch (e: Throwable) {
                        Log.e(TAG, "startPreview failed", e)
                        // 关键：预览起不来时必须先把相机关掉。真实采集卡上
                        // 残留的 native 句柄会在下一次 open/close 时直接崩溃。
                        runCatching { helper.stopPreview() }
                        runCatching { helper.closeCamera() }
                        val msg = e.message ?: "startPreview failed"
                        fail(formatOpenCameraUserMessage(msg, 1))
                    }
                }

                override fun onCameraClose(dev: UsbDevice) {
                    Log.d(TAG, "onCameraClose ${dev.deviceName}")
                }

                override fun onDeviceClose(dev: UsbDevice) {
                    Log.d(TAG, "onDeviceClose ${dev.deviceName}")
                }

                override fun onDetach(dev: UsbDevice) {
                    Log.d(TAG, "onDetach ${dev.deviceName}")
                }

                override fun onCancel(dev: UsbDevice) {
                    Log.w(TAG, "onCancel ${dev.deviceName}")
                    if (dev.deviceName == activeDeviceName) {
                        fail("USB 权限已取消，请重新点击连接并在系统弹窗中允许")
                    }
                }
            })
            synchronized(lock) {
                cameraHelper = helper
            }
            selectOnce(device)
        } catch (e: Exception) {
            Log.e(TAG, "beginOpenOnMain failed", e)
            fail(e.message ?: "UVC direct capture start failed")
            stopLocked()
        }
    }

    /**
     * 预览格式候选：先 YUYV 等常见模式（对齐第三方 USB 摄像头 App），再 MJPEG 720/1080，最后默认 openCamera()。
     */
    private fun buildPreviewSizeCandidates(helper: ICameraHelper): List<Size?> {
        val list = try {
            helper.supportedSizeList
        } catch (e: Throwable) {
            Log.w(TAG, "getSupportedSizeList failed", e)
            return listOf(null)
        }
        if (list.isEmpty()) return listOf(null)

        val ordered = mutableListOf<Size>()
        val seen = HashSet<String>()

        fun addSize(size: Size) {
            if (size.width !in 1..1920 || size.height !in 1..1080) return
            val key = "${size.width}x${size.height}:${size.type}"
            if (seen.add(key)) ordered.add(size)
        }

        fun addMatching(predicate: (Size) -> Boolean) {
            list.filter(predicate)
                .sortedWith(compareBy({ it.width * it.height }, { it.width }))
                .forEach { addSize(it) }
        }

        val notMjpeg = { s: Size -> s.type != UVCCamera.FRAME_FORMAT_MJPEG }
        addMatching { notMjpeg(it) && it.width == 640 && it.height == 480 }
        addMatching { notMjpeg(it) && it.width == 1280 && it.height == 720 }
        addMatching { notMjpeg(it) && it.width <= 1280 }
        addMatching {
            it.type == UVCCamera.FRAME_FORMAT_MJPEG &&
                it.width == 1280 &&
                it.height == 720
        }
        addMatching {
            it.type == UVCCamera.FRAME_FORMAT_MJPEG &&
                it.width == 1920 &&
                it.height == 1080
        }
        addMatching { it.type == UVCCamera.FRAME_FORMAT_MJPEG }
        addMatching { it.width in 1..1920 }

        val result = ordered.map<Size, Size?> { it }.toMutableList()
        result.add(null)
        Log.i(TAG, "preview candidates count=${result.size} modes=${ordered.size}")
        return result
    }

    private fun formatOpenCameraUserMessage(lastError: String?, attempts: Int): String {
        val detail = lastError?.trim().orEmpty()
        val lower = detail.lowercase()
        return when {
            lower.contains("busy") || detail.contains("占用") ->
                "USB 采集卡被占用。请强制停止其他 USB 摄像头 App，拔掉采集卡再插入后重试。" +
                    if (detail.isNotEmpty()) " ($detail)" else ""
            lower.contains("permission") || detail.contains("权限") ->
                "USB/相机权限不足。请在视频设置中重新点击「连接 USB 视频」并允许系统弹窗。" +
                    if (detail.isNotEmpty()) " ($detail)" else ""
            else ->
                "无法以可用分辨率打开采集卡（已尝试 $attempts 种格式）。请关闭占用 UVC 的其他 App 后重试。" +
                    if (detail.isNotEmpty()) " ($detail)" else ""
        }
    }

    fun stop() {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            synchronized(lock) {
                stopLocked()
            }
        } else {
            val latch = CountDownLatch(1)
            mainHandler.post {
                synchronized(lock) {
                    stopLocked()
                }
                latch.countDown()
            }
            latch.await(3, TimeUnit.SECONDS)
        }
    }

    private fun stopLocked() {
        stopFrameNotifyLoop()
        try {
            cameraHelper?.stopPreview()
        } catch (_: Exception) {
        }
        try {
            cameraHelper?.release()
        } catch (_: Exception) {
        }
        cameraHelper = null
        targetSurface = null
        targetDeviceName = null
        frameCallback = null
    }

    private fun startFrameNotifyLoop(onFrame: () -> Unit) {
        stopFrameNotifyLoop()
        val runnable = object : Runnable {
            override fun run() {
                frameCount.incrementAndGet()
                onFrame.invoke()
                frameNotifyHandler.postDelayed(this, 33)
            }
        }
        frameNotifyRunnable = runnable
        frameNotifyHandler.post(runnable)
    }

    private fun stopFrameNotifyLoop() {
        frameNotifyRunnable?.let { frameNotifyHandler.removeCallbacks(it) }
        frameNotifyRunnable = null
    }
}
