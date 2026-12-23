package com.agc.groundcontrol

import android.os.Build
import android.os.Bundle
import com.agc.groundcontrol.ble.BleSessionKeepAlive
import android.os.ParcelFileDescriptor
// RECEIVER_EXPORTED  RECEIVER_NOT_EXPORTED 仅在 Android 13+ (API 33+) 可用
// 使用反射或版本检查来避免在低版本上导入不存在的常量
import android.view.View
import android.view.ViewOutlineProvider
import android.graphics.Outline
import android.view.WindowManager
import android.view.WindowInsetsController
import android.view.SurfaceView
import android.view.SurfaceHolder
import android.view.MotionEvent
import android.view.Gravity
import android.graphics.PixelFormat
import android.graphics.Color
import android.graphics.Bitmap
import android.view.PixelCopy
import android.widget.FrameLayout
import android.widget.TextView
import android.widget.ImageButton
import android.widget.LinearLayout
import android.graphics.Typeface
import android.util.TypedValue
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterJNI
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.StandardMethodCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.view.TextureRegistry
import android.view.Surface
import android.media.MediaMuxer
import android.media.MediaRecorder
import android.media.MediaFormat
import android.hardware.usb.UsbManager
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbConstants
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothSocket
import java.util.UUID
import java.io.InputStream
import java.io.OutputStream
import java.io.IOException
import java.io.ByteArrayOutputStream
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.*
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.BroadcastReceiver
import android.content.pm.PackageManager
import androidx.core.content.ContextCompat
import androidx.core.app.ActivityCompat
import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import androidx.core.app.NotificationCompat
import android.net.VpnService
import android.net.Uri
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.wifi.WifiManager
import android.provider.OpenableColumns
import android.provider.Settings
import androidx.core.content.FileProvider
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.net.NetworkInterface
// 使用 C++ VideoPlayer 实现（PixelPilot 迁移）
import com.agc.groundcontrol.ipc.video.VideoPlayer
import com.agc.groundcontrol.ipc.video.IVideoParamsChanged
import com.agc.groundcontrol.ipc.video.DecodingInfo
import com.agc.groundcontrol.ipc.video.VideoSurfaceViewFactory
import com.agc.groundcontrol.ipc.wfb.WfbNgLink
import com.agc.groundcontrol.rtsp.RtspExoPlayerMethodChannel
import com.agc.groundcontrol.rtsp.RtspExoPlayerViewFactory
import com.agc.groundcontrol.gstreamer.RtspGstreamerAndroid
import com.agc.groundcontrol.gstreamer.RtspGstreamerThermalAndroid
import com.agc.groundcontrol.uvc.UvcDirectCaptureManager
import com.agc.groundcontrol.ipc.wfb.WfbNGStatsChanged
import com.agc.groundcontrol.ipc.wfb.WfbNGStats

// USB串口支持
import com.hoho.android.usbserial.driver.CdcAcmSerialDriver
import com.hoho.android.usbserial.driver.UsbSerialDriver
import com.hoho.android.usbserial.driver.UsbSerialProber
import com.hoho.android.usbserial.driver.UsbSerialPort
import com.hoho.android.usbserial.util.SerialInputOutputManager

class MainActivity: FlutterActivity() {
    companion object {
        private const val ACTION_USB_PERMISSION = "com.agc.groundcontrol.USB_PERMISSION"
        /** [android.hardware.Camera.CameraInfo.CAMERA_FACING_EXTERNAL] (API 28+) */
        private const val CAMERA_FACING_EXTERNAL = 2
        
        // 保存 MainActivity 实例的弱引用，用于 JNI 调用
        @Volatile
        private var instance: MainActivity? = null
        
        /**
         * 在缓冲区阻塞时触发GPU诊断
         * 此方法可以通过JNI从C++代码调用，或从Flutter端调用
         * 注意：此方法在 companion object 中，可以通过 @JvmStatic 暴露为静态方法
         */
        @JvmStatic
        fun diagnoseGpuOnBlocking() {
            val activity = instance
            if (activity == null) {
                android.util.Log.w("MainActivity", "⚠️ [GPU诊断] MainActivity 实例不可用，无法进行GPU诊断")
                return
            }
            
            android.util.Log.w("MainActivity", "🔍 [GPU诊断] 检测到缓冲区阻塞，开始GPU诊断...")
            val gpuInfo = activity.checkGpuUsage()
            
            // 输出诊断结果
            android.util.Log.w("MainActivity", "📊 [GPU诊断] GPU密集型应用数量: ${gpuInfo["runningGpuIntensiveApps"]}")
            android.util.Log.w("MainActivity", "📊 [GPU诊断] 系统内存状态: 可用=${gpuInfo["availableMemoryMB"]}MB, 低内存=${gpuInfo["lowMemory"]}")
            val maxMemMB = gpuInfo["maxMemoryMB"]
            val maxMemMBStr = if (maxMemMB is Long && maxMemMB >= 0) "${maxMemMB}MB" else "未知"
            android.util.Log.w("MainActivity", "📊 [GPU诊断] JVM内存使用: ${gpuInfo["usedMemoryJvmMB"]}MB / $maxMemMBStr")
            
            // 如果内存不足，给出建议
            if (gpuInfo["lowMemory"] == true) {
                android.util.Log.w("MainActivity", "⚠️ [GPU诊断] 系统内存不足，可能影响GPU性能，建议关闭其他应用")
            }
            
            if ((gpuInfo["runningGpuIntensiveApps"] as? Int ?: 0) > 0) {
                android.util.Log.w("MainActivity", "⚠️ [GPU诊断] 检测到其他GPU密集型应用在运行，可能占用GPU资源")
            }
        }

        /** 由 [UvcUsbPermissionReceiver] 投递 USB 视频权限结果（Manifest 显式 Receiver，全 ROM 可用）。 */
        @JvmStatic
        fun dispatchUvcUsbPermissionResult(device: UsbDevice?, granted: Boolean) {
            val activity = instance
            if (activity == null) {
                android.util.Log.w("MainActivity", "⚠️ [UVC] MainActivity 不可用，忽略 USB 权限回调")
                return
            }
            activity.runOnUiThread {
                activity.handleUvcUsbPermissionResult(device, granted)
            }
        }

        /**
         * 预览前补请求 USB 权限（Activity 在前台时弹系统窗，不在「应用权限」里）。
         */
        @JvmStatic
        fun requestUvcUsbPermissionBlocking(deviceId: String, timeoutMs: Long): Boolean {
            val activity = instance ?: return false
            val manager = activity.usbManager ?: return false
            val device = manager.deviceList.values.firstOrNull { it.deviceName == deviceId }
                ?: return false
            if (manager.hasPermission(device)) return true
            if (!activity.isActivityResumed) {
                android.util.Log.w(
                    "MainActivity",
                    "⚠️ [UVC] Activity 不在前台，无法弹出 USB 授权窗: $deviceId",
                )
                return false
            }
            val latch = java.util.concurrent.CountDownLatch(1)
            val granted = java.util.concurrent.atomic.AtomicBoolean(false)
            activity.runOnUiThread {
                activity.requestUvcDevicePermission(
                    deviceId,
                    object : io.flutter.plugin.common.MethodChannel.Result {
                        override fun success(result: Any?) {
                            granted.set(true)
                            latch.countDown()
                        }

                        override fun error(
                            errorCode: String,
                            errorMessage: String?,
                            errorDetails: Any?,
                        ) {
                            granted.set(false)
                            latch.countDown()
                        }

                        override fun notImplemented() {
                            granted.set(false)
                            latch.countDown()
                        }
                    },
                )
            }
            return try {
                latch.await(timeoutMs, java.util.concurrent.TimeUnit.MILLISECONDS) && granted.get()
            } catch (_: InterruptedException) {
                false
            }
        }
    }
    
    private val USB_CHANNEL = "com.agc.groundcontrol/usb_serial"
    private val USB_SERIAL_EVENTS_CHANNEL = "com.agc.groundcontrol/usb_serial_events"
    private val UVC_INPUT_CHANNEL = "com.agc.groundcontrol/uvc_input"
    private val USB_ATTACH_EVENTS_CHANNEL = "com.agc.groundcontrol/usb_attach_events"
    private val CLASSIC_BT_CHANNEL = "com.agc.groundcontrol/classic_bluetooth"
    private val FILE_CHANNEL = "com.agc.groundcontrol/file_handler"
    private val USB_NETWORK_CHANNEL = "com.agc.groundcontrol/usb_network"
    private val DFU_CHANNEL = "com.agc.groundcontrol/dfu"
    private val APP_UPDATE_CHANNEL = "com.agc.groundcontrol/app_update"
    private val OPENIPC_CHANNEL = "com.agc.groundcontrol/openipc"
    private val WIFI_MULTICAST_CHANNEL = "com.agc.groundcontrol/wifi_multicast"
    /** WFB-NG 接收统计（EventChannel）：0.5s 一个窗口，供「链路体检」使用。 */
    private val WFB_STATS_CHANNEL = "com.agc.groundcontrol/wfb_stats"
    
    private var usbChannel: MethodChannel? = null
    private var usbSerialEventsSink: EventChannel.EventSink? = null
    private var uvcInputChannel: MethodChannel? = null
    private var usbAttachEventsSink: EventChannel.EventSink? = null
    private var pendingUsbAttachEvent: Map<String, Any?>? = null
    /** 启动快照 + 已处理插入，用于忽略 ROM 重放 ATTACHED 导致的误弹窗。 */
    private val usbDevicesKnownConnected = mutableSetOf<String>()
    private var classicBtChannel: MethodChannel? = null
    private var fileChannel: MethodChannel? = null
    private var appUpdateChannel: MethodChannel? = null
    private var usbNetworkChannel: MethodChannel? = null
    private var dfuChannel: MethodChannel? = null
    private var openIpcChannel: MethodChannel? = null
    private var wifiMulticastChannel: MethodChannel? = null
    private var physicalJoystickPlugin: PhysicalJoystickPlugin? = null
    private var ttsPlayerPlugin: TtsPlayerPlugin? = null
    private var physicalJoystickHapticPlugin: PhysicalJoystickHapticPlugin? = null
    private var selectedUvcDeviceName: String? = null
    private var pendingUvcPermissionResult: MethodChannel.Result? = null
    private var pendingUvcPermissionDeviceId: String? = null
    /** Android 9+ UVC：先申请 CAMERA，再申请 USB 权限时暂存的 USB 设备 id。 */
    private var pendingUvcUsbDeviceAfterCamera: String? = null
    /** 插入采集卡时：CAMERA 授予后继续执行的 USB 权限请求。 */
    private var pendingUvcAttachUsbAfterCamera: UsbDevice? = null
    private var uvcPermissionTimeoutRunnable: Runnable? = null
    private var uvcPermissionRequestedAtMs: Long = 0
    private var isActivityResumed: Boolean = false
    private val usbAttachNotificationBaseId = 8400
    private val usbAttachNotificationChannelId = "usb_device_attach"

    // WiFi MulticastLock：Android 默认会过滤组播包，不加锁可能导致 UDP 组播/部分广播无法接收
    private var wifiMulticastLock: WifiManager.MulticastLock? = null

    private fun acquireWifiMulticastLock(): Boolean {
        return try {
            val wifiManager = applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager
            if (wifiManager == null) {
                android.util.Log.w("MainActivity", "⚠️ [WiFiMulticast] WifiManager 不可用，无法获取 MulticastLock")
                return false
            }

            if (wifiMulticastLock == null) {
                wifiMulticastLock = wifiManager.createMulticastLock("AGC_WiFiMulticastLock").apply {
                    // 我们只在 UDP 连接期间持有一次锁，避免引用计数错配导致无法释放
                    setReferenceCounted(false)
                }
            }

            if (wifiMulticastLock?.isHeld != true) {
                wifiMulticastLock?.acquire()
                android.util.Log.d("MainActivity", "✅ [WiFiMulticast] MulticastLock 已获取")
            }

            true
        } catch (e: SecurityException) {
            android.util.Log.e("MainActivity", "❌ [WiFiMulticast] 获取 MulticastLock 权限不足: ${e.message}", e)
            false
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [WiFiMulticast] 获取 MulticastLock 失败: ${e.message}", e)
            false
        }
    }

    private fun releaseWifiMulticastLock(): Boolean {
        return try {
            val lock = wifiMulticastLock
            if (lock != null && lock.isHeld) {
                lock.release()
                android.util.Log.d("MainActivity", "✅ [WiFiMulticast] MulticastLock 已释放")
            }
            true
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [WiFiMulticast] 释放 MulticastLock 失败: ${e.message}", e)
            false
        }
    }
    
    // DFU处理
    private var dfuHandler: DfuHandler? = null
    
    // OpenIpc视频相关实例 - 使用 C++ VideoPlayer 实现（PixelPilot 迁移，低延迟）
    // 注意：根据需求，这些资源只在视频开关开启时创建
    // Texture 相关（用于直接解码模式）
    private var videoPlayer: VideoPlayer? = null
    
    // 视频录制相关
    private var mediaRecorder: MediaRecorder? = null
    private var isRecording = false
    private var recordingFilePath: String? = null
    private var wfbNgLink: WfbNgLink? = null

    /** Timer 线程写、主线程读，需要 @Volatile。 */
    @Volatile
    private var wfbStatsSink: EventChannel.EventSink? = null
    private var currentWfbChannel: Int = 60 // 默认信道
    private var currentUsbDevice: UsbDevice? = null
    private var isWfbNgLinkStarted: Boolean = false
    private var lastDeviceSwitchTime: Long = 0 // 记录最后一次设备切换的时间
    private var isUserInitiatedVideoStart: Boolean = false // 跟踪用户是否主动打开过视频开关
    
    // 方案2：直接 SurfaceView（绕过 PlatformView，解决 Android 11 兼容性问题）
    private var directSurfaceView: android.view.SurfaceView? = null
    private var directSurfaceHolder: android.view.SurfaceHolder? = null
    private var directSurfaceContainer: FrameLayout? = null // 容器，包含 SurfaceView 和 UI 覆盖层
    private var windowManager: WindowManager? = null
    private var surfaceViewParams: WindowManager.LayoutParams? = null
    private var isDirectSurfaceViewVisible: Boolean = false
    
    // 视频窗口状态（Android 11 上由 Android 端管理）
    private var videoWindowState: String = "normal" // "normal", "minimized", "fullscreen"
    private var isStateChangedByUser: Boolean = false // 标记状态是否由用户操作改变
    private var videoWindowPosition: Pair<Int, Int> = Pair(0, 0) // x, y (物理像素)
    private var videoWindowSize: Pair<Int, Int> = Pair(800, 600) // width, height (物理像素)
    private var isDraggingWindow: Boolean = false
    private var dragStartX: Float = 0f
    private var dragStartY: Float = 0f
    private var dragStartWindowX: Int = 0
    private var dragStartWindowY: Int = 0
    private var isResizingWindow: Boolean = false
    private var resizeStartX: Float = 0f
    private var resizeStartY: Float = 0f
    private var resizeStartWidth: Int = 0
    private var resizeStartHeight: Int = 0
    
    // 触摸事件诊断计数器
    private var dragMoveCount = 0
    
    // 双击事件检测
    private var lastTapTime: Long = 0
    private var lastTapX: Float = 0f
    private var lastTapY: Float = 0f
    private val doubleTapTimeout: Long = 300 // 双击时间间隔（毫秒）
    private val doubleTapDistance: Float = 50f // 双击距离阈值（像素）
    
    // UI 覆盖层组件
    private var overlayFpsText: TextView? = null
    private var overlayLatencyText: TextView? = null
    private var overlayStatusText: TextView? = null
    private var overlayLoadingView: View? = null
    
    // 最小化恢复按钮（独立窗口）
    private var restoreButtonContainer: FrameLayout? = null
    private var restoreButtonParams: WindowManager.LayoutParams? = null
    
    // 同步锁：防止并发创建 WfbNgLink 对象（避免 spdlog logger 冲突）
    @Volatile
    private var isCreatingWfbNgLink: Boolean = false
    private val wfbNgLinkLock = Any()
    
    // 记录上次释放 WfbNgLink 的时间，用于判断是否需要更长的等待时间
    @Volatile
    private var lastWfbNgLinkReleaseTime: Long = 0
    
    // 记录每个 viewId 的 Surface 尺寸，用于避免相同尺寸时重复刷新
    private val lastSurfaceSizeMap = mutableMapOf<Int, Pair<Int, Int>>()
    
    // 设备可靠性跟踪（用于优先选择更可靠的设备）
    private val deviceReliabilityMap = mutableMapOf<String, DeviceReliabilityInfo>()
    
    // 设备可靠性信息类
    private data class DeviceReliabilityInfo(
        val deviceName: String,
        val vendorId: Int,
        val productId: Int,
        var successCount: Int = 0,
        var failureCount: Int = 0,
        var lastSuccessTime: Long = 0,
        var lastFailureTime: Long = 0
    ) {
        // 计算可靠性分数（0.0-1.0）
        fun getReliabilityScore(): Float {
            val totalAttempts = successCount + failureCount
            if (totalAttempts == 0) {
                // 新设备，根据PID判断初始可靠性
                return when (productId) {
                    0x881a -> 0.8f // RTL8812AU (通常更可靠，EFUSE读取成功率高)
                    0x8153 -> 0.3f // RTL8153 (EFUSE读取经常失败)
                    else -> 0.5f   // 其他设备，中性评分
                }
            }
            // 根据历史成功率计算
            val successRate = successCount.toFloat() / totalAttempts
            // 如果最近成功过，给予加分
            val recentSuccessBonus = if (lastSuccessTime > lastFailureTime && 
                                         System.currentTimeMillis() - lastSuccessTime < 300000) { // 5分钟内
                0.1f
            } else {
                0f
            }
            return (successRate + recentSuccessBonus).coerceIn(0f, 1f)
        }
    }
    
    // 记录设备启动成功
    private fun recordDeviceSuccess(device: UsbDevice) {
        val deviceName = device.deviceName
        val info = deviceReliabilityMap.getOrPut(deviceName) {
            DeviceReliabilityInfo(deviceName, device.vendorId, device.productId)
        }
        info.successCount++
        info.lastSuccessTime = System.currentTimeMillis()
        android.util.Log.d("MainActivity", "✅ [设备可靠性] 记录设备成功: $deviceName, PID=0x${device.productId.toString(16)}, 成功率: ${String.format("%.2f", info.getReliabilityScore())}")
    }
    
    // 记录设备Startup failed
    private fun recordDeviceFailure(device: UsbDevice, reason: String = "") {
        val deviceName = device.deviceName
        val info = deviceReliabilityMap.getOrPut(deviceName) {
            DeviceReliabilityInfo(deviceName, device.vendorId, device.productId)
        }
        info.failureCount++
        info.lastFailureTime = System.currentTimeMillis()
        android.util.Log.w("MainActivity", "❌ [设备可靠性] 记录设备失败: $deviceName, PID=0x${device.productId.toString(16)}, 原因: $reason, 成功率: ${String.format("%.2f", info.getReliabilityScore())}")
    }
    
    // 获取设备的初始可靠性分数（用于新设备）
    private fun getInitialReliabilityScore(device: UsbDevice): Float {
        return when (device.productId) {
            0x881a -> 0.8f // RTL8812AU (通常更可靠)
            0x8153 -> 0.3f // RTL8153 (EFUSE读取经常失败)
            else -> 0.5f   // 其他设备，中性评分
        }
    }
    
    /// 检查视频显示开关是否开启（从Flutter SharedPreferences读取）
    private fun isVideoDisplayEnabled(): Boolean {
        return try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            prefs.getBoolean("flutter.video_enabled", false)
        } catch (e: Exception) {
            android.util.Log.w("MainActivity", "⚠️ 读取视频开关状态失败: ${e.message}")
            false // 默认关闭
        }
    }
    
    /// 检查当前视频源类型是否为OpenIPC
    private fun isOpenIpcSource(): Boolean {
        return try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val videoSourceType = prefs.getString("flutter.video_source_type", "rtsp") ?: "rtsp"
            videoSourceType == "openipc"
        } catch (e: Exception) {
            android.util.Log.w("MainActivity", "⚠️ 读取视频源类型失败: ${e.message}")
            false // 默认不是OpenIPC
        }
    }
    
    /// 完全停止并释放所有OpenIPC资源
    /// @param fullyRelease 是否完全释放（包括将 wfbNgLink 设为 null）
    ///                     - true: 视频开关关闭时，完全释放所有资源
    ///                     - false: 重置网卡时，只停止设备，保留对象引用（避免 spdlog logger 冲突）
    private fun stopAllOpenIpcResources(fullyRelease: Boolean = true) {
        android.util.Log.d("MainActivity", "🛑 [OpenIPC] 停止并释放资源（fullyRelease=$fullyRelease）")
        try {
            // 1. 停止 VideoPlayer
            if (videoPlayer != null) {
                try {
                    videoPlayer?.stopAndRemoveReceiverDecoder()
                    android.util.Log.d("MainActivity", "✅ [OpenIPC] VideoPlayer 已停止")
                } catch (e: Exception) {
                    android.util.Log.w("MainActivity", "⚠️ 停止 VideoPlayer 时出错: ${e.message}")
                }
                videoPlayer = null
            }
            
            // 2. 停止 WfbNgLink（先停止运行，然后显式清理资源）
            if (wfbNgLink != null) {
                val wfbNgLinkInstance = wfbNgLink // 保存引用，避免在等待过程中被其他线程修改
                stopWfbNgLink()
                
                // 关键：如果完全释放，等待设备停止后显式清理 spdlog logger
                if (fullyRelease) {
                    // 等待设备完全停止（使用 Thread.sleep，因为这是同步函数）
                    try {
                        var waitCount = 0
                        val maxWaitCount = 40 // 40 * 50ms = 2秒
                        while (waitCount < maxWaitCount && wfbNgLinkInstance?.isRunning() == true) {
                            Thread.sleep(50)
                            waitCount++
                        }
                        if (wfbNgLinkInstance?.isRunning() == true) {
                            android.util.Log.w("MainActivity", "⚠️ [OpenIPC] WfbNgLink 停止超时，强制清理资源")
                        } else {
                            android.util.Log.d("MainActivity", "✅ [OpenIPC] WfbNgLink 已完全停止（等待 ${waitCount * 50}ms）")
                        }
                    } catch (e: Exception) {
                        android.util.Log.w("MainActivity", "⚠️ 等待 WfbNgLink 停止时出错: ${e.message}")
                    }
                    
                    // 关键修复：显式清理 spdlog logger，而不是被动等待
                    // 这样可以立即清理资源，避免 "logger already exists" 错误
                    try {
                        wfbNgLinkInstance?.cleanup()
                        android.util.Log.d("MainActivity", "✅ [OpenIPC] spdlog logger 已显式清理")
                    } catch (e: Exception) {
                        android.util.Log.w("MainActivity", "⚠️ 清理 spdlog logger 时出错: ${e.message}")
                    }
                    
                    // 3. 释放 WfbNgLink 对象
                    // 关键：在释放前，再次确认对象引用没有被其他线程修改
                    synchronized(wfbNgLinkLock) {
                        if (wfbNgLink == wfbNgLinkInstance) {
                            wfbNgLink = null
                            lastWfbNgLinkReleaseTime = System.currentTimeMillis() // 记录释放时间
                            android.util.Log.d("MainActivity", "✅ [OpenIPC] WfbNgLink 对象已释放（完全释放模式），记录释放时间")
                        } else {
                            android.util.Log.w("MainActivity", "⚠️ [OpenIPC] WfbNgLink 对象引用已改变，跳过释放（可能已被其他线程创建）")
                        }
                    }
                } else {
                    android.util.Log.d("MainActivity", "💡 [OpenIPC] WfbNgLink 对象保留（重置网卡模式，避免 spdlog logger 冲突）")
                }
            } else {
                android.util.Log.d("MainActivity", "💡 [OpenIPC] WfbNgLink 对象已为 null，无需释放")
            }
            
            android.util.Log.d("MainActivity", "✅ [OpenIPC] 资源已${if (fullyRelease) "完全" else "部分"}释放")
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [OpenIPC] 释放资源失败: ${e.message}", e)
        }
    }
    // 管理多个USB WiFi适配器（参考 PixelPilot activeWifiAdapters）
    private val activeWifiAdapters = mutableMapOf<String, UsbDevice>()
    // 防止重复请求权限：记录最近一次权限请求的时间和设备
    private var lastPermissionRequestTime: Long = 0
    private var lastPermissionRequestDevice: String? = null
    private val PERMISSION_REQUEST_COOLDOWN_MS = 3000L // 3秒内不重复请求同一设备的权限
    private var isPermissionRequestInProgress: Boolean = false // 是否正在请求权限
    private val surfaceRegistry = mutableMapOf<Int, Surface>()
    private var currentActiveViewId: Int? = null
    private var openIpcVideoWidth: Int = 1280
    private var openIpcVideoHeight: Int = 720
    private val textureRegistry = mutableMapOf<Long, android.graphics.SurfaceTexture>()
    private var flutterEngine: FlutterEngine? = null // 保存 Flutter 引擎引用，用于注册纹理
    /// Android 11 OpenIPC：Flutter Texture 出画，HUD/顶栏/地图小窗可叠在画面上。
    private val OPENIPC_FLUTTER_TEXTURE_VIEW_ID = -2
    private var openIpcTextureEntry: TextureRegistry.SurfaceTextureEntry? = null
    private var openIpcTextureSurface: Surface? = null
    
    // USB串口相关
    /** 用户/自动连接仍希望保持 USB 会话；切后台后只在此为 true 时才向 Flutter 报断开。 */
    private var usbSessionWanted = false
    private var usbManager: UsbManager? = null
    private var usbConnection: android.hardware.usb.UsbDeviceConnection? = null
    private var usbSerialPort: UsbSerialPort? = null
    private var usbIoManager: SerialInputOutputManager? = null
    private var usbReadJob: Job? = null
    private val usbFlutterMainHandler = android.os.Handler(android.os.Looper.getMainLooper())
    private val usbFlutterDispatchLock = Any()
    private val usbFlutterPendingBytes = mutableListOf<Int>()
    private var usbFlutterDispatchScheduled = false
    private val usbFlutterDispatchDelayMs = 2L // 低延迟链路优先，仍保留小窗合包避免刷爆 MethodChannel
    private val usbFlutterImmediateFlushBytes = 192
    private var usbFlutterBatchSeq = 0
    private val usbWriteScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val usbWriteLock = Any()
    @Volatile private var usbWriteEnabled = false
    @Volatile private var usbDisconnectNotified = false
    private data class PendingUsbSerialConnect(
        val usbDeviceName: String,
        val displayDeviceName: String,
        val baudrate: Int,
    )
    private var pendingUsbSerialConnect: PendingUsbSerialConnect? = null
    private var pendingUsbSerialResult: MethodChannel.Result? = null
    private val deliveredMethodResults =
        java.util.Collections.synchronizedMap(java.util.WeakHashMap<MethodChannel.Result, Boolean>())

    private fun deliverResultSuccessOnce(result: MethodChannel.Result, value: Any?) {
        val shouldDeliver = synchronized(deliveredMethodResults) {
            if (deliveredMethodResults.containsKey(result)) {
                false
            } else {
                deliveredMethodResults[result] = true
                true
            }
        }
        if (shouldDeliver) {
            result.success(value)
        } else {
            android.util.Log.w("MainActivity", "⚠️ [MethodChannel] duplicate success suppressed")
        }
    }

    private fun deliverResultErrorOnce(
        result: MethodChannel.Result,
        code: String,
        message: String?,
        details: Any? = null,
    ) {
        val shouldDeliver = synchronized(deliveredMethodResults) {
            if (deliveredMethodResults.containsKey(result)) {
                false
            } else {
                deliveredMethodResults[result] = true
                true
            }
        }
        if (shouldDeliver) {
            result.error(code, message, details)
        } else {
            android.util.Log.w("MainActivity", "⚠️ [MethodChannel] duplicate error suppressed: $code")
        }
    }
    
    // USB网卡检测相关
    private var usbNetworkReceiver: BroadcastReceiver? = null
    private var connectivityManager: ConnectivityManager? = null
    private var networkCallback: ConnectivityManager.NetworkCallback? = null
    private val USB_PERMISSION_REQUEST_CODE = 1001
    private val UVC_USB_PERMISSION_PI_REQUEST_CODE = 7103
    private val UVC_CAMERA_PERMISSION_REQUEST_CODE = 7104
    
    // DFU设备权限请求延迟处理（避免设备从DFU模式切换到正常模式时重复请求权限）
    private var pendingDfuPermissionRequest: Job? = null
    private val dfuPermissionDelay = 1000L // 延迟1秒，等待设备可能从DFU模式切换到正常模式
    
    // 预申请权限队列：存储待请求权限的设备列表（按优先级排序）
    private val pendingPermissionDevices = mutableListOf<Pair<String, UsbDevice>>()     
    // 经典蓝牙相关
    private var bluetoothAdapter: BluetoothAdapter? = null
    private var bluetoothSocket: BluetoothSocket? = null
    private var bluetoothScanReceiver: BroadcastReceiver? = null
    private var bluetoothBondReceiver: BroadcastReceiver? = null
    private val discoveredDevices = mutableSetOf<String>() // 用于去重，存储已发现的设备地址
    private var pairingDeviceAddress: String? = null // 当前正在配对的设备地址
    private var pairingResult: MethodChannel.Result? = null // 配对结果回调
    private var btReadJob: Job? = null
    
    override fun onCreate(savedInstanceState: Bundle?) {
        // 保存实例引用，用于 JNI 调用
        instance = this
        super.onCreate(savedInstanceState)

        // 现场崩溃排查：未捕获异常写到 Android/data/<包名>/files/crash/
        runCatching { CrashLogger.install(this) }
        
        // Android 11 兼容性：记录 Android 版本信息
        if (Build.VERSION.SDK_INT == Build.VERSION_CODES.R) { // API 30 = Android 11
            android.util.Log.d("MainActivity", "💡 [Android11] 检测到 Android 11 (API 30)，启用兼容性模式")
        }
        
        // 强制使用 IPv4（避免 Socket 自动绑定 IPv6）
        try {
            System.setProperty("java.net.preferIPv4Stack", "true")
            System.setProperty("java.net.preferIPv6Addresses", "false")
            android.util.Log.d("MainActivity", "✅ 已设置系统属性强制使用 IPv4")
        } catch (e: Exception) {
            android.util.Log.w("MainActivity", "⚠️ 无法设置 IPv4 偏好: ${e.message}")
        }
        
        // 检测华为设备
        val isHuaweiDevice = Build.MANUFACTURER.equals("Huawei", ignoreCase = true) ||
                            Build.MANUFACTURER.equals("HONOR", ignoreCase = true)
        if (isHuaweiDevice) {
            android.util.Log.d("MainActivity", "检测到华为设备: ${Build.MANUFACTURER} ${Build.MODEL}, EMUI版本: ${Build.DISPLAY}")
        }
        
        try {
            // 处理文件打开意图
            handleFileIntent(intent)
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "处理文件意图失败", e)
        }
        
        try {
            // 启用边缘到边缘显示，允许内容显示在系统栏后面（包括刘海/摄像头区域）
            // 仅在支持的版本上使用，华为设备可能不支持
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                try {
                    WindowCompat.setDecorFitsSystemWindows(window, false)
                    window.setDecorFitsSystemWindows(false)
                } catch (e: Exception) {
                    android.util.Log.w("MainActivity", "WindowCompat.setDecorFitsSystemWindows失败，可能不支持: ${e.message}")
                }
            }
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "设置窗口属性失败", e)
        }
        
        try {
            // 设置允许内容延伸到刘海/摄像头区域
            // Android 9.0+ (API 28+) 支持刘海/打孔屏
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                val layoutParams = window.attributes
                layoutParams.layoutInDisplayCutoutMode = 
                    WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
                window.attributes = layoutParams
            }
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "设置刘海屏模式失败", e)
        }
        
        try {
            applyImmersiveSystemUi()
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "设置全屏模式失败", e)
        }
        
        try {
            // 保持屏幕常亮
            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "设置屏幕常亮失败", e)
        }
        
        try {
            // 初始化USB Manager（可能为null，华为设备可能不支持）
            usbManager = getSystemService(Context.USB_SERVICE) as? UsbManager
            if (usbManager == null) {
                android.util.Log.w("MainActivity", "USB服务不可用（可能不支持或权限问题）")
            } else {
                // 初始化DFU处理器
                dfuHandler = DfuHandler(usbManager!!)
                android.util.Log.d("MainActivity", "✅ DFU处理器已初始化")
                
                snapshotUsbDevicesPresentAtStartup()
                // 关键优化：USB 权限在用户进入连接/视频相关功能时再申请（见 refreshWifiAdapters / requestUsbNetworkPermission），
                // 冷启动不再批量弹窗，减轻主线程与首屏争用。
                // 冷启动：用户点系统「用 AGC 打开」插入 USB 时 Intent 在 onCreate，不在 onNewIntent
                handleUsbDeviceAttachedIntent(intent)
            }
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "初始化USB Manager失败", e)
            usbManager = null
            dfuHandler = null
        }
        
        // 冷启动竞态修复：Dart 侧会在启动时异步 resetVideoEnabled()，但其执行晚于本次
        // onCreate→onResume。若上次会话残留 flutter.video_enabled=true，首个 onResume 会
        // 基于陈旧状态自动拉起 OpenIPC（含阻塞的 refreshWifiAdapters）→ 卡死/ANR。
        // 这里在 onCreate 早期同步清零该标志（与“每次启动默认关闭”语义一致），
        // SharedPreferences 内存值会立即更新，保证随后的 onResume 读到 false。
        try {
            getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                .edit()
                .putBoolean("flutter.video_enabled", false)
                .apply()
            android.util.Log.d("MainActivity", "🧹 [onCreate] 已清零陈旧的 video_enabled，规避冷启动竞态")
        } catch (e: Exception) {
            android.util.Log.w("MainActivity", "⚠️ [onCreate] 清零 video_enabled 失败: ${e.message}")
        }

        // 初始化 IPC（参考 PixelPilot 的 VideoActivity.onCreate）
        android.util.Log.i("MainActivity", "📡 开始初始化 IPC...")
        // 优化：将文件 I/O 操作移到后台线程，避免阻塞主线程
        CoroutineScope(Dispatchers.IO).launch {
            try {
                // 1. 初始化 gs.key（参考 PixelPilot）
                setDefaultGsKey()
                copyGSKey()
                android.util.Log.i("MainActivity", "✅ IPC gs.key 初始化完成")
                
                // 2. 对象创建改为按需创建（用户打开视频开关时再创建）
                // 不再在 onCreate 时预创建对象，避免不必要的资源占用
                android.util.Log.d("MainActivity", "💡 [OpenIPC] 对象将在用户打开视频开关时按需创建")
            } catch (e: Exception) {
                android.util.Log.e("MainActivity", "❌ IPC Initialization failed: ${e.message}", e)
            }
        }
        
        // 4. 启动 VPN 服务（参考 PixelPilot startVpnService()）
        // 注意：VPN服务启动需要用户授权，在onActivityResult中处理
        startVpnService()
        
        try {
            // 初始化蓝牙适配器（可能为null，华为设备可能不支持或需要权限）
            bluetoothAdapter = BluetoothAdapter.getDefaultAdapter()
            if (bluetoothAdapter == null) {
                android.util.Log.w("MainActivity", "Bluetooth adapter unavailable（可能不支持或需要权限）")
            }
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "初始化蓝牙适配器失败", e)
            bluetoothAdapter = null
        }
        
        try {
            // 初始化网络管理器（可能为null）
            connectivityManager = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            if (connectivityManager == null) {
                android.util.Log.w("MainActivity", "网络服务不可用")
            }
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "初始化网络管理器失败", e)
            connectivityManager = null
        }
        
        try {
            // 注册USB设备监听（可能失败，华为设备可能有额外限制）
            registerUsbDeviceReceiver()
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "注册USB设备监听失败", e)
            // 不抛出异常，允许应用继续启动
        }
        
        try {
            // 注册网络变化监听（用于检测USB网卡，可能失败）
            registerNetworkCallback()
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "注册网络回调失败", e)
            // 不抛出异常，允许应用继续启动
        }
    }
    
    /**
     * 获取 Flutter Shell 参数
     * 根据 Android 版本动态选择是否使用 Impeller 渲染后端
     * - Android >= 33: 使用 Impeller（性能更好）
     * - Android < 33: 禁用 Impeller，使用 Skia（兼容性更好）
     * 
     * Impeller 在 Android < 33 上存在兼容性问题，特别是 ImageTextureEntry 无法等待 fence
     */
    override fun getFlutterShellArgs(): io.flutter.embedding.engine.FlutterShellArgs {
        val sdkInt = android.os.Build.VERSION.SDK_INT
        
        // 根据 Android 版本动态创建 FlutterShellArgs
        val argsList = mutableListOf<String>()

        // 可配置回退开关：部分机型（如小米/HyperOS 高分高刷屏）首帧 Impeller 初始化
        // 可能加重卡顿。读取 flutter.force_disable_impeller（Dart 侧可写入持久化），
        // 为 true 时无论系统版本一律禁用 Impeller 改用 Skia，便于现场对照排查。
        val forceDisableImpeller = try {
            getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                .getBoolean("flutter.force_disable_impeller", false)
        } catch (e: Exception) {
            false
        }

        // 根据配置/Android 版本动态添加 Impeller 配置
        if (forceDisableImpeller) {
            argsList.add("--disable-impeller")
            android.util.Log.w("MainActivity", "⚠️ [Impeller配置] 已通过 force_disable_impeller 强制禁用 Impeller，使用 Skia（设备: ${android.os.Build.MANUFACTURER} ${android.os.Build.MODEL}, API $sdkInt）")
        } else if (sdkInt >= 33) {
            // Android 13+ (API 33+): 启用 Impeller（性能更好）
            argsList.add("--enable-impeller")
            android.util.Log.i("MainActivity", "✅ [Impeller配置] Android 版本 (API $sdkInt) >= 33，启用 Impeller 渲染后端（性能优化）")
        } else {
            // Android < 33: 禁用 Impeller，使用 Skia（兼容性更好）
            argsList.add("--disable-impeller")
            android.util.Log.w("MainActivity", "⚠️ [Impeller配置] Android 版本 (API $sdkInt) < 33，禁用 Impeller 渲染后端，使用 Skia（兼容性优先）")
            android.util.Log.w("MainActivity", "⚠️ [Impeller配置] 原因：Impeller 在 Android < 33 上存在 ImageTextureEntry fence 兼容性问题")
            android.util.Log.w("MainActivity", "⚠️ [Impeller配置] 设备: ${android.os.Build.MANUFACTURER} ${android.os.Build.MODEL}")
        }
        
        // 创建新的 FlutterShellArgs 实例
        return try {
            io.flutter.embedding.engine.FlutterShellArgs(argsList.toTypedArray())
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [Impeller配置] 创建 FlutterShellArgs 失败: ${e.message}", e)
            // 如果创建失败，返回基础参数（不包含 Impeller 配置，使用默认行为）
            android.util.Log.w("MainActivity", "⚠️ [Impeller配置] 回退到默认配置")
            super.getFlutterShellArgs()
        }
    }
    
    override fun dispatchKeyEvent(event: android.view.KeyEvent): Boolean {
        physicalJoystickPlugin?.let { plugin ->
            if (plugin.handleKeyEvent(event)) return true
        }
        return super.dispatchKeyEvent(event)
    }

    override fun dispatchGenericMotionEvent(event: android.view.MotionEvent): Boolean {
        physicalJoystickPlugin?.let { plugin ->
            if (plugin.handleGenericMotionEvent(event)) return true
        }
        return super.dispatchGenericMotionEvent(event)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        RtspGstreamerAndroid.detach(flutterEngine)
        RtspGstreamerThermalAndroid.detach(flutterEngine)
        ttsPlayerPlugin?.dispose()
        ttsPlayerPlugin = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        // 保存 Flutter 引擎引用，用于注册纹理
        this.flutterEngine = flutterEngine

        // ELRS / CRSF（USB 高频头）MethodChannel + EventChannel
        CrsfPlugin(this).register(flutterEngine.dartExecutor.binaryMessenger)

        physicalJoystickPlugin = PhysicalJoystickPlugin(this).also {
            it.register(flutterEngine.dartExecutor.binaryMessenger)
        }
        PhysicalJoystickHapticPlugin(this).also {
            it.register(flutterEngine.dartExecutor.binaryMessenger)
        }

        // 离线语音包（sherpa-onnx 合成）的 WAV 播放
        ttsPlayerPlugin = TtsPlayerPlugin(this).also {
            it.register(flutterEngine.dartExecutor.binaryMessenger)
        }
        
        // Impeller 配置已通过 getFlutterShellArgs() 动态设置，这里只记录日志
        val sdkInt = android.os.Build.VERSION.SDK_INT
        if (sdkInt < 33) {
            android.util.Log.d("MainActivity", "💡 [兼容性] 当前运行在 Android < 33 (API $sdkInt)，已自动禁用 Impeller，使用 Skia 渲染后端")
        } else {
            android.util.Log.d("MainActivity", "💡 [兼容性] 当前运行在 Android >= 33 (API $sdkInt)，已自动启用 Impeller 渲染后端")
        }
        
        // 注册 Platform View Factory（使用 Android 直接解码模式）
        // 参考 FPVue 工程：完全由 Surface 生命周期控制 VideoPlayer
        val videoSurfaceFactory = VideoSurfaceViewFactory(
            flutterEngine.dartExecutor.binaryMessenger,
            object : VideoSurfaceViewFactory.OnSurfaceReadyCallback {
                override fun onSurfaceReady(viewId: Int, surface: android.view.Surface) {
                    // Surface 就绪回调
                    // 注意：全屏切换时，Surface 可能会被销毁和重建，但这是正常的 UI 布局变化
                    // 如果 VideoPlayer 已存在，只需要重新启动解码器，不需要重新创建 VideoPlayer 和 WfbNgLink
                    android.util.Log.d("MainActivity", "✅ Surface 已创建: viewId=$viewId（使用 C++ VideoPlayer）")
                    android.util.Log.d("MainActivity", "📱 [设备信息] Android版本: API ${android.os.Build.VERSION.SDK_INT}, 设备: ${android.os.Build.MANUFACTURER} ${android.os.Build.MODEL}")
                    
                    // 低版本 Android 兼容性检查（Android < 33 时，Impeller 渲染后端可能不支持某些特性）
                    val isLowVersionAndroid = android.os.Build.VERSION.SDK_INT < 33
                    if (isLowVersionAndroid) {
                        android.util.Log.w("MainActivity", "⚠️ [兼容性] 检测到低版本 Android (API ${android.os.Build.VERSION.SDK_INT} < 33)，可能存在 Impeller 渲染兼容性问题")
                        android.util.Log.w("MainActivity", "⚠️ [兼容性] ImageTextureEntry 在 Android < 33 上无法等待 fence，可能导致渲染问题")
                    }
                    
                    // 验证 Surface 有效性
                    if (!surface.isValid) {
                        android.util.Log.e("MainActivity", "❌ [Surface验证] Surface 无效: viewId=$viewId")
                        return
                    }
                    
                    // 优化：Android 12+ (API 31+) 设置Surface帧率，帮助系统更好地管理Surface队列
                    // 参考：https://developer.android.com/reference/android/view/Surface#setFrameRate(float,%20int)
                    if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.S) {
                        try {
                            // 设置帧率为60fps（视频通常为30或60fps，设置为60可以匹配大多数情况）
                            // 使用反射调用setFrameRate，因为常量在Kotlin中可能无法直接访问
                            val surfaceClass = surface.javaClass
                            val setFrameRateMethod = surfaceClass.getMethod("setFrameRate", Float::class.java, Int::class.java)
                            // FRAME_RATE_COMPATIBILITY_FIXED_SOURCE = 1 (固定帧率模式，用于视频播放)
                            val compatibilityMode = 1 // FRAME_RATE_COMPATIBILITY_FIXED_SOURCE
                            setFrameRateMethod.invoke(surface, 60.0f, compatibilityMode)
                            android.util.Log.d("MainActivity", "✅ [Surface优化] 已设置Surface帧率: 60fps (API ${android.os.Build.VERSION.SDK_INT})")
                        } catch (e: Exception) {
                            android.util.Log.w("MainActivity", "⚠️ [Surface优化] 设置Surface帧率失败: ${e.message}")
                        }
                    } else {
                        android.util.Log.d("MainActivity", "💡 [Surface优化] Android版本过低 (API ${android.os.Build.VERSION.SDK_INT})，不支持Surface.setFrameRate()")
                    }
                    
                    // 关键修复：立即注册 Surface，避免在后续处理期间 Surface 被销毁
                    // 必须在主线程上设置，确保线程安全
                    // Android 11 兼容性：立即注册并尝试启动，不等待，避免 Surface 在等待期间被销毁
                    runOnUiThread {
                        // 立即注册 Surface，即使后续处理失败，Surface 也已经注册
                        surfaceRegistry[viewId] = surface
                        val previousViewId = currentActiveViewId
                        currentActiveViewId = viewId
                        android.util.Log.d("MainActivity", "✅ [Surface注册] Surface已注册: viewId=$viewId, previousViewId=$previousViewId, currentActiveViewId=$currentActiveViewId")
                        android.util.Log.d("MainActivity", "✅ [Surface注册] Surface状态: isValid=${surface.isValid}, hashCode=${surface.hashCode()}")
                        
                        // Android 11 兼容性：立即尝试启动 VideoPlayer，不等待设备初始化
                        // 因为 Surface 可能在等待期间被销毁（Presentation is being dismissed）
                        val sdkInt = android.os.Build.VERSION.SDK_INT
                        val isAndroid11 = sdkInt == android.os.Build.VERSION_CODES.R // API 30
                        
                        if (isAndroid11) {
                            android.util.Log.w("MainActivity", "⚠️ [Surface注册] Android 11 检测到，Surface 可能不稳定，立即尝试启动 VideoPlayer")
                        } else if (sdkInt < 33) {
                            android.util.Log.w("MainActivity", "⚠️ [Surface注册] Android < 33，Surface 可能不稳定，立即尝试启动 VideoPlayer")
                        }
                        
                        // 关键修复：立即处理，不延迟，避免 Surface 在等待期间被销毁
                        // 使用 C++ VideoPlayer 实现（FPVue 迁移）
                        // 新逻辑：只有在视频开关开启、是OpenIPC、且资源已初始化时，才创建 VideoPlayer
                        // 关键修复：Android 11 兼容性 - 立即处理，不延迟，避免 Surface 在等待期间被销毁
                        try {
                                    // 使用注册的 Surface，而不是回调参数中的 Surface（可能已被销毁）
                                    val activeSurface = surfaceRegistry[viewId] ?: surface
                                    if (!activeSurface.isValid) {
                                        android.util.Log.w("MainActivity", "⚠️ [Surface验证] Surface 在回调执行期间已失效: viewId=$viewId")
                                        android.util.Log.w("MainActivity", "⚠️ [Surface验证] 尝试等待 Surface 重新创建...")
                                        
                                        // Android 11 兼容性：Surface 可能被销毁，等待重新创建
                                        // 使用增强的重试机制
                                        if (isAndroid11) {
                                            // Android 11: 使用协程重试机制，更可靠
                                            CoroutineScope(Dispatchers.Main).launch {
                                                var retryCount = 0
                                                val maxRetries = 15 // Android 11 需要更多重试次数
                                                val retryDelay = 200L // 每 200ms 重试一次
                                                
                                                while (retryCount < maxRetries) {
                                                    kotlinx.coroutines.delay(retryDelay)
                                                    retryCount++
                                                    
                                                    val retrySurface = surfaceRegistry[viewId]
                                                    if (retrySurface != null && retrySurface.isValid) {
                                                        android.util.Log.d("MainActivity", "✅ [Surface验证] Android 11: Surface 已重新创建（重试 $retryCount 次），继续处理")
                                                        // 递归调用，使用新的 Surface
                                                        onSurfaceReady(viewId, retrySurface)
                                                        return@launch
                                                    }
                                                    
                                                    android.util.Log.d("MainActivity", "⏳ [Surface验证] Android 11: 等待 Surface 重新创建（重试 $retryCount/$maxRetries）...")
                                                }
                                                
                                                android.util.Log.e("MainActivity", "❌ [Surface验证] Android 11: 等待后 Surface 仍未就绪（已重试 $retryCount 次），放弃启动")
                                            }
                                        } else if (sdkInt < 33) {
                                            // Android < 33 (非 Android 11): 使用 Handler 重试
                                            var retryCount = 0
                                            val maxRetries = 10
                                            val retryHandler = android.os.Handler(android.os.Looper.getMainLooper())
                                            val retryRunnable = object : Runnable {
                                                override fun run() {
                                                    val retrySurface = surfaceRegistry[viewId]
                                                    if (retrySurface != null && retrySurface.isValid) {
                                                        android.util.Log.w("MainActivity", "💡 [Surface验证] Surface 已重新创建（重试 $retryCount 次），继续处理")
                                                        // 递归调用，使用新的 Surface
                                                        onSurfaceReady(viewId, retrySurface)
                                                    } else if (retryCount < maxRetries) {
                                                        retryCount++
                                                        android.util.Log.d("MainActivity", "⏳ [Surface验证] 等待 Surface 重新创建（重试 $retryCount/$maxRetries）...")
                                                        retryHandler.postDelayed(this, 500) // 每 500ms 重试一次
                                                    } else {
                                                        android.util.Log.e("MainActivity", "❌ [Surface验证] 等待后 Surface 仍未就绪（已重试 $retryCount 次），放弃启动")
                                                    }
                                                }
                                            }
                                            retryHandler.postDelayed(retryRunnable, 500)
                                        } else {
                                            // Android 13+: 短暂延迟后重试
                                            android.os.Handler(android.os.Looper.getMainLooper()).postDelayed({
                                                val retrySurface = surfaceRegistry[viewId]
                                                if (retrySurface != null && retrySurface.isValid) {
                                                    android.util.Log.w("MainActivity", "💡 [Surface验证] Surface 已重新创建，继续处理")
                                                    // 递归调用，使用新的 Surface
                                                    onSurfaceReady(viewId, retrySurface)
                                                } else {
                                                    android.util.Log.e("MainActivity", "❌ [Surface验证] 等待后 Surface 仍未就绪，放弃启动")
                                                }
                                            }, 200)
                                        }
                                        return@runOnUiThread
                                    }
                                    
                                    // 检查视频开关状态和视频源类型
                                    val isVideoEnabled = isVideoDisplayEnabled()
                                    val isOpenIpc = isOpenIpcSource()
                                    
                                    android.util.Log.d("MainActivity", "🔍 [OpenIpc] Surface就绪检查: viewId=$viewId, isVideoEnabled=$isVideoEnabled, isOpenIpc=$isOpenIpc, currentActiveViewId=$currentActiveViewId")
                                    
                                    if (!isVideoEnabled || !isOpenIpc) {
                                        android.util.Log.d("MainActivity", "💡 [OpenIpc] Surface已创建，但Video switch is disabled or source is not OpenIPC，跳过资源创建")
                                        android.util.Log.d("MainActivity", "💡 [OpenIpc] 视频开关: enabled=$isVideoEnabled, source=openipc=$isOpenIpc")
                                        return@runOnUiThread
                                    }
                                    
                                    // 关键修复：只有在用户主动打开视频开关后才启动 VideoPlayer
                                    // 如果 WfbNgLink 已经在运行，但这不是用户主动触发的（应用启动时的自动状态），
                                    // 不应该自动启动 VideoPlayer，应该等待用户打开视频开关
                                    if (!isUserInitiatedVideoStart) {
                                        android.util.Log.d("MainActivity", "💡 [OpenIpc] Surface已创建，但用户尚未主动打开视频开关，等待用户操作后再启动 VideoPlayer")
                                        android.util.Log.d("MainActivity", "💡 [OpenIpc] isUserInitiatedVideoStart=$isUserInitiatedVideoStart, isWfbNgLinkStarted=$isWfbNgLinkStarted")
                                        return@runOnUiThread
                                    }
                                    
                                    // 检查 WfbNgLink 和 VideoPlayer 是否已创建
                                    // 注意：如果对象未创建，可能是 initOpenIpcResources 正在创建中，等待一段时间后重试
                                    if (wfbNgLink == null || videoPlayer == null) {
                                        android.util.Log.d("MainActivity", "💡 [OpenIpc] Surface已创建，但 WfbNgLink 或 VideoPlayer 对象未创建，等待初始化完成...")
                                        android.util.Log.d("MainActivity", "💡 [OpenIpc] wfbNgLink=${wfbNgLink != null}, videoPlayer=${videoPlayer != null}")
                                        
                                        // 关键修复：等待一段时间后重试，因为 initOpenIpcResources 可能正在创建对象
                                        CoroutineScope(Dispatchers.Main).launch {
                                            var retryCount = 0
                                            val maxRetries = 30 // 最多重试 30 次，每次等待 100ms，总共 3 秒
                                            while (retryCount < maxRetries && (wfbNgLink == null || videoPlayer == null)) {
                                                kotlinx.coroutines.delay(100)
                                                retryCount++
                                            }
                                            
                                            // 再次检查对象是否已创建和 Surface 是否仍然有效
                                            // 使用注册的 Surface，而不是回调参数中的 Surface（可能已被销毁）
                                            val retrySurface = surfaceRegistry[viewId]
                                            if (wfbNgLink != null && videoPlayer != null && retrySurface != null && retrySurface.isValid) {
                                                android.util.Log.d("MainActivity", "✅ [OpenIpc] 对象已创建（等待 ${retryCount * 100}ms），启动 VideoPlayer")
                                                // 使用统一的启动函数，使用注册的 Surface
                                                tryStartVideoPlayer(retrySurface, viewId, "onSurfaceReady-retry")
                                            } else {
                                                android.util.Log.w("MainActivity", "⚠️ [OpenIpc] 等待 ${retryCount * 100}ms 后对象仍未创建或Surface已失效")
                                                android.util.Log.w("MainActivity", "⚠️ [OpenIpc] wfbNgLink=${wfbNgLink != null}, videoPlayer=${videoPlayer != null}, retrySurface.isValid=${retrySurface?.isValid}")
                                            }
                                        }
                                        return@runOnUiThread
                                    }
                                    
                                    // 对象已创建，使用统一的启动函数
                                    // 低版本 Android 兼容性：即使存在 Impeller 渲染问题，也尝试启动 VideoPlayer
                                    // 使用注册的 Surface，而不是回调参数中的 Surface（可能已被销毁）
                                    // 注意：activeSurface 已在上面声明，这里直接使用
                                    android.util.Log.d("MainActivity", "🚀 [OpenIpc] 准备启动 VideoPlayer: viewId=$viewId, currentActiveViewId=$currentActiveViewId, surface.isValid=${activeSurface.isValid}")
                                    tryStartVideoPlayer(activeSurface, viewId, "onSurfaceReady")
                                } catch (e: Exception) {
                                    android.util.Log.e("MainActivity", "❌ Failed to start VideoPlayer: ${e.message}", e)
                                    android.util.Log.e("MainActivity", "❌ 堆栈跟踪:", e)
                                }
                    }
                }
            },
            object : VideoSurfaceViewFactory.OnSurfaceDestroyedCallback {
                override fun onSurfaceDestroyed(viewId: Int) {
                    // Surface 销毁回调
                    // 注意：全屏切换时，Surface 可能会被销毁和重建，但这是正常的 UI 布局变化
                    // 我们不应该停止 WfbNgLink 和 VideoPlayer，只暂停解码器渲染
                    // 只有在用户明确关闭视频窗口开关或应用退出时才停止视频流
                    android.util.Log.d("MainActivity", "🗑️ Surface 已销毁: viewId=$viewId（可能是全屏切换，不停止视频流，等待 Surface 重新创建）")
                    surfaceRegistry.remove(viewId)
                    // 清除尺寸记录，这样当 Surface 重新创建时，可以正确检测尺寸变化
                    lastSurfaceSizeMap.remove(viewId)
                    if (currentActiveViewId == viewId) {
                        currentActiveViewId = null
                    }
                    
                    // 全屏切换时，Surface 可能会被销毁，但这是正常的 UI 布局变化
                    // 我们不应该停止 VideoPlayer 和 WfbNgLink，只暂停解码器渲染
                    // 当 Surface 重新创建时，会自动恢复渲染
                    // 注意：不调用 stopAndRemoveReceiverDecoder()，让 VideoPlayer 保持运行状态
                    // 这样当 Surface 重新创建时，可以立即恢复渲染，不需要重新初始化
                    android.util.Log.d("MainActivity", "💡 [OpenIpc] Surface 已销毁，但保持 VideoPlayer 和 WfbNgLink 运行，等待 Surface 重新创建")
                }
            },
            object : VideoSurfaceViewFactory.OnSurfaceSizeChangedCallback {
                override fun onSurfaceSizeChanged(viewId: Int, surface: android.view.Surface, width: Int, height: Int) {
                    // Android 11 兼容性：Surface 尺寸变化回调
                    // 当 Surface 尺寸就绪时（width > 0 && height > 0），如果 VideoPlayer 正在运行，重新设置 Surface
                    // 关键修复：如果 VideoPlayer 未运行，也应该尝试启动（Android 11 上 Surface 创建时尺寸可能无效）
                    val sdkInt = android.os.Build.VERSION.SDK_INT
                    val isAndroid11 = sdkInt == android.os.Build.VERSION_CODES.R // API 30
                    
                    android.util.Log.d("MainActivity", "📐 [Surface尺寸] Surface 尺寸变化: viewId=$viewId, ${width}x${height}, Android11=$isAndroid11")
                    
                    // 更新 Surface 注册表（必须在主线程）
                    runOnUiThread {
                        if (surface.isValid && width > 0 && height > 0) {
                            // 检查尺寸是否真的变化了
                            val lastSize = lastSurfaceSizeMap[viewId]
                            if (lastSize != null && lastSize.first == width && lastSize.second == height) {
                                android.util.Log.d("MainActivity", "💡 [Surface尺寸] 尺寸完全相同（${width}x${height}），跳过刷新，避免解码器被重置")
                                // 只更新注册表，不刷新 Surface
                                surfaceRegistry[viewId] = surface
                                if (currentActiveViewId == null) {
                                    currentActiveViewId = viewId
                                }
                                return@runOnUiThread
                            }
                            
                            // 尺寸确实变化了，更新记录
                            lastSurfaceSizeMap[viewId] = Pair(width, height)
                            
                            surfaceRegistry[viewId] = surface
                            if (currentActiveViewId == null) {
                                currentActiveViewId = viewId
                            }
                            android.util.Log.d("MainActivity", "✅ [Surface尺寸] Surface 已更新到注册表: viewId=$viewId")
                        } else {
                            android.util.Log.w("MainActivity", "⚠️ [Surface尺寸] Surface 无效或尺寸无效: isValid=${surface.isValid}, size=${width}x${height}")
                            
                            // Android 11: 如果尺寸无效，等待尺寸就绪
                            if (isAndroid11 && surface.isValid) {
                                android.util.Log.d("MainActivity", "💡 [Surface尺寸] Android 11: Surface 有效但尺寸无效，等待尺寸就绪...")
                                // 尺寸会在后续回调中更新，这里只记录日志
                            }
                        }
                        
                        // 使用统一的刷新方法处理 Surface 尺寸变化
                        if (surface.isValid && width > 0 && height > 0) {
                            try {
                                refreshVideoSurface(surface, viewId, width, height, "onSurfaceSizeChanged")
                            } catch (e: Exception) {
                                android.util.Log.e("MainActivity", "❌ [Surface尺寸] 刷新失败: ${e.message}", e)
                            }
                        } else if (isAndroid11) {
                            // Android 11: 即使尺寸无效，也尝试启动（尺寸可能在后续回调中更新）
                            android.util.Log.d("MainActivity", "💡 [Surface尺寸] Android 11: 尺寸无效，但尝试启动 VideoPlayer（尺寸可能在后续更新）")
                            try {
                                tryStartVideoPlayer(surface, viewId, "onSurfaceSizeChanged-invalidSize")
                            } catch (e: Exception) {
                                android.util.Log.e("MainActivity", "❌ [Surface尺寸] Startup failed: ${e.message}", e)
                            }
                        }
                    }
                }
            }
        )
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "VideoSurfaceView", videoSurfaceFactory)

        // ExoPlayer RTSP 平台视图（主路）
        val exoMessenger = flutterEngine.dartExecutor.binaryMessenger
        val rtspExoPlayerFactory = RtspExoPlayerViewFactory(
            exoMessenger,
            "com.agc.groundcontrol/rtsp_exoplayer",
        )
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "rtsp_exoplayer", rtspExoPlayerFactory)
        RtspExoPlayerMethodChannel.attach(
            exoMessenger,
            "com.agc.groundcontrol/rtsp_exoplayer",
            rtspExoPlayerFactory,
        )

        // 热成像 PIP：独立 Factory/Channel，避免第二路 VLC 与主路 ExoPlayer 同屏导致闪退
        val rtspExoPlayerThermalFactory = RtspExoPlayerViewFactory(
            exoMessenger,
            "com.agc.groundcontrol/rtsp_exoplayer_thermal",
        )
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "rtsp_exoplayer_thermal", rtspExoPlayerThermalFactory)
        RtspExoPlayerMethodChannel.attach(
            exoMessenger,
            "com.agc.groundcontrol/rtsp_exoplayer_thermal",
            rtspExoPlayerThermalFactory,
        )

        // GStreamer RTSP（与 Flutter 共用 com.agc.groundcontrol/rtsp_gstreamer；默认桩 isAvailable=false）
        RtspGstreamerAndroid.attach(flutterEngine, applicationContext)
        // 热成像 PIP：第二路 GStreamer（com.agc.groundcontrol/rtsp_gstreamer_thermal）
        RtspGstreamerThermalAndroid.attach(flutterEngine, applicationContext)
        
        // 添加 Surface 就绪监听 Method Channel
        val videoSurfaceChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.agc.groundcontrol/video_surface")
        videoSurfaceChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getSurface" -> {
                    val viewId = call.argument<Int>("viewId")
                    if (viewId != null) {
                        val surface = surfaceRegistry[viewId]
                        if (surface != null && surface.isValid) {
                            android.util.Log.d("MainActivity", "✅ 返回 Surface: viewId=$viewId")
                            result.success(true)
                        } else {
                            android.util.Log.w("MainActivity", "⚠️ Surface 未就绪: viewId=$viewId")
                            result.success(false)
                        }
                    } else {
                        result.error("INVALID_VIEW_ID", "View ID is empty", null)
                    }
                }
                "forceCreateSurface" -> {
                    // 强制触发 Surface 创建（用于 Android 11 兼容性）
                    // 当 Presentation 被销毁导致 Surface 无法创建时，可以调用此方法
                    android.util.Log.w("MainActivity", "🔄 [forceCreateSurface] 收到强制创建 Surface 请求")
                    
                    val sdkInt = android.os.Build.VERSION.SDK_INT
                    if (sdkInt < 33) {
                        android.util.Log.w("MainActivity", "💡 [forceCreateSurface] Android < 33，尝试查找并启动 VideoPlayer")
                        
                        // 检查是否有已注册的 Surface
                        var foundSurface = false
                        for ((viewId, surface) in surfaceRegistry) {
                            if (surface.isValid) {
                                android.util.Log.d("MainActivity", "✅ [forceCreateSurface] 发现有效的 Surface: viewId=$viewId")
                                currentActiveViewId = viewId
                                
                                // 如果 VideoPlayer 已创建但未运行，尝试启动
                                if (videoPlayer != null && !videoPlayer!!.isRunning()) {
                                    try {
                                        tryStartVideoPlayer(surface, viewId, "forceCreateSurface")
                                        foundSurface = true
                                        result.success(true)
                                        return@setMethodCallHandler
                                    } catch (e: Exception) {
                                        android.util.Log.e("MainActivity", "❌ [forceCreateSurface] Startup failed: ${e.message}", e)
                                    }
                                } else if (videoPlayer != null && videoPlayer!!.isRunning()) {
                                    android.util.Log.d("MainActivity", "💡 [forceCreateSurface] VideoPlayer 已在运行，刷新 Surface")
                                    refreshVideoSurface(surface, viewId, -1, -1, "forceCreateSurface")
                                    foundSurface = true
                                    result.success(true)
                                    return@setMethodCallHandler
                                }
                            }
                        }
                        
                        if (!foundSurface) {
                            android.util.Log.w("MainActivity", "⚠️ [forceCreateSurface] 未找到有效的 Surface，等待 Surface 创建")
                            result.success(false)
                        }
                    } else {
                        android.util.Log.d("MainActivity", "💡 [forceCreateSurface] Android >= 33，不需要强制创建")
                        result.success(true)
                    }
                }
                else -> result.notImplemented()
            }
        }
        
        // OpenIpc channel - 使用 C++ VideoPlayer（参考工程实现，自动在端口 5600 接收 UDP 数据）
        openIpcChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, OPENIPC_CHANNEL)
        
        // 关键修复：如果 VideoPlayer 已在 onCreate 中预创建，但 openIpcChannel 还未初始化，
        // 现在 openIpcChannel 已初始化，需要设置回调
        if (videoPlayer != null) {
            try {
                videoPlayer?.setIVideoParamsChanged(object : IVideoParamsChanged {
                    override fun onVideoRatioChanged(videoW: Int, videoH: Int) {
                        handleOpenIpcVideoRatioChanged(videoW, videoH)
                    }
                    
                    override fun onDecodingInfoChanged(decodingInfo: DecodingInfo) {
                        handleOpenIpcDecodingInfoChanged(decodingInfo)
                    }
                })
                android.util.Log.d("MainActivity", "✅ [OpenIPC] 已为预创建的 VideoPlayer 设置回调")
            } catch (e: Exception) {
                android.util.Log.e("MainActivity", "❌ [OpenIPC] 为预创建的 VideoPlayer 设置回调失败: ${e.message}", e)
            }
        }
        
        openIpcChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "initOpenIpcResources" -> {
                    // 刷新并启动 OpenIPC 资源（用户手动开启视频开关时调用）
                    // 参考 PixelPilot：对象在 onCreate 时已创建，这里只负责刷新适配器和启动
                    android.util.Log.d("MainActivity", "🚀 [OpenIpc] 刷新并启动 OpenIPC 资源（用户手动开启）")
                    
                    // 关键修复：标记这是用户主动打开视频开关的操作
                    isUserInitiatedVideoStart = true
                    android.util.Log.d("MainActivity", "✅ [OpenIpc] 标记为用户主动打开视频开关")
                    
                    // 检查视频开关状态和视频源类型
                    val isVideoEnabled = isVideoDisplayEnabled()
                    val isOpenIpc = isOpenIpcSource()
                    
                    if (!isVideoEnabled || !isOpenIpc) {
                        android.util.Log.w("MainActivity", "⚠️ [OpenIpc] Initialization failed：Video switch is disabled or source is not OpenIPC")
                        result.error("INIT_FAILED", "Video switch is disabled or source is not OpenIPC", null)
                        return@setMethodCallHandler
                    }
                    
                    // 在后台线程执行刷新和启动，避免阻塞主线程
                    CoroutineScope(Dispatchers.IO).launch {
                        try {
                            // 关键优化：一打开开关就立即请求权限，不等待对象创建
                            // 1. 立即请求所有 USB 网卡设备的权限（确保权限是最新的）
                            android.util.Log.d("MainActivity", "🔍 [OpenIpc] 立即检查 USB 网卡设备并请求权限...")
                            val currentUsbManager = usbManager
                            val usbNetworkDevices = mutableListOf<UsbDevice>()
                            
                            if (currentUsbManager != null) {
                                val usbDevices = currentUsbManager.deviceList
                                for (device in usbDevices.values) {
                                    val vid = device.vendorId
                                    val pid = device.productId
                                    // 检查是否是 USB 网卡设备
                                    val isUsbNetworkDevice = vid == 0x0bda || vid == 0x2357 || vid == 0x148f || 
                                                            vid == 0x07aa || vid == 0x2001 || vid == 0x0fe6 || 
                                                            vid == 0x0b95 || vid == 0x0df6 || vid == 0x04e8
                                    if (isUsbNetworkDevice) {
                                        usbNetworkDevices.add(device)
                                        val hasPermission = currentUsbManager.hasPermission(device)
                                        if (hasPermission) {
                                            android.util.Log.d("MainActivity", "✅ [OpenIpc] USB网卡已有权限: ${device.deviceName}")
                                        } else {
                                            android.util.Log.w("MainActivity", "⚠️ [OpenIpc] USB网卡需要权限: ${device.deviceName}")
                                        }
                                    }
                                }
                            }
                            
                            // 关键优化：优先检查是否已有权限，避免重复请求权限导致弹窗
                            // 这样可以避免在打开视频开关时弹出权限对话框（如果权限已通过应用选择器授予）
                            if (usbNetworkDevices.isNotEmpty()) {
                                // 优先选择已有权限的设备（避免等待权限请求和弹窗）
                                val deviceWithPermission = usbNetworkDevices.firstOrNull { 
                                    currentUsbManager?.hasPermission(it) == true 
                                }
                                
                                if (deviceWithPermission != null) {
                                    // 关键修复：如果找到已有权限的设备，完全跳过权限请求流程
                                    // 这样可以避免在打开视频开关时弹出权限对话框
                                    android.util.Log.d("MainActivity", "✅ [OpenIpc] 找到已有权限的设备，跳过权限请求: ${deviceWithPermission.deviceName}")
                                    android.util.Log.d("MainActivity", "💡 [OpenIpc] 权限已通过应用选择器授予，无需再次请求，避免重复弹窗")
                                    // 已有权限，不需要请求，直接继续（节省时间，避免弹窗）
                                    isPermissionRequestInProgress = false
                                } else {
                                    // 只有当所有设备都没有权限时，才请求权限
                                    val deviceToRequest = usbNetworkDevices.first()
                                    android.util.Log.d("MainActivity", "📱 [OpenIpc] 所有设备均无权限，请求 USB 网卡权限: ${deviceToRequest.deviceName}")
                                    
                                    // 先检查权限状态
                                    val hadPermissionBefore = currentUsbManager?.hasPermission(deviceToRequest) == true
                                    
                                    // 设置权限请求标志
                                    isPermissionRequestInProgress = true
                                    
                                    // 立即在主线程请求权限（不等待其他操作）
                                    withContext(Dispatchers.Main) {
                                        // 只对没有权限的设备请求权限（不强制请求）
                                        this@MainActivity.requestUsbPermission(deviceToRequest, forceRequest = false)
                                    }
                                    
                                    // 等待权限授予（最多等待 10 秒）
                                    var waitCount = 0
                                    val maxWaitCount = 100 // 100 * 100ms = 10秒
                                    var permissionGrantedQuickly = false
                                    
                                    while (waitCount < maxWaitCount) {
                                        kotlinx.coroutines.delay(100) // 每 100ms 检查一次
                                        waitCount++
                                        
                                        // 检查权限是否已授予
                                        if (currentUsbManager?.hasPermission(deviceToRequest) == true) {
                                            val waitTime = waitCount * 100
                                            android.util.Log.d("MainActivity", "✅ [OpenIpc] USB 网卡权限已授予（等待 ${waitTime}ms）")
                                            
                                            // 如果权限在 200ms 内授予，说明权限已经存在，系统不会弹出对话框
                                            if (waitTime <= 200 && hadPermissionBefore) {
                                                permissionGrantedQuickly = true
                                                android.util.Log.d("MainActivity", "💡 [OpenIpc] 权限已存在，系统未弹出对话框，无需显示提示")
                                            }
                                            
                                            isPermissionRequestInProgress = false
                                            break
                                        }
                                        
                                        // 如果权限请求被拒绝，提前退出（等待至少1秒后检查）
                                        if (!isPermissionRequestInProgress && waitCount > 10) {
                                            android.util.Log.w("MainActivity", "⚠️ [OpenIpc] 权限请求可能被拒绝或取消")
                                            break
                                        }
                                    }
                                    
                                    // 再次检查权限
                                    if (currentUsbManager?.hasPermission(deviceToRequest) != true) {
                                        android.util.Log.e("MainActivity", "❌ [OpenIpc] USB 网卡权限未授予，无法启动设备")
                                        isPermissionRequestInProgress = false
                                        withContext(Dispatchers.Main) {
                                            result.error("PERMISSION_DENIED", "USB WiFi permission not granted. Please authorize and retry", null)
                                        }
                                        return@launch
                                    }
                                    
                                    // 如果权限已存在（系统未弹出对话框），不显示任何提示，也不等待
                                    if (permissionGrantedQuickly) {
                                        android.util.Log.d("MainActivity", "💡 [OpenIpc] 权限已存在，系统未弹出对话框，无需显示提示，立即继续")
                                        // 权限已存在，不需要等待系统更新，立即继续
                                    } else {
                                        // 权限刚刚授予，等待一小段时间确保系统已更新权限状态
                                        android.util.Log.d("MainActivity", "⏳ [OpenIpc] 权限已授予，等待系统更新权限状态（100ms）...")
                                        kotlinx.coroutines.delay(100) // 从200ms减少到100ms
                                    }
                                }
                            } else {
                                // 没有找到 USB 网卡设备
                                android.util.Log.w("MainActivity", "⚠️ [OpenIpc] 未找到 USB 网卡设备")
                                isPermissionRequestInProgress = false
                            }
                            
                            // 2. 创建 WfbNgLink 对象（按需创建）
                            val wfbNgLinkExists = synchronized(wfbNgLinkLock) {
                                wfbNgLink != null
                            }
                            
                            if (!wfbNgLinkExists) {
                                // 对象不存在，需要创建
                                android.util.Log.d("MainActivity", "📦 [OpenIpc] WfbNgLink 对象未创建，开始创建...")
                                
                                val shouldWait = synchronized(wfbNgLinkLock) {
                                    if (isCreatingWfbNgLink) {
                                        android.util.Log.w("MainActivity", "⏳ [OpenIpc] 其他线程正在创建 WfbNgLink，等待完成...")
                                        true // 需要等待
                                    } else {
                                        isCreatingWfbNgLink = true
                                        false // 不需要等待
                                    }
                                }
                                
                                // 在 synchronized 块外执行挂起操作
                                if (shouldWait) {
                                    // 等待其他线程创建完成
                                    var waitCount = 0
                                    val maxWaitCount = 50 // 50 * 100ms = 5秒
                                    var objectCreated = false
                                    while (waitCount < maxWaitCount && !objectCreated) {
                                        kotlinx.coroutines.delay(100)
                                        waitCount++
                                        
                                        // 检查对象是否已创建
                                        synchronized(wfbNgLinkLock) {
                                            if (wfbNgLink != null) {
                                                android.util.Log.d("MainActivity", "✅ [OpenIpc] 其他线程已创建 WfbNgLink（等待 ${waitCount * 100}ms）")
                                                objectCreated = true
                                            }
                                        }
                                    }
                                }
                                
                                // 如果仍未创建，尝试创建
                                val needCreate = synchronized(wfbNgLinkLock) {
                                    wfbNgLink == null
                                }
                                
                                if (needCreate) {
                                    try {
                                        val created = synchronized(wfbNgLinkLock) {
                                            if (wfbNgLink == null) {
                                                wfbNgLink = WfbNgLink(this@MainActivity)
                                                android.util.Log.d("MainActivity", "✅ [OpenIpc] WfbNgLink 对象已创建")
                                                true
                                            } else {
                                                false
                                            }
                                        }
                                        
                                        // 在 synchronized 块外执行挂起操作
                                        if (created) {
                                            // 初始化默认选项
                                            withContext(Dispatchers.Main) {
                                                this@MainActivity.initDefaultOptions()
                                            }
                                        }
                                    } catch (e: Exception) {
                                        val errorMsg = e.message ?: e.toString()
                                        android.util.Log.e("MainActivity", "❌ [OpenIpc] 创建 WfbNgLink 失败: $errorMsg", e)
                                        synchronized(wfbNgLinkLock) {
                                            isCreatingWfbNgLink = false
                                        }
                                        withContext(Dispatchers.Main) {
                                            result.error("INIT_FAILED", "Failed to create WfbNgLink: $errorMsg", null)
                                        }
                                        return@launch
                                    } finally {
                                        synchronized(wfbNgLinkLock) {
                                            isCreatingWfbNgLink = false
                                        }
                                    }
                                }
                            } else {
                                android.util.Log.d("MainActivity", "💡 [OpenIpc] WfbNgLink 对象已存在，跳过创建")
                            }
                            
                            // 3. 创建 VideoPlayer 对象（按需创建）
                            if (videoPlayer == null) {
                                android.util.Log.d("MainActivity", "📦 [OpenIpc] VideoPlayer 对象未创建，开始创建...")
                                try {
                                    withContext(Dispatchers.Main) {
                                        videoPlayer = VideoPlayer(this@MainActivity)
                                        videoPlayer?.setIVideoParamsChanged(object : IVideoParamsChanged {
                                            override fun onVideoRatioChanged(videoW: Int, videoH: Int) {
                                                handleOpenIpcVideoRatioChanged(videoW, videoH)
                                            }
                                            
                                            override fun onDecodingInfoChanged(decodingInfo: DecodingInfo) {
                                                handleOpenIpcDecodingInfoChanged(decodingInfo)
                                            }
                                        })
                                        android.util.Log.d("MainActivity", "✅ [OpenIpc] VideoPlayer 对象已创建")
                                    }
                                } catch (e: Exception) {
                                    val errorMsg = e.message ?: e.toString()
                                    android.util.Log.e("MainActivity", "❌ [OpenIpc] 创建 VideoPlayer 失败: $errorMsg", e)
                                    withContext(Dispatchers.Main) {
                                        result.error("INIT_FAILED", "Failed to create VideoPlayer: $errorMsg", null)
                                    }
                                    return@launch
                                }
                            } else {
                                android.util.Log.d("MainActivity", "💡 [OpenIpc] VideoPlayer 对象已存在，跳过创建")
                            }
                            // 读取 OpenIPC 设置（从 SharedPreferences）
                            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                            val codec = prefs.getString("flutter.video_openipc_codec", "h265") ?: "h265"
                            val wifiChannel = try {
                                prefs.getInt("flutter.video_openipc_channel", 60)
                            } catch (e: ClassCastException) {
                                prefs.getLong("flutter.video_openipc_channel", 60L).toInt()
                            }
                            val bandWidth = getBandWidthFromPrefs(prefs)
                            
                            // 3. 权限已确认，刷新USB WiFi适配器列表并启动设备（参考 PixelPilot wfbLinkManager.refreshAdapters()）
                            // 关键：确保权限已授予后再刷新适配器，这样 refreshWifiAdapters 才能正确检测到设备
                            // 注意：如果找到了设备并请求了权限，上面的代码已经等待了200ms，这里直接继续
                            android.util.Log.d("MainActivity", "🔄 [OpenIpc] 刷新USB WiFi适配器列表，信道=$wifiChannel，带宽=$bandWidth MHz")
                            refreshWifiAdapters(wifiChannel, bandWidth)
                            
                            // 3. 确保WfbNgLink已启动（参考 PixelPilot wfbLinkManager.startAdapters()）
                            // 注意：refreshWifiAdapters 已经会启动新设备，这里只检查状态并确保已启动
                            val currentWfbNgLink = wfbNgLink // 创建局部变量避免智能转换问题
                            if (!isWfbNgLinkStarted && currentWfbNgLink != null && currentWfbNgLink.isRunning()) {
                                // 状态不一致：设备在运行但标志为 false，同步状态
                                android.util.Log.d("MainActivity", "💡 [OpenIpc] 同步 WfbNgLink 状态标志")
                                isWfbNgLinkStarted = true
                            } else if (!isWfbNgLinkStarted && currentWfbNgLink != null && activeWifiAdapters.isNotEmpty()) {
                                // 设备未启动但有活动设备，尝试启动
                                android.util.Log.d("MainActivity", "🔄 [OpenIpc] 设备未启动，尝试启动 WfbNgLink")
                                startWfbNgLink(wifiChannel, bandWidth)
                                
                                // 检查启动结果
                                if (!isWfbNgLinkStarted) {
                                    android.util.Log.w("MainActivity", "⚠️ [OpenIpc] WfbNgLink Startup failed，可能原因：硬件Initialization failed、权限问题或设备故障")
                                    // 通知 Flutter 端Initialization failed
                                    try {
                                        openIpcChannel?.invokeMethod("onWfbNgLinkInitFailed", mapOf(
                                            "reason" to "Startup failed",
                                            "message" to "WfbNgLink startup failed. Possible causes: hardware initialization failure, permission issues, or device fault"
                                        ))
                                        android.util.Log.d("MainActivity", "✅ [OpenIpc] 已通知 Flutter 端Startup failed")
                                    } catch (e: Exception) {
                                        android.util.Log.w("MainActivity", "⚠️ [OpenIpc] 通知 Flutter 端失败: ${e.message}")
                                    }
                                }
                            } else if (isWfbNgLinkStarted) {
                                android.util.Log.d("MainActivity", "✅ [OpenIpc] WfbNgLink 已启动并正在运行")
                            } else {
                                android.util.Log.w("MainActivity", "⚠️ [OpenIpc] WfbNgLink 未启动且No active device")
                                // 如果没有活动设备，通知 Flutter 端
                                if (activeWifiAdapters.isEmpty()) {
                                    try {
                                        openIpcChannel?.invokeMethod("onWfbNgLinkInitFailed", mapOf(
                                            "reason" to "No active device",
                                            "message" to "No available USB WiFi adapter found. Please check device connection and permissions"
                                        ))
                                        android.util.Log.d("MainActivity", "✅ [OpenIpc] 已通知 Flutter 端No active device")
                                    } catch (e: Exception) {
                                        android.util.Log.w("MainActivity", "⚠️ [OpenIpc] 通知 Flutter 端失败: ${e.message}")
                                    }
                                }
                            }
                            
                            // 3. 启动 VPN 服务
                            startVpnService()
                            
                            // 4. 如果 WfbNgLink 已启动，使用轮询检测数据包接收，而不是固定延迟
                            // 关键修复：设备切换后，新设备需要时间初始化并开始接收数据包
                            // 优化：使用轮询检测，最多等待2秒，如果提前接收到数据则立即继续
                            if (isWfbNgLinkStarted) {
                                android.util.Log.d("MainActivity", "⏳ [OpenIpc] WfbNgLink 已启动，等待设备开始接收数据包（轮询检测，最多2秒）...")
                                var waitCount = 0
                                val maxWaitCount = 20 // 20 * 100ms = 2秒
                                var dataReceived = false
                                
                                while (waitCount < maxWaitCount && !dataReceived) {
                                    kotlinx.coroutines.delay(100) // 每100ms检查一次
                                    waitCount++
                                    
                                    // 关键修复：先检查 VideoPlayer 是否已启动
                                    val player = videoPlayer
                                    if (player != null && player.isRunning()) {
                                        val nativeInstance = player.getNativeInstance()
                                        if (nativeInstance != 0L) {
                                            val hasData = VideoPlayer.anyVideoDataReceived(nativeInstance)
                                            if (hasData) {
                                                dataReceived = true
                                                android.util.Log.d("MainActivity", "✅ [OpenIpc] 检测到视频数据接收（${waitCount * 100}ms），提前继续")
                                                break
                                            }
                                        }
                                    } else {
                                        // VideoPlayer 未启动，继续等待（最多等待1秒让 VideoPlayer 启动）
                                        if (waitCount < 10) {
                                            android.util.Log.d("MainActivity", "⏳ [OpenIpc] VideoPlayer 未启动，等待启动（${waitCount * 100}ms/1000ms）...")
                                        }
                                    }
                                }
                                
                                if (dataReceived) {
                                    android.util.Log.d("MainActivity", "✅ [OpenIpc] 设备已开始接收数据包（${waitCount * 100}ms）")
                                } else {
                                    android.util.Log.d("MainActivity", "✅ [OpenIpc] 等待完成（${waitCount * 100}ms），设备应该已开始接收数据包（或即将开始）")
                                }
                            }
                            
                            // 5. 如果 Surface 已创建，启动 VideoPlayer（参考 PixelPilot videoPlayer.start()）
                            withContext(Dispatchers.Main) {
                                if (currentActiveViewId != null) {
                                    val surface = surfaceRegistry[currentActiveViewId]
                                    if (surface != null) {
                                        // 使用统一的启动函数
                                        tryStartVideoPlayer(surface, currentActiveViewId!!, "initOpenIpcResources")
                                    } else {
                                        android.util.Log.d("MainActivity", "💡 [OpenIpc] Surface未创建，等待 Surface 就绪后再启动 VideoPlayer")
                                    }
                                } else {
                                    android.util.Log.d("MainActivity", "💡 [OpenIpc] currentActiveViewId 为 null，等待 Surface 创建后再启动 VideoPlayer")
                                    
                                    // 关键修复：如果 Surface 未创建，主动检查并尝试恢复
                                    // 原因：Presentation 可能被销毁（display metrics changed），导致 Surface 回调未触发
                                    val sdkInt = android.os.Build.VERSION.SDK_INT
                                    if (sdkInt < 33) {
                                        android.util.Log.w("MainActivity", "⚠️ [OpenIpc] Android < 33，Surface 可能因 Presentation 被销毁而未创建，延迟检查并尝试恢复")
                                        
                                        // 延迟检查 Surface 是否已创建（Presentation 重建后）
                                        CoroutineScope(Dispatchers.Main).launch {
                                            var checkCount = 0
                                            val maxChecks = 30 // 增加到 30 次，每次 200ms，总共 6 秒
                                            
                                            while (checkCount < maxChecks && currentActiveViewId == null) {
                                                kotlinx.coroutines.delay(200)
                                                checkCount++
                                                
                                                // 检查是否有 Surface 已创建
                                                if (currentActiveViewId != null) {
                                                    val surface = surfaceRegistry[currentActiveViewId]
                                                    if (surface != null && surface.isValid) {
                                                        android.util.Log.d("MainActivity", "✅ [OpenIpc] Surface 已创建（延迟检查 ${checkCount * 200}ms），启动 VideoPlayer")
                                                        tryStartVideoPlayer(surface, currentActiveViewId!!, "initOpenIpcResources-delayed")
                                                        return@launch
                                                    }
                                                }
                                                
                                                // 检查所有已注册的 Surface（包括无效的，因为可能正在创建中）
                                                for ((viewId, registeredSurface) in surfaceRegistry) {
                                                    if (registeredSurface.isValid) {
                                                        android.util.Log.d("MainActivity", "✅ [OpenIpc] 发现有效的 Surface: viewId=$viewId，启动 VideoPlayer")
                                                        currentActiveViewId = viewId
                                                        tryStartVideoPlayer(registeredSurface, viewId, "initOpenIpcResources-delayed")
                                                        return@launch
                                                    } else {
                                                        android.util.Log.d("MainActivity", "💡 [OpenIpc] 发现 Surface 但无效: viewId=$viewId，等待其变为有效...")
                                                    }
                                                }
                                                
                                                // Android 11 特殊处理：即使 Surface 未创建，如果数据已经在接收，也尝试创建临时 Surface
                                                // 这可以解决 Presentation 被销毁导致 Surface 无法创建的问题
                                                if (checkCount >= 10 && wfbNgLink != null && wfbNgLink!!.isRunning()) {
                                                    android.util.Log.w("MainActivity", "⚠️ [OpenIpc] Android 11: Surface 未创建但数据已在接收，尝试强制触发 Surface 创建")
                                                    android.util.Log.w("MainActivity", "💡 [OpenIpc] 这可能需要 Flutter 端重新创建 VideoSurfaceView")
                                                    
                                                    // 通知 Flutter 端 Surface 未创建
                                                    try {
                                                        openIpcChannel?.invokeMethod("onSurfaceNotCreated", mapOf(
                                                            "viewId" to 0,
                                                            "reason" to "Presentation dismissed on Android 11"
                                                        ))
                                                    } catch (e: Exception) {
                                                        android.util.Log.w("MainActivity", "⚠️ [OpenIpc] 通知 Flutter 失败: ${e.message}")
                                                    }
                                                }
                                            }
                                            
                                            if (currentActiveViewId == null) {
                                                android.util.Log.w("MainActivity", "⚠️ [OpenIpc] 延迟检查 ${checkCount * 200}ms 后 Surface 仍未创建，可能 Presentation 被销毁")
                                                android.util.Log.w("MainActivity", "💡 [OpenIpc] 建议：检查 Flutter 端 VideoSurfaceView 是否正确创建和显示")
                                                android.util.Log.w("MainActivity", "💡 [OpenIpc] 如果数据已在接收，可能需要手动刷新视频窗口")
                                            }
                                        }
                                    }
                                }
                                
                                android.util.Log.d("MainActivity", "✅ [OpenIpc] OpenIPC 资源刷新完成 (wfbNgLink=${wfbNgLink != null}, isWfbNgLinkStarted=$isWfbNgLinkStarted, videoPlayer=${videoPlayer != null})")
                                result.success(true)
                            }
                        } catch (e: Exception) {
                            android.util.Log.e("MainActivity", "❌ [OpenIpc] Initialization failed: ${e.message}", e)
                            withContext(Dispatchers.Main) {
                                result.error("INIT_FAILED", "Initialization failed: ${e.message}", null)
                            }
                        }
                    }
                }
                "startVideo" -> {
                    val args = call.arguments as? Map<*, *>
                    val useTextureWidget = args?.get("useTextureWidget") as? Boolean ?: false
                    
                    // 处理 textureId：可能是 Int 或 Long（Flutter 的 int 可能是 32 位或 64 位）
                    val textureIdRaw = args?.get("textureId")
                    val textureId = when (textureIdRaw) {
                        is Int -> textureIdRaw.toLong()
                        is Long -> textureIdRaw
                        is Number -> textureIdRaw.toLong()
                        else -> null
                    }
                    
                    // 处理 viewId：可能是 Int 或 Long
                    val viewIdRaw = args?.get("viewId")
                    val viewId = when (viewIdRaw) {
                        is Int -> viewIdRaw
                        is Long -> viewIdRaw.toInt()
                        is Number -> viewIdRaw.toInt()
                        else -> null
                    }
                    
                    // 调试日志：打印所有参数
                    android.util.Log.d("MainActivity", "📹 [OpenIpc] startVideo 调用: useTextureWidget=$useTextureWidget, textureId=$textureId (raw=$textureIdRaw), viewId=$viewId (raw=$viewIdRaw)")
                    
                    // Android 11：Flutter Texture 出画，解码到 SurfaceTexture，HUD 可叠在画面上
                    if (useTextureWidget) {
                        android.util.Log.d("MainActivity", "📹 [OpenIpc] startVideo 调用（Android 11 Texture Widget 模式） textureId=$textureId")
                        try {
                            val createdId = createOpenIpcFlutterTexture(openIpcVideoWidth, openIpcVideoHeight)
                            val surface = openIpcTextureSurface
                            if (surface == null || !surface.isValid) {
                                result.error("TEXTURE_NOT_FOUND", "OpenIPC Flutter Texture Surface 无效", null)
                                return@setMethodCallHandler
                            }
                            tryStartVideoPlayer(surface, OPENIPC_FLUTTER_TEXTURE_VIEW_ID, "startVideo-texture")
                            result.success(mapOf(
                                "success" to true,
                                "mode" to "textureWidget",
                                "textureId" to createdId,
                                "waitingForSurface" to false,
                                "note" to "VideoPlayer 使用 Flutter Texture"
                            ))
                        } catch (e: Exception) {
                            android.util.Log.e("MainActivity", "❌ [OpenIpc] Texture startVideo 失败: ${e.message}", e)
                            result.error("START_VIDEO_FAILED", "Failed to start Texture VideoPlayer: ${e.message}", null)
                        }
                    } else {
                        // Android 12+ 使用 SurfaceView，由 Surface 生命周期控制
                        android.util.Log.d("MainActivity", "📹 [OpenIpc] startVideo 调用（参考工程：完全 Surface 生命周期控制，此方法仅用于兼容）")
                        result.success(mapOf(
                            "success" to true,
                            "note" to "VideoPlayer 由 Surface 生命周期自动控制"
                        ))
                    }
                }
                "createTexture" -> {
                    val args = call.arguments as? Map<*, *>
                    val width = (args?.get("width") as? Number)?.toInt() ?: openIpcVideoWidth
                    val height = (args?.get("height") as? Number)?.toInt() ?: openIpcVideoHeight
                    try {
                        val textureId = createOpenIpcFlutterTexture(width, height)
                        result.success(textureId)
                    } catch (e: Exception) {
                        android.util.Log.e("MainActivity", "❌ createTexture 失败: ${e.message}", e)
                        result.error("CREATE_TEXTURE_FAILED", e.message, null)
                    }
                }
                "createOpenIpcFlutterTexture" -> {
                    val args = call.arguments as? Map<*, *>
                    val width = (args?.get("width") as? Number)?.toInt() ?: openIpcVideoWidth
                    val height = (args?.get("height") as? Number)?.toInt() ?: openIpcVideoHeight
                    try {
                        val textureId = createOpenIpcFlutterTexture(width, height)
                        result.success(textureId)
                    } catch (e: Exception) {
                        android.util.Log.e("MainActivity", "❌ createOpenIpcFlutterTexture 失败: ${e.message}", e)
                        result.error("CREATE_TEXTURE_FAILED", e.message, null)
                    }
                }
                "disposeOpenIpcFlutterTexture" -> {
                    try {
                        disposeOpenIpcFlutterTexture()
                        result.success(true)
                    } catch (e: Exception) {
                        android.util.Log.w("MainActivity", "⚠️ disposeOpenIpcFlutterTexture: ${e.message}")
                        result.success(false)
                    }
                }
                "getAndroidSdkInt" -> {
                    // 获取 Android SDK 版本号（用于版本检测）
                    val sdkInt = android.os.Build.VERSION.SDK_INT
                    android.util.Log.d("MainActivity", "📱 Android SDK 版本: $sdkInt")
                    result.success(sdkInt)
                }
                "disposeTexture" -> {
                    // 释放 Texture（优化：即使 textureId 为空也返回成功，避免错误）
                    val args = call.arguments as? Map<*, *>
                    val textureId = args?.get("textureId") as? Long
                    if (textureId != null) {
                        val surfaceTexture: android.graphics.SurfaceTexture? = textureRegistry.remove(textureId)
                        if (surfaceTexture != null) {
                            try {
                                surfaceTexture.release()
                                android.util.Log.d("MainActivity", "✅ 释放 Texture: $textureId")
                            } catch (e: Exception) {
                                android.util.Log.w("MainActivity", "⚠️ 释放 Texture 失败（可能已释放）: ${e.message}")
                            }
                        } else {
                            android.util.Log.d("MainActivity", "📁 Texture 不存在或已释放: $textureId")
                        }
                        result.success(true)
                    } else {
                        // 优化：textureId 为空时不抛出错误，直接返回成功（可能已经被清理）
                        android.util.Log.d("MainActivity", "📁 Texture ID 为空，跳过释放（可能已清理）")
                        result.success(true)
                    }
                }
                "getWfbNgLinkStatus" -> {
                    // 检查 WfbNgLink 的状态
                    try {
                        val status = mapOf(
                            "isCreated" to (wfbNgLink != null),
                            "isRunning" to (wfbNgLink?.isRunning() == true),
                            "isStarted" to isWfbNgLinkStarted,
                            "hasActiveDevice" to activeWifiAdapters.isNotEmpty(),
                            "currentDevice" to (currentUsbDevice?.deviceName ?: ""),
                            "currentChannel" to currentWfbChannel
                        )
                        android.util.Log.d("MainActivity", "📊 [WfbNgLink] 状态: $status")
                        result.success(status)
                    } catch (e: Exception) {
                        android.util.Log.e("MainActivity", "❌ [WfbNgLink] Failed to get status: ${e.message}", e)
                        result.error("GET_STATUS_FAILED", "Failed to get status: ${e.message}", null)
                    }
                }
                "createDirectSurfaceView" -> {
                    // 方案2：创建直接 SurfaceView（绕过 PlatformView，解决 Android 11 兼容性问题）
                    android.util.Log.d("MainActivity", "📹 [方案2] 创建直接 SurfaceView（绕过 PlatformView）")
                    
                    val args = call.arguments as? Map<*, *>
                    val x = (args?.get("x") as? Number)?.toInt() ?: 0
                    val y = (args?.get("y") as? Number)?.toInt() ?: 0
                    val width = (args?.get("width") as? Number)?.toInt() ?: 1920
                    val height = (args?.get("height") as? Number)?.toInt() ?: 1080
                    
                    try {
                        createDirectSurfaceView(x, y, width, height)
                        result.success(true)
                    } catch (e: Exception) {
                        android.util.Log.e("MainActivity", "❌ [方案2] Failed to create direct SurfaceView: ${e.message}", e)
                        result.error("CREATE_SURFACE_FAILED", "Failed to create direct SurfaceView: ${e.message}", null)
                    }
                }
                "updateDirectSurfaceView" -> {
                    // 更新直接 SurfaceView 的位置和大小
                    val args = call.arguments as? Map<*, *>
                    val x = (args?.get("x") as? Number)?.toInt() ?: 0
                    val y = (args?.get("y") as? Number)?.toInt() ?: 0
                    val width = (args?.get("width") as? Number)?.toInt() ?: 1920
                    val height = (args?.get("height") as? Number)?.toInt() ?: 1080
                    
                    try {
                        updateDirectSurfaceView(x, y, width, height)
                        result.success(true)
                    } catch (e: Exception) {
                        android.util.Log.e("MainActivity", "❌ [方案2] Failed to update direct SurfaceView: ${e.message}", e)
                        result.error("UPDATE_SURFACE_FAILED", "Failed to update direct SurfaceView: ${e.message}", null)
                    }
                }
                "removeDirectSurfaceView" -> {
                    // 移除直接 SurfaceView
                    try {
                        removeDirectSurfaceView()
                        result.success(true)
                    } catch (e: Exception) {
                        android.util.Log.e("MainActivity", "❌ [方案2] Failed to remove direct SurfaceView: ${e.message}", e)
                        result.error("REMOVE_SURFACE_FAILED", "Failed to remove direct SurfaceView: ${e.message}", null)
                    }
                }
                "updateVideoWindowState" -> {
                    // 更新视频窗口状态（Android 11 上由 Android 端管理窗口）
                    val args = call.arguments as? Map<*, *>
                    try {
                        updateVideoWindowState(args)
                        result.success(true)
                    } catch (e: Exception) {
                        android.util.Log.e("MainActivity", "❌ [方案2] Failed to update video window state: ${e.message}", e)
                        result.error("UPDATE_WINDOW_STATE_FAILED", "Failed to update video window state: ${e.message}", null)
                    }
                }
                "stopVideo" -> {
                    android.util.Log.d("MainActivity", "📹 [OpenIpc] 停止视频")
                    // removeDirectSurfaceView 触碰视图，保留在主线程；stopAllOpenIpcResources
                    // 含 Thread.sleep/线程 join（累计可达数秒），下沉到 IO 线程避免阻塞主线程 ANR。
                    try {
                        removeDirectSurfaceView()
                    } catch (e: Exception) {
                        android.util.Log.w("MainActivity", "⚠️ [OpenIpc] removeDirectSurfaceView 失败: ${e.message}")
                    }
                    // 关键修复：重置用户主动打开视频开关的标志
                    isUserInitiatedVideoStart = false
                    CoroutineScope(Dispatchers.IO).launch {
                        try {
                            // 根据需求：完全释放所有OpenIPC资源
                            stopAllOpenIpcResources()
                            withContext(Dispatchers.Main) {
                                try {
                                    disposeOpenIpcFlutterTexture()
                                } catch (e: Exception) {
                                    android.util.Log.w("MainActivity", "⚠️ [OpenIpc] disposeOpenIpcFlutterTexture 失败: ${e.message}")
                                }
                                android.util.Log.d("MainActivity", "✅ [OpenIpc] 视频流已完全停止")
                                result.success(true)
                            }
                        } catch (e: Exception) {
                            android.util.Log.e("MainActivity", "❌ [OpenIpc] Failed to stop video stream: ${e.message}", e)
                            withContext(Dispatchers.Main) {
                                result.error("STOP_FAILED", "Failed to stop video stream: ${e.message}", null)
                            }
                        }
                    }
                }
                "startVideoRecording" -> {
                    android.util.Log.d("MainActivity", "📹 [OpenIpc] 开始视频录制")
                    CoroutineScope(Dispatchers.IO).launch {
                        try {
                            val args = call.arguments as? Map<*, *>
                            val filePath = args?.get("filePath") as? String
                            
                            if (filePath == null) {
                                android.util.Log.e("MainActivity", "❌ [OpenIpc] File path cannot be empty")
                                withContext(Dispatchers.Main) {
                                    result.error("INVALID_ARGUMENT", "File path cannot be empty", null)
                                }
                                return@launch
                            }
                            
                            if (isRecording) {
                                android.util.Log.w("MainActivity", "⚠️ [OpenIpc] 已经在录制中")
                                withContext(Dispatchers.Main) {
                                    result.success(false)
                                }
                                return@launch
                            }
                            
                            // 检查视频开关状态和视频源类型
                            val isVideoEnabled = isVideoDisplayEnabled()
                            val isOpenIpc = isOpenIpcSource()
                            
                            android.util.Log.d("MainActivity", "🔍 [OpenIpc] 录制检查: isVideoEnabled=$isVideoEnabled, isOpenIpc=$isOpenIpc")
                            
                            if (!isVideoEnabled) {
                                android.util.Log.e("MainActivity", "❌ [OpenIpc] 视频开关未开启，无法录制")
                                withContext(Dispatchers.Main) {
                                    result.error("VIDEO_NOT_ENABLED", "Please ensure video is enabled", null)
                                }
                                return@launch
                            }
                            
                            if (!isOpenIpc) {
                                android.util.Log.e("MainActivity", "❌ [OpenIpc] Video source is not OpenIPC，无法录制")
                                withContext(Dispatchers.Main) {
                                    result.error("NOT_OPENIPC", "Video source is not OpenIPC", null)
                                }
                                return@launch
                            }
                            
                            // 检查VideoPlayer是否存在且正在运行
                            val player = videoPlayer
                            if (player == null) {
                                android.util.Log.e("MainActivity", "❌ [OpenIpc] VideoPlayer未初始化，无法录制")
                                withContext(Dispatchers.Main) {
                                    result.error("PLAYER_NOT_INITIALIZED", "VideoPlayer is not initialized. Please ensure video is connected", null)
                                }
                                return@launch
                            }
                            
                            // 检查VideoPlayer是否正在运行
                            if (!player.isRunning()) {
                                android.util.Log.e("MainActivity", "❌ [OpenIpc] VideoPlayer未运行，无法录制")
                                withContext(Dispatchers.Main) {
                                    result.error("PLAYER_NOT_RUNNING", "Video is not connected. Please ensure video is enabled and connected", null)
                                }
                                return@launch
                            }
                            
                            // 使用VideoPlayer的startDvr方法开始录制
                            try {
                                // 打开文件获取文件描述符
                                val file = java.io.File(filePath)
                                val parentDir = file.parentFile
                                if (parentDir != null && !parentDir.exists()) {
                                    parentDir.mkdirs()
                                }
                                
                                // 创建文件（如果不存在）
                                if (!file.exists()) {
                                    file.createNewFile()
                                }
                                
                                // 打开文件获取文件描述符
                                val fileDescriptor = android.os.ParcelFileDescriptor.open(
                                    file,
                                    android.os.ParcelFileDescriptor.MODE_WRITE_ONLY or 
                                    android.os.ParcelFileDescriptor.MODE_CREATE or 
                                    android.os.ParcelFileDescriptor.MODE_TRUNCATE
                                )
                                
                                if (fileDescriptor == null) {
                                    android.util.Log.e("MainActivity", "❌ [OpenIpc] 无法创建文件描述符")
                                    withContext(Dispatchers.Main) {
                                        result.error("FILE_ERROR", "Unable to create recording file", null)
                                    }
                                    return@launch
                                }
                                
                                val fd = fileDescriptor.detachFd()
                                
                                // 调用VideoPlayer的startDvr方法开始录制
                                // enabled_fmp4 = false 表示使用标准MP4格式
                                player.startDvr(fd, false)
                                
                                // 更新录制状态
                                isRecording = true
                                recordingFilePath = filePath
                                
                                android.util.Log.d("MainActivity", "✅ [OpenIpc] 视频录制已启动: $filePath")
                                
                                withContext(Dispatchers.Main) {
                                    result.success(true)
                                }
                            } catch (e: Exception) {
                                android.util.Log.e("MainActivity", "❌ [OpenIpc] Failed to start recording: ${e.message}", e)
                                withContext(Dispatchers.Main) {
                                    result.error("RECORDING_FAILED", "Failed to start recording: ${e.message}", null)
                                }
                            }
                        } catch (e: Exception) {
                            android.util.Log.e("MainActivity", "❌ [OpenIpc] Start recording failed: ${e.message}", e)
                            withContext(Dispatchers.Main) {
                                result.error("RECORDING_FAILED", "Start recording failed: ${e.message}", null)
                            }
                        }
                    }
                }
                "stopVideoRecording" -> {
                    android.util.Log.d("MainActivity", "📹 [OpenIpc] 停止视频录制")
                    CoroutineScope(Dispatchers.IO).launch {
                        try {
                            if (!isRecording) {
                                android.util.Log.w("MainActivity", "⚠️ [OpenIpc] 当前未在录制")
                                withContext(Dispatchers.Main) {
                                    result.success(false)
                                }
                                return@launch
                            }
                            
                            // 停止VideoPlayer的录制
                            val player = videoPlayer
                            if (player != null) {
                                try {
                                    player.stopDvr()
                                    android.util.Log.d("MainActivity", "✅ [OpenIpc] VideoPlayer录制已停止")
                                } catch (e: Exception) {
                                    android.util.Log.e("MainActivity", "❌ [OpenIpc] 停止VideoPlayer录制失败: ${e.message}", e)
                                }
                            }
                            
                            // 清理MediaRecorder（如果存在，用于兼容旧代码）
                            mediaRecorder?.stop()
                            mediaRecorder?.release()
                            mediaRecorder = null
                            
                            // 更新状态
                            val savedPath = recordingFilePath
                            isRecording = false
                            recordingFilePath = null
                            
                            android.util.Log.d("MainActivity", "✅ [OpenIpc] 录制已停止: $savedPath")
                            
                            withContext(Dispatchers.Main) {
                                result.success(true)
                            }
                        } catch (e: Exception) {
                            android.util.Log.e("MainActivity", "❌ [OpenIpc] 停止录制失败: ${e.message}", e)
                            // 即使失败也清理状态
                            try {
                                videoPlayer?.stopDvr()
                            } catch (ex: Exception) {
                                // 忽略
                            }
                            mediaRecorder?.release()
                            mediaRecorder = null
                            isRecording = false
                            recordingFilePath = null
                            withContext(Dispatchers.Main) {
                                result.success(false)
                            }
                        }
                    }
                }
                "captureSnapshot" -> {
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) {
                        result.error("UNSUPPORTED", "Snapshot requires Android 7+", null)
                        return@setMethodCallHandler
                    }
                    val player = videoPlayer
                    if (player == null || !player.isRunning) {
                        result.error("NO_FRAME", "Video is not playing", null)
                        return@setMethodCallHandler
                    }
                    val viewId = currentActiveViewId
                    val surface = if (viewId != null) surfaceRegistry[viewId] else null
                    if (surface == null || !surface.isValid) {
                        result.error("NO_SURFACE", "Video surface is not ready", null)
                        return@setMethodCallHandler
                    }
                    try {
                        val bytes = captureOpenIpcSnapshotPng(surface)
                        if (bytes != null && bytes.isNotEmpty()) {
                            result.success(bytes)
                        } else {
                            result.error("SNAPSHOT_FAILED", "Failed to capture frame", null)
                        }
                    } catch (e: Exception) {
                        android.util.Log.e(
                            "MainActivity",
                            "❌ [OpenIpc] captureSnapshot failed: ${e.message}",
                            e,
                        )
                        result.error("SNAPSHOT_FAILED", e.message, null)
                    }
                }
                "restartWfbNgLink" -> {
                    // 根据需求：重置网卡按键只允许在显示视频打开、是OpenIPC的情况下点击
                    val isVideoEnabled = isVideoDisplayEnabled()
                    val isOpenIpc = isOpenIpcSource()
                    
                    if (!isVideoEnabled || !isOpenIpc) {
                        android.util.Log.w("MainActivity", "⚠️ [OpenIpc] 重置网卡失败：Video switch is disabled or source is not OpenIPC")
                        result.error("RESTART_NOT_ALLOWED", "NIC reset is only allowed when video is enabled and source is OpenIPC", null)
                        return@setMethodCallHandler
                    }
                    
                    android.util.Log.d("MainActivity", "🔄 [OpenIpc] 重新初始化 WfbNgLink（重置网卡）")
                    // 在后台线程执行，避免阻塞主线程
                    CoroutineScope(Dispatchers.IO).launch {
                        try {
                            // 先停止所有资源，但不完全释放（保留 wfbNgLink 对象引用，避免 spdlog logger 冲突）
                            stopAllOpenIpcResources(fullyRelease = false)
                            
                            // 等待设备完全停止
                            kotlinx.coroutines.delay(1000) // 增加等待时间，确保设备完全停止
                            
                            // 重新启动（如果对象已存在，不会重新创建，避免 spdlog logger 冲突）
                            restartWfbNgLink()
                            
                            // 如果Surface已创建，重新创建并启动VideoPlayer
                            withContext(Dispatchers.Main) {
                                try {
                                    // 关键：stopAllOpenIpcResources 会将 videoPlayer 设为 null
                                    // 所以需要检查 Surface 是否存在，如果存在，重新创建 VideoPlayer
                                    if (currentActiveViewId != null) {
                                        val surface = surfaceRegistry[currentActiveViewId]
                                        if (surface != null) {
                                            android.util.Log.d("MainActivity", "🔄 [OpenIpc] Surface存在，重新创建并启动VideoPlayer")
                                            try {
                                                // 读取编解码器设置
                                                val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                                                val codec = prefs.getString("flutter.video_openipc_codec", "h265") ?: "h265"
                                                
                                                // 读取信道设置
                                                val channel = prefs.getInt("flutter.video_openipc_channel", 60)
                                                
                                                android.util.Log.d("MainActivity", "📹 [OpenIpc] 创建新的 VideoPlayer，编解码 $codec, 信道=$channel")
                                                
                                                // 重新创建 VideoPlayer（这会重新创建 UDP 接收器和解码器）
                                                videoPlayer = VideoPlayer(this@MainActivity)
                                                
                                                // 使用统一的启动函数
                                                tryStartVideoPlayer(surface, currentActiveViewId!!, "restartWfbNgLink")
                                                
                                                // 关键：通知 Flutter 端视频流已重新启动，需要重置状态
                                                try {
                                                    openIpcChannel?.invokeMethod("onVideoRestarted", mapOf(
                                                        "success" to true,
                                                        "message" to "VideoPlayer restarted successfully"
                                                    ))
                                                    android.util.Log.d("MainActivity", "✅ [OpenIpc] 已通知 Flutter 端视频流已重新启动")
                                                } catch (e: Exception) {
                                                    android.util.Log.w("MainActivity", "⚠️ [OpenIpc] 通知 Flutter 端失败: ${e.message}")
                                                }
                                            } catch (e: Exception) {
                                                android.util.Log.e("MainActivity", "❌ [OpenIpc] 重新Failed to create VideoPlayer: ${e.message}", e)
                                            }
                                        } else {
                                            android.util.Log.w("MainActivity", "⚠️ [OpenIpc] Surface不存在，无法重新创建VideoPlayer")
                                        }
                                    } else {
                                        android.util.Log.w("MainActivity", "⚠️ [OpenIpc] currentActiveViewId为null，无法重新创建VideoPlayer")
                                    }
                                    result.success(true)
                                } catch (e: Exception) {
                                    android.util.Log.e("MainActivity", "❌ [OpenIpc] Failed to restart VideoPlayer: ${e.message}", e)
                                    result.error("RESTART_VIDEO_FAILED", "Failed to restart VideoPlayer: ${e.message}", null)
                                }
                            }
                        } catch (e: Exception) {
                            android.util.Log.e("MainActivity", "❌ [OpenIpc] 重新Initialization failed: ${e.message}", e)
                            withContext(Dispatchers.Main) {
                                result.error("RESTART_FAILED", "Re-initialization failed: ${e.message}", null)
                            }
                        }
                    }
                }
                else -> {
                    result.notImplemented()
                }
            }
        }
        
        // WiFi 组播锁（MulticastLock）通道：用于允许接收 UDP 组播/部分广播
        wifiMulticastChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WIFI_MULTICAST_CHANNEL)
        wifiMulticastChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "acquire" -> {
                    result.success(acquireWifiMulticastLock())
                }
                "release" -> {
                    result.success(releaseWifiMulticastLock())
                }
                else -> result.notImplemented()
            }
        }

        RidWifiScanPlugin.register(flutterEngine, this)

        // 设置USB串口channel
        usbChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, USB_CHANNEL)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, USB_SERIAL_EVENTS_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    usbSerialEventsSink = events
                    android.util.Log.d("MainActivity", "✅ [USB串口] EventChannel 已监听")
                }

                override fun onCancel(arguments: Any?) {
                    usbSerialEventsSink = null
                    android.util.Log.d("MainActivity", "🛑 [USB串口] EventChannel 已取消")
                }
            })
        usbChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getDevices" -> {
                    CoroutineScope(Dispatchers.IO).launch {
                        try {
                            val devices = getUsbDevices()
                            withContext(Dispatchers.Main) {
                                result.success(devices)
                            }
                        } catch (e: Exception) {
                            android.util.Log.e("MainActivity", "❌ [USB串口] getDevices 失败", e)
                            withContext(Dispatchers.Main) {
                                result.error("USB_ERROR", e.message, null)
                            }
                        }
                    }
                }
                "connect" -> {
                    val deviceName = call.argument<String>("deviceName")
                    val baudrate = readIntArgument(call, "baudrate", 57600)
                    android.util.Log.d("MainActivity", "📱 [USB串口] connect 解析波特率=$baudrate device=$deviceName")
                    connectUsb(deviceName ?: "", baudrate, result)
                }
                "disconnect" -> {
                    usbSessionWanted = false
                    disconnectUsb()
                    result.success(true)
                }
                "write" -> {
                    // Flutter侧可能传 List<int> 或 Uint8List（Android侧会变成 byte[]）
                    val rawData = call.argument<Any>("data")
                    val byteArray: ByteArray? = when (rawData) {
                        is ByteArray -> rawData
                        is IntArray -> ByteArray(rawData.size) { i -> rawData[i].toByte() }
                        is List<*> -> {
                            val list = rawData
                            val out = ByteArray(list.size)
                            var ok = true
                            for (i in list.indices) {
                                val n = list[i] as? Number
                                if (n == null) {
                                    ok = false
                                    break
                                }
                                out[i] = n.toInt().toByte()
                            }
                            if (ok) out else null
                        }
                        else -> null
                    }

                    if (byteArray != null) {
                        writeUsbData(byteArray)
                        result.success(true)
                    } else {
                        android.util.Log.e("MainActivity", "❌ [USB串口] write参数data类型不支持: ${rawData?.javaClass?.name}")
                        result.error("INVALID_ARGUMENT", "Unsupported data type (requires List<int> or Uint8List)", null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        // UVC 视频输入通道（安卓端：枚举/选择 USB Video Class 设备）
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, USB_ATTACH_EVENTS_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    usbAttachEventsSink = events
                    pendingUsbAttachEvent?.let { pending ->
                        events?.success(pending)
                        pendingUsbAttachEvent = null
                        android.util.Log.d("MainActivity", "📡 [USB Attach] 已投递缓存的插入事件到 Flutter")
                    }
                    android.util.Log.d("MainActivity", "✅ [USB Attach] EventChannel 已监听")
                }

                override fun onCancel(arguments: Any?) {
                    usbAttachEventsSink = null
                }
            })

        // WFB-NG 接收统计（EventChannel）：供「链路体检」展示丢包/FEC/收包速率。
        // 统计只在 WfbNgLink 存在且图传在跑时才有：nativeCallBack 在没有
        // video_aggregator 时会直接返回，前端据此降级为「无数据」。
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, WFB_STATS_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    wfbStatsSink = events
                    android.util.Log.d("MainActivity", "✅ [WFB统计] EventChannel 已监听")
                }

                override fun onCancel(arguments: Any?) {
                    wfbStatsSink = null
                }
            })
        // 注册到 WfbNgLink 静态钩子：此后创建（含重建）的实例都会自动上报统计
        val wfbStatsListener = object : WfbNGStatsChanged {
            override fun onWfbNgStatsChanged(stats: WfbNGStats?) {
                publishWfbStats(stats)
            }
        }
        WfbNgLink.SetGlobalStatsListener(wfbStatsListener)
        // 引擎重建/热重启时可能已有实例存在，补绑一次
        wfbNgLink?.SetWfbNGStatsChanged(wfbStatsListener)
        uvcInputChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, UVC_INPUT_CHANNEL)
        uvcInputChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "listDevices" -> {
                    result.success(getUvcDevices())
                }
                "selectDevice" -> {
                    val id = call.argument<String>("id")
                    if (id.isNullOrBlank()) {
                        result.error("BAD_ARGS", "Missing UVC device id", null)
                    } else {
                        selectedUvcDeviceName = id
                        when {
                            id.startsWith(UvcDirectCaptureManager.PLAYBACK_PREFIX) -> {
                                result.success(
                                    mapOf(
                                        "playbackId" to id,
                                        "playbackCandidates" to listOf(id),
                                    ),
                                )
                            }
                            id.startsWith("/dev/bus/usb") -> {
                                // 用户选中的是采集卡本身。优先 libuvc 直采；ahcsrc 只作
                                // 已编入 GStreamer 时的备选，避免未编入时被改成摄像头索引后无法出图。
                                val directId =
                                    UvcDirectCaptureManager.buildDirectPlaybackId(id)
                                // 采集卡被 Camera2 暴露成「外部相机」时优先走 GStreamer(ahcsrc)：
                                // 统一管线、不碰 libuvc，也就没有 native 崩溃风险；
                                // 否则退回 libuvc 直采（很多平板不暴露 EXTERNAL）。
                                val external = if (BuildConfig.AGC_GSTREAMER_ANDROID) {
                                    resolveAhcsrcExternalCandidatesOnly()
                                } else {
                                    emptyList()
                                }
                                val candidates = if (external.isNotEmpty()) {
                                    external + directId
                                } else {
                                    listOf(directId)
                                }
                                android.util.Log.i(
                                    "MainActivity",
                                    "📱 [UVC] 采集卡播放候选: $candidates (external=$external direct=$directId)",
                                )
                                result.success(
                                    mapOf(
                                        "playbackId" to candidates.first(),
                                        "playbackCandidates" to candidates,
                                    ),
                                )
                            }
                            id.isUvcCameraIndex() -> {
                                result.success(
                                    mapOf(
                                        "playbackId" to id,
                                        "playbackCandidates" to listOf(id),
                                    ),
                                )
                            }
                            else -> {
                                result.error(
                                    "NO_PLAYBACK_MAPPING",
                                    "Unsupported UVC device id: $id",
                                    null,
                                )
                            }
                        }
                    }
                }
                "requestPermission" -> {
                    val id = call.argument<String>("id")
                    if (id.isNullOrBlank()) {
                        result.error("BAD_ARGS", "Missing UVC device id", null)
                    } else if (id.startsWith(UvcDirectCaptureManager.PLAYBACK_PREFIX)) {
                        val usbPath =
                            UvcDirectCaptureManager.parseUsbDeviceNameFromPlaybackId(id)
                        if (usbPath.isNullOrBlank()) {
                            result.error("BAD_ARGS", "Invalid usb-direct playback id", null)
                        } else {
                            requestUvcDevicePermission(usbPath, result)
                        }
                    } else if (id.isUvcCameraIndex()) {
                        requestUvcCameraPermission(result)
                    } else if (id.startsWith("/dev/video")) {
                        result.success(true)
                    } else if (id.startsWith("/dev/bus/usb")) {
                        requestUvcDevicePermission(id, result)
                    } else {
                        result.error("NOT_FOUND", "UVC device not found: $id", null)
                    }
                }
                else -> result.notImplemented()
            }
        }
        
        // BLE 会话保活通道（前台服务，防止退后台链路被回收）
        try {
            BleSessionKeepAlive.register(flutterEngine, this)
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [BLE保活] 通道注册失败", e)
        }

        // 设置经典蓝牙channel
        classicBtChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CLASSIC_BT_CHANNEL)
        classicBtChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getPairedDevices" -> {
                    CoroutineScope(Dispatchers.IO).launch {
                        try {
                            val devices = getPairedBluetoothDevices()
                            withContext(Dispatchers.Main) {
                                result.success(devices)
                            }
                        } catch (e: Exception) {
                            android.util.Log.e("MainActivity", "❌ [经典蓝牙] getPairedDevices 失败", e)
                            withContext(Dispatchers.Main) {
                                result.error("BLUETOOTH_ERROR", e.message, null)
                            }
                        }
                    }
                }
                "startScan" -> {
                    startBluetoothScan()
                    result.success(null)
                }
                "stopScan" -> {
                    stopBluetoothScan()
                    result.success(null)
                }
                "connect" -> {
                    val address = call.argument<String>("address")
                    connectClassicBluetooth(address ?: "", result)
                }
                "disconnect" -> {
                    disconnectClassicBluetooth()
                    result.success(true)
                }
                "write" -> {
                    // Flutter侧可能传 List<int> 或 Uint8List（Android侧会变成 byte[]）
                    val rawData = call.argument<Any>("data")
                    val byteArray: ByteArray? = when (rawData) {
                        is ByteArray -> rawData
                        is IntArray -> ByteArray(rawData.size) { i -> rawData[i].toByte() }
                        is List<*> -> {
                            val list = rawData
                            val out = ByteArray(list.size)
                            var ok = true
                            for (i in list.indices) {
                                val n = list[i] as? Number
                                if (n == null) {
                                    ok = false
                                    break
                                }
                                out[i] = n.toInt().toByte()
                            }
                            if (ok) out else null
                        }
                        else -> null
                    }

                    if (byteArray != null) {
                        // android.util.Log.d("MainActivity", "📤 [SPP蓝牙] 收到Flutter发送请求: ${byteArray.size}字节")
                        writeBluetoothData(byteArray)
                        result.success(true)
                    } else {
                        android.util.Log.e("MainActivity", "❌ [SPP蓝牙] write参数data类型不支持: ${rawData?.javaClass?.name}")
                        result.error("INVALID_ARGUMENT", "Unsupported data type (requires List<int> or Uint8List)", null)
                    }
                }
                else -> result.notImplemented()
            }
        }
        
        // 设置文件处理channel
        fileChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, FILE_CHANNEL)
        
        // 应用更新（增量更新时获取当前 APK 路径）
        appUpdateChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, APP_UPDATE_CHANNEL)
        appUpdateChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getApkPath" -> {
                    try {
                        val path = applicationContext.applicationInfo.sourceDir
                        result.success(path)
                    } catch (e: Exception) {
                        android.util.Log.e("MainActivity", "getApkPath failed", e)
                        result.error("GET_APK_PATH_FAILED", e.message, null)
                    }
                }
                // 更新包下载目录：由原生用 Android 自己的 getExternalFilesDir 创建。
                // Dart 侧 path_provider 在个别 ROM/新系统上会全部失败，导致「无法创建下载目录」。
                "getUpdateDir" -> {
                    val dir = resolveUpdateDir()
                    if (dir == null) {
                        result.error("NO_UPDATE_DIR", "无法创建更新下载目录（外部私有目录与缓存目录都不可写）", null)
                    } else {
                        result.success(dir.absolutePath)
                    }
                }
                // 安装下载好的 APK。
                // 不再走 open_file 插件的 `ACTION_VIEW` 裸调用：那条路径在部分国产 ROM 上
                // 会因为 FileProvider 授权/包可见性直接失败，而且失败原因只有一句英文，
                // 用户侧只剩「下载或安装失败」。这里自己完成
                // ①APK 头校验 ②「安装未知应用」权限检查 ③拷到 cacheDir
                // ④自有 FileProvider 授权 ⑤拉起系统安装器，每一步失败都回传具体原因。
                "installApk" -> {
                    val path = call.argument<String>("path")
                    if (path.isNullOrBlank()) {
                        result.error("INVALID_ARGUMENT", "缺少安装包路径", null)
                        return@setMethodCallHandler
                    }
                    installDownloadedApk(path, result)
                }
                else -> result.notImplemented()
            }
        }
        
        // 设置DFU通道
        dfuChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DFU_CHANNEL)
        dfuChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "scanDfuDevices" -> {
                    // 在后台线程执行扫描，避免阻塞主线程
                    CoroutineScope(Dispatchers.IO).launch {
                        try {
                            val devices = dfuHandler?.scanDfuDevices() ?: emptyList()
                            withContext(Dispatchers.Main) {
                                result.success(devices)
                            }
                        } catch (e: Exception) {
                            android.util.Log.e("MainActivity", "扫描DFU设备失败", e)
                            withContext(Dispatchers.Main) {
                                result.success(emptyList<Map<String, Any>>())
                            }
                        }
                    }
                }
                "connectDfuDevice" -> {
                    val deviceId = call.argument<String>("deviceId")
                    if (deviceId == null) {
                        result.error("INVALID_ARGUMENT", "Device ID is empty", null)
                        return@setMethodCallHandler
                    }
                    try {
                        // 先获取设备
                        val device = usbManager?.deviceList?.get(deviceId)
                        if (device == null) {
                            result.error("DEVICE_NOT_FOUND", "Device does not exist: $deviceId", null)
                            return@setMethodCallHandler
                        }
                        
                        // 检查是否有权限
                        if (!usbManager!!.hasPermission(device)) {
                            android.util.Log.d("MainActivity", "🔐 [DFU] 需要请求权限")
                            // 请求权限
                            requestDfuPermission(device)
                            // 返回错误，提示需要等待权限授予
                            result.error("PERMISSION_PENDING", "Requesting USB permission. Please authorize and retry", null)
                            return@setMethodCallHandler
                        }
                        
                        // 有权限，直接连接
                        val connected = dfuHandler?.connectDevice(deviceId) ?: false
                        result.success(connected)
                    } catch (e: SecurityException) {
                        android.util.Log.e("MainActivity", "连接DFU设备权限错误", e)
                        result.error("PERMISSION_DENIED", "USB permission denied: ${e.message}", null)
                    } catch (e: Exception) {
                        android.util.Log.e("MainActivity", "连接DFU设备失败", e)
                        result.error("CONNECTION_FAILED", "Connection failed: ${e.message}", null)
                    }
                }
                "disconnectDfuDevice" -> {
                    try {
                        dfuHandler?.disconnect()
                        result.success(null)
                    } catch (e: Exception) {
                        android.util.Log.e("MainActivity", "断开DFU设备失败", e)
                        result.success(null)
                    }
                }
                "uploadFirmware" -> {
                    val deviceId = call.argument<String>("deviceId")
                    val firmwarePath = call.argument<String>("firmwarePath")
                    val eraseAll = call.argument<Boolean>("eraseAll") ?: false
                    if (deviceId == null || firmwarePath == null) {
                        result.error("INVALID_ARGUMENT", "Invalid argument", null)
                        return@setMethodCallHandler
                    }
                    CoroutineScope(Dispatchers.IO).launch {
                        try {
                            val success = dfuHandler?.uploadFirmware(
                                firmwarePath = firmwarePath,
                                eraseAll = eraseAll,
                                onProgress = { progress ->
                                    // 在主线程上调用Flutter方法
                                    withContext(Dispatchers.Main) {
                                        try {
                                            // 减少日志输出，只在进度变化较大时输出（每5%输出一次）
                                            if ((progress % 5.0) < 0.01 || progress >= 100.0) {
                                                android.util.Log.d("MainActivity", "📊 [DFU] 发送进度: ${String.format("%.2f", progress)}%")
                                            }
                                            dfuChannel?.invokeMethod("onProgress", progress)
                                        } catch (e: Exception) {
                                            android.util.Log.e("MainActivity", "调用onProgress失败", e)
                                        }
                                    }
                                },
                                onStatus = { status ->
                                    // 在主线程上调用Flutter方法
                                    withContext(Dispatchers.Main) {
                                        try {
                                            dfuChannel?.invokeMethod("onStatus", status)
                                        } catch (e: Exception) {
                                            android.util.Log.e("MainActivity", "调用onStatus失败", e)
                                        }
                                    }
                                }
                            ) ?: false
                            
                            withContext(Dispatchers.Main) {
                                result.success(success)
                            }
                        } catch (e: Exception) {
                            android.util.Log.e("MainActivity", "上传固件失败", e)
                            withContext(Dispatchers.Main) {
                                result.success(false)
                            }
                        }
                    }
                }
                "getDfuStatus" -> {
                    try {
                        val status = dfuHandler?.getStatus()
                        result.success(status)
                    } catch (e: Exception) {
                        android.util.Log.e("MainActivity", "获取DFU状态失败", e)
                        result.success(null)
                    }
                }
                "clearDfuStatus" -> {
                    try {
                        CoroutineScope(Dispatchers.Main).launch {
                            val success = dfuHandler?.clearStatus() ?: false
                            result.success(success)
                        }
                    } catch (e: Exception) {
                        android.util.Log.e("MainActivity", "清除DFU状态失败", e)
                        result.success(false)
                    }
                }
                else -> result.notImplemented()
            }
        }
        
        // 设置USB网卡检测channel
        usbNetworkChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, USB_NETWORK_CHANNEL)
        usbNetworkChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "checkUsbNetworkAdapter" -> {
                    // 检查 USB 网卡状态
                    CoroutineScope(Dispatchers.IO).launch {
                        try {
                            val status = checkUsbNetworkAdapterStatus()
                            withContext(Dispatchers.Main) {
                                result.success(status)
                            }
                        } catch (e: Exception) {
                            android.util.Log.e("MainActivity", "检查 USB 网卡状态失败", e)
                            withContext(Dispatchers.Main) {
                                result.success(mapOf(
                                    "isConnected" to false,
                                    "hasPermission" to false,
                                    "interfaceName" to null
                                ))
                            }
                        }
                    }
                }
                "requestUsbNetworkPermission" -> {
                    // 请求 USB 网卡权限
                    CoroutineScope(Dispatchers.IO).launch {
                        try {
                            // 从参数中获取 forceRequest（默认为 false）
                            val forceRequest = call.arguments<Map<String, Any>>()?.get("forceRequest") as? Boolean ?: false
                            val granted = requestUsbNetworkPermission(forceRequest)
                            withContext(Dispatchers.Main) {
                                result.success(granted)
                            }
                        } catch (e: Exception) {
                            android.util.Log.e("MainActivity", "请求 USB 网卡权限失败", e)
                            withContext(Dispatchers.Main) {
                                result.success(false)
                            }
                        }
                    }
                }
                else -> {
                    result.notImplemented()
                }
            }
        }
    }
    
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleFileIntent(intent)
        handleUsbDeviceAttachedIntent(intent)
    }

    /** 处理 USB 插入 Intent（系统「用 AGC 打开」或 Activity 已在前台时的 USB_DEVICE_ATTACHED）。 */
    private fun handleUsbDeviceAttachedIntent(intent: Intent?) {
        if (intent?.action != UsbManager.ACTION_USB_DEVICE_ATTACHED) return
        @Suppress("DEPRECATION")
        val device: UsbDevice? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(UsbManager.EXTRA_DEVICE, UsbDevice::class.java)
        } else {
            intent.getParcelableExtra(UsbManager.EXTRA_DEVICE)
        }
        device ?: return
        android.util.Log.d(
            "MainActivity",
            "📱 [USB] 通过Intent接收到USB设备: ${device.deviceName}, VID=${device.vendorId}, PID=${device.productId}",
        )

        if (isUvcUsbDevice(device)) {
            if (shouldPromptForUsbAttach(device, launchedFromIntent = true)) {
                promptUvcUsbPermissionOnAttach(device)
                dispatchUsbAttachUiHint(device, "uvc", launchedFromIntent = true)
            }
            return
        }

        val isDfuDevice = dfuHandler?.isDfuDevice(device) == true
        if (isDfuDevice) {
            android.util.Log.d("MainActivity", "🔌 [DFU] 通过Intent检测到DFU设备: ${device.deviceName}, productName=${device.productName}")
            if (usbManager?.hasPermission(device) == true) {
                android.util.Log.d("MainActivity", "✅ [DFU] 已有权限，通知Flutter刷新设备列表")
                dfuChannel?.invokeMethod("onDfuDeviceAttached", mapOf(
                    "deviceId" to device.deviceName,
                    "deviceName" to (device.productName ?: "DFU Device"),
                    "vendorId" to device.vendorId,
                    "productId" to device.productId
                ))
            } else {
                pendingDfuPermissionRequest?.cancel()
                android.util.Log.d("MainActivity", "⚠️ [DFU] 检测到DFU设备，延迟${dfuPermissionDelay}ms后请求权限（等待设备可能切换到正常模式）")
                pendingDfuPermissionRequest = CoroutineScope(Dispatchers.Main).launch {
                    delay(dfuPermissionDelay)
                    val currentDeviceList = usbManager?.deviceList
                    var foundNormalModeDevice = false
                    currentDeviceList?.forEach { (_, dev) ->
                        if (dev.vendorId == device.vendorId &&
                            dev.productId != device.productId &&
                            dfuHandler?.isDfuDevice(dev) != true) {
                            android.util.Log.d("MainActivity", "✅ [DFU] 延迟后发现设备已切换到正常模式: ${dev.productName}, 请求正常模式权限")
                            if (!usbManager!!.hasPermission(dev)) {
                                requestDfuPermission(dev)
                            }
                            foundNormalModeDevice = true
                        }
                    }
                    if (!foundNormalModeDevice && !usbManager!!.hasPermission(device)) {
                        android.util.Log.d("MainActivity", "⚠️ [DFU] 延迟后设备仍在DFU模式，请求DFU模式权限")
                        requestDfuPermission(device)
                    }
                }
            }
        } else {
            handleUsbSerialDeviceAttached(device)
            if (usbManager?.hasPermission(device) == true) {
                android.util.Log.d("MainActivity", "✅ [USB网卡] 已有权限，直接检查网卡")
                checkForUsbNetworkAdapter(device)
                if (wfbNgLink != null && !isWfbNgLinkStarted && videoPlayer != null) {
                    android.util.Log.d("MainActivity", "🔄 [WfbNgLink] 设备已有权限，尝试启动 WfbNgLink")
                    val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                    val bandWidth = getBandWidthFromPrefs(prefs)
                    CoroutineScope(Dispatchers.IO).launch {
                        try {
                            startWfbNgLink(currentWfbChannel, bandWidth)
                        } catch (e: Exception) {
                            android.util.Log.e("MainActivity", "❌ [USB网卡] 启动WfbNgLink失败: ${e.message}", e)
                        }
                    }
                }
            } else {
                android.util.Log.d("MainActivity", "⚠️ [USB网卡] 需要权限，等待 refreshWifiAdapters() 统一处理（避免重复请求）")
                CoroutineScope(Dispatchers.Main).launch {
                    delay(500)
                    val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                    val wifiChannel = try {
                        prefs.getInt("flutter.video_openipc_channel", 60)
                    } catch (e: ClassCastException) {
                        prefs.getLong("flutter.video_openipc_channel", 60L).toInt()
                    }
                    val bandWidth = getBandWidthFromPrefs(prefs)
                    refreshWifiAdapters(wifiChannel, bandWidth)
                }
            }
        }
        val attachCategory = classifyUsbAttachCategory(device)
        if (attachCategory != "unknown" && attachCategory != "uvc") {
            if (shouldPromptForUsbAttach(device, launchedFromIntent = true)) {
                dispatchUsbAttachUiHint(device, attachCategory, launchedFromIntent = true)
            }
        }
    }
    
    private fun handleFileIntent(intent: Intent?) {
        if (intent?.action == Intent.ACTION_VIEW) {
            val uri = intent.data
            if (uri != null) {
                // android.util.Log.d("MainActivity", "收到文件打开意图: $uri")
                // 在后台线程处理文件
                CoroutineScope(Dispatchers.IO).launch {
                    try {
                        val filePath = getFilePathFromUri(uri)
                        if (filePath != null) {
                            // android.util.Log.d("MainActivity", "文件路径: $filePath")
                            // 通知Flutter层
                            withContext(Dispatchers.Main) {
                                fileChannel?.invokeMethod("onFileOpened", filePath)
                            }
                        } else {
                            android.util.Log.e("MainActivity", "无法获取文件路径")
                        }
                    } catch (e: Exception) {
                        android.util.Log.e("MainActivity", "处理文件意图失败", e)
                    }
                }
            }
        }
    }
    
    private fun getFilePathFromUri(uri: Uri): String? {
        return try {
            when (uri.scheme) {
                "file" -> {
                    // 直接文件路径
                    uri.path
                }
                "content" -> {
                    // Content URI，需要从content provider读取
                    val cursor = contentResolver.query(uri, null, null, null, null)
                    cursor?.use {
                        if (it.moveToFirst()) {
                            val nameIndex = it.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                            if (nameIndex >= 0) {
                                val fileName = it.getString(nameIndex)
                                // 将文件复制到应用缓存目录
                                val cacheDir = cacheDir
                                val file = File(cacheDir, fileName)
                                val inputStream = contentResolver.openInputStream(uri)
                                inputStream?.use { input ->
                                    FileOutputStream(file).use { output ->
                                        input.copyTo(output)
                                    }
                                }
                                file.absolutePath
                            } else {
                                null
                            }
                        } else {
                            null
                        }
                    }
                }
                else -> null
            }
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "获取文件路径失败", e)
            null
        }
    }
    
    // USB串口相关方法
    /**
     * 从 Flutter [MethodCall] 读取整型参数。
     * 部分 Android/Flutter 组合会把 Dart int 解码为 [Long]，`call.argument<Int>` 会得到 null 并误用默认值，
     * 导致用户选 115200 实际按 57600 打开串口——USB 显示已连接但 MAVLink 全错、遥测全 0；Mission Planner 等无此桥接问题。
     */
    private fun readIntArgument(call: MethodCall, key: String, defaultValue: Int): Int {
        val v = call.argument<Any>(key) ?: return defaultValue
        return when (v) {
            is Int -> v
            is Long -> v.toInt()
            is Short -> v.toInt()
            is Byte -> v.toInt()
            is Double -> v.toInt()
            is Float -> v.toInt()
            is Number -> v.toInt()
            is String -> v.toIntOrNull() ?: defaultValue
            else -> defaultValue
        }
    }

    private fun getUsbDevices(): List<Map<String, Any>> {
        val devices = mutableListOf<Map<String, Any>>()
        
        try {
            if (usbManager == null) {
                android.util.Log.e("MainActivity", " [USB串口] UsbManager 未初始化")
                return devices
            }
            
            // 获取所有可用的 USB 串口驱动
            val availableDrivers = UsbSerialProber.getDefaultProber().findAllDrivers(usbManager)
            
            android.util.Log.d("MainActivity", "📱 [USB串口] 找到 ${availableDrivers.size}  USB 串口驱动")
            
            for (driver in availableDrivers) {
                val device = driver.device
                val ports = driver.ports
                
                // 检查权限
                val hasPermission = usbManager!!.hasPermission(device)
                
                for (portIndex in ports.indices) {
                    val port = ports[portIndex]
                    val deviceName = if (ports.size > 1) {
                        "${device.deviceName} (Port $portIndex)"
                    } else {
                        device.deviceName
                    }
                    
                    // 获取设备产品名称与制造商（API 21+，部分设备可能不提供）
                    val manufacturerName = try { device.manufacturerName ?: "" } catch (_: Exception) { "" }
                    val productName = try { device.productName ?: "" } catch (_: Exception) { "" }

                    devices.add(mapOf(
                        "name" to deviceName,
                        "vendorId" to device.vendorId,
                        "productId" to device.productId,
                        "portIndex" to portIndex,
                        "hasPermission" to hasPermission,
                        "description" to "${driver.javaClass.simpleName} - ${device.deviceName}",
                        "deviceId" to device.deviceId,
                        "manufacturerName" to manufacturerName,
                        "productName" to productName
                    ))
                    
                    android.util.Log.d("MainActivity", 
                        "📱 [USB串口] 设备: $deviceName, 产品=$productName, 厂商=$manufacturerName, VID=0x${device.vendorId.toString(16)}, PID=0x${device.productId.toString(16)}, 权限=$hasPermission")
                }
            }
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", " [USB串口] 获取设备列表失败", e)
        }
        
        return devices
    }

    private fun isUvcUsbDevice(device: UsbDevice): Boolean {
        if (device.deviceClass == UsbConstants.USB_CLASS_VIDEO) return true
        return (0 until device.interfaceCount).any { idx ->
            device.getInterface(idx).interfaceClass == UsbConstants.USB_CLASS_VIDEO
        }
    }

    /** 与 [uvc_usb_attach_filter.xml] 及常见 HDMI 采集卡芯片 VID 对齐。 */
    private fun isKnownCaptureCardVendorId(vendorId: Int): Boolean {
        return vendorId in setOf(
            0x534D, // MacroSilicon (MS2109 等)
            0xEB1A, // Empia
            0x1B3F, // Genesys Logic
            0x0AC8, // Z-Star
            0x345F, // 部分绿联 / 公版采集卡
        )
    }

    /** 列举阶段：未授权也显示，避免 ROM 在授权前 interfaceCount=0 导致列表为空。 */
    private fun shouldListAsUvcCaptureDevice(device: UsbDevice): Boolean {
        if (isUvcUsbDevice(device)) return true
        if (isKnownCaptureCardVendorId(device.vendorId)) return true
        val product = try {
            device.productName ?: ""
        } catch (_: Exception) {
            ""
        }
        val manufacturer = try {
            device.manufacturerName ?: ""
        } catch (_: Exception) {
            ""
        }
        val blob = "$product $manufacturer".lowercase()
        return listOf(
            "hdmi", "uvc", "video", "capture", "ugreen", "绿联", "采集",
        ).any { blob.contains(it) }
    }

    /** 记录进程启动前已连接的 USB，避免注册 Receiver 时 ROM 重放 ATTACHED 误弹窗。 */
    private fun snapshotUsbDevicesPresentAtStartup() {
        usbDevicesKnownConnected.clear()
        usbManager?.deviceList?.values?.forEach { usbDevicesKnownConnected.add(it.deviceName) }
        if (usbDevicesKnownConnected.isNotEmpty()) {
            android.util.Log.d(
                "MainActivity",
                "📋 [USB] 启动时已连接 ${usbDevicesKnownConnected.size} 个 USB 设备，仅新插入才弹窗",
            )
        }
    }

    /**
     * 是否应对本次插入展示引导/权限弹窗。
     * - 系统「用 AGC 打开」：始终处理（用户明确选择）
     * - 广播 ATTACHED：仅设备不在已知集合时（真正新插入）
     */
    private fun shouldPromptForUsbAttach(device: UsbDevice, launchedFromIntent: Boolean): Boolean {
        val id = device.deviceName
        if (launchedFromIntent) {
            usbDevicesKnownConnected.add(id)
            return true
        }
        if (usbDevicesKnownConnected.contains(id)) {
            android.util.Log.d(
                "MainActivity",
                "💡 [USB] 跳过已连接设备的 ATTACHED 重放，不弹窗: $id",
            )
            return false
        }
        usbDevicesKnownConnected.add(id)
        return true
    }

    private fun rememberUsbDeviceDetached(device: UsbDevice) {
        usbDevicesKnownConnected.remove(device.deviceName)
    }

    /** ELRS / CRSF 常用 CH347 等 USB 设备。 */
    private fun isCrsfUsbDevice(device: UsbDevice): Boolean {
        if (device.vendorId == 0x1a86 && device.productId in listOf(0x55d4, 0x55de)) return true
        val pn = try { device.productName ?: "" } catch (_: Exception) { "" }
        return pn.contains("CH347", ignoreCase = true) ||
            pn.contains("CRSF", ignoreCase = true) ||
            pn.contains("Crossfire", ignoreCase = true) ||
            pn.contains("ELRS", ignoreCase = true)
    }

    /**
     * 识别 USB 插入设备类型，用于系统「用 AGC 打开」与应用内引导。
     * 返回值：uvc / wifi / serial / dfu / crsf / unknown
     */
    private fun classifyUsbAttachCategory(device: UsbDevice): String {
        if (isUvcUsbDevice(device)) return "uvc"
        if (dfuHandler?.isDfuDevice(device) == true) return "dfu"
        if (isUsbNetworkAdapterDevice(device)) return "wifi"
        if (isCrsfUsbDevice(device)) return "crsf"
        if (isUsbSerialMavlinkDevice(device)) return "serial"
        return "unknown"
    }

    private fun usbDeviceDisplayName(device: UsbDevice): String {
        return try {
            device.productName?.takeIf { it.isNotBlank() } ?: device.deviceName
        } catch (_: Exception) {
            device.deviceName
        }
    }

    private fun dispatchUsbAttachUiHint(
        device: UsbDevice,
        category: String,
        launchedFromIntent: Boolean,
    ) {
        if (category == "unknown") return
        notifyFlutterUsbDeviceAttached(device, category, launchedFromIntent)
    }

    /** 小米/华为等 ROM：PendingIntent 必须带 package，且 API 34+ 需 IMMUTABLE。 */
    private fun createUsbPermissionPendingIntent(requestCode: Int): PendingIntent {
        val intentFlags = if (Build.VERSION.SDK_INT >= 34) {
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        return PendingIntent.getBroadcast(
            this,
            requestCode,
            Intent(ACTION_USB_PERMISSION).apply { setPackage(packageName) },
            intentFlags,
        )
    }

    /** UVC 专用：显式指向 Manifest 声明的 [UvcUsbPermissionReceiver]，避免 Activity Receiver 被 onPause 注销。 */
    private fun createUvcUsbPermissionPendingIntent(device: UsbDevice): PendingIntent {
        val intentFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // UsbManager writes EXTRA_DEVICE / EXTRA_PERMISSION_GRANTED into this
            // PendingIntent. Android 12+ needs MUTABLE or some ROMs drop the result.
            PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        return PendingIntent.getBroadcast(
            this,
            UVC_USB_PERMISSION_PI_REQUEST_CODE + (device.deviceName.hashCode() and 0x0fff),
            Intent(this, UvcUsbPermissionReceiver::class.java).apply {
                action = UvcUsbPermissionReceiver.ACTION_UVC_USB_PERMISSION
                setPackage(packageName)
                putExtra(UsbManager.EXTRA_DEVICE, device)
            },
            intentFlags,
        )
    }

    private fun cancelUvcPermissionTimeout() {
        uvcPermissionTimeoutRunnable?.let { usbFlutterMainHandler.removeCallbacks(it) }
        uvcPermissionTimeoutRunnable = null
    }

    private fun scheduleUvcPermissionTimeout(deviceId: String) {
        cancelUvcPermissionTimeout()
        uvcPermissionTimeoutRunnable = Runnable {
            val result = pendingUvcPermissionResult
            val pendingId = pendingUvcPermissionDeviceId
            if (result != null && pendingId == deviceId) {
                android.util.Log.w(
                    "MainActivity",
                    "⚠️ [UVC] USB 权限请求超时（系统未弹窗或未收到回调）: $deviceId",
                )
                pendingUvcPermissionResult = null
                pendingUvcPermissionDeviceId = null
                isPermissionRequestInProgress = false
                try {
                    result.error(
                        "DIALOG_TIMEOUT",
                        "USB video permission dialog did not respond",
                        null,
                    )
                } catch (_: Exception) {
                }
            }
        }
        usbFlutterMainHandler.postDelayed(uvcPermissionTimeoutRunnable!!, 20_000L)
    }

    /** 解析 USB 采集卡对应的 ahcsrc 摄像头索引（Android 无 v4l2，需走 Camera API）。 */
    private fun resolveAhcsrcIndexForUvcUsb(): String? {
        return resolveAhcsrcCandidatesForUvcUsb().firstOrNull()
    }

    /** 仅返回 API 28+ 的 EXTERNAL 摄像头索引（不含内置前后摄回退）。 */
    private fun resolveAhcsrcExternalCandidatesOnly(): List<String> {
        if (Build.VERSION.SDK_INT < 28) return emptyList()
        val candidates = mutableListOf<String>()
        return try {
            @Suppress("DEPRECATION")
            val count = android.hardware.Camera.getNumberOfCameras()
            for (i in 0 until count) {
                val info = android.hardware.Camera.CameraInfo()
                @Suppress("DEPRECATION")
                android.hardware.Camera.getCameraInfo(i, info)
                if (info.facing == CAMERA_FACING_EXTERNAL) {
                    candidates.add(i.toString())
                }
            }
            candidates
        } catch (e: Exception) {
            android.util.Log.w("MainActivity", "⚠️ [UVC] 解析 EXTERNAL 摄像头失败", e)
            emptyList()
        }
    }

    /** 按优先级返回 ahcsrc 候选索引（外部摄像头优先，便于零帧时自动切换）。 */
    private fun resolveAhcsrcCandidatesForUvcUsb(): List<String> {
        val external = resolveAhcsrcExternalCandidatesOnly()
        if (external.isNotEmpty()) return external
        val candidates = mutableListOf<String>()
        return try {
            @Suppress("DEPRECATION")
            val count = android.hardware.Camera.getNumberOfCameras()
            if (count <= 0) return emptyList()
            if (count > 1) {
                candidates.add((count - 1).toString())
            }
            candidates.add("0")
            candidates.distinct()
        } catch (e: Exception) {
            android.util.Log.w("MainActivity", "⚠️ [UVC] 解析 ahcsrc 候选索引失败", e)
            emptyList()
        }
    }

    private fun hasUvcCameraPermission(): Boolean {
        return ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA) ==
            PackageManager.PERMISSION_GRANTED
    }

    /** Android 9+：UVC 设备必须先有 CAMERA 权限，系统才会弹出 USB 授权窗。 */
    private fun needsCameraPermissionBeforeUvcUsb(): Boolean {
        return Build.VERSION.SDK_INT >= Build.VERSION_CODES.P && !hasUvcCameraPermission()
    }

    private fun beginUvcUsbPermissionRequest(deviceId: String, result: MethodChannel.Result) {
        val manager = usbManager
        if (manager == null) {
            result.error("USB_MANAGER_NULL", "USB Manager not initialized", null)
            return
        }
        val device = UvcDirectCaptureManager.resolveCaptureDevice(manager, deviceId)
        if (device == null) {
            result.error("NOT_FOUND", "UVC device not found: $deviceId", null)
            return
        }
        val resolvedId = device.deviceName
        if (manager.hasPermission(device)) {
            result.success(true)
            return
        }

        pendingUvcPermissionResult?.let { prev ->
            try {
                prev.error("CANCELLED", "Superseded by a new UVC permission request", null)
            } catch (_: Exception) {
            }
        }
        cancelUvcPermissionTimeout()
        pendingUvcPermissionResult = result
        pendingUvcPermissionDeviceId = resolvedId
        uvcPermissionRequestedAtMs = System.currentTimeMillis()
        isPermissionRequestInProgress = true
        android.util.Log.d("MainActivity", "📱 [UVC] 请求 USB 视频设备权限: $resolvedId")
        try {
            if (!isActivityResumed) {
                android.util.Log.w(
                    "MainActivity",
                    "⚠️ [UVC] Activity 未在前台，延迟到下一帧再请求 USB 权限",
                )
            }
            manager.requestPermission(device, createUvcUsbPermissionPendingIntent(device))
            scheduleUvcPermissionTimeout(resolvedId)
        } catch (e: Exception) {
            pendingUvcPermissionResult = null
            pendingUvcPermissionDeviceId = null
            isPermissionRequestInProgress = false
            cancelUvcPermissionTimeout()
            result.error("REQUEST_FAILED", e.message ?: "requestPermission failed", null)
        }
    }

    private fun finishPendingUvcPermission(
        deviceId: String,
        granted: Boolean,
        errorCodeIfDenied: String = "PERMISSION_DENIED",
    ) {
        cancelUvcPermissionTimeout()
        val pendingId = pendingUvcPermissionDeviceId
        val result = pendingUvcPermissionResult
        if (result == null || pendingId == null || pendingId != deviceId) return
        pendingUvcPermissionResult = null
        pendingUvcPermissionDeviceId = null
        isPermissionRequestInProgress = false
        if (granted) {
            android.util.Log.d("MainActivity", "✅ [UVC] USB 视频设备权限已授予: $deviceId")
            result.success(true)
        } else {
            val elapsed = System.currentTimeMillis() - uvcPermissionRequestedAtMs
            val code = if (elapsed < 800L) "IMMEDIATE_DENY" else errorCodeIfDenied
            android.util.Log.w(
                "MainActivity",
                "⚠️ [UVC] USB 视频设备权限被拒绝 ($code, ${elapsed}ms): $deviceId",
            )
            result.error(
                code,
                "USB video permission denied by user",
                null,
            )
        }
    }

    /** [UvcUsbPermissionReceiver] 回调入口。 */
    private fun handleUvcUsbPermissionResult(device: UsbDevice?, granted: Boolean) {
        isPermissionRequestInProgress = false
        val pendingId = pendingUvcPermissionDeviceId
        if (pendingId != null) {
            if (device == null || device.deviceName == pendingId) {
                finishPendingUvcPermission(pendingId, granted)
            } else {
                android.util.Log.w(
                    "MainActivity",
                    "⚠️ [UVC] 权限回调设备不匹配: expected=$pendingId actual=${device.deviceName}",
                )
            }
            return
        }
        if (granted && device != null) {
            android.util.Log.d(
                "MainActivity",
                "✅ [UVC] 插入时 USB 视频权限已授予: ${device.productName ?: device.deviceName}",
            )
        }
    }

    /** 通知 Flutter：USB 设备已插入（应用内弹窗 / 后台通知）。 */
    private fun notifyFlutterUsbDeviceAttached(
        device: UsbDevice,
        category: String,
        launchedFromIntent: Boolean,
    ) {
        val displayName = usbDeviceDisplayName(device)
        val payload = mapOf<String, Any?>(
            "event" to "onUsbDeviceAttached",
            "category" to category,
            "deviceId" to device.deviceName,
            "deviceName" to displayName,
            "vendorId" to device.vendorId,
            "productId" to device.productId,
            "launchedFromIntent" to launchedFromIntent,
            "hasPermission" to (usbManager?.hasPermission(device) == true),
        )
        val sink = usbAttachEventsSink
        if (sink != null) {
            runOnUiThread {
                try {
                    sink.success(payload)
                    android.util.Log.d(
                        "MainActivity",
                        "📡 [USB Attach] 已通知 Flutter ($category): $displayName",
                    )
                } catch (e: Exception) {
                    android.util.Log.w("MainActivity", "⚠️ [USB Attach] EventChannel 通知失败: ${e.message}")
                }
            }
        } else {
            pendingUsbAttachEvent = payload
            android.util.Log.d("MainActivity", "💡 [USB Attach] Flutter 未就绪，缓存插入事件: $displayName")
        }
        if (!isActivityResumed) {
            showUsbAttachNotification(device, category, displayName)
        }
    }

    /** 应用在后台时发通知，点击打开 AGC。 */
    private fun showUsbAttachNotification(
        device: UsbDevice,
        category: String,
        displayName: String,
    ) {
        if (Build.VERSION.SDK_INT >= 33) {
            if (ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS)
                != PackageManager.PERMISSION_GRANTED) {
                return
            }
        }
        try {
            val (title, body, iconRes) = when (category) {
                "uvc" -> Triple(
                    "检测到 USB 视频设备",
                    "$displayName — 点击打开 AGC 连接视频",
                    android.R.drawable.ic_menu_camera,
                )
                "wifi" -> Triple(
                    "检测到 USB 网卡",
                    "$displayName — 点击打开 AGC 配置 OpenIPC",
                    android.R.drawable.ic_menu_compass,
                )
                "serial" -> Triple(
                    "检测到 USB 飞控/数传",
                    "$displayName — 点击打开 AGC 连接设置",
                    android.R.drawable.ic_menu_upload,
                )
                "dfu" -> Triple(
                    "检测到 DFU 设备",
                    "$displayName — 点击打开 AGC 升级固件",
                    android.R.drawable.ic_menu_save,
                )
                "crsf" -> Triple(
                    "检测到 ELRS/CRSF 设备",
                    "$displayName — 点击打开 AGC ELRS 设置",
                    android.R.drawable.ic_menu_manage,
                )
                else -> Triple(
                    "检测到 USB 设备",
                    "$displayName — 点击打开 AGC",
                    android.R.drawable.ic_dialog_info,
                )
            }
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val channel = NotificationChannel(
                    usbAttachNotificationChannelId,
                    "USB 设备",
                    NotificationManager.IMPORTANCE_HIGH,
                ).apply {
                    description = "检测到 USB 设备时提醒打开 AGC"
                }
                manager.createNotificationChannel(channel)
            }
            val launchIntent = Intent(this, MainActivity::class.java).apply {
                action = UsbManager.ACTION_USB_DEVICE_ATTACHED
                putExtra(UsbManager.EXTRA_DEVICE, device)
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
            }
            val pendingFlags = if (Build.VERSION.SDK_INT >= 34) {
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            val notifyId = usbAttachNotificationBaseId + (category.hashCode() and 0xff)
            val contentIntent = PendingIntent.getActivity(
                this,
                notifyId,
                launchIntent,
                pendingFlags,
            )
            val notification = NotificationCompat.Builder(this, usbAttachNotificationChannelId)
                .setSmallIcon(iconRes)
                .setContentTitle(title)
                .setContentText(body)
                .setAutoCancel(true)
                .setContentIntent(contentIntent)
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .build()
            manager.notify(notifyId, notification)
            android.util.Log.d("MainActivity", "🔔 [USB Attach] 已发送后台通知 ($category): $displayName")
        } catch (e: Exception) {
            android.util.Log.w("MainActivity", "⚠️ [USB Attach] 发送通知失败: ${e.message}")
        }
    }

    private fun promptUvcUsbPermissionOnAttach(device: UsbDevice) {
        val manager = usbManager ?: return
        if (manager.hasPermission(device)) return
        if (!isActivityResumed) {
            android.util.Log.d(
                "MainActivity",
                "💡 [UVC] 应用不在前台，跳过插入时 USB 权限弹窗: ${device.deviceName}",
            )
            return
        }
        if (isPermissionRequestInProgress) {
            android.util.Log.d(
                "MainActivity",
                "💡 [UVC] 已有 USB 权限请求进行中，跳过插入弹窗: ${device.deviceName}",
            )
            return
        }
        if (needsCameraPermissionBeforeUvcUsb()) {
            android.util.Log.d(
                "MainActivity",
                "📱 [UVC] 插入采集卡，先请求 Camera 权限再请求 USB: ${device.productName ?: device.deviceName}",
            )
            pendingUvcAttachUsbAfterCamera = device
            ActivityCompat.requestPermissions(
                this,
                arrayOf(Manifest.permission.CAMERA),
                UVC_CAMERA_PERMISSION_REQUEST_CODE,
            )
            return
        }
        beginUvcUsbPermissionRequestOnAttach(device)
    }

    /** 插入时请求 USB 权限（无 Flutter MethodChannel 回调）。 */
    private fun beginUvcUsbPermissionRequestOnAttach(device: UsbDevice) {
        val manager = usbManager ?: return
        if (manager.hasPermission(device)) return
        try {
            isPermissionRequestInProgress = true
            android.util.Log.d(
                "MainActivity",
                "📱 [UVC] 设备插入，请求 USB 视频权限: ${device.productName ?: device.deviceName}",
            )
            pendingUvcPermissionDeviceId = device.deviceName
            uvcPermissionRequestedAtMs = System.currentTimeMillis()
            manager.requestPermission(device, createUvcUsbPermissionPendingIntent(device))
            scheduleUvcPermissionTimeout(device.deviceName)
        } catch (e: Exception) {
            pendingUvcPermissionDeviceId = null
            cancelUvcPermissionTimeout()
            isPermissionRequestInProgress = false
            android.util.Log.e("MainActivity", "❌ [UVC] 插入时请求 USB 权限失败: ${e.message}", e)
        }
    }

    private fun getUvcDevices(): List<Map<String, Any>> {
        val out = mutableListOf<Map<String, Any>>()
        val seenIds = mutableSetOf<String>()

        // ahcsrc 使用 Camera 索引（androidmedia 插件；官方 GStreamer Android 无 v4l2src）
        try {
            @Suppress("DEPRECATION")
            val count = android.hardware.Camera.getNumberOfCameras()
            for (i in 0 until count) {
                val id = i.toString()
                if (!seenIds.add(id)) continue
                val info = android.hardware.Camera.CameraInfo()
                @Suppress("DEPRECATION")
                android.hardware.Camera.getCameraInfo(i, info)
                val name = when (info.facing) {
                    android.hardware.Camera.CameraInfo.CAMERA_FACING_BACK ->
                        "本机后置摄像头 $i（非 USB 采集卡）"
                    android.hardware.Camera.CameraInfo.CAMERA_FACING_FRONT ->
                        "本机前置摄像头 $i（非 USB 采集卡）"
                    else -> if (Build.VERSION.SDK_INT >= 28 &&
                        info.facing == CAMERA_FACING_EXTERNAL
                    ) {
                        "USB/外部摄像头 $i"
                    } else {
                        "摄像头 $i"
                    }
                }
                out.add(
                    mapOf(
                        "id" to id,
                        "name" to name,
                        "hasPermission" to true,
                        "source" to "ahcsrc",
                        "isSelected" to (selectedUvcDeviceName == id),
                    )
                )
            }
        } catch (e: Exception) {
            android.util.Log.w("MainActivity", "⚠️ [UVC] Camera 枚举失败", e)
        }

        val manager = usbManager
        if (manager != null) {
            for (device in manager.deviceList.values) {
                try {
                    if (!shouldListAsUvcCaptureDevice(device)) continue

                    val manufacturerName = try {
                        device.manufacturerName ?: ""
                    } catch (_: Exception) {
                        ""
                    }
                    val productName = try {
                        device.productName ?: ""
                    } catch (_: Exception) {
                        ""
                    }
                    val displayName = if (productName.isNotBlank()) productName else device.deviceName
                    val deviceId = device.deviceName
                    if (seenIds.contains(deviceId)) continue
                    seenIds.add(deviceId)
                    out.add(
                        mapOf(
                            "id" to deviceId,
                            "name" to displayName,
                            "vendorId" to device.vendorId,
                            "productId" to device.productId,
                            "hasPermission" to manager.hasPermission(device),
                            "manufacturerName" to manufacturerName,
                            "productName" to productName,
                            "source" to "usb",
                            "isSelected" to (selectedUvcDeviceName == deviceId),
                        ),
                    )
                } catch (e: Exception) {
                    android.util.Log.w(
                        "MainActivity",
                        "⚠️ [UVC] 跳过无法读取的 USB 设备: ${device.deviceName}",
                        e,
                    )
                }
            }
        }
        return out
    }

    private fun String.isUvcCameraIndex(): Boolean {
        if (isBlank()) return false
        return all { it.isDigit() }
    }

    private fun requestUvcCameraPermission(result: MethodChannel.Result) {
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success(true)
            return
        }

        pendingUvcPermissionResult?.let { prev ->
            try {
                prev.error("CANCELLED", "Superseded by a new UVC camera permission request", null)
            } catch (_: Exception) {
            }
        }
        pendingUvcPermissionResult = result
        pendingUvcPermissionDeviceId = "camera"
        uvcPermissionRequestedAtMs = System.currentTimeMillis()
        ActivityCompat.requestPermissions(
            this,
            arrayOf(Manifest.permission.CAMERA),
            UVC_CAMERA_PERMISSION_REQUEST_CODE,
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != UVC_CAMERA_PERMISSION_REQUEST_CODE) return

        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED

        val attachDevice = pendingUvcAttachUsbAfterCamera
        if (attachDevice != null) {
            pendingUvcAttachUsbAfterCamera = null
            if (granted) {
                android.util.Log.d(
                    "MainActivity",
                    "✅ [UVC] Camera 已授予，继续插入时 USB 权限请求",
                )
                beginUvcUsbPermissionRequestOnAttach(attachDevice)
            } else {
                android.util.Log.w(
                    "MainActivity",
                    "⚠️ [UVC] Camera 被拒绝，无法请求 USB 视频权限",
                )
            }
            return
        }

        val usbDeviceIdAfterCamera = pendingUvcUsbDeviceAfterCamera
        if (usbDeviceIdAfterCamera != null) {
            pendingUvcUsbDeviceAfterCamera = null
            val usbResult = pendingUvcPermissionResult
            pendingUvcPermissionResult = null
            pendingUvcPermissionDeviceId = null
            if (!granted) {
                android.util.Log.w("MainActivity", "⚠️ [UVC] Camera 被拒绝，USB 权限中止")
                try {
                    usbResult?.error(
                        "CAMERA_PERMISSION_DENIED",
                        "Android camera permission denied",
                        null,
                    )
                } catch (_: Exception) {
                }
                return
            }
            android.util.Log.d(
                "MainActivity",
                "✅ [UVC] Camera 已授予，继续请求 USB 视频设备权限",
            )
            if (usbResult != null) {
                beginUvcUsbPermissionRequest(usbDeviceIdAfterCamera, usbResult)
            }
            return
        }

        val result = pendingUvcPermissionResult ?: return
        if (pendingUvcPermissionDeviceId != "camera") return

        pendingUvcPermissionResult = null
        pendingUvcPermissionDeviceId = null
        if (granted) {
            android.util.Log.d("MainActivity", "✅ [UVC] Android Camera permission granted")
            result.success(true)
        } else {
            android.util.Log.w("MainActivity", "⚠️ [UVC] Android Camera permission denied")
            result.error(
                "CAMERA_PERMISSION_DENIED",
                "Android camera permission denied",
                null,
            )
        }
    }

    private fun requestUvcDevicePermission(deviceId: String, result: MethodChannel.Result) {
        val manager = usbManager
        if (manager == null) {
            result.error("USB_MANAGER_NULL", "USB Manager not initialized", null)
            return
        }
        val device = manager.deviceList.values.firstOrNull { it.deviceName == deviceId }
        if (device == null) {
            result.error("NOT_FOUND", "UVC device not found: $deviceId", null)
            return
        }
        if (manager.hasPermission(device)) {
            result.success(true)
            return
        }

        fun startUsbRequest() {
            if (isActivityResumed) {
                beginUvcUsbPermissionRequest(deviceId, result)
            } else {
                runOnUiThread { beginUvcUsbPermissionRequest(deviceId, result) }
            }
        }

        if (needsCameraPermissionBeforeUvcUsb()) {
            android.util.Log.d(
                "MainActivity",
                "📱 [UVC] 先请求 Camera 权限，再请求 USB: $deviceId",
            )
            pendingUvcUsbDeviceAfterCamera = deviceId
            pendingUvcPermissionResult = result
            pendingUvcPermissionDeviceId = "camera"
            uvcPermissionRequestedAtMs = System.currentTimeMillis()
            ActivityCompat.requestPermissions(
                this,
                arrayOf(Manifest.permission.CAMERA),
                UVC_CAMERA_PERMISSION_REQUEST_CODE,
            )
            return
        }
        startUsbRequest()
    }
    
    private fun connectUsb(deviceName: String, baudrate: Int, result: MethodChannel.Result) {
        CoroutineScope(Dispatchers.IO).launch {
            try {
                usbWriteEnabled = false
                usbDisconnectNotified = false
                if (usbManager == null) {
                    android.util.Log.e("MainActivity", " [USB串口] UsbManager 未初始化")
                    withContext(Dispatchers.Main) {
                        deliverResultErrorOnce(result, "USB_MANAGER_NULL", "USB Manager not initialized", null)
                    }
                    return@launch
                }
                
                // 查找设备
                val availableDrivers = UsbSerialProber.getDefaultProber().findAllDrivers(usbManager)
                var targetDriver: UsbSerialDriver? = null
                var targetPortIndex = 0
                
                for (driver in availableDrivers) {
                    val ports = driver.ports
                    for (portIndex in ports.indices) {
                        val portName = if (ports.size > 1) {
                            "${driver.device.deviceName} (Port $portIndex)"
                        } else {
                            driver.device.deviceName
                        }
                        
                        if (portName == deviceName) {
                            targetDriver = driver
                            targetPortIndex = portIndex
                            break
                        }
                    }
                    if (targetDriver != null) break
                }
                
                if (targetDriver == null) {
                    android.util.Log.e("MainActivity", "❌ [USB串口] Device not found: $deviceName")
                    withContext(Dispatchers.Main) {
                        deliverResultErrorOnce(result, "DEVICE_NOT_FOUND", "Device not found: $deviceName", null)
                    }
                    return@launch
                }
                
                val device = targetDriver.device
                
                // 检查权限
                if (!usbManager!!.hasPermission(device)) {
                    android.util.Log.w("MainActivity", "⚠️ [USB串口] 需要请求权限: ${device.deviceName}")
                    // 请求权限（异步，需要用户授权）
                    withContext(Dispatchers.Main) {
                        val previousPendingResult = pendingUsbSerialResult
                        if (previousPendingResult != null && previousPendingResult !== result) {
                            try {
                                deliverResultErrorOnce(previousPendingResult, "CANCELLED", "Superseded by a new USB connection request", null)
                            } catch (_: Exception) { }
                        }
                        pendingUsbSerialConnect = PendingUsbSerialConnect(
                            usbDeviceName = device.deviceName,
                            displayDeviceName = deviceName,
                            baudrate = baudrate,
                        )
                        pendingUsbSerialResult = result

                        // 创建权限请求 Intent
                        // Android 14+ (API 34+) 要求隐式 Intent 使用 FLAG_IMMUTABLE
                        // Android 12-13 (API 31-33) 可以使用 FLAG_MUTABLE
                        // 为了兼容性和安全性，统一使用 FLAG_IMMUTABLE（USB权限请求不需要修改Intent）
                        val flags = if (Build.VERSION.SDK_INT >= 34) {
                            // Android 14+ (API 34+): 必须使用 FLAG_IMMUTABLE
                            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
                        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            // Android 12-13 (API 31-33): 可以使用 FLAG_MUTABLE
                            PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
                        } else {
                            // Android 11 及以下
                            PendingIntent.FLAG_UPDATE_CURRENT
                        }
                        
                        val permissionIntent = PendingIntent.getBroadcast(
                            this@MainActivity,
                            USB_PERMISSION_REQUEST_CODE,
                            Intent(ACTION_USB_PERMISSION).apply {
                                // 明确设置包名，使其成为显 Intent（提高安全性）
                                setPackage(packageName)
                            },
                            flags
                        )
                        
                        android.util.Log.d("MainActivity", "📱 [USB串口] 请求USB权限: ${device.deviceName}")
                        usbManager!!.requestPermission(device, permissionIntent)
                        android.util.Log.d("MainActivity", "⏳ [USB串口] 已发起权限请求，等待用户确认后自动继续连接")
                    }
                    return@launch
                }
                
                // 打开连接
                usbConnection = usbManager!!.openDevice(device)
                if (usbConnection == null) {
                    android.util.Log.e("MainActivity", " [USB串口] Unable to open device connection")
                    withContext(Dispatchers.Main) {
                        deliverResultErrorOnce(result, "CONNECTION_FAILED", "Unable to open device connection", null)
                    }
                    return@launch
                }
                
                // 获取端口
                val port = targetDriver.ports[targetPortIndex]
                usbSerialPort = port
                
                // 打开端口
                port.open(usbConnection)
                port.setParameters(baudrate, 8, UsbSerialPort.STOPBITS_1, UsbSerialPort.PARITY_NONE)
                // 关键：CDC ACM 设备通常要求 DTR=true 才接受主机写入；若保持低电平会出现写 rc=-1。
                // 其它芯片（CP210x/CH34x）维持原策略，避免把既有“低电平可用”的链路改坏。
                try {
                    val isCdcAcm = targetDriver is CdcAcmSerialDriver
                    if (isCdcAcm) {
                        port.setDTR(true)
                        port.setRTS(true)
                        // CDC 设备在切线后需要短暂稳定期，避免“刚连上首包即失败”。
                        delay(120)
                    } else {
                        port.setDTR(false)
                        port.setRTS(false)
                        delay(50)
                        port.setDTR(true)
                        port.setRTS(true)
                        delay(50)
                        port.setDTR(false)
                        port.setRTS(false)
                    }
                } catch (e: Exception) {
                    android.util.Log.d("MainActivity", " [USB串口] DTR/RTS 切换跳过: ${e.message}")
                }
                
                android.util.Log.d("MainActivity", " [USB串口] 连接成功: $deviceName @ $baudrate")
                
                // 等待USB设备初始化完成（某些USB转串口芯片需要时间）
                delay(200)
                
                // 创建可重用的数据监听器
                val dataListener = object : SerialInputOutputManager.Listener {
                    override fun onNewData(data: ByteArray) {
                        // 数据接收回调
                        // android.util.Log.d("MainActivity", "📥 [USB串口] 收到数据: ${data.size} 字节")
                        enqueueUsbDataToFlutter(data)
                    }
                    
                    override fun onRunError(e: Exception) {
                        android.util.Log.e("MainActivity", " [USB串口] 读取错误: ${e.message}")
                        
                        // 如果是队列错误，尝试重新启动读取管理器
                        if (e.message?.contains("Queueing USB request failed") == true) {
                            android.util.Log.w("MainActivity", "⚠️ [USB串口] 检测到队列错误，尝试重新启动读取管理器")
                            // 在协程中执行重试逻辑
                            CoroutineScope(Dispatchers.IO).launch {
                                try {
                                    // 停止当前管理器
                                    usbIoManager?.stop()
                                    delay(300) // 等待资源释放
                                    
                                    // 重新创建并启动（重用同一个Listener）
                                    if (usbSerialPort != null) {
                                        // 在协程lambda中，我们可以通过闭包访问外部作用域的dataListener
                                        // 但由于我们在嵌套的lambda中，直接使用外部变量
                                        // 我们需要创建一个新的Listener，但可以重用相同的逻辑
                                        val retryListener = object : SerialInputOutputManager.Listener {
                                            override fun onNewData(data: ByteArray) {
                                                // android.util.Log.d("MainActivity", "📥 [USB串口] 收到数据（重试后  ${data.size} 字节")
                                                enqueueUsbDataToFlutter(data)
                                            }
                                            
                                            override fun onRunError(e: Exception) {
                                                android.util.Log.e("MainActivity", "❌ [USB串口] 读取错误（重试后）: ${e.message}")
                                                notifyUsbDisconnectedOnce("usb_read_error_retry")
                                            }
                                        }
                                        usbIoManager = SerialInputOutputManager(usbSerialPort, retryListener)
                                        delay(300) // 再次等待初始化
                                        usbIoManager?.start()
                                        android.util.Log.d("MainActivity", "✅ [USB串口] 读取管理器已重新启动")
                                    }
                                } catch (retryException: Exception) {
                                    android.util.Log.e("MainActivity", " [USB串口] 重新启动读取失败: ${retryException.message}")
                                    notifyUsbDisconnectedOnce("usb_read_restart_failed")
                                }
                            }
                        } else {
                            // 其他错误，通知连接断开
                            notifyUsbDisconnectedOnce("usb_read_error")
                        }
                    }
                }
                
                // 启动数据读取
                usbIoManager = SerialInputOutputManager(usbSerialPort, dataListener)
                
                // 再次延迟后启动，确保USB设备完全就绪
                delay(300) // 增加延迟时间，确保设备完全初始化
                android.util.Log.d("MainActivity", "🚀 [USB串口] 准备启动读取管理器")
                usbIoManager?.start()
                android.util.Log.d("MainActivity", "✅ [USB串口] 读取管理器已启动，等待数据...")
                
                // 2026-11-30 G3-4：删除此处纯空等 delay(100)——原代码既不发送
                // 数据也不检查状态，只打一条日志，白抬首帧 100ms。
                // 其余 delay（DTR 稳定期 120ms / 设备初始化 200ms / 读取启动
                // 300ms）涉及硬件兼容，保留不动。
                android.util.Log.d("MainActivity", "📱 [USB串口] 读取已启动，等待设备数据...")
                
                // 通知连接成功
                CoroutineScope(Dispatchers.Main).launch {
                    usbWriteEnabled = true
                    usbDisconnectNotified = false
                    usbSessionWanted = true
                    usbChannel?.invokeMethod("onConnectionStateChanged", true)
                    deliverResultSuccessOnce(result, true)
                }
                
            } catch (e: Exception) {
                usbWriteEnabled = false
                android.util.Log.e("MainActivity", "❌ [USB串口] Connection failed", e)
                withContext(Dispatchers.Main) {
                    deliverResultErrorOnce(
                        result,
                        "CONNECTION_FAILED",
                        e.message ?: "Unknown error: ${e.javaClass.simpleName}",
                        null,
                    )
                }
            }
        }
    }
    
    private fun disconnectUsb() {
        try {
            usbWriteEnabled = false
            pendingUsbSerialConnect = null
            pendingUsbSerialResult = null
            usbFlutterMainHandler.removeCallbacksAndMessages(null)
            synchronized(usbFlutterDispatchLock) {
                usbFlutterPendingBytes.clear()
                usbFlutterDispatchScheduled = false
            }
            usbIoManager?.stop()
            usbIoManager = null
            
            usbSerialPort?.close()
            usbSerialPort = null
            
            usbConnection?.close()
            usbConnection = null
            
            usbReadJob?.cancel()
            usbReadJob = null
            
            android.util.Log.d("MainActivity", "🔴 [USB串口] 已断开连接")

            notifyUsbDisconnectedOnce("disconnect_usb")
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [USB串口] 断开Connection failed", e)
        }
    }
    
    /**
     * 应用从后台恢复（onResume）时，根据原生层实际连接状态同步到 Flutter，
     * 避免界面仍显示“已连接”而实际已断开（例如蓝牙超时、USB 拔出、进程被系统回收等）。
     */
    private fun syncConnectionStateToFlutterOnResume() {
        runOnUiThread {
            try {
                // 仅当本会话仍要保持 USB 时才同步断开，避免 UDP/TCP 被误报掉线。
                if (usbSessionWanted) {
                    val usbAlive = usbSerialPort != null && usbConnection != null
                    if (!usbAlive) {
                        usbChannel?.invokeMethod("onConnectionStateChanged", false)
                    }
                }
                val btSocket = bluetoothSocket
                val classicBtActuallyDisconnected = (btSocket == null || !btSocket.isConnected)
                if (classicBtActuallyDisconnected && btSocket != null) {
                    classicBtChannel?.invokeMethod("onConnectionStateChanged", false)
                }
            } catch (e: Exception) {
                android.util.Log.e("MainActivity", "❌ [onResume] 同步连接状态到 Flutter 失败: ${e.message}")
            }
        }
    }
    
    private fun writeUsbData(data: ByteArray) {
        if (data.isEmpty()) return
        if (!usbWriteEnabled) return
        val payload = data.copyOf()
        usbWriteScope.launch {
            try {
                synchronized(usbWriteLock) {
                    if (!usbWriteEnabled) return@synchronized
                    val port = usbSerialPort ?: return@synchronized
                    // 避免主线程阻塞：USB 写入在后台串行执行；较短超时可更快探测掉线。
                    port.write(payload, 150)
                }
            } catch (e: Exception) {
                android.util.Log.e("MainActivity", "❌ [USB串口] 发送数据失败", e)
                usbWriteEnabled = false
                notifyUsbDisconnectedOnce("usb_write_failed")
            }
        }
    }

    private fun notifyUsbDisconnectedOnce(reason: String) {
        if (usbDisconnectNotified) return
        usbDisconnectNotified = true
        android.util.Log.w("MainActivity", "⚠️ [USB串口] 通知断开(reason=$reason)")
        CoroutineScope(Dispatchers.Main).launch {
            try {
                usbChannel?.invokeMethod("onConnectionStateChanged", false)
            } catch (_: Exception) { }
        }
    }

    private fun enqueueUsbDataToFlutter(data: ByteArray) {
        if (data.isEmpty()) return
        var shouldDispatchNow = false
        var pendingSize = 0
        synchronized(usbFlutterDispatchLock) {
            for (b in data) {
                usbFlutterPendingBytes.add(b.toInt() and 0xFF)
            }
            pendingSize = usbFlutterPendingBytes.size
            shouldDispatchNow = pendingSize >= usbFlutterImmediateFlushBytes
            if (usbFlutterDispatchScheduled) {
                return
            }
            usbFlutterDispatchScheduled = true
        }
        val dispatchRunnable = Runnable {
            val batch: ByteArray? = synchronized(usbFlutterDispatchLock) {
                usbFlutterDispatchScheduled = false
                if (usbFlutterPendingBytes.isEmpty()) return@synchronized null
                val copy = ByteArray(usbFlutterPendingBytes.size)
                for (i in usbFlutterPendingBytes.indices) {
                    copy[i] = usbFlutterPendingBytes[i].toByte()
                }
                usbFlutterPendingBytes.clear()
                copy
            }
            if (batch == null) return@Runnable
            try {
                usbFlutterBatchSeq += 1
                if (usbFlutterBatchSeq <= 6) {
                    android.util.Log.d(
                        "MainActivity",
                        "🧪 [USB延迟探针] stage=android_to_flutter batch=$usbFlutterBatchSeq bytes=${batch.size} immediate=$shouldDispatchNow pending=$pendingSize"
                    )
                }
                usbChannel?.invokeMethod("onDataReceived", batch)
            } catch (e: Exception) {
                android.util.Log.e("MainActivity", "❌ [USB串口] 批量发送到Flutter失败: ${e.message}")
            }
        }
        if (shouldDispatchNow) {
            usbFlutterMainHandler.post(dispatchRunnable)
        } else {
            usbFlutterMainHandler.postDelayed(dispatchRunnable, usbFlutterDispatchDelayMs)
        }
    }
    
    /** Android 13+ 动态注册广播必须带 RECEIVER_* 标志，否则扫描/配对回调收不到。 */
    private fun registerAppBroadcastReceiver(receiver: BroadcastReceiver, filter: IntentFilter) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            try {
                val receiverNotExportedField = Context::class.java.getField("RECEIVER_NOT_EXPORTED")
                val flags = receiverNotExportedField.getInt(null)
                registerReceiver(receiver, filter, flags)
                return
            } catch (e: Exception) {
                android.util.Log.w("MainActivity", "registerAppBroadcastReceiver: RECEIVER_NOT_EXPORTED 失败: ${e.message}")
                try {
                    val receiverExportedField = Context::class.java.getField("RECEIVER_EXPORTED")
                    val flags = receiverExportedField.getInt(null)
                    registerReceiver(receiver, filter, flags)
                    return
                } catch (e2: Exception) {
                    android.util.Log.w("MainActivity", "registerAppBroadcastReceiver: RECEIVER_EXPORTED 失败: ${e2.message}")
                }
            }
        }
        @Suppress("DEPRECATION")
        registerReceiver(receiver, filter)
    }

    // 经典蓝牙相关方法
    private fun getPairedBluetoothDevices(): List<Map<String, Any>> {
        val devices = mutableListOf<Map<String, Any>>()
        try {
            // Android 12+ (API 31+): 读取已配对列表/设备名称需要 BLUETOOTH_CONNECT
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val hasConnectPermission =
                    ContextCompat.checkSelfPermission(this, Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED
                if (!hasConnectPermission) {
                    android.util.Log.e("MainActivity", "❌ [经典蓝牙] 缺少BLUETOOTH_CONNECT权限，无法读取已配对设备列表")
                    return devices
                }
            }

            bluetoothAdapter?.bondedDevices?.forEach { device ->
                val name = try {
                    device.name ?: ""
                } catch (se: SecurityException) {
                    android.util.Log.w("MainActivity", "⚠️ [经典蓝牙] 读取设备名称被系统拦截（缺少权限）: ${se.message}")
                    ""
                }

                devices.add(
                    mapOf(
                        "name" to name,
                        "address" to device.address
                    )
                )
            }
        } catch (se: SecurityException) {
            android.util.Log.e("MainActivity", "❌ [经典蓝牙] 读取已配对设备列表失败（权限不足）: ${se.message}", se)
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [经典蓝牙] 读取已配对设备列表失败: ${e.message}", e)
        }
        return devices
    }
    
    private fun startBluetoothScan() {
        try {
            // 检查蓝牙适配器
            if (bluetoothAdapter == null) {
                android.util.Log.e("MainActivity", "❌ [SPP蓝牙扫描] 蓝牙适配器为null")
                return
            }
            
            // 检查蓝牙是否启用
            if (!bluetoothAdapter!!.isEnabled) {
                android.util.Log.e("MainActivity", "❌ [SPP蓝牙扫描] Bluetooth is disabled")
                return
            }
            
            // 关键修复：检查运行时权限（Android 12+ 需要 BLUETOOTH_SCAN + BLUETOOTH_CONNECT 权限）
            val hasPermission = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                // Android 12+ (API 31+): 需要 BLUETOOTH_SCAN + BLUETOOTH_CONNECT
                ContextCompat.checkSelfPermission(this, Manifest.permission.BLUETOOTH_SCAN) == PackageManager.PERMISSION_GRANTED &&
                ContextCompat.checkSelfPermission(this, Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED
            } else {
                // Android 11 及以下: 需要 BLUETOOTH 和 BLUETOOTH_ADMIN 权限
                ContextCompat.checkSelfPermission(this, Manifest.permission.BLUETOOTH) == PackageManager.PERMISSION_GRANTED &&
                ContextCompat.checkSelfPermission(this, Manifest.permission.BLUETOOTH_ADMIN) == PackageManager.PERMISSION_GRANTED
            }
            
            if (!hasPermission) {
                android.util.Log.e("MainActivity", "❌ [SPP蓝牙扫描] 缺少蓝牙扫描权限")
                android.util.Log.e(
                    "MainActivity",
                    "💡 [SPP蓝牙扫描] Android ${Build.VERSION.SDK_INT} 需要: ${
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) "BLUETOOTH_SCAN + BLUETOOTH_CONNECT" else "BLUETOOTH + BLUETOOTH_ADMIN"
                    }"
                )
                // 通过 MethodChannel 通知 Flutter 端请求权限
                CoroutineScope(Dispatchers.Main).launch {
                    classicBtChannel?.invokeMethod("onPermissionRequired", mapOf(
                        "message" to "Bluetooth scan/connect permission is required to search classic Bluetooth devices",
                        "androidVersion" to Build.VERSION.SDK_INT
                    ))
                }
                return
            }
            
            // 如果正在扫描，先停止
            if (bluetoothAdapter!!.isDiscovering) {
                bluetoothAdapter!!.cancelDiscovery()
            }
            
            // 清空已发现的设备列表
            discoveredDevices.clear()
            
            // 注册设备发现广播接收器
            val filter = IntentFilter().apply {
                addAction(BluetoothDevice.ACTION_FOUND)
                addAction(BluetoothAdapter.ACTION_DISCOVERY_FINISHED)
            }
            
            bluetoothScanReceiver = object : BroadcastReceiver() {
                override fun onReceive(context: Context?, intent: Intent?) {
                    when (intent?.action) {
                        BluetoothDevice.ACTION_FOUND -> {
                            val device: BluetoothDevice? = intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
                            device?.let {
                                val address = it.address
                                
                                // 去重：检查是否已经发现过
                                if (discoveredDevices.contains(address)) {
                                    return
                                }
                                discoveredDevices.add(address)
                                
                                // 首先检查设备类型，排除纯BLE设备（Android 12+ 读取 type 需要 BLUETOOTH_CONNECT）
                                val deviceType = try {
                                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.JELLY_BEAN_MR2) {
                                        it.type
                                    } else {
                                        // API 18以下，使用其他方法判断（但minSdkVersion是26，所以不会到这里）
                                        BluetoothDevice.DEVICE_TYPE_CLASSIC
                                    }
                                } catch (se: SecurityException) {
                                    android.util.Log.w("MainActivity", "⚠️ [SPP蓝牙扫描] 读取设备类型被系统拦截（缺少BLUETOOTH_CONNECT）: ${se.message}")
                                    return@let
                                }
                                
                                // 只处理Classic蓝牙设备（TYPE_CLASSIC或TYPE_DUAL），排除纯BLE设备（TYPE_LE）
                                if (deviceType == BluetoothDevice.DEVICE_TYPE_LE) {
                                    // 这是纯BLE设备，应该通过FlutterBluePlus扫描，不通过经典蓝牙通道发送
                                    android.util.Log.d("MainActivity", "⏭️ [SPP蓝牙扫描] 跳过纯BLE设备: ${it.name} ($address), type=LE")
                                    return@let
                                }
                                
                                // 检查设备是否支持SPP（通过检查UUID）
                                // SPP设备通常包含UUID: 00001101-0000-1000-8000-00805F9B34FB
                                val sppUuid = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
                                val uuids = try {
                                    it.uuids
                                } catch (se: SecurityException) {
                                    android.util.Log.w("MainActivity", "⚠️ [SPP蓝牙扫描] 读取设备UUID被系统拦截（缺少BLUETOOTH_CONNECT）: ${se.message}")
                                    null
                                }
                                
                                // 判断是否为SPP设备：
                                // 1. 如果有UUID列表，检查是否包含SPP UUID
                                // 2. 如果没有UUID列表：
                                //    - 纯Classic设备（DEVICE_TYPE_CLASSIC）：假设是SPP设备
                                //    - 双模设备（DEVICE_TYPE_DUAL）：需要UUID确认，否则不假设是SPP（避免误判BLE设备）
                                val isSppDevice = if (uuids != null && uuids.isNotEmpty()) {
                                    uuids.any { uuid -> uuid.uuid == sppUuid }
                                } else {
                                    // inquiry 阶段常无 UUID：Classic / Dual 均纳入列表，由 UI 优先展示 SPP
                                    deviceType == BluetoothDevice.DEVICE_TYPE_CLASSIC ||
                                        deviceType == BluetoothDevice.DEVICE_TYPE_DUAL
                                }
                                
                                if (isSppDevice) {
                                    val deviceName = try {
                                        it.name ?: "未知设备"
                                    } catch (se: SecurityException) {
                                        "未知设备"
                                    }
                                    val typeStr = when (deviceType) {
                                        BluetoothDevice.DEVICE_TYPE_CLASSIC -> "Classic"
                                        BluetoothDevice.DEVICE_TYPE_DUAL -> "Dual"
                                        else -> "Unknown"
                                    }
                                    android.util.Log.d("MainActivity", "🔍 [SPP蓝牙扫描] 发现Classic/SPP设备: $deviceName ($address), type=$typeStr")
                                    
                                    // 通过MethodChannel发送设备信息到Flutter端
                                    CoroutineScope(Dispatchers.Main).launch {
                                        classicBtChannel?.invokeMethod("onDeviceFound", mapOf(
                                            "name" to deviceName,
                                            "address" to address,
                                            "type" to "Classic"
                                        ))
                                    }
                                } else {
                                    val typeStr = when (deviceType) {
                                        BluetoothDevice.DEVICE_TYPE_CLASSIC -> "Classic"
                                        BluetoothDevice.DEVICE_TYPE_DUAL -> "Dual(无SPP UUID)"
                                        BluetoothDevice.DEVICE_TYPE_LE -> "LE"
                                        else -> "Unknown"
                                    }
                                    android.util.Log.d("MainActivity", "⏭️ [SPP蓝牙扫描] 跳过非SPP设备: ${it.name} ($address), type=$typeStr")
                                }
                            }
                        }
                        BluetoothAdapter.ACTION_DISCOVERY_FINISHED -> {
                            android.util.Log.d("MainActivity", "✅ [SPP蓝牙扫描] 扫描完成")
                            // 扫描完成后，注销接收器
                            try {
                                unregisterReceiver(bluetoothScanReceiver)
                            } catch (e: Exception) {
                                android.util.Log.w("MainActivity", "注销扫描接收器失败: ${e.message}")
                            }
                            bluetoothScanReceiver = null
                        }
                    }
                }
            }
            
            // 注册接收器
            try {
                registerAppBroadcastReceiver(bluetoothScanReceiver!!, filter)
                android.util.Log.d("MainActivity", "✅ [SPP蓝牙扫描] 广播接收器已注册")
            } catch (e: Exception) {
                android.util.Log.e("MainActivity", "❌ [SPP蓝牙扫描] 注册广播接收器失败: ${e.message}", e)
                return
            }
            
            // 开始扫描
            val discoveryStarted = bluetoothAdapter!!.startDiscovery()
            if (discoveryStarted) {
                android.util.Log.d("MainActivity", "🔍 [SPP蓝牙扫描] 开始扫描...")
            } else {
                android.util.Log.e("MainActivity", "❌ [SPP蓝牙扫描] 启动扫描失败")
                // 如果Startup failed，注销接收器
                try {
                    unregisterReceiver(bluetoothScanReceiver)
                } catch (e: Exception) {
                    // 忽略
                }
                bluetoothScanReceiver = null
            }
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [SPP蓝牙扫描] 扫描异常: ${e.message}", e)
        }
    }
    
    private fun stopBluetoothScan() {
        try {
            // 取消扫描
            if (bluetoothAdapter?.isDiscovering == true) {
                bluetoothAdapter?.cancelDiscovery()
                android.util.Log.d("MainActivity", "🛑 [SPP蓝牙扫描] 已停止扫描")
            }
            
            // 注销广播接收器
            bluetoothScanReceiver?.let {
                try {
                    unregisterReceiver(it)
                    android.util.Log.d("MainActivity", "✅ [SPP蓝牙扫描] 广播接收器已注销")
                } catch (e: Exception) {
                    android.util.Log.w("MainActivity", "注销扫描接收器失败: ${e.message}")
                }
                bluetoothScanReceiver = null
            }
            
            // 清空已发现的设备列表
            discoveredDevices.clear()
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [SPP蓝牙扫描] 停止扫描异常: ${e.message}", e)
        }
    }
    
    private fun connectClassicBluetooth(address: String, result: MethodChannel.Result) {
        // 完全移植自Android工程 BluetoothService.java 的经典蓝牙连接逻辑
        CoroutineScope(Dispatchers.IO).launch {
            var socket: BluetoothSocket? = null
            var lastException: Exception? = null
            
            try {
                // 检查蓝牙适配器
                if (bluetoothAdapter == null) {
                    android.util.Log.e("MainActivity", "❌ [SPP蓝牙] 蓝牙适配器为null")
                    withContext(Dispatchers.Main) {
                        result.error("BLUETOOTH_NOT_AVAILABLE", "Bluetooth adapter unavailable", null)
                    }
                    return@launch
                }
                
                // 检查蓝牙是否启用
                if (!bluetoothAdapter!!.isEnabled) {
                    android.util.Log.e("MainActivity", "❌ [SPP蓝牙] Bluetooth is disabled")
                    withContext(Dispatchers.Main) {
                        result.error("BLUETOOTH_DISABLED", "Bluetooth is disabled", null)
                    }
                    return@launch
                }
                
                // 获取设备
                val device = try {
                    bluetoothAdapter!!.getRemoteDevice(address)
                } catch (e: IllegalArgumentException) {
                    android.util.Log.e("MainActivity", " [SPP蓝牙] Invalid device address: $address", e)
                    withContext(Dispatchers.Main) {
                        result.error("INVALID_ADDRESS", "Invalid device address: $address", null)
                    }
                    return@launch
                }
                
                if (device == null) {
                    android.util.Log.e("MainActivity", "❌ [SPP蓝牙] Device not found: $address")
                    withContext(Dispatchers.Main) {
                        result.error("DEVICE_NOT_FOUND", "Device not found: $address", null)
                    }
                    return@launch
                }
                
                // android.util.Log.d("MainActivity", "🔵 [SPP蓝牙] 开始连接设备: ${device.name} ($address)")
                
                // 检查设备配对状态，如果未配对则自动配对
                try {
                    val bondState = device.bondState
                    android.util.Log.d("MainActivity", "设备配对状态: " + when(bondState) {
                        BluetoothDevice.BOND_BONDED -> "已配对"
                        BluetoothDevice.BOND_BONDING -> "配对中"
                        else -> "未配对"
                    })
                    
                    if (bondState != BluetoothDevice.BOND_BONDED) {
                        android.util.Log.d("MainActivity", "🔗 [SPP蓝牙] 设备未配对，开始自动配对...")
                        
                        // 如果正在配对中，等待配对完成
                        if (bondState == BluetoothDevice.BOND_BONDING) {
                            android.util.Log.d("MainActivity", "⏳ [SPP蓝牙] 设备正在配对中，等待配对完成...")
                            val pairingSuccess = waitForPairing(device, 30000) // 30秒超时
                            if (!pairingSuccess) {
                                android.util.Log.e("MainActivity", "❌ [SPP蓝牙] 配对超时或失败")
                                withContext(Dispatchers.Main) {
                                    result.error("PAIRING_FAILED", "Device pairing timed out or failed", null)
                                }
                                return@launch
                            }
                        } else {
                            // 发起配对
                            val pairingSuccess = pairDevice(device, 30000) // 30秒超时
                            if (!pairingSuccess) {
                                android.util.Log.e("MainActivity", "❌ [SPP蓝牙] 配对失败")
                                withContext(Dispatchers.Main) {
                                    result.error("PAIRING_FAILED", "Device pairing failed", null)
                                }
                                return@launch
                            }
                        }
                        android.util.Log.d("MainActivity", "✅ [SPP蓝牙] 设备配对成功")
                    }
                } catch (e: Exception) {
                    android.util.Log.e("MainActivity", "❌ [SPP蓝牙] Pairing process error: ${e.message}", e)
                    withContext(Dispatchers.Main) {
                        result.error("PAIRING_FAILED", "Pairing process error: ${e.message}", null)
                    }
                    return@launch
                }
                
                // 取消扫描以提高连接速度
                try {
                    if (bluetoothAdapter?.isDiscovering == true) {
                        bluetoothAdapter?.cancelDiscovery()
                    }
                } catch (e: Exception) {
                    // 忽略
                }
                
                // 等待一小段时间确保扫描完全停止
                kotlinx.coroutines.delay(200)
                
                // RFCOMM UUID (SPP)
                val uuid = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
                
                // 方法1：尝试使用标准UUID连接
                try {
                    // android.util.Log.d("MainActivity", "尝试方法1: createRfcommSocketToServiceRecord")
                    socket = device.createRfcommSocketToServiceRecord(uuid)
                    socket?.connect()
                    // android.util.Log.d("MainActivity", "方法1成功: 标准UUID连接成功")
                } catch (e: Exception) {
                    android.util.Log.w("MainActivity", "方法1失败: ${e.message}")
                    lastException = e as? Exception ?: Exception(e.message)
                    socket?.close()
                    socket = null
                    
                    // 方法2：尝试使用不安全连接（某些设备需要）
                    try {
                        // android.util.Log.d("MainActivity", "🔵 [SPP蓝牙] 尝试方法2: createInsecureRfcommSocketToServiceRecord")
                        socket = device.createInsecureRfcommSocketToServiceRecord(uuid)
                        socket?.connect()
                        // android.util.Log.d("MainActivity", " [SPP蓝牙] 方法2成功: 不安全连接成 )
                    } catch (e2: Exception) {
                        android.util.Log.w("MainActivity", "⚠️ [SPP蓝牙] 方法2失败: ${e2.message}", e2)
                        lastException = e2 as? Exception ?: Exception(e2.message)
                        try {
                            socket?.close()
                        } catch (closeEx: Exception) {
                            // 忽略关闭异常
                        }
                        socket = null
                        
                        // 方法3：尝试使用反射调用createRfcommSocket（某些设备需要）
                        try {
                            // android.util.Log.d("MainActivity", "🔵 [SPP蓝牙] 尝试方法3: 反射调用createRfcommSocket")
                            val method = device.javaClass.getMethod("createRfcommSocket", Int::class.javaPrimitiveType)
                            socket = method.invoke(device, 1) as? BluetoothSocket
                            socket?.connect()
                            // android.util.Log.d("MainActivity", " [SPP蓝牙] 方法3成功: 反射连接成功")
                        } catch (e3: Exception) {
                            android.util.Log.w("MainActivity", "⚠️ [SPP蓝牙] 方法3失败: ${e3.message}", e3)
                            lastException = e3 as? Exception ?: Exception(e3.message)
                            try {
                                socket?.close()
                            } catch (closeEx: Exception) {
                                // 忽略关闭异常
                            }
                            socket = null
                            
                            // 方法4：尝试使用反射调用createInsecureRfcommSocket
                            try {
                                // android.util.Log.d("MainActivity", "🔵 [SPP蓝牙] 尝试方法4: 反射调用createInsecureRfcommSocket")
                                val method = device.javaClass.getMethod("createInsecureRfcommSocket", Int::class.javaPrimitiveType)
                                socket = method.invoke(device, 1) as? BluetoothSocket
                                socket?.connect()
                                // android.util.Log.d("MainActivity", " [SPP蓝牙] 方法4成功: 反射不安全连接成 )
                            } catch (e4: Exception) {
                                android.util.Log.w("MainActivity", "⚠️ [SPP蓝牙] 方法4失败: ${e4.message}", e4)
                                lastException = e4 as? Exception ?: Exception(e4.message)
                                try {
                                    socket?.close()
                                } catch (closeEx: Exception) {
                                    // 忽略关闭异常
                                }
                                socket = null
                            }
                        }
                    }
                }
                
                // 如果所有方法都失败
                if (socket == null || !socket.isConnected) {
                    val errorMsg = "经典蓝牙Connection failed: 所有连接方法都失败" + 
                        (lastException?.message?.let { "，最后错误: $it" } ?: "")
                    android.util.Log.e("MainActivity", "❌ [SPP蓝牙] $errorMsg")
                    if (lastException != null) {
                        android.util.Log.e("MainActivity", "❌ [SPP蓝牙] 最后异常堆栈", lastException)
                    }
                    withContext(Dispatchers.Main) {
                        result.error("CONNECTION_FAILED", errorMsg, null)
                    }
                    return@launch
                }
                
                // 连接成功
                bluetoothSocket = socket
                // android.util.Log.d("MainActivity", "✅ [SPP蓝牙] Socket连接成功: ${socket.isConnected}")
                
                // 验证socket状态
                if (!socket.isConnected) {
                    android.util.Log.e("MainActivity", "❌ [SPP蓝牙] Socket state invalid after connection: isConnected=false")
                    try {
                        socket.close()
                    } catch (closeError: Exception) {
                        android.util.Log.w(
                            "MainActivity",
                            "⚠️ [SPP蓝牙] 关闭异常Socket失败: ${closeError.message}",
                        )
                    }
                    withContext(Dispatchers.Main) {
                        result.error("CONNECTION_FAILED", "Socket state invalid after connection", null)
                    }
                    return@launch
                }
                
                // 通知连接成功（在主线程）
                withContext(Dispatchers.Main) {
                    classicBtChannel?.invokeMethod("onConnectionStateChanged", true)
                }
                
                // 启动数据读取
                startBluetoothRead(socket)
                
                // android.util.Log.d("MainActivity", " [SPP蓝牙] 连接流程完成，返回成 )
                withContext(Dispatchers.Main) {
                    result.success(true)
                }
            } catch (e: Exception) {
                android.util.Log.e("MainActivity", "经典蓝牙连接异常", e)
                withContext(Dispatchers.Main) {
                    result.error("CONNECTION_FAILED", e.message ?: "Unknown error", null)
                }
            }
        }
    }
    
    private fun startBluetoothRead(socket: BluetoothSocket) {
        btReadJob = CoroutineScope(Dispatchers.IO).launch {
            try {
                // android.util.Log.d("MainActivity", "🔵 [SPP蓝牙] 开始数据读取线程")
                val inputStream: InputStream = socket.inputStream
                val buffer = ByteArray(1024)
                var readCount = 0
                
                // 数据累积缓冲区，用于批量传递数据，减少主线程切换频率
                val accumulatedData = mutableListOf<Int>()
                var lastFlushTime = System.currentTimeMillis()
                val flushInterval = 1L // 1ms刷新一次，最小化延迟（参考工程无缓冲立即处理）
                val maxAccumulateSize = 256 // 最大累积256字节，快速传递（参考工程无缓冲）
                
                while (isActive && socket.isConnected) {
                    try {
                        val bytes = inputStream.read(buffer)
                        if (bytes > 0) {
                            readCount++
                            
                            // 前10次每次都记录，之后每10次记录一次
                            if (readCount <= 10 || readCount % 10 == 0) {
                                // android.util.Log.d("MainActivity", "📥 [SPP蓝牙] 第${readCount}次读取数据，长度=${bytes}字节")
                            }
                            
                            // 将数据添加到累积缓冲区
                            for (i in 0 until bytes) {
                                accumulatedData.add(buffer[i].toInt() and 0xFF)
                            }
                            
                            // 检查是否需要刷新数据
                            val currentTime = System.currentTimeMillis()
                            val shouldFlush = accumulatedData.size >= maxAccumulateSize || 
                                            (currentTime - lastFlushTime >= flushInterval && accumulatedData.isNotEmpty())
                            
                            if (shouldFlush) {
                                // 批量传递累积的数据，减少主线程切换频率
                                val dataToSend = accumulatedData.toList()
                                accumulatedData.clear()
                                lastFlushTime = currentTime
                                
                                // 在主线程通知数据接收（批量传递）
                                withContext(Dispatchers.Main) {
                                    classicBtChannel?.invokeMethod("onDataReceived", dataToSend)
                                }
                            }
                        } else if (bytes == -1) {
                            // 连接关闭前，发送剩余数据
                            if (accumulatedData.isNotEmpty()) {
                                val dataToSend = accumulatedData.toList()
                                accumulatedData.clear()
                                withContext(Dispatchers.Main) {
                                    classicBtChannel?.invokeMethod("onDataReceived", dataToSend)
                                }
                            }
                            android.util.Log.w("MainActivity", "⚠️ [SPP蓝牙] 读取 1，连接可能已关闭")
                            break
                        }
                    } catch (e: IOException) {
                        // 异常前，发送剩余数据
                        if (accumulatedData.isNotEmpty()) {
                            val dataToSend = accumulatedData.toList()
                            accumulatedData.clear()
                            try {
                                withContext(Dispatchers.Main) {
                                    classicBtChannel?.invokeMethod("onDataReceived", dataToSend)
                                }
                            } catch (e2: Exception) {
                                android.util.Log.e("MainActivity", "❌ [SPP蓝牙] 发送剩余数据失败", e2)
                            }
                        }
                        android.util.Log.e("MainActivity", " [SPP蓝牙] 读取数据IO异常", e)
                        throw e
                    }
                }
                
                // 循环结束后，发送剩余数据
                if (accumulatedData.isNotEmpty()) {
                    val dataToSend = accumulatedData.toList()
                    accumulatedData.clear()
                    try {
                        withContext(Dispatchers.Main) {
                            classicBtChannel?.invokeMethod("onDataReceived", dataToSend)
                        }
                    } catch (e: Exception) {
                        android.util.Log.e("MainActivity", "❌ [SPP蓝牙] 发送最终剩余数据失败", e)
                    }
                }
                // android.util.Log.d("MainActivity", "🔴 [SPP蓝牙] 数据读取循环结束, 总读取次 $readCount")
            } catch (e: Exception) {
                android.util.Log.e("MainActivity", " [SPP蓝牙] 数据读取异常", e)
                // 在主线程通知连接断开
                try {
                    withContext(Dispatchers.Main) {
                        classicBtChannel?.invokeMethod("onConnectionStateChanged", false)
                    }
                } catch (notifyError: Exception) {
                    android.util.Log.w(
                        "MainActivity",
                        "⚠️ [SPP蓝牙] 读取线程通知Flutter断开失败: ${notifyError.message}",
                    )
                }
            }
        }
    }
    
    // 配对设备
    private suspend fun pairDevice(device: BluetoothDevice, timeoutMs: Long): Boolean {
        return withContext(Dispatchers.IO) {
            try {
                val address = device.address
                pairingDeviceAddress = address
                
                // 检查当前配对状态
                if (device.bondState == BluetoothDevice.BOND_BONDED) {
                    android.util.Log.d("MainActivity", "✅ [SPP蓝牙配对] 设备已配对: $address")
                    return@withContext true
                }
                
                // 如果正在配对中，等待完成
                if (device.bondState == BluetoothDevice.BOND_BONDING) {
                    android.util.Log.d("MainActivity", "⏳ [SPP蓝牙配对] 设备正在配对中: $address")
                    return@withContext waitForPairing(device, timeoutMs)
                }
                
                // 注册配对状态广播接收器
                val filter = IntentFilter(BluetoothDevice.ACTION_BOND_STATE_CHANGED)
                val pairingResult = CompletableDeferred<Boolean>()
                
                bluetoothBondReceiver = object : BroadcastReceiver() {
                    override fun onReceive(context: Context?, intent: Intent?) {
                        val action = intent?.action
                        if (action == BluetoothDevice.ACTION_BOND_STATE_CHANGED) {
                            val device = intent.getParcelableExtra<BluetoothDevice>(BluetoothDevice.EXTRA_DEVICE)
                            if (device?.address == address) {
                                val bondState = intent.getIntExtra(BluetoothDevice.EXTRA_BOND_STATE, BluetoothDevice.BOND_NONE)
                                val previousBondState = intent.getIntExtra(BluetoothDevice.EXTRA_PREVIOUS_BOND_STATE, BluetoothDevice.BOND_NONE)
                                
                                android.util.Log.d("MainActivity", "📡 [SPP蓝牙配对] 配对状态变化: $address, 状态: $bondState, 之前: $previousBondState")
                                
                                when (bondState) {
                                    BluetoothDevice.BOND_BONDED -> {
                                        android.util.Log.d("MainActivity", "✅ [SPP蓝牙配对] 配对成功: $address")
                                        pairingResult.complete(true)
                                    }
                                    BluetoothDevice.BOND_NONE -> {
                                        if (previousBondState == BluetoothDevice.BOND_BONDING) {
                                            android.util.Log.e("MainActivity", "❌ [SPP蓝牙配对] 配对失败: $address")
                                            pairingResult.complete(false)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                
                try {
                    registerAppBroadcastReceiver(bluetoothBondReceiver!!, filter)
                    android.util.Log.d("MainActivity", "✅ [SPP蓝牙配对] 广播接收器已注册: $address")
                } catch (e: Exception) {
                    android.util.Log.e("MainActivity", "❌ [SPP蓝牙配对] 注册广播接收器失败: ${e.message}", e)
                    return@withContext false
                }
                
                // 发起配对
                try {
                    val method = device.javaClass.getMethod("createBond")
                    val success = method.invoke(device) as Boolean
                    android.util.Log.d("MainActivity", "🔗 [SPP蓝牙配对] 发起配对: $address, 结果: $success")
                    
                    if (!success) {
                        // 配对请求失败，注销接收器
                        try {
                            unregisterReceiver(bluetoothBondReceiver)
                        } catch (e: Exception) {
                            // 忽略
                        }
                        bluetoothBondReceiver = null
                        pairingDeviceAddress = null
                        return@withContext false
                    }
                } catch (e: Exception) {
                    android.util.Log.e("MainActivity", "❌ [SPP蓝牙配对] 调用createBond失败: ${e.message}", e)
                    // 注销接收器
                    try {
                        unregisterReceiver(bluetoothBondReceiver)
                    } catch (e2: Exception) {
                        // 忽略
                    }
                    bluetoothBondReceiver = null
                    pairingDeviceAddress = null
                    return@withContext false
                }
                
                // 等待配对完成（带超时）
                try {
                    val result = withTimeoutOrNull(timeoutMs) {
                        pairingResult.await()
                    }
                    
                    // 注销接收器
                    try {
                        unregisterReceiver(bluetoothBondReceiver)
                    } catch (e: Exception) {
                        android.util.Log.w("MainActivity", "注销配对接收器失败: ${e.message}")
                    }
                    bluetoothBondReceiver = null
                    pairingDeviceAddress = null
                    
                    return@withContext result ?: false
                } catch (e: Exception) {
                    android.util.Log.e("MainActivity", "❌ [SPP蓝牙配对] 等待配对结果异常: ${e.message}", e)
                    // 注销接收器
                    try {
                        unregisterReceiver(bluetoothBondReceiver)
                    } catch (e2: Exception) {
                        // 忽略
                    }
                    bluetoothBondReceiver = null
                    pairingDeviceAddress = null
                    return@withContext false
                }
            } catch (e: Exception) {
                android.util.Log.e("MainActivity", "❌ [SPP蓝牙配对] 配对异常: ${e.message}", e)
                // 清理
                try {
                    bluetoothBondReceiver?.let {
                        unregisterReceiver(it)
                    }
                } catch (e2: Exception) {
                    // 忽略
                }
                bluetoothBondReceiver = null
                pairingDeviceAddress = null
                return@withContext false
            }
        }
    }
    
    // 等待配对完成
    private suspend fun waitForPairing(device: BluetoothDevice, timeoutMs: Long): Boolean {
        return withContext(Dispatchers.IO) {
            try {
                val address = device.address
                
                // 如果已经配对，直接返回成功
                if (device.bondState == BluetoothDevice.BOND_BONDED) {
                    android.util.Log.d("MainActivity", "✅ [SPP蓝牙配对] 设备已配对: $address")
                    return@withContext true
                }
                
                // 注册配对状态广播接收器
                val filter = IntentFilter(BluetoothDevice.ACTION_BOND_STATE_CHANGED)
                val pairingResult = CompletableDeferred<Boolean>()
                
                bluetoothBondReceiver = object : BroadcastReceiver() {
                    override fun onReceive(context: Context?, intent: Intent?) {
                        val action = intent?.action
                        if (action == BluetoothDevice.ACTION_BOND_STATE_CHANGED) {
                            val device = intent.getParcelableExtra<BluetoothDevice>(BluetoothDevice.EXTRA_DEVICE)
                            if (device?.address == address) {
                                val bondState = intent.getIntExtra(BluetoothDevice.EXTRA_BOND_STATE, BluetoothDevice.BOND_NONE)
                                val previousBondState = intent.getIntExtra(BluetoothDevice.EXTRA_PREVIOUS_BOND_STATE, BluetoothDevice.BOND_NONE)
                                
                                android.util.Log.d("MainActivity", "📡 [SPP蓝牙配对] 配对状态变化: $address, 状态: $bondState, 之前: $previousBondState")
                                
                                when (bondState) {
                                    BluetoothDevice.BOND_BONDED -> {
                                        android.util.Log.d("MainActivity", "✅ [SPP蓝牙配对] 配对成功: $address")
                                        pairingResult.complete(true)
                                    }
                                    BluetoothDevice.BOND_NONE -> {
                                        if (previousBondState == BluetoothDevice.BOND_BONDING) {
                                            android.util.Log.e("MainActivity", "❌ [SPP蓝牙配对] 配对失败: $address")
                                            pairingResult.complete(false)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                
                try {
                    registerAppBroadcastReceiver(bluetoothBondReceiver!!, filter)
                    android.util.Log.d("MainActivity", "✅ [SPP蓝牙配对] 广播接收器已注册（等待配对）: $address")
                } catch (e: Exception) {
                    android.util.Log.e("MainActivity", "❌ [SPP蓝牙配对] 注册广播接收器失败: ${e.message}", e)
                    return@withContext false
                }
                
                // 等待配对完成（带超时）
                try {
                    val result = withTimeoutOrNull(timeoutMs) {
                        pairingResult.await()
                    }
                    
                    // 注销接收器
                    try {
                        unregisterReceiver(bluetoothBondReceiver)
                    } catch (e: Exception) {
                        android.util.Log.w("MainActivity", "注销配对接收器失败: ${e.message}")
                    }
                    bluetoothBondReceiver = null
                    
                    return@withContext result ?: false
                } catch (e: Exception) {
                    android.util.Log.e("MainActivity", "❌ [SPP蓝牙配对] 等待配对结果异常: ${e.message}", e)
                    // 注销接收器
                    try {
                        unregisterReceiver(bluetoothBondReceiver)
                    } catch (e2: Exception) {
                        // 忽略
                    }
                    bluetoothBondReceiver = null
                    return@withContext false
                }
            } catch (e: Exception) {
                android.util.Log.e("MainActivity", "❌ [SPP蓝牙配对] 等待配对异常: ${e.message}", e)
                // 清理
                try {
                    bluetoothBondReceiver?.let {
                        unregisterReceiver(it)
                    }
                } catch (e2: Exception) {
                    // 忽略
                }
                bluetoothBondReceiver = null
                return@withContext false
            }
        }
    }
    
    private fun disconnectClassicBluetooth() {
        try {
            btReadJob?.cancel()
        } catch (e: Exception) {
            android.util.Log.w("MainActivity", "⚠️ [SPP蓝牙] 取消读取任务失败: ${e.message}")
        } finally {
            btReadJob = null
        }

        val socketToClose = bluetoothSocket
        bluetoothSocket = null
        try {
            socketToClose?.close()
        } catch (e: Exception) {
            android.util.Log.w("MainActivity", "⚠️ [SPP蓝牙] 关闭Socket失败: ${e.message}")
        }

        CoroutineScope(Dispatchers.Main).launch {
            try {
                classicBtChannel?.invokeMethod("onConnectionStateChanged", false)
            } catch (e: Exception) {
                android.util.Log.w("MainActivity", "⚠️ [SPP蓝牙] 通知Flutter断开失败: ${e.message}")
            }
        }
    }
    
    /**
     * 解析更新包下载目录（原生侧创建）。
     *
     * 优先外部私有目录（/sdcard/Android/data/<pkg>/files/downloads），
     * 失败退回内部 cacheDir/update。两个都不行才返回 null。
     */
    private fun resolveUpdateDir(): File? {
        val candidates = mutableListOf<File>()
        try {
            getExternalFilesDir(null)?.let { candidates.add(File(it, "downloads")) }
        } catch (e: Exception) {
            android.util.Log.w("MainActivity", "getExternalFilesDir 失败: ${e.message}")
        }
        candidates.add(File(cacheDir, "update"))
        for (dir in candidates) {
            try {
                if (!dir.exists() && !dir.mkdirs()) continue
                if (!dir.canWrite()) continue
                return dir
            } catch (e: Exception) {
                android.util.Log.w("MainActivity", "更新目录不可用 ${dir.absolutePath}: ${e.message}")
            }
        }
        return null
    }

    /**
     * 安装下载到本地的 APK（Android 更新用）。
     *
     * 失败原因通过 result.error 回传，Flutter 侧会直接显示在更新弹窗里，
     * 避免用户只看到「下载或安装失败，请稍后重试」这种无法定位的提示。
     */
    private fun installDownloadedApk(path: String, result: MethodChannel.Result) {
        val src = File(path)
        if (!src.exists() || src.length() <= 0L) {
            result.error("APK_NOT_FOUND", "安装包不存在或为空：$path", null)
            return
        }

        // ① 文件头校验：下载被截断 / CDN 返回错误页时这里能立刻发现
        try {
            val magic = ByteArray(4)
            FileInputStream(src).use { it.read(magic) }
            val isZip = magic[0] == 'P'.code.toByte() && magic[1] == 'K'.code.toByte()
            if (!isZip) {
                result.error("APK_INVALID", "安装包不是有效的 APK（文件头错误），请重新下载", null)
                return
            }
        } catch (e: Exception) {
            result.error("APK_READ_FAILED", "读取安装包失败：${e.message}", null)
            return
        }

        // ② 「安装未知应用」权限：未开启时直接跳到本应用的授权页，并明确告知用户
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val canInstall = try {
                packageManager.canRequestPackageInstalls()
            } catch (e: Exception) {
                true // 判断失败就不拦，交给系统安装器兜底
            }
            if (!canInstall) {
                try {
                    startActivity(
                        Intent(
                            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                            Uri.parse("package:$packageName")
                        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    )
                } catch (_: Exception) {
                    // 个别 ROM 没有这个设置页，忽略即可
                }
                result.error(
                    "NEED_INSTALL_PERMISSION",
                    "请先允许「AGC 地面站」安装未知来源应用，再点一次「立即更新」",
                    null
                )
                return
            }
        }

        // ③ 拷到应用私有 cacheDir：Android/data 目录在部分机型上安装器读不到
        val stageDir = File(cacheDir, "update")
        try {
            if (!stageDir.exists()) stageDir.mkdirs()
            stageDir.listFiles()?.forEach { old ->
                if (old.isFile && old.absolutePath != File(stageDir, src.name).absolutePath) {
                    old.delete()
                }
            }
        } catch (_: Exception) {}
        val staged = File(stageDir, src.name)
        try {
            src.copyTo(staged, overwrite = true)
        } catch (e: Exception) {
            result.error("APK_STAGE_FAILED", "复制安装包失败：${e.message}", null)
            return
        }

        // ④ 自有 FileProvider 生成 content:// URI（manifests 里 authorities=${applicationId}.provider）
        val uri = try {
            FileProvider.getUriForFile(this, "$packageName.provider", staged)
        } catch (e: Exception) {
            result.error("APK_URI_FAILED", "生成安装链接失败：${e.message}", null)
            return
        }

        // ⑤ 拉起系统安装器；先把 URI 读权限显式授给所有能处理该 Intent 的包
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        try {
            val handlers = packageManager.queryIntentActivities(intent, PackageManager.MATCH_DEFAULT_ONLY)
            for (handler in handlers) {
                grantUriPermission(
                    handler.activityInfo.packageName,
                    uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION
                )
            }
        } catch (_: Exception) {
            // 包可见性查询失败不影响 startActivity
        }
        try {
            startActivity(intent)
            result.success(true)
        } catch (e: android.content.ActivityNotFoundException) {
            result.error("NO_INSTALLER", "系统里没有可用的安装器，请用文件管理器手动安装：$staged", null)
        } catch (e: Exception) {
            result.error("INSTALL_FAILED", "拉起安装器失败：${e.message}", null)
        }
    }

    private fun writeBluetoothData(data: ByteArray) {
        CoroutineScope(Dispatchers.IO).launch {
            try {
                val socket = bluetoothSocket
                if (socket == null || !socket.isConnected) {
                    android.util.Log.e("MainActivity", "❌ [SPP蓝牙] Socket未连接，无法发送数据")
                    return@launch
                }
                
                val outputStream = socket.outputStream
                if (outputStream == null) {
                    android.util.Log.e("MainActivity", "❌ [SPP蓝牙] OutputStream为null，无法发送数据")
                    return@launch
                }
                
                // android.util.Log.d("MainActivity", "📤 [SPP蓝牙] 准备发送数  ${data.size}字节")
                // android.util.Log.d("MainActivity", "📤 [SPP蓝牙] 数据(hex): ${data.joinToString(" ") { "%02X".format(it) }}")
                
                // 写入数据
                outputStream.write(data)
                // 刷新输出流，确保数据立即发送
                outputStream.flush()
                
                // android.util.Log.d("MainActivity", " [SPP蓝牙] 数据已发送并刷新: ${data.size}字节")
            } catch (e: IOException) {
                android.util.Log.e("MainActivity", " [SPP蓝牙] 发送数据IO异常: ${e.message}", e)
            } catch (e: Exception) {
                android.util.Log.e("MainActivity", "❌ [SPP蓝牙] 发送数据异常: ${e.message}", e)
            }
        }
    }
    
    /// 注册USB设备监听
    private fun isUsbNetworkAdapterDevice(device: UsbDevice): Boolean {
        val vid = device.vendorId
        return vid == 0x0bda || vid == 0x2357 || vid == 0x148f ||
                vid == 0x07aa || vid == 0x2001 || vid == 0x0fe6 ||
                vid == 0x0b95 || vid == 0x0df6 || vid == 0x04e8
    }

    private fun isUsbSerialMavlinkDevice(device: UsbDevice): Boolean {
        if (dfuHandler?.isDfuDevice(device) == true) return false
        if (isUsbNetworkAdapterDevice(device)) return false
        val manager = usbManager ?: return false
        val drivers = UsbSerialProber.getDefaultProber().findAllDrivers(manager)
        return drivers.any { it.device.deviceName == device.deviceName }
    }

    private fun notifyUsbSerialDeviceAttached(device: UsbDevice) {
        val sink = usbSerialEventsSink ?: return
        runOnUiThread {
            try {
                sink.success(
                    mapOf(
                        "event" to "onDeviceAttached",
                        "deviceName" to device.deviceName,
                        "vendorId" to device.vendorId,
                        "productId" to device.productId,
                    ),
                )
                android.util.Log.d(
                    "MainActivity",
                    "📡 [USB串口] 已通知 Flutter 设备插入: ${device.deviceName}",
                )
            } catch (e: Exception) {
                android.util.Log.w("MainActivity", "⚠️ [USB串口] EventChannel 通知失败: ${e.message}")
            }
        }
    }

    private fun requestUsbSerialAutoConnectPermission(device: UsbDevice) {
        val manager = usbManager ?: return
        if (manager.hasPermission(device)) {
            notifyUsbSerialDeviceAttached(device)
            return
        }
        try {
            val permissionIntent = createUsbPermissionPendingIntent(
                device.deviceName.hashCode() and 0xffff,
            )
            android.util.Log.d(
                "MainActivity",
                "📱 [USB串口] 自动连接：请求 USB 权限 ${device.deviceName}",
            )
            manager.requestPermission(device, permissionIntent)
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [USB串口] 自动连接权限请求失败: ${e.message}", e)
        }
    }

    private fun handleUsbSerialDeviceAttached(device: UsbDevice) {
        if (!isUsbSerialMavlinkDevice(device)) return
        android.util.Log.d(
            "MainActivity",
            "📱 [USB串口] 检测到飞控串口设备: ${device.deviceName}, VID=${device.vendorId}, PID=${device.productId}",
        )
        if (usbManager?.hasPermission(device) == true) {
            notifyUsbSerialDeviceAttached(device)
        } else {
            requestUsbSerialAutoConnectPermission(device)
        }
    }

    private fun registerUsbDeviceReceiver() {
        try {
            // 防重复注册：onCreate 与 onResume 都会调用本方法，冷启动时（onCreate→onResume
            // 之间无 onPause）若不先注销旧 receiver，会造成 receiver 泄漏与回调重复触发，
            // 在部分 ROM 上放大启动/恢复期的异常与卡顿。这里先注销上一个再重新创建注册。
            usbNetworkReceiver?.let { prev ->
                try {
                    unregisterReceiver(prev)
                    android.util.Log.d("MainActivity", "♻️ [USB] 已注销旧的 BroadcastReceiver，避免重复注册")
                } catch (e: IllegalArgumentException) {
                    // 之前未注册（或已注销），忽略即可
                }
            }
            usbNetworkReceiver = object : BroadcastReceiver() {
                override fun onReceive(context: Context, intent: Intent) {
                    try {
                        when (intent.action) {
                            UsbManager.ACTION_USB_DEVICE_ATTACHED -> {
                                @Suppress("DEPRECATION")
                                val device: UsbDevice? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                    intent.getParcelableExtra(UsbManager.EXTRA_DEVICE, UsbDevice::class.java)
                                } else {
                                    intent.getParcelableExtra(UsbManager.EXTRA_DEVICE)
                                }
                                device?.let {
                                    android.util.Log.d("MainActivity", "📱 [USB] BroadcastReceiver接收到USB设备: ${it.deviceName}, VID=${it.vendorId}, PID=${it.productId}")
                                    
                                    // 检查是否为DFU设备
                                    val isDfuDevice = dfuHandler?.isDfuDevice(it) == true
                                    if (isDfuDevice) {
                                        android.util.Log.d("MainActivity", "🔌 [DFU] BroadcastReceiver检测到DFU设备: ${it.deviceName}, productName=${it.productName}")
                                        // 检查是否已有权限
                                        if (usbManager?.hasPermission(it) == true) {
                                            android.util.Log.d("MainActivity", "✅ [DFU] 已有权限，通知Flutter刷新设备列表")
                                            // 通知Flutter层刷新DFU设备列表
                                            dfuChannel?.invokeMethod("onDfuDeviceAttached", mapOf(
                                                "deviceId" to it.deviceName,
                                                "deviceName" to (it.productName ?: "DFU Device"),
                                                "vendorId" to it.vendorId,
                                                "productId" to it.productId
                                            ))
                                        } else {
                                            // 取消之前的延迟请求（如果有）
                                            pendingDfuPermissionRequest?.cancel()
                                            
                                            // 延迟请求权限，等待设备可能从DFU模式切换到正常模式
                                            // 这样可以避免先请求DFU模式（H743）的权限，然后再请求正常模式的权限
                                            android.util.Log.d("MainActivity", "⚠️ [DFU] 检测到DFU设备，延迟${dfuPermissionDelay}ms后请求权限（等待设备可能切换到正常模式）")
                                            pendingDfuPermissionRequest = CoroutineScope(Dispatchers.Main).launch {
                                                delay(dfuPermissionDelay)
                                                
                                                // 延迟后再次检查设备状态
                                                val currentDeviceList = usbManager?.deviceList
                                                var foundNormalModeDevice = false
                                                
                                                // 检查是否有相同VID但非DFU模式的设备（正常模式）
                                                currentDeviceList?.forEach { (_, device) ->
                                                    if (device.vendorId == it.vendorId && 
                                                        device.productId != it.productId &&
                                                        dfuHandler?.isDfuDevice(device) != true) {
                                                        // 找到正常模式的设备，优先请求正常模式的权限
                                                        android.util.Log.d("MainActivity", "✅ [DFU] 延迟后发现设备已切换到正常模式: ${device.productName}, 请求正常模式权限")
                                                        if (!usbManager!!.hasPermission(device)) {
                                                            requestDfuPermission(device)
                                                        }
                                                        foundNormalModeDevice = true
                                                    }
                                                }
                                                
                                                // 如果没有找到正常模式的设备，或者正常模式设备已有权限，再请求DFU模式的权限
                                                if (!foundNormalModeDevice && !usbManager!!.hasPermission(it)) {
                                                    android.util.Log.d("MainActivity", "⚠️ [DFU] 延迟后设备仍在DFU模式，请求DFU模式权限")
                                                    requestDfuPermission(it)
                                                }
                                            }
                                        }
                                } else {
                                    val isFreshAttach = shouldPromptForUsbAttach(it, launchedFromIntent = false)
                                    if (!isFreshAttach) {
                                        return@let
                                    }
                                    if (isUvcUsbDevice(it)) {
                                        promptUvcUsbPermissionOnAttach(it)
                                    }
                                    handleUsbSerialDeviceAttached(it)
                                    android.util.Log.d("MainActivity", "📱 [USB网卡] USB设备插入: ${it.deviceName}, VID=${it.vendorId}, PID=${it.productId}")
                                    // 检查是否已有权限
                                    if (usbManager?.hasPermission(it) == true) {
                                            android.util.Log.d("MainActivity", "✅ [USB网卡] 已有权限，直接检查网卡")
                                            checkForUsbNetworkAdapter(it)
                                            
                                            // 权限已有，如果 WfbNgLink 已创建，检查是否需要启动或重新启动
                                            if (wfbNgLink != null && videoPlayer != null) {
                                                // 检查是否未启动，或者当前设备不匹配（设备被重新插入）
                                                val needsRestart = !isWfbNgLinkStarted || 
                                                                    currentUsbDevice == null || 
                                                                    currentUsbDevice?.deviceName != it.deviceName
                                                if (needsRestart) {
                                                    android.util.Log.d("MainActivity", "🔄 [WfbNgLink] 设备已有权限，尝试启动/重新启动 WfbNgLink (isStarted=$isWfbNgLinkStarted, currentDevice=${currentUsbDevice?.deviceName}, newDevice=${it.deviceName})")
                                                    // 如果已启动但设备不匹配，先停止
                                                    if (isWfbNgLinkStarted && currentUsbDevice != null && currentUsbDevice?.deviceName != it.deviceName) {
                                                        android.util.Log.d("MainActivity", "🔄 [WfbNgLink] 设备已更换，先停止旧的")
                                                        stopWfbNgLink()
                                                    }
                                                    // 读取带宽设置（默认20 MHz）
                                                    val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                                                    val bandWidth = getBandWidthFromPrefs(prefs)
                                                    // 使用当前信道和带宽启动（在后台线程执行）
                                                    CoroutineScope(Dispatchers.IO).launch {
                                                        try {
                                                            startWfbNgLink(currentWfbChannel, bandWidth)
                                                        } catch (e: Exception) {
                                                            android.util.Log.e("MainActivity", "❌ [USB网卡] 启动WfbNgLink失败: ${e.message}", e)
                                                        }
                                                    }
                                                }
                                            }
                                        } else {
                                            // 关键优化：设备插入时，如果视频开关已开启且已有可用设备，延迟请求新设备权限
                                            // 这样可以避免在用户打开视频开关时弹出额外的权限对话框
                                            val isVideoEnabled = isVideoDisplayEnabled()
                                            val isOpenIpc = isOpenIpcSource()
                                            val hasActiveDevice = activeWifiAdapters.isNotEmpty()
                                            
                                            // 检查是否已有其他设备有权限
                                            var hasOtherDeviceWithPermission = false
                                            if (usbManager != null) {
                                                val deviceList = usbManager!!.deviceList
                                                for (device in deviceList.values) {
                                                    val vid = device.vendorId
                                                    val isUsbNetworkDevice = vid == 0x0bda || vid == 0x2357 || vid == 0x148f || 
                                                                            vid == 0x07aa || vid == 0x2001 || vid == 0x0fe6 || 
                                                                            vid == 0x0b95 || vid == 0x0df6 || vid == 0x04e8
                                                    if (isUsbNetworkDevice && device.deviceName != it.deviceName) {
                                                        if (usbManager!!.hasPermission(device)) {
                                                            hasOtherDeviceWithPermission = true
                                                            break
                                                        }
                                                    }
                                                }
                                            }
                                            
                                            // 如果视频开关已开启且已有可用设备，延迟请求权限（避免在打开开关时弹窗）
                                            if (isVideoEnabled && isOpenIpc && (hasActiveDevice || hasOtherDeviceWithPermission)) {
                                                android.util.Log.d("MainActivity", "💡 [USB网卡] 视频开关已开启且已有可用设备，延迟请求新设备权限（避免弹窗）")
                                                // 延迟5秒后再请求权限，避免在用户打开视频开关时弹出对话框
                                                CoroutineScope(Dispatchers.Main).launch {
                                                    delay(5000) // 延迟5秒
                                                    // 再次检查是否仍然需要权限
                                                    if (usbManager?.hasPermission(it) != true) {
                                                        android.util.Log.d("MainActivity", "📱 [USB网卡] 延迟后请求新设备权限: ${it.deviceName}")
                                                        preRequestUsbPermissions()
                                                    }
                                                }
                                            } else {
                                                // 视频开关未开启或没有可用设备，正常请求权限
                                                android.util.Log.d("MainActivity", "⚠️ [USB网卡] 需要权限，调用 preRequestUsbPermissions() 统一处理（避免重复请求）")
                                                // 延迟一小段时间，确保设备完全插入
                                                CoroutineScope(Dispatchers.Main).launch {
                                                    delay(300) // 延迟300ms，等待设备完全插入
                                                    // 调用预申请权限函数，统一管理权限请求
                                                    preRequestUsbPermissions()
                                                    
                                                    // 如果权限已授予，刷新适配器列表
                                                    if (usbManager?.hasPermission(it) == true) {
                                                        android.util.Log.d("MainActivity", "✅ [USB网卡] 权限已授予，刷新适配器列表")
                                                        // 读取设置
                                                        val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                                                        val wifiChannel = try {
                                                            prefs.getInt("flutter.video_openipc_channel", 60)
                                                        } catch (e: ClassCastException) {
                                                            prefs.getLong("flutter.video_openipc_channel", 60L).toInt()
                                                        }
                                                        val bandWidth = getBandWidthFromPrefs(prefs)
                                                        // 刷新适配器列表
                                                        refreshWifiAdapters(wifiChannel, bandWidth)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                    dispatchUsbAttachUiHint(
                                        it,
                                        classifyUsbAttachCategory(it),
                                        launchedFromIntent = false,
                                    )
                                }
                            }
                            UsbManager.ACTION_USB_DEVICE_DETACHED -> {
                                @Suppress("DEPRECATION")
                                val device: UsbDevice? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                    intent.getParcelableExtra(UsbManager.EXTRA_DEVICE, UsbDevice::class.java)
                                } else {
                                    intent.getParcelableExtra(UsbManager.EXTRA_DEVICE)
                                }
                                device?.let {
                                    android.util.Log.d("MainActivity", "📱 [USB网卡] USB设备拔出: ${it.deviceName}")
                                    rememberUsbDeviceDetached(it)
                                    
                                    // 如果这是当前正在使用的设备，停止WfbNgLink（参考 PixelPilot refreshAdapters()）
                                    if (currentUsbDevice?.deviceName == it.deviceName && isWfbNgLinkStarted) {
                                        android.util.Log.d("MainActivity", "🛑 [USB网卡] 停止已拔出的设备: ${it.deviceName}")
                                        stopWfbNgLink()
                                    }
                                    
                                    // 从活动适配器列表中移除（参考 PixelPilot）
                                    activeWifiAdapters.remove(it.deviceName)
                                    
                                    // 通知Flutter
                                    usbNetworkChannel?.invokeMethod("onUsbNetworkDetached", mapOf(
                                        "deviceName" to it.deviceName,
                                        "vendorId" to it.vendorId,
                                        "productId" to it.productId
                                    ))
                                }
                            }
                            ACTION_USB_PERMISSION -> {
                                // 处理USB权限请求结果
                                android.util.Log.d("MainActivity", "📱 [USB权限] 收到权限请求结果广播")
                                // 重置权限请求进行中标志
                                isPermissionRequestInProgress = false
                                android.util.Log.d("MainActivity", "✅ [USB权限] 已重置 isPermissionRequestInProgress = false")
                                
                                // 关键优化：如果还有待请求权限的设备，继续请求下一个
                                // 这样可以依次请求所有设备的权限，而不是只请求第一个
                                if (pendingPermissionDevices.isNotEmpty()) {
                                    android.util.Log.d("MainActivity", "🔄 [USB权限] 还有 ${pendingPermissionDevices.size} 个设备待请求权限，继续请求下一个")
                                    // 延迟一小段时间，确保当前权限请求完全处理完成
                                    CoroutineScope(Dispatchers.Main).launch {
                                        delay(500)
                                        requestNextPendingPermission()
                                    }
                                }
                                
                                @Suppress("DEPRECATION")
                                val device: UsbDevice? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                    intent.getParcelableExtra(UsbManager.EXTRA_DEVICE, UsbDevice::class.java)
                                } else {
                                    intent.getParcelableExtra(UsbManager.EXTRA_DEVICE)
                                }
                                val permissionGranted = intent.getBooleanExtra(UsbManager.EXTRA_PERMISSION_GRANTED, false)
                                android.util.Log.d("MainActivity", "📱 [USB权限] 权限授予结果: $permissionGranted, 设备: ${device?.deviceName}")
                                val pendingSerial = pendingUsbSerialConnect
                                val pendingSerialMatches = pendingSerial != null &&
                                        device != null &&
                                        pendingSerial.usbDeviceName == device.deviceName
                                if (pendingSerialMatches) {
                                    val serialResult = pendingUsbSerialResult
                                    val serialReq = pendingSerial
                                    pendingUsbSerialResult = null
                                    pendingUsbSerialConnect = null
                                    if (serialResult != null) {
                                        if (permissionGranted) {
                                            android.util.Log.d(
                                                "MainActivity",
                                                "✅ [USB串口] 权限已授予，自动继续连接: ${serialReq.displayDeviceName} @ ${serialReq.baudrate}",
                                            )
                                            connectUsb(
                                                serialReq.displayDeviceName,
                                                serialReq.baudrate,
                                                serialResult,
                                            )
                                        } else {
                                            android.util.Log.w(
                                                "MainActivity",
                                                "⚠️ [USB串口] 用户拒绝权限，自动连接取消: ${serialReq.displayDeviceName}",
                                            )
                                            deliverResultErrorOnce(
                                                serialResult,
                                                "PERMISSION_DENIED",
                                                "USB permission denied by user",
                                                null,
                                            )
                                        }
                                    }
                                }

                                // UVC 权限改由 UvcUsbPermissionReceiver 处理，此处不再重复
                                
                                if (permissionGranted) {
                                    device?.let {
                                        if (isUsbSerialMavlinkDevice(it)) {
                                            notifyUsbSerialDeviceAttached(it)
                                        }
                                        // 检查是否为DFU设备
                                        val isDfuDevice = dfuHandler?.isDfuDevice(it) == true
                                        if (isDfuDevice) {
                                            android.util.Log.d("MainActivity", "✅ [DFU] USB权限已授予: ${it.deviceName}")
                                            // 通知Flutter层刷新DFU设备列表（权限授予后可以获取序列号）
                                            dfuChannel?.invokeMethod("onDfuDeviceAttached", mapOf(
                                                "deviceId" to it.deviceName,
                                                "deviceName" to (it.productName ?: "DFU Device"),
                                                "vendorId" to it.vendorId,
                                                "productId" to it.productId
                                            ))
                                            // 权限授予后，如果Flutter层正在等待连接，可以自动连接
                                            // 但这里不自动连接，让Flutter层在收到onDfuDeviceAttached后重试连接
                                        } else {
                                            android.util.Log.d("MainActivity", "✅ [USB网卡] USB权限已授予: ${it.deviceName}")
                                            checkForUsbNetworkAdapter(it)
                                            
                                            // 关键：权限授予后，重新刷新设备列表，确保设备被添加到 activeWifiAdapters
                                            // 因为之前权限请求时 refreshWifiAdapters 被跳过了
                                            android.util.Log.d("MainActivity", "🔄 [USB网卡] 权限已授予，重新刷新设备列表")
                                            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                                            val wifiChannel = try {
                                                prefs.getInt("flutter.video_openipc_channel", 60)
                                            } catch (e: ClassCastException) {
                                                prefs.getLong("flutter.video_openipc_channel", 60L).toInt()
                                            }
                                            val bandWidth = getBandWidthFromPrefs(prefs)
                                            
                                            // 新逻辑：权限授予后不再自动初始化 IPC 资源
                                            // 所有 IPC 资源必须通过用户手动开启视频开关后，通过 MethodChannel 调用 initOpenIpcResources 来初始化
                                            android.util.Log.d("MainActivity", "✅ [USB网卡] 权限已授予，但不会自动初始化 IPC 资源（等待用户手动开启视频开关）")
                                        }
                                    }
                                } else {
                                    val deniedDevice = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                        intent.getParcelableExtra(UsbManager.EXTRA_DEVICE, UsbDevice::class.java)
                                    } else {
                                        @Suppress("DEPRECATION")
                                        intent.getParcelableExtra(UsbManager.EXTRA_DEVICE)
                                    } ?: device
                                    
                                    // 检查是否为DFU设备
                                    val isDfuDevice = deniedDevice?.let { dfuHandler?.isDfuDevice(it) == true } ?: false
                                    if (isDfuDevice) {
                                        android.util.Log.w("MainActivity", "⚠️ [DFU] USB permission denied: ${deniedDevice?.deviceName}")
                                        } else {
                                        android.util.Log.w("MainActivity", "⚠️ [USB网卡] USB permission denied: ${deniedDevice?.deviceName}")
                                        // 通知Flutter端权限被拒绝
                                        deniedDevice?.let {
                                            usbNetworkChannel?.invokeMethod("onUsbPermissionDenied", mapOf(
                                                "deviceName" to it.deviceName,
                                                "vendorId" to it.vendorId,
                                                "productId" to it.productId
                                            ))
                                        }
                                    }
                                    // 重置权限请求进行中标志（权限被拒绝时也要重置）
                                    isPermissionRequestInProgress = false
                                }
                            }
                        }
                    } catch (e: Exception) {
                        android.util.Log.e("MainActivity", "BroadcastReceiver处理失败", e)
                    }
                }
            }
            
            val filter = IntentFilter().apply {
                addAction(UsbManager.ACTION_USB_DEVICE_ATTACHED)
                addAction(UsbManager.ACTION_USB_DEVICE_DETACHED)
                addAction(ACTION_USB_PERMISSION)
            }
            
            // Android 13+：USB 权限回调由系统 PendingIntent 触发，小米/华为等 ROM 需 RECEIVER_EXPORTED
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                try {
                    val receiverExportedField = Context::class.java.getField("RECEIVER_EXPORTED")
                    val flags = receiverExportedField.getInt(null)
                    registerReceiver(usbNetworkReceiver, filter, flags)
                    android.util.Log.d("MainActivity", "✅ [USB] BroadcastReceiver 已注册（RECEIVER_EXPORTED）")
                } catch (e: Exception) {
                    android.util.Log.w("MainActivity", "无法通过反射获取 RECEIVER_EXPORTED，尝试 RECEIVER_NOT_EXPORTED: ${e.message}")
                    try {
                        val receiverNotExportedField = Context::class.java.getField("RECEIVER_NOT_EXPORTED")
                        val flags = receiverNotExportedField.getInt(null)
                        registerReceiver(usbNetworkReceiver, filter, flags)
                    } catch (e2: Exception) {
                        android.util.Log.w("MainActivity", "使用反射注册失败，尝试不指定标志: ${e2.message}")
                        @Suppress("DEPRECATION")
                        registerReceiver(usbNetworkReceiver, filter)
                    }
                }
            } else {
                // Android 12 及以下不需要标志
                @Suppress("DEPRECATION")
                registerReceiver(usbNetworkReceiver, filter)
            }
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "注册USB设备监听器失败", e)
            // 不抛出异常，允许应用继续启动
        }
    }
    
    /// 请求USB设备权限
    /// 这会触发系统权限请求对话框
    private fun requestUsbPermission(device: UsbDevice, forceRequest: Boolean = false) {
        if (usbManager == null) {
            android.util.Log.e("MainActivity", "❌ [USB网卡] UsbManager 未初始化")
            return
        }
        
        // 检查是否已有权限（除非强制请求）
        if (!forceRequest && usbManager!!.hasPermission(device)) {
            android.util.Log.d("MainActivity", "✅ [USB网卡] 已有权限，无需请求: ${device.deviceName}, VID=0x${device.vendorId.toString(16)}, PID=0x${device.productId.toString(16)}")
            checkForUsbNetworkAdapter(device)
            return
        }
        
        // 关键：如果强制请求，即使已有权限也重新请求（确保权限是最新的）
        if (forceRequest) {
            val hasPermission = usbManager!!.hasPermission(device)
            if (hasPermission) {
                android.util.Log.d("MainActivity", "🔄 [USB网卡] 强制请求权限（即使已有权限也重新请求）: ${device.deviceName}, VID=0x${device.vendorId.toString(16)}, PID=0x${device.productId.toString(16)}")
            } else {
                android.util.Log.d("MainActivity", "📱 [USB网卡] 请求权限（设备无权限）: ${device.deviceName}, VID=0x${device.vendorId.toString(16)}, PID=0x${device.productId.toString(16)}")
            }
        }
        
        // 创建权限请求的PendingIntent
        val permissionIntent = createUsbPermissionPendingIntent(
            device.deviceName.hashCode() and 0xffff,
        )
        
        // 请求权限（这会触发系统权限对话框）
        // 注意：即使已有权限，调用 requestPermission 也会弹出权限对话框（Android 系统行为）
        // 注意：requestPermission() 返回 Unit，权限请求结果通过 BroadcastReceiver 异步返回
        android.util.Log.d("MainActivity", "📱 [USB网卡] 调用 usbManager.requestPermission()，系统权限对话框应该会弹出")
        usbManager!!.requestPermission(device, permissionIntent)
        android.util.Log.d("MainActivity", "📱 [USB网卡] requestPermission() 已调用，等待用户响应（结果将通过 BroadcastReceiver 返回）")
        
        // 关键修复：权限请求是异步的，标志已在调用前设置
        // 权限请求结果将通过 ACTION_USB_PERMISSION BroadcastReceiver 处理
        // 如果权限立即授予（已有权限），BroadcastReceiver 会立即收到通知并重置标志
        // 如果需要用户响应，标志保持为 true，直到用户响应后 BroadcastReceiver 重置
        android.util.Log.d("MainActivity", "💡 [USB网卡] isPermissionRequestInProgress = true，等待权限请求结果（通过 BroadcastReceiver）")
    }
    
    /// 预先申请所有 USB 设备权限（在应用启动时调用，避免打开视频开关时弹出权限对话框）
    /// 这样可以避免权限对话框导致的服务中断问题
    /// 优化：按设备优先级排序，依次请求所有设备的权限（避免只请求第一个可能不是要使用的设备）
    private fun preRequestUsbPermissions() {
        if (usbManager == null) {
            android.util.Log.d("MainActivity", "💡 [预申请权限] UsbManager 未初始化，跳过")
            return
        }
        
        // 如果正在请求权限，跳过（避免重复请求）
        if (isPermissionRequestInProgress) {
            android.util.Log.d("MainActivity", "💡 [预申请权限] 权限请求正在进行中，跳过")
            return
        }
        
        android.util.Log.d("MainActivity", "🔍 [预申请权限] 开始检查并预申请所有 USB 设备权限...")
        
        // 获取所有已连接的 USB 设备
        val deviceList = usbManager!!.deviceList
        if (deviceList.isEmpty()) {
            android.util.Log.d("MainActivity", "💡 [预申请权限] 未检测到 USB 设备")
            return
        }
        
        // 收集所有需要权限的 WiFi 网卡设备
        val devicesNeedingPermission = mutableListOf<Pair<String, UsbDevice>>()
        for ((deviceName, device) in deviceList) {
            // 只处理 WiFi 网卡设备（VID=0xbda）
            if (device.vendorId == 0x0bda.toUShort().toInt()) {
                val hasPermission = usbManager!!.hasPermission(device)
                if (!hasPermission) {
                    devicesNeedingPermission.add(Pair(deviceName, device))
                } else {
                    android.util.Log.d("MainActivity", "✅ [预申请权限] 设备已有权限: $deviceName, PID=0x${device.productId.toString(16)}")
                }
            }
        }
        
        if (devicesNeedingPermission.isEmpty()) {
            android.util.Log.d("MainActivity", "✅ [预申请权限] 所有设备权限已就绪，无需请求")
            return
        }
        
        // 按设备优先级排序（PID=0x881a 优先级最高，PID=0x8153 优先级较低）
        // 这样可以优先请求更可靠的设备权限
        val sortedDevices = devicesNeedingPermission.sortedByDescending { (_, device) ->
            when (device.productId) {
                0x881a.toUShort().toInt() -> 2.0f  // RTL8812AU，可靠性高
                0x8153.toUShort().toInt() -> 1.0f  // RTL8153，可靠性较低
                else -> 0.5f  // 其他设备
            }
        }
        
        android.util.Log.d("MainActivity", "📱 [预申请权限] 找到 ${sortedDevices.size} 个需要权限的设备，按优先级排序:")
        sortedDevices.forEachIndexed { index, (deviceName, device) ->
            val priority = when (device.productId) {
                0x881a.toUShort().toInt() -> "高 (PID=0x881a)"
                0x8153.toUShort().toInt() -> "中 (PID=0x8153)"
                else -> "低 (PID=0x${device.productId.toString(16)})"
            }
            android.util.Log.d("MainActivity", "  ${index + 1}. $deviceName, 优先级: $priority")
        }
        
        // 将需要权限的设备添加到队列（按优先级排序）
        pendingPermissionDevices.clear()
        pendingPermissionDevices.addAll(sortedDevices)
        
        // 请求第一个设备的权限（其他设备会在权限授予后通过 BroadcastReceiver 继续请求）
        requestNextPendingPermission()
    }
    
    /// 请求队列中下一个待处理设备的权限（用于依次请求所有设备的权限）
    private fun requestNextPendingPermission() {
        // 如果正在请求权限，跳过（等待当前请求完成）
        if (isPermissionRequestInProgress) {
            android.util.Log.d("MainActivity", "💡 [预申请权限] 权限请求正在进行中，等待完成后再请求下一个")
            return
        }
        
        // 如果队列为空，所有设备权限已请求完成
        if (pendingPermissionDevices.isEmpty()) {
            android.util.Log.d("MainActivity", "✅ [预申请权限] 所有设备权限已请求完成")
            return
        }
        
        // 获取队列中第一个设备
        val (deviceName, device) = pendingPermissionDevices.removeAt(0)
        
        // 检查是否在冷却期内
        val currentTime = System.currentTimeMillis()
        val isInCooldown = (currentTime - lastPermissionRequestTime) < PERMISSION_REQUEST_COOLDOWN_MS
        val isSameDevice = lastPermissionRequestDevice == deviceName
        
        if (!isInCooldown || !isSameDevice) {
            // 设置权限请求标志
            isPermissionRequestInProgress = true
            requestUsbPermission(device, forceRequest = false)
            
            // 记录请求时间和设备
            lastPermissionRequestTime = currentTime
            lastPermissionRequestDevice = deviceName
            
            android.util.Log.d("MainActivity", "✅ [预申请权限] 已请求设备权限（队列中还有 ${pendingPermissionDevices.size} 个）: $deviceName, PID=0x${device.productId.toString(16)}")
        } else {
            android.util.Log.d("MainActivity", "💡 [预申请权限] 跳过设备（冷却期内）: $deviceName，稍后重试")
            // 如果冷却期内，将设备重新添加到队列末尾，稍后重试
            pendingPermissionDevices.add(Pair(deviceName, device))
        }
    }
    
    /// 请求DFU设备USB权限
    private fun requestDfuPermission(device: UsbDevice) {
        if (usbManager == null) {
                android.util.Log.e("MainActivity", "❌ [DFU] UsbManager 未初始化")
            return
        }
        
        // 检查是否已有权限
        if (usbManager!!.hasPermission(device)) {
            android.util.Log.d("MainActivity", "✅ [DFU] 已有权限，无需请求")
            dfuChannel?.invokeMethod("onDfuDeviceAttached", mapOf(
                "deviceId" to device.deviceName,
                "deviceName" to (device.productName ?: "DFU Device"),
                "vendorId" to device.vendorId,
                "productId" to device.productId
            ))
            return
        }
        
        // 创建权限请求的PendingIntent
        val permissionIntent = createUsbPermissionPendingIntent(
            device.deviceName.hashCode() and 0xffff,
        )
        
        // 请求权限（这会触发系统权限对话框）
        android.util.Log.d("MainActivity", "📱 [DFU] 请求USB权限: ${device.deviceName}")
        usbManager!!.requestPermission(device, permissionIntent)
    }
    
    /// 从 assets 读取 gs.key 并存储到 SharedPreferences（参考 FPVue 实现）
    private fun setDefaultGsKey() {
        try {
            // 检查是否已经存储过
            if (getGsKey().isNotEmpty()) {
                android.util.Log.d("MainActivity", "📁 [gs.key] 已从 SharedPreferences 加载")
                return
            }
            
            // 从 assets 读取
            try {
                android.util.Log.d("MainActivity", "📁 [gs.key] 从 assets 导入默认密钥...")
                val inputStream = assets.open("gs.key")
                val keyBytes = inputStream.readBytes()
                inputStream.close()
                
                // Base64 编码后存储到 SharedPreferences（参考 FPVue）
                val prefs = getSharedPreferences("general", Context.MODE_PRIVATE)
                val encodedKey = android.util.Base64.encodeToString(keyBytes, android.util.Base64.DEFAULT)
                prefs.edit().putString("gs.key", encodedKey).apply()
                
                android.util.Log.i("MainActivity", "✅ [gs.key] 已从 assets 导入并存储到 SharedPreferences")
            } catch (e: java.io.FileNotFoundException) {
                android.util.Log.d("MainActivity", "📁 [gs.key] assets 中未找到 gs.key 文件（可选）")
            } catch (e: Exception) {
                android.util.Log.e("MainActivity", "❌ [gs.key] 从 assets 导入失败: ${e.message}", e)
            }
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [gs.key] 导入过程出错: ${e.message}", e)
        }
    }
    
    /// 从 SharedPreferences 获取 gs.key 字节数组
    private fun getGsKey(): ByteArray {
        return try {
            val prefs = getSharedPreferences("general", Context.MODE_PRIVATE)
            val encodedKey = prefs.getString("gs.key", "")
            if (encodedKey != null && encodedKey.isNotEmpty()) {
                android.util.Base64.decode(encodedKey, android.util.Base64.DEFAULT)
            } else {
                ByteArray(0)
            }
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [gs.key] 从 SharedPreferences 读取失败: ${e.message}", e)
            ByteArray(0)
        }
    }
    
    /// 复制 gs.key 到目标路径（参考 FPVue 的 copyGSKey 实现）
    private fun copyGSKey() {
        try {
            val targetFile = java.io.File(filesDir, "gs.key")
            val keyBytes = getGsKey()
            if (keyBytes.isEmpty()) {
                android.util.Log.w("MainActivity", "⚠️ [gs.key] SharedPreferences 中没有密钥，跳过复制")
                return
            }
            
            android.util.Log.d("MainActivity", "📁 [gs.key] 复制到: ${targetFile.absolutePath}")
            val outputStream = java.io.FileOutputStream(targetFile)
            outputStream.write(keyBytes, 0, keyBytes.size)
            outputStream.close()
            android.util.Log.i("MainActivity", "✅ [gs.key] 已复制到: ${targetFile.absolutePath}")
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [gs.key] 复制过程出错: ${e.message}", e)
        }
    }
    
    /// 字节数组转十六进制字符串（参考原工程）
    private fun bytesToHex(bytes: ByteArray): String {
        val hexString = StringBuilder()
        for (b in bytes) {
            val hex = Integer.toHexString(0xFF and b.toInt())
            if (hex.length == 1) {
                hexString.append('0')
            }
            hexString.append(hex)
        }
        return hexString.toString()
    }
    
    /// 获取 USB WiFi 设备（用于 WfbNgLink）
    private fun getUsbWiFiDevice(): UsbDevice? {
        if (usbManager == null) {
            return null
        }
        
        val usbDevices = usbManager!!.deviceList
        for (device in usbDevices.values) {
            val vid = device.vendorId
            val pid = device.productId
            
            // 检查是否是已知 USB WiFi 网卡 VID（特别是 RTL8812AU/BU 等）
            val isUsbWiFiDevice = vid == 0x0bda || // Realtek (包括 RTL8812AU, RTL8812BU  
                                vid == 0x2357 || // TP-Link
                                vid == 0x148f || // Ralink
                                vid == 0x07aa || // Corega
                                vid == 0x2001 || // D-Link
                                vid == 0x0fe6 || // JCG
                                vid == 0x0b95 || // ASIX
                                vid == 0x0df6 || // Sitecom
                                vid == 0x04e8    // Samsung
            
            // 检查是否有权限
            if (isUsbWiFiDevice && usbManager!!.hasPermission(device)) {
                android.util.Log.d("MainActivity", "📡 [WfbNgLink] 找到 USB WiFi 设备: ${device.deviceName}, VID=0x${vid.toString(16)}, PID=0x${pid.toString(16)}")
                return device
            }
        }
        
        android.util.Log.w("MainActivity", "⚠️ [WfbNgLink] 未找到可用的 USB WiFi 设备")
        return null
    }
    
    /// 检查USB设备是否是网卡
    private fun checkForUsbNetworkAdapter(device: UsbDevice) {
        // 在后台线程检查网络接口
        CoroutineScope(Dispatchers.IO).launch {
            try {
                // 等待一小段时间，让系统识别USB设备
                delay(500)
                
                val vid = device.vendorId
                val pid = device.productId
                
                // 检查是否是已知 USB 网卡 VID
                val isKnownUsbNetwork = vid == 0x0bda || // Realtek
                                        vid == 0x2357 || // TP-Link
                                        vid == 0x148f || // Ralink
                                        vid == 0x07aa || // Corega
                                        vid == 0x2001 || // D-Link
                                        vid == 0x0fe6 || // JCG
                                        vid == 0x0b95 || // ASIX
                                        vid == 0x0df6 || // Sitecom
                                        vid == 0x04e8    // Samsung
                
                // 检查网络接口
                val networkInterfaces = NetworkInterface.getNetworkInterfaces()
                var foundEthernet = false
                var interfaceName: String? = null
                var interfaceIp: String? = null
                
                while (networkInterfaces.hasMoreElements()) {
                    val networkInterface = networkInterfaces.nextElement()
                    val name = networkInterface.name
                    
                    // 检查是否是USB以太网适配器（通常以eth或usb开头）
                    if (name.startsWith("eth") || name.startsWith("usb") || 
                        name.contains("rndis", ignoreCase = true) || 
                        name.contains("cdc", ignoreCase = true) ||
                        name.contains("rmnet", ignoreCase = true)) {
                        val addresses = networkInterface.inetAddresses
                        val ipList = mutableListOf<String>()
                        while (addresses.hasMoreElements()) {
                            val addr = addresses.nextElement()
                            if (addr is java.net.Inet4Address && !addr.isLoopbackAddress) {
                                ipList.add(addr.hostAddress ?: "")
                            }
                        }
                        val validIps = ipList.filter { !it.startsWith("169.254.") }
                        if (validIps.isNotEmpty() || isKnownUsbNetwork) {
                            foundEthernet = true
                            interfaceName = name
                            interfaceIp = validIps.firstOrNull()
                            android.util.Log.d("MainActivity", "📱 [USB网卡] 检测到USB网卡接口: $name${if (interfaceIp != null) ", IP=$interfaceIp" else " (无IP)"}")
                            break
                        }
                    }
                }
                
                // 对于 WFB-NG，即使没有网络接口，如果 VID 匹配已知 USB 网卡，也通知 Flutter
                if (foundEthernet || isKnownUsbNetwork) {
                    // 通知Flutter端USB网卡已插入
                    withContext(Dispatchers.Main) {
                        val interfaceStatus = if (interfaceName != null) {
                            "接口=$interfaceName"
                        } else {
                            "无网络接口（WFB-NG模式：直接通过USB接收数据包，无需网络接口）"
                        }
                        usbNetworkChannel?.invokeMethod("onUsbNetworkAttached", mapOf(
                            "deviceName" to device.deviceName,
                            "vendorId" to device.vendorId,
                            "productId" to device.productId,
                            "interfaceName" to (interfaceName ?: ""),
                            "ipAddress" to (interfaceIp ?: "")
                        ))
                        android.util.Log.d("MainActivity", "✅ [USB网卡] 已通知Flutter: $interfaceStatus")
                    }
                } else {
                    android.util.Log.d("MainActivity", "⚠️ [USB网卡] USB设备不是网卡或网卡未就绪: VID=0x${vid.toString(16)}, PID=0x${pid.toString(16)}")
                }
            } catch (e: Exception) {
                android.util.Log.e("MainActivity", "❌ [USB网卡] 检查网络接口失败", e)
            }
        }
    }
    
    /// 注册网络变化监听
    private fun registerNetworkCallback() {
        try {
            if (connectivityManager == null) {
                android.util.Log.w("MainActivity", "ConnectivityManager为null，跳过网络回调注册")
                return
            }
            
            networkCallback = object : ConnectivityManager.NetworkCallback() {
                override fun onAvailable(network: Network) {
                    super.onAvailable(network)
                    try {
                        val capabilities = connectivityManager?.getNetworkCapabilities(network)
                        val transport = capabilities?.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) == true
                        
                        if (transport) {
                            android.util.Log.d("MainActivity", "📱 [USB网卡] 检测到以太网网络可用")
                            // 检查是否是USB网卡
                            CoroutineScope(Dispatchers.IO).launch {
                                try {
                                    checkForUsbNetworkInterfaces()
                                } catch (e: Exception) {
                                    android.util.Log.e("MainActivity", "检查USB网络接口失败", e)
                                }
                            }
                        }
                    } catch (e: Exception) {
                        android.util.Log.e("MainActivity", "处理网络可用事件失败", e)
                    }
                }
                
                override fun onLost(network: Network) {
                    super.onLost(network)
                    android.util.Log.d("MainActivity", "📱 [USB网卡] 以太网网络断开")
                }
            }
            
            val request = NetworkRequest.Builder()
                .addTransportType(NetworkCapabilities.TRANSPORT_ETHERNET)
                .build()
            
            connectivityManager?.registerNetworkCallback(request, networkCallback!!)
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "注册网络回调失败", e)
            // 不抛出异常，允许应用继续启动
        }
    }
    
    /// 检查 USB 网卡状态（同步方法，供 Flutter 调用）
    private suspend fun checkUsbNetworkAdapterStatus(): Map<String, Any?> {
        try {
            android.util.Log.d("MainActivity", "📡 [USB网卡] 开始检查 USB 网卡状态...")
            
            // 先检查 USB 设备列表
            val usbDeviceList = mutableListOf<String>()
            if (usbManager != null) {
                val usbDevices = usbManager!!.deviceList
                android.util.Log.d("MainActivity", "📡 [USB网卡] 找到 ${usbDevices.size}  USB 设备")
                for (device in usbDevices.values) {
                    val deviceInfo = "${device.deviceName} (VID=${device.vendorId}, PID=${device.productId})"
                    usbDeviceList.add(deviceInfo)
                    android.util.Log.d("MainActivity", "   - $deviceInfo")
                }
            } else {
                android.util.Log.w("MainActivity", "⚠️ [USB网卡] UsbManager 未初始化")
            }
            
            // 先收集已知的 USB 网卡 VID 列表
            val knownUsbNetworkVids = mutableSetOf<Int>()
            val knownUsbNetworkDevices = mutableListOf<Pair<Int, Int>>() // VID, PID
            if (usbManager != null) {
                val usbDevices = usbManager!!.deviceList
                for (device in usbDevices.values) {
                    val deviceName = device.deviceName
                    val vid = device.vendorId
                    val pid = device.productId
                    
                    // 扩展 USB 网卡识别列表
                    // 常见 USB 网卡 VID: 
                    // 0x0bda (Realtek), 0x2357 (TP-Link), 0x148f (Ralink), 
                    // 0x07aa (Corega), 0x2001 (D-Link), 0x0fe6 (JCG), 
                    // 0x0b95 (ASIX), 0x0df6 (Sitecom), 0x04e8 (Samsung)
                    val isNetworkDevice = deviceName.contains("usb", ignoreCase = true) || 
                                         deviceName.contains("rndis", ignoreCase = true) ||
                                         deviceName.contains("ethernet", ignoreCase = true) ||
                                         vid == 0x0bda || // Realtek (包括 RTL8812AU, RTL8812BU  
                                         vid == 0x2357 || // TP-Link
                                         vid == 0x148f || // Ralink
                                         vid == 0x07aa || // Corega
                                         vid == 0x2001 || // D-Link
                                         vid == 0x0fe6 || // JCG
                                         vid == 0x0b95 || // ASIX
                                         vid == 0x0df6 || // Sitecom
                                         vid == 0x04e8    // Samsung
                    
                    if (isNetworkDevice) {
                        knownUsbNetworkVids.add(vid)
                        knownUsbNetworkDevices.add(Pair(vid, pid))
                        android.util.Log.d("MainActivity", "📡 [USB网卡] 发现USB网卡设备: $deviceName, VID=0x${vid.toString(16)} (${vid}), PID=0x${pid.toString(16)} (${pid})")
                    }
                }
            }
            
            // 检查网络接口
            val networkInterfaces = NetworkInterface.getNetworkInterfaces()
            val allInterfaces = mutableListOf<String>()
            var foundUsbNetwork = false
            var interfaceName: String? = null
            var interfaceIp: String? = null
            var hasPermission = false
            
            // 存储非标准接口（用于备选匹配）
            val candidateInterfaces = mutableListOf<Pair<String, String>>()
            
            android.util.Log.d("MainActivity", "📡 [USB网卡] 检查网络接口...")
            while (networkInterfaces.hasMoreElements()) {
                val networkInterface = networkInterfaces.nextElement()
                val name = networkInterface.name
                val addresses = networkInterface.inetAddresses
                val ipList = mutableListOf<String>()
                
                while (addresses.hasMoreElements()) {
                    val addr = addresses.nextElement()
                    if (addr is java.net.Inet4Address && !addr.isLoopbackAddress) {
                        ipList.add(addr.hostAddress ?: "")
                    }
                }
                
                val interfaceInfo = "$name: ${ipList.joinToString(", ")}"
                allInterfaces.add(interfaceInfo)
                android.util.Log.d("MainActivity", "   - $interfaceInfo")
                
                // 检查是否是 USB 以太网适配器（标准接口名称）
                // 扩展接口识别：支持 eth*, usb*, rndis*, cdc*, rmnet*, wlan1+ (第二 WiFi 接口通常 USB WiFi)
                val isUsbInterface = name.startsWith("eth") || 
                                    name.startsWith("usb") || 
                                    name.contains("rndis", ignoreCase = true) || 
                                    name.contains("cdc", ignoreCase = true) ||
                                    name.contains("rmnet", ignoreCase = true) ||
                                    (name.startsWith("wlan") && name != "wlan0") // wlan1, wlan2 等可能是 USB WiFi
                
                // 排除已知的非 USB 接口
                val isExcludedInterface = name == "wlan0" || 
                                         name == "lo" || 
                                         name == "dummy0" ||
                                         name.startsWith("p2p") ||
                                         name.startsWith("ap")
                
                if (isUsbInterface && !isExcludedInterface) {
                    // 排除链路本地地址 169.254.x.x
                    val validIps = ipList.filter { !it.startsWith("169.254.") }
                    if (validIps.isNotEmpty()) {
                        // 有有效 IP 地址
                        foundUsbNetwork = true
                        interfaceName = name
                        interfaceIp = validIps.first()
                        android.util.Log.d("MainActivity", "✅ [USB网卡] 检测到USB网卡接口: $name, IP=$interfaceIp")
                        break
                    } else if (knownUsbNetworkVids.isNotEmpty()) {
                        // 即使没有 IP 地址，如果找到了已知 USB 网卡 VID，也认为 USB 网卡接口
                        // 这种情况可能 USB 网卡刚插入，还没有配 IP
                        foundUsbNetwork = true
                        interfaceName = name
                        interfaceIp = null
                        android.util.Log.d("MainActivity", "✅ [USB网卡] 检测到USB网卡接口（无IP）: $name (等待IP配置)")
                        break
                    } else {
                        android.util.Log.d("MainActivity", "⚠️ [USB网卡] USB接口 $name 只有链路本地地址或未配置IP，等待配置...")
                    }
                } else if (!isUsbInterface && !isExcludedInterface && knownUsbNetworkVids.isNotEmpty()) {
                    // 如果标准接口未匹配，但找到了已知 USB 网卡 VID，检查非标准接口
                    // 排除移动数据接口和回环接口
                    val validIps = ipList.filter { !it.startsWith("169.254.") }
                    if (validIps.isNotEmpty()) {
                        // 收集可能的候选接口（如 rmnet_data1, rmnet_data2 等，这些可能是 USB 网卡）
                        candidateInterfaces.add(Pair(name, validIps.first()))
                        android.util.Log.d("MainActivity", "🔍 [USB网卡] 发现候选接口: $name, IP=${validIps.first()}")
                    } else if (ipList.isEmpty() || ipList.any { it.startsWith("169.254.") }) {
                        // 即使没有有效 IP，如果接口名称看起来像 USB 网卡，也加入候选
                        if (name.contains("rmnet") || name.contains("usb") || name.contains("eth")) {
                            candidateInterfaces.add(Pair(name, ""))
                            android.util.Log.d("MainActivity", "🔍 [USB网卡] 发现候选接口（无IP）: $name (等待IP配置)")
                        }
                    }
                }
            }
            
            // 如果标准接口未找到，但找到了已知 USB 网卡 VID 和候选接口，使用候选接口
            if (!foundUsbNetwork && knownUsbNetworkVids.isNotEmpty() && candidateInterfaces.isNotEmpty()) {
                // 优先选择有 IP 地址的接口
                val interfaceWithIp = candidateInterfaces.firstOrNull { it.second.isNotEmpty() }
                if (interfaceWithIp != null) {
                    foundUsbNetwork = true
                    interfaceName = interfaceWithIp.first
                    interfaceIp = interfaceWithIp.second
                    android.util.Log.d("MainActivity", "✅ [USB网卡] 通过VID匹配检测到USB网卡接口: $interfaceName, IP=$interfaceIp")
                } else {
                    // 如果没有 IP 的接口，选择第一个候选接口（可能是刚插入，还没配置 IP）
                    foundUsbNetwork = true
                    interfaceName = candidateInterfaces.first().first
                    interfaceIp = if (candidateInterfaces.first().second.isNotEmpty()) candidateInterfaces.first().second else null
                    android.util.Log.d("MainActivity", "✅ [USB网卡] 通过VID匹配检测到USB网卡接口（无IP）: $interfaceName (等待IP配置)")
                }
            }
            
            // 如果仍然没有找到，但找到了已知的 USB 网卡 VID
            // 对于 WFB-NG 接收，不需要网络接口，数据包直接通过 USB 设备接收
            if (!foundUsbNetwork && knownUsbNetworkVids.isNotEmpty()) {
                android.util.Log.w("MainActivity", "⚠️ [USB网卡] 找到USB网卡设备（VID=${knownUsbNetworkVids.joinToString()}），但未找到对应的网络接口")
                android.util.Log.w("MainActivity", "💡 [USB网卡] 对于 WFB-NG 接收，不需要网络接口，数据包直接通过 USB 设备接收")
                android.util.Log.w("MainActivity", "💡 [USB网卡] 允许继续，UDP Socket 将绑定到 0.0.0.0:5600")
                
                // 检查是否有权限，如果有权限但没接口，可能是驱动未加载或接口未创建
                // 对于 WFB-NG，即使没有网络接口也允许继续
                if (usbManager != null) {
                    val usbDevices = usbManager!!.deviceList
                    for (device in usbDevices.values) {
                        val vid = device.vendorId
                        if (knownUsbNetworkVids.contains(vid)) {
                            val deviceHasPermission = usbManager!!.hasPermission(device)
                            if (deviceHasPermission) {
                                android.util.Log.d("MainActivity", "✅ [USB网卡] USB设备已有权限，可用于 WFB-NG 接收")
                                // 即使没有接口，如果有权限，也允许继续（用户可能需要手动配置）
                                // 注意：这种情况下 UDP Socket 可能无法绑定，但至少可以尝试
                            } else {
                                android.util.Log.w("MainActivity", "⚠️ [USB网卡] USB设备需要权限: VID=0x${vid.toString(16)}")
                            }
                        }
                    }
                }
            }
            
            // 检查 USB 设备权限（无论是否找到网络接口，只要找到 USB 网卡设备就检查）
            if (usbManager != null && (foundUsbNetwork || knownUsbNetworkVids.isNotEmpty())) {
                // 获取所有 USB 设备
                val usbDevices = usbManager!!.deviceList
                android.util.Log.d("MainActivity", "📡 [USB网卡] 检查 USB 设备权限...")
                for (device in usbDevices.values) {
                    val deviceName = device.deviceName
                    val vid = device.vendorId
                    val pid = device.productId
                    
                    // 检查是否是网卡设备（使用与上面相同的识别逻辑）
                    val isNetworkDevice = deviceName.contains("usb", ignoreCase = true) || 
                                         deviceName.contains("rndis", ignoreCase = true) ||
                                         deviceName.contains("ethernet", ignoreCase = true) ||
                                         vid == 0x0bda || // Realtek
                                         vid == 0x2357 || // TP-Link
                                         vid == 0x148f || // Ralink
                                         vid == 0x07aa || // Corega
                                         vid == 0x2001 || // D-Link
                                         vid == 0x0fe6 || // JCG
                                         vid == 0x0b95 || // ASIX
                                         vid == 0x0df6 || // Sitecom
                                         vid == 0x04e8    // Samsung
                    
                    if (isNetworkDevice) {
                        val deviceHasPermission = usbManager!!.hasPermission(device)
                        android.util.Log.d("MainActivity", "📡 [USB网卡] USB设备: $deviceName, VID=0x${vid.toString(16)} (${vid}), PID=0x${pid.toString(16)} (${pid}), 权限=$deviceHasPermission")
                        if (deviceHasPermission) {
                            hasPermission = true
                            android.util.Log.d("MainActivity", "✅ [USB网卡] USB设备已有权限: $deviceName")
                            break
                        } else {
                            android.util.Log.w("MainActivity", "⚠️ [USB网卡] USB设备需要权限: $deviceName")
                        }
                    }
                }
            }
            
            if (!foundUsbNetwork) {
                android.util.Log.w("MainActivity", "⚠️ [USB网卡] 未找到 USB 网卡接口")
                android.util.Log.w("MainActivity", "📡 [USB网卡] 所有网络接口:")
                for (iface in allInterfaces) {
                    android.util.Log.w("MainActivity", "   - $iface")
                }
                if (usbDeviceList.isNotEmpty()) {
                    android.util.Log.w("MainActivity", "📡 [USB网卡] 找到 USB 设备但未找到对应的网络接口:")
                    for (device in usbDeviceList) {
                        android.util.Log.w("MainActivity", "   - $device")
                    }
                    android.util.Log.w("MainActivity", "💡 提示：USB 网卡可能需要时间初始化，请稍后重试")
                }
            }
            
            // 对于 WFB-NG，即使没有网络接口，如果找到 USB 网卡设备，也标记为可用
            val hasUsbNetworkDevice = knownUsbNetworkVids.isNotEmpty()
            // 如果找到 USB 网卡设备（通过 VID 识别），即使没有网络接口也可以用 WFB-NG
            val isUsableForWfbNg = foundUsbNetwork || hasUsbNetworkDevice
            
            val result = mapOf(
                "isConnected" to foundUsbNetwork,
                "hasUsbDevice" to hasUsbNetworkDevice, // 新增：是否有 USB 网卡设备
                "isUsableForWfbNg" to isUsableForWfbNg, // 新增：是否可用于 WFB-NG（即使没有网络接口）
                "hasPermission" to hasPermission,
                "interfaceName" to interfaceName,
                "interfaceIp" to interfaceIp,
                "allInterfaces" to allInterfaces,
                "usbDevices" to usbDeviceList
            )
            
            android.util.Log.d("MainActivity", "📡 [USB网卡] 检查结果: 已连接=$foundUsbNetwork, 有USB设备=$hasUsbNetworkDevice, 可用于WFB-NG=$isUsableForWfbNg, 有权限=$hasPermission, 接口=$interfaceName")
            
            return result
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [USB网卡] 检查状态失败", e)
            return mapOf(
                "isConnected" to false,
                "hasPermission" to false,
                "interfaceName" to null,
                "interfaceIp" to null,
                "error" to e.message
            )
        }
    }
    
    /// 请求 USB 网卡权限（同步方法，供 Flutter 调用）
    /// @param forceRequest 是否强制请求（即使已有权限也重新请求，用于测试）
    private suspend fun requestUsbNetworkPermission(forceRequest: Boolean = false): Boolean {
        return withContext(Dispatchers.Main) {
            try {
                if (usbManager == null) {
                    android.util.Log.e("MainActivity", "❌ [USB网卡] UsbManager 未初始化")
                    return@withContext false
                }
                
                if (forceRequest) {
                    android.util.Log.d("MainActivity", "🔄 [USB网卡] 强制请求权限模式（即使已有权限也重新请求）")
                }
                
                // 获取所有 USB 设备
                val usbDevices = usbManager!!.deviceList
                var foundDevice: UsbDevice? = null
                
                for (device in usbDevices.values) {
                    val deviceName = device.deviceName
                    val vid = device.vendorId
                    val pid = device.productId
                    
                    // 检查是否是网卡设备（使用与检测逻辑相同的识别标准）
                    val isNetworkDevice = deviceName.contains("usb", ignoreCase = true) || 
                                         deviceName.contains("rndis", ignoreCase = true) ||
                                         deviceName.contains("ethernet", ignoreCase = true) ||
                                         vid == 0x0bda || // Realtek
                                         vid == 0x2357 || // TP-Link
                                         vid == 0x148f || // Ralink
                                         vid == 0x07aa || // Corega
                                         vid == 0x2001 || // D-Link
                                         vid == 0x0fe6 || // JCG
                                         vid == 0x0b95 || // ASIX
                                         vid == 0x0df6 || // Sitecom
                                         vid == 0x04e8    // Samsung
                    
                    if (isNetworkDevice) {
                        val hasPermission = usbManager!!.hasPermission(device)
                        if (forceRequest || !hasPermission) {
                            foundDevice = device
                            if (forceRequest && hasPermission) {
                                android.util.Log.d("MainActivity", "📱 [USB网卡] 强制请求权限（设备已有权限）: $deviceName, VID=0x${vid.toString(16)} (${vid}), PID=0x${pid.toString(16)} (${pid})")
                            } else {
                                android.util.Log.d("MainActivity", "📱 [USB网卡] 找到需要权限的设备: $deviceName, VID=0x${vid.toString(16)} (${vid}), PID=0x${pid.toString(16)} (${pid})")
                            }
                            break
                        } else {
                            android.util.Log.d("MainActivity", "✅ [USB网卡] 设备已有权限: $deviceName")
                        }
                    }
                }
                
                if (foundDevice != null) {
                    // 请求权限（这会触发系统权限对话框）
                    android.util.Log.d("MainActivity", "📱 [USB网卡] 准备请求权限: ${foundDevice.deviceName}, VID=0x${foundDevice.vendorId.toString(16)}, PID=0x${foundDevice.productId.toString(16)}, 强制请求=$forceRequest")
                    requestUsbPermission(foundDevice, forceRequest)
                    // 等待权限结果（通过 BroadcastReceiver 处理）
                    // 这里返回 true，实际权限结果通过 BroadcastReceiver 处理
                    android.util.Log.d("MainActivity", "📱 [USB网卡] 已请求权限，等待用户响应（系统权限对话框应该已弹出）")
                    return@withContext true
                } else {
                    // 没有找到需要权限的设备，或者已有权限
                    android.util.Log.d("MainActivity", "✅ [USB网卡] 所有设备已有权限或未找到需要权限的设备")
                    return@withContext true
                }
            } catch (e: Exception) {
                android.util.Log.e("MainActivity", "❌ [USB网卡] 请求权限失败", e)
                return@withContext false
            }
        }
    }
    
    /// 检查USB网络接口
    private suspend fun checkForUsbNetworkInterfaces() {
        try {
            val networkInterfaces = NetworkInterface.getNetworkInterfaces()
            while (networkInterfaces.hasMoreElements()) {
                val networkInterface = networkInterfaces.nextElement()
                val name = networkInterface.name
                
                if (name.startsWith("eth") || name.startsWith("usb") || 
                    name.contains("rndis") || name.contains("cdc")) {
                    val addresses = networkInterface.inetAddresses
                    if (addresses.hasMoreElements()) {
                        val address = addresses.nextElement()
                        android.util.Log.d("MainActivity", "📱 [USB网卡] 检测到USB网卡: $name, IP=${address.hostAddress}")
                        
                        withContext(Dispatchers.Main) {
                            usbNetworkChannel?.invokeMethod("onUsbNetworkAttached", mapOf(
                                "deviceName" to name,
                                "vendorId" to 0,
                                "productId" to 0,
                                "interfaceName" to name,
                                "ipAddress" to (address.hostAddress ?: "")
                            ))
                        }
                    }
                }
            }
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [USB网卡] 检查网络接口失败", e)
        }
    }
    
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) {
            applyImmersiveSystemUi()
        }
    }

    /** 隐藏系统状态栏与导航栏（沉浸式）；页面切换/回前台后需重新调用。 */
    private fun applyImmersiveSystemUi() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            try {
                val controller = WindowInsetsControllerCompat(window, window.decorView)
                controller.hide(WindowInsetsCompat.Type.systemBars())
                controller.systemBarsBehavior =
                    WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                return
            } catch (e: Exception) {
                android.util.Log.w("MainActivity", "WindowInsetsControllerCompat失败，使用旧API: ${e.message}")
            }
        }
        @Suppress("DEPRECATION")
        window.decorView.systemUiVisibility = (
            View.SYSTEM_UI_FLAG_FULLSCREEN
            or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
            or View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
            or View.SYSTEM_UI_FLAG_LAYOUT_STABLE
            or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
            or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
        )
    }
    
    override fun onResume() {
        super.onResume()
        isActivityResumed = true
        applyImmersiveSystemUi()
        physicalJoystickPlugin?.onActivityResumed()
        // 修复：应用从后台恢复时，若 USB/经典蓝牙实际已断开，通知 Flutter 更新状态，避免界面仍显示“已连接”
        syncConnectionStateToFlutterOnResume()
        // 参考 PixelPilot VideoActivity.onResume() 实现
        // 1. 重新注册 BroadcastReceiver
        // 2. 刷新USB WiFi适配器列表
        // 3. 启动适配器
        // 4. 启动 VideoPlayer（如果 Surface 已创建）
        // 5. 启动 VPN 服务
        
        // 重新注册 BroadcastReceiver（参考 PixelPilot registerReceivers()）
        try {
            registerUsbDeviceReceiver()
            android.util.Log.d("MainActivity", "✅ [onResume] BroadcastReceiver 已重新注册")
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [onResume] 注册 BroadcastReceiver 失败: ${e.message}", e)
        }
        
        // USB 权限按需申请：仅在视频/网卡刷新等路径调用 preRequestUsbPermissions()，
        // onResume 冷启动不再批量预申请，避免与 Flutter 首帧争用主线程。
        
        // 注意：本块原先整体跑在 runOnUiThread，内部 refreshWifiAdapters / stopWfbNgLink
        // 含多处 Thread.sleep 与 native join，累计可达数秒，会直接卡死主线程 → ANR 闪退
        // （在小米/HyperOS 等 ROM 上尤为敏感）。改为主线程协程，仅把阻塞工作 withContext(IO)
        // 下沉到后台线程，Surface/VideoPlayer 等需主线程的操作仍在主线程执行。
        CoroutineScope(Dispatchers.Main).launch {
            try {
                // 检查视频开关状态和视频源类型
                val isVideoEnabled = isVideoDisplayEnabled()
                val isOpenIpc = isOpenIpcSource()
                
                if (!isVideoEnabled || !isOpenIpc) {
                    android.util.Log.d("MainActivity", "💡 [onResume] Video switch is disabled or source is not OpenIPC，停止所有资源（但不释放对象，避免频繁创建/销毁）")
                    // 只停止运行，不释放对象（避免频繁创建/销毁导致的 spdlog logger 冲突）
                    // 如果对象已创建，只停止运行；如果未创建，什么都不做
                    // stopWfbNgLink 内含线程 join，下沉到 IO 线程，避免阻塞主线程。
                    withContext(Dispatchers.IO) {
                        if (videoPlayer != null) {
                            try {
                                videoPlayer?.stopAndRemoveReceiverDecoder()
                                android.util.Log.d("MainActivity", "✅ [onResume] VideoPlayer 已停止（对象保留）")
                            } catch (e: Exception) {
                                android.util.Log.w("MainActivity", "⚠️ 停止 VideoPlayer 时出错: ${e.message}")
                            }
                        }
                        if (wfbNgLink != null && isWfbNgLinkStarted) {
                            try {
                                stopWfbNgLink()
                                android.util.Log.d("MainActivity", "✅ [onResume] WfbNgLink 已停止（对象保留）")
                            } catch (e: Exception) {
                                android.util.Log.w("MainActivity", "⚠️ 停止 WfbNgLink 时出错: ${e.message}")
                            }
                        }
                    }
                    return@launch
                }
                
                // 参考 PixelPilot onResume()：刷新适配器并启动
                val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                val wifiChannel = try {
                    prefs.getInt("flutter.video_openipc_channel", 60)
                } catch (e: ClassCastException) {
                    prefs.getLong("flutter.video_openipc_channel", 60L).toInt()
                }
                val bandWidth = getBandWidthFromPrefs(prefs)
                
                // 1. 刷新USB WiFi适配器列表（参考 PixelPilot wfbLinkManager.refreshAdapters()）
                // 含多处 Thread.sleep（累计数秒），必须在后台线程执行，避免 ANR。
                android.util.Log.d("MainActivity", "🔄 [onResume] 刷新USB WiFi适配器列表，信道=$wifiChannel，带宽=$bandWidth MHz")
                withContext(Dispatchers.IO) {
                    refreshWifiAdapters(wifiChannel, bandWidth)
                }
                
                // 2. 启动适配器（参考 PixelPilot wfbLinkManager.startAdapters()）
                // 注意：refreshWifiAdapters 已经会启动新设备，这里确保已启动的设备继续运行
                // 如果对象未创建，等待用户点击视频开关时通过 initOpenIpcResources 创建
                if (wfbNgLink == null) {
                    android.util.Log.d("MainActivity", "💡 [onResume] WfbNgLink 对象未创建，等待用户点击视频开关时初始化")
                } else if (!isWfbNgLinkStarted) {
                    android.util.Log.d("MainActivity", "🔄 [onResume] 启动WfbNgLink")
                    // 在后台线程执行，避免阻塞主线程
                    CoroutineScope(Dispatchers.IO).launch {
                        try {
                            startWfbNgLink(wifiChannel, bandWidth)
                        } catch (e: Exception) {
                            android.util.Log.e("MainActivity", "❌ [onResume] 启动WfbNgLink失败: ${e.message}", e)
                        }
                    }
                }
                
                // 3. 启动 VideoPlayer（参考 PixelPilot videoPlayer.start()）
                // 注意：如果 Surface 已创建，VideoPlayer 应该已经配置好
                if (videoPlayer != null && currentActiveViewId != null) {
                    val surface = surfaceRegistry[currentActiveViewId]
                    if (surface != null) {
                        try {
                            val codec = prefs.getString("flutter.video_openipc_codec", "h265") ?: "h265"
                            // 如果解码器未启动，启动它
                            // 使用统一的启动函数
                            tryStartVideoPlayer(surface, currentActiveViewId!!, "onResume")
                        } catch (e: Exception) {
                            android.util.Log.e("MainActivity", "❌ [onResume] 启动VideoPlayer失败: ${e.message}", e)
                        }
                    } else {
                        android.util.Log.d("MainActivity", "💡 [onResume] Surface未创建，等待 Surface 就绪")
                        // 关键修复：如果 Surface 未创建，主动检查并尝试恢复
                        // 原因：Presentation 可能被销毁（display metrics changed），导致 Surface 回调未触发
                        val sdkInt = android.os.Build.VERSION.SDK_INT
                        if (sdkInt < 33) {
                            android.util.Log.w("MainActivity", "⚠️ [onResume] Android < 33，Surface 可能因 Presentation 被销毁而未创建，延迟检查并尝试恢复")
                            CoroutineScope(Dispatchers.Main).launch {
                                var checkCount = 0
                                val maxChecks = 20 // 最多检查 20 次，每次 200ms，总共 4 秒
                                
                                while (checkCount < maxChecks && (currentActiveViewId == null || videoPlayer == null)) {
                                    kotlinx.coroutines.delay(200)
                                    checkCount++
                                    
                                    // 检查是否有 Surface 已创建
                                    if (currentActiveViewId != null && videoPlayer != null) {
                                        val surface = surfaceRegistry[currentActiveViewId]
                                        if (surface != null && surface.isValid) {
                                            android.util.Log.d("MainActivity", "✅ [onResume] Surface 已创建（延迟检查 ${checkCount * 200}ms），启动 VideoPlayer")
                                            tryStartVideoPlayer(surface, currentActiveViewId!!, "onResume-delayed")
                                            return@launch
                                        }
                                    }
                                    
                                    // 检查所有已注册的 Surface
                                    for ((viewId, registeredSurface) in surfaceRegistry) {
                                        if (registeredSurface.isValid && videoPlayer != null) {
                                            android.util.Log.d("MainActivity", "✅ [onResume] 发现有效的 Surface: viewId=$viewId，启动 VideoPlayer")
                                            currentActiveViewId = viewId
                                            tryStartVideoPlayer(registeredSurface, viewId, "onResume-delayed")
                                            return@launch
                                        }
                                    }
                                }
                                
                                if (currentActiveViewId == null) {
                                    android.util.Log.w("MainActivity", "⚠️ [onResume] 延迟检查 ${checkCount * 200}ms 后 Surface 仍未创建，可能 Presentation 被销毁")
                                }
                            }
                        }
                    }
                } else {
                    android.util.Log.d("MainActivity", "💡 [onResume] VideoPlayer或ViewId未创建，等待初始化")
                }
                
                // 4. 启动 VPN 服务（参考 PixelPilot startVpnService()）
                startVpnService()
                
                android.util.Log.d("MainActivity", "✅ [onResume] OpenIPC 资源刷新完成")
            } catch (e: Exception) {
                android.util.Log.e("MainActivity", "❌ [onResume] 处理失败: ${e.message}", e)
            }
        }
        
        // 注册 WfbLinkManager  BroadcastReceiver（如果已初始化）
        // TODO: IpcInitializer 类不存在，需要重写此部分
        /*
        ipcInitializer?.getWfbLinkManager()?.let { manager ->
            try {
                val filter = IntentFilter().apply {
                    addAction(UsbManager.ACTION_USB_DEVICE_ATTACHED)
                    addAction(UsbManager.ACTION_USB_DEVICE_DETACHED)
                    addAction(com.agc.groundcontrol.ipc.WfbLinkManager.ACTION_USB_PERMISSION)
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        // Android 13+ 需要指定标志
                        try {
                        val flagsField = Context::class.java.getField("RECEIVER_EXPORTED")
                        val flags = flagsField.get(null) as Int
                        registerReceiver(manager, filter, flags)
                    } catch (e: Exception) {
                        registerReceiver(manager, filter, 0x00000002)
                    }
                } else {
                    @Suppress("DEPRECATION")
                    registerReceiver(manager, filter)
                }
                android.util.Log.d("MainActivity", "✅ WfbLinkManager BroadcastReceiver 已注册")
            } catch (e: Exception) {
                android.util.Log.e("MainActivity", "❌ 注册 WfbLinkManager BroadcastReceiver 失败: ${e.message}", e)
            }
        }
        */
    }
    
    override fun onPause() {
        super.onPause()
        isActivityResumed = false
        // 参考 PixelPilot VideoActivity.onPause() 实现
        // 停止VideoPlayer和WfbNgLink
        
        // 关键修复：如果正在请求权限，不停止服务（权限对话框会导致 onPause）
        android.util.Log.d("MainActivity", "🔍 [onPause] 检查权限请求状态: isPermissionRequestInProgress=$isPermissionRequestInProgress")
        if (isPermissionRequestInProgress) {
            android.util.Log.d("MainActivity", "💡 [onPause] 权限请求正在进行中，跳过停止服务（避免权限对话框导致的服务中断）")
            return
        } else {
            android.util.Log.d("MainActivity", "⚠️ [onPause] 权限请求未进行中，将停止服务（isPermissionRequestInProgress=$isPermissionRequestInProgress）")
        }
        
        runOnUiThread {
            try {
                // 停止VideoPlayer（参考 PixelPilot videoPlayer.stop() 和 videoPlayer.stopAudio()）
                if (videoPlayer != null) {
                    android.util.Log.d("MainActivity", "🛑 [onPause] 停止VideoPlayer")
                    try {
                        val player = videoPlayer // 使用局部变量避免重复空检查
                        if (player != null) {
                            // 注意：我们不调用stopAndRemoveReceiverDecoder()，只调用stop()
                            // 因为stopAndRemoveReceiverDecoder()会移除Surface，导致解码器无法恢复
                            // 参考：Surface销毁时不调用stopAndRemoveReceiverDecoder()，让VideoPlayer保持运行状态
                            if (player.isRunning()) {
                                player.stop()
                                android.util.Log.d("MainActivity", "✅ [onPause] VideoPlayer已停止")
                            } else {
                                android.util.Log.d("MainActivity", "💡 [onPause] VideoPlayer未运行，跳过停止")
                            }
                        }
                    } catch (e: Exception) {
                        android.util.Log.e("MainActivity", "❌ [onPause] 停止VideoPlayer失败: ${e.message}", e)
                    }
                }
                
                // 停止WfbNgLink（参考 PixelPilot wfbLinkManager.stopAdapters()）
                android.util.Log.d("MainActivity", "🛑 [onPause] 停止WfbNgLink")
                stopWfbNgLink()
                
                // 停止 VPN 服务（参考 PixelPilot）
                android.util.Log.d("MainActivity", "🛑 [onPause] 停止VPN服务")
                val vpnIntent = Intent(this, WfbNgVpnService::class.java)
                vpnIntent.action = "STOP_SERVICE"
                startService(vpnIntent)
            } catch (e: Exception) {
                android.util.Log.e("MainActivity", "❌ [onPause] 停止失败: ${e.message}", e)
            }
        }
        
        // 注销 BroadcastReceiver（参考 PixelPilot unregisterReceivers()）
        // 关键修复：如果正在请求权限，不注销 BroadcastReceiver（权限对话框会导致 onPause）
        if (!isPermissionRequestInProgress) {
            try {
                usbNetworkReceiver?.let {
                    unregisterReceiver(it)
                    android.util.Log.d("MainActivity", "✅ [onPause] BroadcastReceiver 已注销")
                }
            } catch (e: Exception) {
                android.util.Log.e("MainActivity", "❌ [onPause] 注销 BroadcastReceiver 失败: ${e.message}", e)
            }
        } else {
            android.util.Log.d("MainActivity", "💡 [onPause] 权限请求正在进行中，跳过注销 BroadcastReceiver")
        }
    }
    
    override fun onDestroy() {
        // 清理蓝牙扫描和配对的BroadcastReceiver
        try {
            bluetoothScanReceiver?.let {
                unregisterReceiver(it)
                bluetoothScanReceiver = null
            }
        } catch (e: Exception) {
            android.util.Log.w("MainActivity", "清理蓝牙扫描接收器失败: ${e.message}")
        }
        
        try {
            bluetoothBondReceiver?.let {
                unregisterReceiver(it)
                bluetoothBondReceiver = null
            }
        } catch (e: Exception) {
            android.util.Log.w("MainActivity", "清理蓝牙配对接收器失败: ${e.message}")
        }
        
        // 停止蓝牙扫描
        stopBluetoothScan()
        // 清除实例引用
        instance = null

        // 先释放连接/USB，再 super.onDestroy()，避免 Activity 销毁后句柄残留。
        disconnectUsb()
        disconnectClassicBluetooth()

        // 停止所有 WiFi 适配器
        // TODO: IpcInitializer 类不存在，需要重写此部分
        // ipcInitializer?.getWfbLinkManager()?.stopAdapters()

        // 注销USB设备监听
        usbNetworkReceiver?.let {
            try {
                unregisterReceiver(it)
            } catch (e: Exception) {
                android.util.Log.e("MainActivity", "注销 USB 设备监听失败", e)
            }
        }

        // 注销网络回调
        networkCallback?.let {
            connectivityManager?.unregisterNetworkCallback(it)
        }

        // 应用退出时，停止视频流和 WfbNgLink
        try {
            if (videoPlayer != null) {
                videoPlayer?.stopAndRemoveReceiverDecoder()
                android.util.Log.d("MainActivity", "✅ [OpenIpc] VideoPlayer 已停止（应用退出）")
            }
            videoPlayer = null

            // 停止 WfbNgLink
            stopWfbNgLink()
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ 停止 VideoPlayer 失败: ${e.message}", e)
        }

        super.onDestroy()
    }
    
    // 注意：VideoPlayer 通过 setIVideoParamsChanged 设置回调，已在 onSurfaceReady 中配置
    
    /// Android 11 兼容性：刷新视频 Surface（统一处理 Surface 刷新逻辑）
    /// 此方法用于在 Surface 重建或尺寸变化时刷新视频窗口
    private fun refreshVideoSurface(surface: Surface, viewId: Int, width: Int = -1, height: Int = -1, source: String = "unknown") {
        val sdkInt = android.os.Build.VERSION.SDK_INT
        val isAndroid11 = sdkInt == android.os.Build.VERSION_CODES.R // API 30
        
        // 关键优化：如果尺寸完全相同，跳过刷新（避免解码器被频繁重置）
        if (width > 0 && height > 0) {
            val lastSize = lastSurfaceSizeMap[viewId]
            if (lastSize != null && lastSize.first == width && lastSize.second == height) {
                android.util.Log.d("MainActivity", "💡 [refreshVideoSurface] 尺寸完全相同（${width}x${height}），跳过刷新，避免解码器被重置: viewId=$viewId, source=$source")
                return
            }
        }
        
        android.util.Log.d("MainActivity", "🔄 [refreshVideoSurface] 开始刷新: viewId=$viewId, source=$source, Android11=$isAndroid11, size=${width}x${height}")
        
        // Android 11 特殊处理：检查 Surface 有效性
        if (isAndroid11) {
            if (!surface.isValid) {
                android.util.Log.w("MainActivity", "⚠️ [refreshVideoSurface] Android 11: Surface 无效，等待重新创建...")
                // Android 11: 使用重试机制等待 Surface 重新创建
                CoroutineScope(Dispatchers.Main).launch {
                    var retryCount = 0
                    val maxRetries = 15 // Android 11 需要更多重试次数
                    val retryDelay = 200L // 每 200ms 重试一次
                    
                    while (retryCount < maxRetries) {
                        kotlinx.coroutines.delay(retryDelay)
                        retryCount++
                        
                        val retrySurface = surfaceRegistry[viewId]
                        if (retrySurface != null && retrySurface.isValid) {
                            android.util.Log.d("MainActivity", "✅ [refreshVideoSurface] Android 11: Surface 已重新创建（重试 $retryCount 次），继续刷新")
                            refreshVideoSurface(retrySurface, viewId, width, height, "$source-retry")
                            return@launch
                        }
                    }
                    
                    android.util.Log.e("MainActivity", "❌ [refreshVideoSurface] Android 11: Surface 等待超时（已重试 $retryCount 次）")
                }
                return
            }
            
            // Android 11: 如果尺寸无效，等待尺寸就绪
            if (width <= 0 || height <= 0) {
                android.util.Log.w("MainActivity", "⚠️ [refreshVideoSurface] Android 11: Surface 尺寸无效 ($width x $height)，等待尺寸就绪...")
                // 尺寸会在 onSurfaceSizeChanged 回调中更新，这里只记录日志
                return
            }
        }
        
        // 检查 VideoPlayer 是否正在运行
        if (videoPlayer == null || !videoPlayer!!.isRunning()) {
            android.util.Log.d("MainActivity", "💡 [refreshVideoSurface] VideoPlayer 未运行，尝试启动...")
            tryStartVideoPlayer(surface, viewId, source)
            return
        }
        
        // VideoPlayer 正在运行，刷新 Surface
        try {
            android.util.Log.d("MainActivity", "🔄 [refreshVideoSurface] 刷新运行中的 VideoPlayer Surface...")
            
            // Android 11: 先停止解码器，然后重新设置 Surface
            if (isAndroid11) {
                videoPlayer?.stop() // 先停止当前解码器
                kotlinx.coroutines.CoroutineScope(Dispatchers.Main).launch {
                    kotlinx.coroutines.delay(50) // Android 11: 短暂延迟确保停止完成
                    
                    if (surface.isValid) {
                        videoPlayer?.addAndStartDecoderReceiver(surface)
                        val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                        val codec = prefs.getString("flutter.video_openipc_codec", "h265") ?: "h265"
                        videoPlayer?.start(codec)
                        android.util.Log.d("MainActivity", "✅ [refreshVideoSurface] Android 11: 解码器已刷新，Surface 尺寸: ${width}x${height}")
                    } else {
                        android.util.Log.w("MainActivity", "⚠️ [refreshVideoSurface] Android 11: Surface 在刷新期间失效")
                    }
                }
            } else {
                // Android 13+: 直接更新 Surface
                videoPlayer?.addAndStartDecoderReceiver(surface)
                android.util.Log.d("MainActivity", "✅ [refreshVideoSurface] 解码器已刷新，Surface 尺寸: ${width}x${height}")
            }
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [refreshVideoSurface] 刷新失败: ${e.message}", e)
        }
    }
    
    /// 统一的启动 VideoPlayer 函数（避免重复代码，确保时序同步）
    /// 此函数会检查所有前置条件，并在满足条件时启动 VideoPlayer
    private fun tryStartVideoPlayer(surface: Surface, viewId: Int, source: String = "unknown") {
        try {
            // 低版本 Android 兼容性检查
            val isLowVersionAndroid = android.os.Build.VERSION.SDK_INT < 33
            if (isLowVersionAndroid) {
                android.util.Log.w("MainActivity", "⚠️ [tryStartVideoPlayer] 低版本 Android (API ${android.os.Build.VERSION.SDK_INT} < 33)，可能存在 Impeller 渲染兼容性问题")
            }
            
            // 验证 Surface 有效性（关键：低版本 Android 上 Surface 可能被过早销毁）
            if (!surface.isValid) {
                android.util.Log.e("MainActivity", "❌ [tryStartVideoPlayer] Surface 无效: viewId=$viewId, source=$source")
                android.util.Log.e("MainActivity", "❌ [tryStartVideoPlayer] 这可能是低版本 Android 上的兼容性问题，Surface 可能被过早销毁")
                return
            }
            
            android.util.Log.d("MainActivity", "🔍 [tryStartVideoPlayer] 开始启动: viewId=$viewId, source=$source, currentActiveViewId=$currentActiveViewId, surface.isValid=${surface.isValid}")
            
            // 检查视频开关状态和视频源类型
            val isVideoEnabled = isVideoDisplayEnabled()
            val isOpenIpc = isOpenIpcSource()
            
            if (!isVideoEnabled || !isOpenIpc) {
                android.util.Log.d("MainActivity", "💡 [tryStartVideoPlayer] Video switch is disabled or source is not OpenIPC，跳过启动 (source=$source)")
                return
            }
            
            // 检查对象是否已创建
            if (wfbNgLink == null || videoPlayer == null) {
                android.util.Log.d("MainActivity", "💡 [tryStartVideoPlayer] 对象未创建，无法启动 (source=$source)")
                android.util.Log.d("MainActivity", "💡 [tryStartVideoPlayer] wfbNgLink=${wfbNgLink != null}, videoPlayer=${videoPlayer != null}")
                return
            }
            
            // 读取 OpenIPC 设置
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val codec = prefs.getString("flutter.video_openipc_codec", "h265") ?: "h265"
            
            // 如果 VideoPlayer 已在运行，说明是 Surface 重建（比如全屏切换或从最小化恢复）
            if (videoPlayer!!.isRunning()) {
                android.util.Log.d("MainActivity", "🔄 [tryStartVideoPlayer] VideoPlayer 已在运行，重新设置 Surface（Surface 重建，source=$source）")
                // 关键修复：只更新 Surface，不重启 UDP 接收器（避免丢失数据包）
                // 参考备份代码：当 VideoPlayer 已运行时，只需要更新 Surface，不需要重新启动
                videoPlayer?.addAndStartDecoderReceiver(surface)
                android.util.Log.d("MainActivity", "✅ [tryStartVideoPlayer] Surface 已更新，UDP 接收器保持运行")
                return
            }
            
            // 如果 WfbNgLink 已创建但未启动，记录日志但仍启动 VideoPlayer
            if (!isWfbNgLinkStarted) {
                android.util.Log.d("MainActivity", "💡 [tryStartVideoPlayer] WfbNgLink 对象已创建但未启动 (isWfbNgLinkStarted=false)，可能设备Startup failed，但仍启动 VideoPlayer 等待数据 (source=$source)")
            }
            
            // 关键修复：Android 11 兼容性 - 不等待设备初始化，直接启动 VideoPlayer
            // 原因：Surface 在等待期间可能被销毁（Presentation is being dismissed）
            // 数据已经在接收（从日志看 Aggregator 正在发送数据包），可以直接启动解码器
            val sdkInt = android.os.Build.VERSION.SDK_INT
            val shouldWaitForDeviceSwitch = if (sdkInt < 33) {
                // Android 11 及以下：不等待，直接启动（避免 Surface 在等待期间被销毁）
                android.util.Log.w("MainActivity", "⚠️ [tryStartVideoPlayer] Android < 33，跳过设备等待，直接启动 VideoPlayer（避免 Surface 失效）")
                false
            } else {
                // Android 13+：可以等待设备初始化
                synchronized(this@MainActivity) {
                    if (!isWfbNgLinkStarted || (source != "onSurfaceReady" && source != "initOpenIpcResources")) {
                        false
                    } else {
                        // 检查设备是否在最近 20 秒内切换（设备初始化需要约 8 秒，加上缓冲时间）
                        val timeSinceDeviceSwitch = System.currentTimeMillis() - lastDeviceSwitchTime
                        val wasRecentlySwitched = lastDeviceSwitchTime > 0 && timeSinceDeviceSwitch < 20000
                        
                        if (wasRecentlySwitched) {
                            android.util.Log.d("MainActivity", "⏳ [tryStartVideoPlayer] 检测到设备在 ${timeSinceDeviceSwitch}ms 前切换，异步等待确保新设备完成初始化...")
                            true
                        } else {
                            android.util.Log.d("MainActivity", "💡 [tryStartVideoPlayer] 未检测到设备切换，直接启动 VideoPlayer")
                            false
                        }
                    }
                }
            }
            
            if (shouldWaitForDeviceSwitch) {
                // 在后台协程中等待，然后在主线程启动 VideoPlayer
                // 优化：使用轮询检测，最多等待8秒（设备初始化通常需要5-6秒），如果设备提前就绪则立即启动
                kotlinx.coroutines.CoroutineScope(kotlinx.coroutines.Dispatchers.IO).launch {
                    var waitCount = 0
                    val maxWaitCount = 80 // 80 * 100ms = 8秒（从15秒减少到8秒）
                    var deviceReady = false
                    
                    while (waitCount < maxWaitCount && !deviceReady) {
                        kotlinx.coroutines.delay(100) // 每100ms检查一次
                        waitCount++
                        
                        // 检查设备是否已就绪（WfbNgLink正在运行且已初始化完成）
                        val link = wfbNgLink
                        if (link != null && link.isRunning()) {
                            // 设备已运行，检查是否已初始化完成（至少等待2秒，确保StartWithMonitorMode完成）
                            // 优化：从3秒减少到2秒，加快启动速度
                            if (waitCount >= 20) { // 2秒（从3秒减少）
                                deviceReady = true
                                android.util.Log.d("MainActivity", "✅ [tryStartVideoPlayer] 设备已就绪（${waitCount * 100}ms），提前启动 VideoPlayer")
                            } else {
                                android.util.Log.d("MainActivity", "⏳ [tryStartVideoPlayer] 设备运行中，等待初始化完成（${waitCount * 100}ms/2000ms）...")
                            }
                        }
                    }
                    
                    if (!deviceReady) {
                        android.util.Log.d("MainActivity", "✅ [tryStartVideoPlayer] 等待完成（${waitCount * 100}ms），设备应该已开始接收数据包，现在启动 VideoPlayer")
                    }
                    
                    runOnUiThread {
                        // 再次验证 Surface 有效性（可能在等待期间被销毁）
                        if (!surface.isValid) {
                            android.util.Log.e("MainActivity", "❌ [tryStartVideoPlayer] Surface 在等待期间已失效: viewId=$viewId, source=$source")
                            return@runOnUiThread
                        }
                        
                        // 启动 VideoPlayer
                        android.util.Log.d("MainActivity", "📹 [tryStartVideoPlayer] 启动 VideoPlayer (source=$source, viewId=$viewId)")
                        try {
                            // 关键修复：Android 11 兼容性 - 先设置 Surface，然后立即启动解码器
                            videoPlayer?.addAndStartDecoderReceiver(surface)
                            android.util.Log.d("MainActivity", "✅ [tryStartVideoPlayer] Surface 已设置到 VideoPlayer")
                            
                            // Android 11 及以下版本：立即启动，不延迟（避免 Surface 在延迟期间被销毁）
                            val sdkInt = android.os.Build.VERSION.SDK_INT
                            if (sdkInt < 33) {
                                // 关键修复：立即启动，不延迟
                                // 原因：延迟期间 Surface 可能被销毁（Presentation is being dismissed）
                                android.util.Log.d("MainActivity", "💡 [tryStartVideoPlayer] Android < 33，立即启动解码器（不延迟，避免 Surface 失效）")
                                try {
                                    if (surface.isValid) {
                                        videoPlayer?.start(codec)
                                        android.util.Log.d("MainActivity", "✅ [tryStartVideoPlayer] VideoPlayer已启动（立即启动，C++ 实现，端口 5600，编解码器=$codec, source=$source）")
                                        android.util.Log.i("MainActivity", "💡 [tryStartVideoPlayer] 等待 UDP 数据 ..")
                                    } else {
                                        android.util.Log.w("MainActivity", "⚠️ [tryStartVideoPlayer] Surface 已失效，等待 Surface 重新创建")
                                    }
                                } catch (e: Exception) {
                                    android.util.Log.e("MainActivity", "❌ [tryStartVideoPlayer] 立即Failed to start VideoPlayer: ${e.message}", e)
                                }
                            } else {
                                // Android 13+ 直接启动
                                videoPlayer?.start(codec)
                                android.util.Log.d("MainActivity", "✅ [tryStartVideoPlayer] VideoPlayer已启动（C++ 实现，端口 5600，编解码器=$codec, source=$source）")
                                android.util.Log.i("MainActivity", "💡 [tryStartVideoPlayer] 等待 UDP 数据 ..")
                            }
                        } catch (e: Exception) {
                            android.util.Log.e("MainActivity", "❌ [tryStartVideoPlayer] Failed to start VideoPlayer: ${e.message}", e)
                        }
                    }
                }
                return // 等待完成后再启动，所以这里先返回
            }
            
            // 启动 VideoPlayer（如果不需要等待）
            // 再次验证 Surface 有效性（可能在检查期间被销毁）
            if (!surface.isValid) {
                android.util.Log.e("MainActivity", "❌ [tryStartVideoPlayer] Surface 在检查期间已失效: viewId=$viewId, source=$source")
                return
            }
            
            android.util.Log.d("MainActivity", "📹 [tryStartVideoPlayer] 启动 VideoPlayer (source=$source, viewId=$viewId)")
            try {
                // 关键修复：Android 11 兼容性 - 先设置 Surface，然后立即启动解码器
                videoPlayer?.addAndStartDecoderReceiver(surface)
                android.util.Log.d("MainActivity", "✅ [tryStartVideoPlayer] Surface 已设置到 VideoPlayer")
                
                // Android 11 及以下版本：立即启动，不延迟（避免 Surface 在延迟期间被销毁）
                val sdkInt = android.os.Build.VERSION.SDK_INT
                if (sdkInt < 33) {
                    // 关键修复：立即启动，不延迟
                    // 原因：延迟期间 Surface 可能被销毁（Presentation is being dismissed）
                    android.util.Log.d("MainActivity", "💡 [tryStartVideoPlayer] Android < 33，立即启动解码器（不延迟，避免 Surface 失效）")
                    try {
                        if (surface.isValid) {
                            videoPlayer?.start(codec)
                            android.util.Log.d("MainActivity", "✅ [tryStartVideoPlayer] VideoPlayer已启动（立即启动，C++ 实现，端口 5600，编解码器=$codec, source=$source）")
                            android.util.Log.i("MainActivity", "💡 [tryStartVideoPlayer] 等待 UDP 数据 ..")
                        } else {
                            android.util.Log.w("MainActivity", "⚠️ [tryStartVideoPlayer] Surface 已失效，等待 Surface 重新创建")
                        }
                    } catch (e: Exception) {
                        android.util.Log.e("MainActivity", "❌ [tryStartVideoPlayer] 立即Failed to start VideoPlayer: ${e.message}", e)
                    }
                } else {
                    // Android 13+ 直接启动
                    videoPlayer?.start(codec)
                    android.util.Log.d("MainActivity", "✅ [tryStartVideoPlayer] VideoPlayer已启动（C++ 实现，端口 5600，编解码器=$codec, source=$source）")
                    android.util.Log.i("MainActivity", "💡 [tryStartVideoPlayer] 等待 UDP 数据 ..")
                }
            } catch (e: Exception) {
                android.util.Log.e("MainActivity", "❌ [tryStartVideoPlayer] Failed to start VideoPlayer: ${e.message}", e)
            }
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [tryStartVideoPlayer] Failed to start VideoPlayer (source=$source): ${e.message}", e)
        }
    }
    
    /// 启动 WfbNgLink（如果 USB 网卡已连接）
    /**
     * 初始化默认选项（参考 PixelPilot initDefaultOptions()）
     * 必须在 WfbNgLink 创建后调用
     */
    private fun initDefaultOptions() {
        if (wfbNgLink == null) {
            android.util.Log.w("MainActivity", "⚠️ [initDefaultOptions] WfbNgLink 未创建，跳过初始化")
            return
        }
        
        try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            
            // 自适应链路（如果方法存在）
            try {
                val adaptiveEnabled = prefs.getBoolean("flutter.adaptive_link_enabled", true)
                wfbNgLink?.nativeSetAdaptiveLinkEnabled(adaptiveEnabled)
                android.util.Log.d("MainActivity", "✅ [initDefaultOptions] 自适应链路: $adaptiveEnabled")
            } catch (e: NoSuchMethodError) {
                android.util.Log.w("MainActivity", "⚠️ [initDefaultOptions] nativeSetAdaptiveLinkEnabled 方法不存在，跳过")
            }
            
            // TX功率（如果方法存在）
            try {
                val adaptiveTxPower = prefs.getInt("flutter.adaptive_tx_power", 20)
                wfbNgLink?.nativeSetTxPower(adaptiveTxPower)
                android.util.Log.d("MainActivity", "✅ [initDefaultOptions] TX功率: $adaptiveTxPower")
            } catch (e: NoSuchMethodError) {
                android.util.Log.w("MainActivity", "⚠️ [initDefaultOptions] nativeSetTxPower 方法不存在，跳过")
            }
            
            // FEC（如果方法存在）
            try {
                val fecEnabled = prefs.getBoolean("flutter.custom_fec_enabled", true)
                wfbNgLink?.nativeSetUseFec(if (fecEnabled) 1 else 0)
                android.util.Log.d("MainActivity", "✅ [initDefaultOptions] FEC: $fecEnabled")
            } catch (e: NoSuchMethodError) {
                android.util.Log.w("MainActivity", "⚠️ [initDefaultOptions] nativeSetUseFec 方法不存在，跳过")
            }
            
            // LDPC（如果方法存在）
            try {
                val ldpcEnabled = prefs.getBoolean("flutter.custom_ldpc_enabled", true)
                wfbNgLink?.nativeSetUseLdpc(if (ldpcEnabled) 1 else 0)
                android.util.Log.d("MainActivity", "✅ [initDefaultOptions] LDPC: $ldpcEnabled")
            } catch (e: NoSuchMethodError) {
                android.util.Log.w("MainActivity", "⚠️ [initDefaultOptions] nativeSetUseLdpc 方法不存在，跳过")
            }
            
            // STBC（如果方法存在）
            try {
                val stbcEnabled = prefs.getBoolean("flutter.custom_stbc_enabled", true)
                wfbNgLink?.nativeSetUseStbc(if (stbcEnabled) 1 else 0)
                android.util.Log.d("MainActivity", "✅ [initDefaultOptions] STBC: $stbcEnabled")
            } catch (e: NoSuchMethodError) {
                android.util.Log.w("MainActivity", "⚠️ [initDefaultOptions] nativeSetUseStbc 方法不存在，跳过")
            }
            
            // FEC阈值（如果方法存在）
            try {
                setFecThresholdsFromPrefs()
            } catch (e: NoSuchMethodError) {
                android.util.Log.w("MainActivity", "⚠️ [initDefaultOptions] nativeSetFecThresholds 方法不存在，跳过")
            }
            
            android.util.Log.d("MainActivity", "✅ [initDefaultOptions] 默认选项初始化完成")
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [initDefaultOptions] Initialization failed: ${e.message}", e)
        }
    }
    
    /**
     * 从SharedPreferences读取FEC阈值并应用（参考 PixelPilot setFecThresholdsFromPrefs()）
     */
    private fun setFecThresholdsFromPrefs() {
        if (wfbNgLink == null) {
            return
        }
        
        try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val lostTo5 = prefs.getInt("flutter.fec_lost_to_5", 2)
            val recTo4 = prefs.getInt("flutter.fec_recovered_to_4", 30)
            val recTo3 = prefs.getInt("flutter.fec_recovered_to_3", 24)
            val recTo2 = prefs.getInt("flutter.fec_recovered_to_2", 14)
            val recTo1 = prefs.getInt("flutter.fec_recovered_to_1", 8)
            
            wfbNgLink?.nativeSetFecThresholds(lostTo5, recTo4, recTo3, recTo2, recTo1)
            android.util.Log.d("MainActivity", "✅ [setFecThresholdsFromPrefs] FEC阈值已设置: lostTo5=$lostTo5, recTo4=$recTo4, recTo3=$recTo3, recTo2=$recTo2, recTo1=$recTo1")
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [setFecThresholdsFromPrefs] 设置失败: ${e.message}", e)
        }
    }
    
    /**
     * 从SharedPreferences读取带宽设置
     * Flutter端保存的是字符串格式："20Mhz" 或 "40Mhz"
     * 需要解析出数字部分
     */
    private fun getBandWidthFromPrefs(prefs: android.content.SharedPreferences): Int {
        return try {
            // 先尝试读取字符串（Flutter保存的格式）
            val bandwidthStr = prefs.getString("flutter.video_openipc_bandwidth", "20Mhz") ?: "20Mhz"
            // 解析字符串，提取数字部分（"20Mhz" -> 20, "40Mhz" -> 40）
            val bandwidthValue = bandwidthStr.replace("Mhz", "", ignoreCase = true)
                .replace("MHz", "", ignoreCase = true)
                .trim()
                .toIntOrNull() ?: 20
            android.util.Log.d("MainActivity", "📊 [带宽] 从设置读取: $bandwidthStr -> $bandwidthValue MHz")
            bandwidthValue
        } catch (e: Exception) {
            // 如果解析失败，使用默认值20
            android.util.Log.w("MainActivity", "⚠️ [带宽] 解析失败，使用默认值20: ${e.message}")
            20
        }
    }
    
    /// 刷新USB WiFi适配器列表（参考 PixelPilot refreshAdapters()）
    /// 检测已连接的设备、停止已拔出的设备、启动新插入的设备
    private fun refreshWifiAdapters(wifiChannel: Int, bandWidth: Int = 20) {
        try {
            if (usbManager == null) {
                android.util.Log.w("MainActivity", "⚠️ [refreshWifiAdapters] UsbManager 未初始化")
                return
            }
            
            // 优化：如果正在请求权限，跳过本次刷新，避免重复请求
            if (isPermissionRequestInProgress) {
                android.util.Log.d("MainActivity", "💡 [refreshWifiAdapters] 权限请求正在进行中，跳过本次刷新")
                return
            }
            
            // 获取所有已连接的USB设备
            // 优化：使用LinkedHashMap保持插入顺序，优先处理第一个设备
            val attachedDevices = linkedMapOf<String, UsbDevice>()
            val usbDevices = usbManager!!.deviceList
            
            // 优化：只对第一个需要权限的设备请求权限，避免同时弹出多个权限对话框
            var firstDeviceNeedingPermission: UsbDevice? = null
            
            // 优化：优先处理已有权限的设备，减少等待时间
            val devicesWithPermission = mutableListOf<UsbDevice>()
            val devicesNeedingPermission = mutableListOf<UsbDevice>()
            
            for (device in usbDevices.values) {
                val vid = device.vendorId
                val pid = device.productId
                
                // 检查是否是 USB 网卡设备（RTL8812AU/BU 等）
                val isUsbNetworkDevice = vid == 0x0bda || // Realtek (RTL8812AU/BU)
                                        vid == 0x2357 || // TP-Link
                                        vid == 0x148f || // Ralink
                                        vid == 0x07aa || // Corega
                                        vid == 0x2001 || // D-Link
                                        vid == 0x0fe6 || // JCG
                                        vid == 0x0b95 || // ASIX
                                        vid == 0x0df6 || // Sitecom
                                        vid == 0x04e8    // Samsung
                
                if (isUsbNetworkDevice) {
                    // 检查权限
                    if (usbManager!!.hasPermission(device)) {
                        devicesWithPermission.add(device)
                        android.util.Log.d("MainActivity", "✅ [refreshWifiAdapters] 找到已连接的USB网卡: ${device.deviceName}, VID=0x${vid.toString(16)}, PID=0x${pid.toString(16)}")
                    } else {
                        devicesNeedingPermission.add(device)
                        android.util.Log.w("MainActivity", "⚠️ [refreshWifiAdapters] USB网卡需要权限: ${device.deviceName}")
                        // 优化：只记录第一个需要权限的设备，避免同时弹出多个权限对话框
                        if (firstDeviceNeedingPermission == null) {
                            firstDeviceNeedingPermission = device
                        } else {
                            android.util.Log.d("MainActivity", "💡 [refreshWifiAdapters] 跳过其他需要权限的设备，等待第一个设备权限授予: ${device.deviceName}")
                        }
                    }
                }
            }
            
            // 优化：优先添加已有权限的设备，并按以下优先级排序：
            // 1. 当前正在运行的设备（最高优先级）
            // 2. 可靠性分数高的设备
            val sortedDevices = devicesWithPermission.sortedByDescending { device: UsbDevice ->
                // 如果设备正在运行，给予最高优先级
                val isCurrentlyRunning = isWfbNgLinkStarted && 
                                        currentUsbDevice == device && 
                                        wfbNgLink?.isRunning() == true
                
                if (isCurrentlyRunning) {
                    // 正在运行的设备，给予最高优先级（分数 1000）
                    1000.0f
                } else {
                    // 其他设备，按可靠性分数排序
                    val info = deviceReliabilityMap[device.deviceName]
                    if (info != null) {
                        info.getReliabilityScore()
                    } else {
                        getInitialReliabilityScore(device)
                    }
                }
            }
            
            // 按优先级从高到低添加设备
            for (device in sortedDevices) {
                attachedDevices[device.deviceName] = device
                val isCurrentlyRunning = isWfbNgLinkStarted && 
                                        currentUsbDevice == device && 
                                        wfbNgLink?.isRunning() == true
                val score: Float = if (isCurrentlyRunning) {
                    1000.0f // 正在运行的设备
                } else {
                    deviceReliabilityMap[device.deviceName]?.getReliabilityScore() 
                        ?: getInitialReliabilityScore(device)
                }
                android.util.Log.d("MainActivity", "📊 [设备选择] 设备: ${device.deviceName}, PID=0x${device.productId.toString(16)}, 可靠性分数: ${String.format("%.2f", score)}${if (isCurrentlyRunning) " (正在运行)" else ""}")
            }
            // 然后添加需要权限的设备（等待权限授予后才会启动）
            for (device in devicesNeedingPermission) {
                // 注意：这些设备需要权限，暂时不添加到attachedDevices
                // 等权限授予后，会在下次refreshWifiAdapters调用时添加
            }
            
            // 只对第一个需要权限的设备请求权限
            // 优化：防止在短时间内重复请求同一设备的权限
            if (firstDeviceNeedingPermission != null) {
                val currentTime = System.currentTimeMillis()
                val deviceName = firstDeviceNeedingPermission.deviceName
                
                // 关键修复：统一使用 preRequestUsbPermissions() 来请求权限，而不是直接调用 requestUsbPermission()
                // 这样可以确保权限请求统一管理，避免重复请求和权限对话框冲突
                if (isPermissionRequestInProgress) {
                    android.util.Log.d("MainActivity", "💡 [refreshWifiAdapters] 权限请求正在进行中，跳过本次请求")
                } else {
                    android.util.Log.d("MainActivity", "📱 [refreshWifiAdapters] 检测到需要权限的设备，调用 preRequestUsbPermissions() 统一处理")
                    // 调用预申请权限函数，统一管理权限请求（会按优先级排序并依次请求）
                    preRequestUsbPermissions()
                }
            }
            
            // 停止已拔出的适配器（参考 PixelPilot refreshAdapters()）
            val iterator = activeWifiAdapters.iterator()
            while (iterator.hasNext()) {
                val entry = iterator.next()
                val deviceName = entry.key
                val device = entry.value
                
                if (attachedDevices.containsKey(deviceName)) {
                    continue  // 设备仍然连接
                }
                
                // 设备已拔出，停止它
                android.util.Log.d("MainActivity", "🛑 [refreshWifiAdapters] 停止已拔出的设备: $deviceName")
                if (deviceName == currentUsbDevice?.deviceName && isWfbNgLinkStarted) {
                    stopWfbNgLink()
                }
                iterator.remove()
            }
            
            // 启动新插入的适配器（参考 PixelPilot refreshAdapters()）
            // 关键：PixelPilot 在 refreshAdapters() 中检测到新设备时立即启动
            // 但只启动第一个设备，避免多个设备同时启动导致冲突
            for ((deviceName, device) in attachedDevices) {
                if (activeWifiAdapters.containsKey(deviceName)) {
                    continue  // 设备已在活动列表中
                }
                
                // 新设备，添加到活动列表
                activeWifiAdapters[deviceName] = device
                android.util.Log.d("MainActivity", "✅ [refreshWifiAdapters] 新设备已添加到活动列表: $deviceName")
                
                // 关键：如果设备已经在运行，不要重复启动
                // 检查当前运行的设备是否匹配
                val linkToStart = wfbNgLink // 使用局部变量避免智能转换问题
                if (linkToStart != null && usbManager!!.hasPermission(device)) {
                    // 检查是否已有设备在运行且匹配
                    val isRunning = linkToStart.isRunning()
                    val isCurrentDeviceMatching = isWfbNgLinkStarted && 
                                                  currentUsbDevice == device && 
                                                  currentWfbChannel == wifiChannel
                    
                    if (isRunning && isCurrentDeviceMatching) {
                        android.util.Log.d("MainActivity", "💡 [refreshWifiAdapters] 设备已在运行且匹配，跳过启动: $deviceName")
                        // 只启动第一个设备，如果当前设备匹配，直接返回
                        break
                    }
                    
                    // 关键修复：如果当前设备正在运行且正常，不应该切换到新设备
                    // 只有在当前设备停止或异常时，才切换到新设备
                    if (isRunning && currentUsbDevice != device) {
                        // 检查当前设备是否仍然存在且正常
                        val currentDeviceStillExists = currentUsbDevice != null && 
                                                       attachedDevices.containsKey(currentUsbDevice!!.deviceName)
                        
                        if (currentDeviceStillExists) {
                            // 当前设备仍然存在且正在运行，不应该切换到新设备
                            android.util.Log.d("MainActivity", "💡 [refreshWifiAdapters] 当前设备 ${currentUsbDevice?.deviceName} 正在运行且正常，跳过切换到新设备 $deviceName")
                            // 跳过这个新设备，继续处理下一个
                            continue
                        } else {
                            // 当前设备已不存在（可能被拔出），切换到新设备
                            android.util.Log.d("MainActivity", "🔄 [refreshWifiAdapters] 当前设备已不存在，切换到新设备: $deviceName")
                        }
                        
                        android.util.Log.d("MainActivity", "🔄 [refreshWifiAdapters] 检测到新设备，停止旧设备: ${currentUsbDevice?.deviceName}")
                        try {
                            // 检查设备是否正在销毁（通过检查异常消息）
                            linkToStart.stopAll()
                            // 等待停止完成
                            var waitCount = 0
                            val maxWaitCount = 20 // 增加到20次（1秒），给设备更多时间停止
                            while (waitCount < maxWaitCount && linkToStart.isRunning()) {
                                Thread.sleep(50)
                                waitCount++
                            }
                            
                            // 即使停止过程中出现错误，也继续尝试新设备
                            if (linkToStart.isRunning()) {
                                android.util.Log.w("MainActivity", "⚠️ [refreshWifiAdapters] 旧设备停止超时，但继续尝试新设备")
                            } else {
                                android.util.Log.d("MainActivity", "✅ [refreshWifiAdapters] 旧设备已停止")
                            }
                            
                            isWfbNgLinkStarted = false
                            currentUsbDevice = null
                        } catch (e: Exception) {
                            // 如果设备正在销毁，这是正常的，继续尝试新设备
                            val errorMsg = e.message ?: e.toString()
                            if (errorMsg.contains("being destroyed", ignoreCase = true) ||
                                errorMsg.contains("invalid", ignoreCase = true) ||
                                errorMsg.contains("iostream_category", ignoreCase = true)) {
                                android.util.Log.w("MainActivity", "💡 [refreshWifiAdapters] 旧设备正在销毁，这是正常的，继续尝试新设备: ${e.message}")
                            } else {
                                android.util.Log.e("MainActivity", "❌ [refreshWifiAdapters] 停止旧设备失败: ${e.message}", e)
                            }
                            // 无论是否出错，都重置状态并继续尝试新设备
                            isWfbNgLinkStarted = false
                            currentUsbDevice = null
                        }
                    }
                    
                    try {
                        android.util.Log.d("MainActivity", "🚀 [refreshWifiAdapters] 立即启动新设备: $deviceName, 信道=$wifiChannel, 带宽=$bandWidth MHz")
                        linkToStart.start(wifiChannel, bandWidth, device)
                        
                        // 优化：使用轮询检查设备状态，提前退出（最多等待2秒）
                        // 这样可以减少延迟，当设备快速初始化时立即继续
                        // 进一步优化：减少等待时间从3秒到2秒，更快检测设备就绪
                        android.util.Log.d("MainActivity", "⏳ [refreshWifiAdapters] 等待设备初始化完成（轮询检查，最多2秒，包含 EFUSE 读取时间）...")
                        var waitCount = 0
                        val maxWaitCount = 20 // 20 * 100ms = 2秒（从3秒减少到2秒）
                        var deviceReady = false
                        
                        while (waitCount < maxWaitCount && !deviceReady) {
                            Thread.sleep(100) // 每100ms检查一次
                            waitCount++
                            
                            if (linkToStart.isRunning()) {
                                // 关键修复：即使 isRunning() 返回 true，也要等待更长时间
                                // 确保设备完全初始化（包括 StartWithMonitorMode 完成）
                                if (waitCount < 5) {
                                    // 前 500ms 内，即使 isRunning() 返回 true，也继续等待
                                    android.util.Log.d("MainActivity", "⏳ [refreshWifiAdapters] 设备已运行，但等待初始化完成（${waitCount * 100}ms/${5 * 100}ms，确保 StartWithMonitorMode 完成）...")
                                    continue
                                }
                                deviceReady = true
                                val waitTime = waitCount * 100
                                android.util.Log.d("MainActivity", "✅ [refreshWifiAdapters] 设备已就绪（${waitTime}ms，轮询 ${waitCount} 次）")
                            }
                        }
                        
                        // 检查启动是否成功（通过检查 isRunning() 状态）
                        if (linkToStart.isRunning()) {
                            // 关键修复：等待一段时间，确保设备完全初始化
                            // 如果 StartWithMonitorMode 失败，设备可能会在短时间内停止
                            android.util.Log.d("MainActivity", "⏳ [refreshWifiAdapters] 设备已运行，等待 500ms 验证设备状态（确保 StartWithMonitorMode 完成）...")
                            Thread.sleep(500)
                            
                            // 关键修复：直接查询 USB 设备列表，避免竞态条件
                            // 避免在验证期间 refreshWifiAdapters 被调用导致设备被误移除
                            val currentDeviceName = device.deviceName
                            val deviceStillExistsInActiveList = activeWifiAdapters.containsKey(currentDeviceName)
                            // 直接检查USB设备列表，避免lambda变量捕获问题
                            val usbDeviceList = usbManager?.deviceList ?: emptyMap()
                            val deviceStillExistsInUsbManager = usbDeviceList.values.any { it.deviceName == currentDeviceName }
                            val deviceStillRunning = linkToStart.isRunning()
                            
                            // 关键优化：即使设备在验证期间从 USB 设备列表中消失，只要 isRunning() 返回 true，就认为设备启动成功
                            // 这是因为 EFUSE 读取超时是正常的，设备会使用默认值继续运行
                            // 设备可能在初始化过程中被重新枚举（USB 设备路径改变），但设备本身仍在运行
                            if (deviceStillRunning) {
                                // 设备正在运行，启动成功（即使 USB 设备路径可能已改变）
                                // 如果设备不在 activeWifiAdapters 中，重新添加
                                if (!deviceStillExistsInActiveList) {
                                    if (deviceStillExistsInUsbManager) {
                                        android.util.Log.d("MainActivity", "💡 [refreshWifiAdapters] 设备在验证期间被移除，但设备仍在，重新添加")
                                        activeWifiAdapters[currentDeviceName] = device
                                    } else {
                                        // 设备不在 USB 设备列表中，但仍在运行（可能是重新枚举）
                                        android.util.Log.d("MainActivity", "💡 [refreshWifiAdapters] 设备在验证期间从 USB 设备列表中消失，但设备仍在运行（可能是重新枚举），保持设备状态")
                                        // 不添加回 activeWifiAdapters，但保持设备运行状态
                                    }
                                }
                                
                                // 记录设备切换时间（如果设备发生变化）
                                val previousDevice = currentUsbDevice
                                if (previousDevice != device) {
                                    lastDeviceSwitchTime = System.currentTimeMillis()
                                    android.util.Log.d("MainActivity", "📝 [refreshWifiAdapters] 检测到设备切换: ${previousDevice?.deviceName} -> ${device.deviceName}，记录切换时间: ${lastDeviceSwitchTime}")
                                }
                                
                                isWfbNgLinkStarted = true
                                currentUsbDevice = device
                                currentWfbChannel = wifiChannel
                                android.util.Log.d("MainActivity", "✅ [refreshWifiAdapters] 新设备已启动并正在运行（已验证）")
                                android.util.Log.d("MainActivity", "💡 [refreshWifiAdapters] 注意：如果日志中出现 EFUSE 读取超时，设备会使用默认值继续运行")
                                // 记录设备启动成功
                                recordDeviceSuccess(device)
                                // 关键：只启动第一个设备，成功后立即退出循环
                                break
                            } else {
                                // 设备在验证期间停止，说明Initialization failed
                                if (!deviceStillExistsInUsbManager) {
                                    android.util.Log.w("MainActivity", "⚠️ [refreshWifiAdapters] 设备在验证期间被拔出且停止运行（USB设备列表中不存在）")
                                } else {
                                    android.util.Log.w("MainActivity", "⚠️ [refreshWifiAdapters] 设备在验证期间停止，初始化可能失败（StartWithMonitorMode 可能失败）")
                                }
                                android.util.Log.w("MainActivity", "💡 [refreshWifiAdapters] 可能原因：rtw_read 错误、USB 通信问题、设备拔出、或硬件故障")
                                // 记录设备Startup failed
                                recordDeviceFailure(device, if (!deviceStillExistsInUsbManager) "设备在验证期间被拔出且停止运行" else "设备在验证期间停止（StartWithMonitorMode 可能失败）")
                                // Startup failed，从活动列表中移除（但只有在 USB 设备列表中也不存在时才移除）
                                if (!deviceStillExistsInUsbManager) {
                                    activeWifiAdapters.remove(currentDeviceName)
                                }
                                isWfbNgLinkStarted = false
                                currentUsbDevice = null
                                // 继续尝试下一个设备
                            }
                        } else {
                            android.util.Log.w("MainActivity", "⚠️ [refreshWifiAdapters] 新Device not running after startup，可能Initialization failed")
                            android.util.Log.w("MainActivity", "💡 [refreshWifiAdapters] 可能原因：EFUSE 读取失败、USB 权限问题、或硬件故障")
                            // 记录设备Startup failed
                            recordDeviceFailure(device, "Device not running after startup")
                            // Startup failed，从活动列表中移除
                            activeWifiAdapters.remove(deviceName)
                            isWfbNgLinkStarted = false
                            currentUsbDevice = null
                            // 继续尝试下一个设备
                        }
                    } catch (e: Exception) {
                        android.util.Log.e("MainActivity", "❌ [refreshWifiAdapters] 启动新设备失败: ${e.message}", e)
                        android.util.Log.e("MainActivity", "💡 [refreshWifiAdapters] 如果错误与 EFUSE 相关，设备可能仍会使用默认值继续运行")
                        // 记录设备Startup failed
                        recordDeviceFailure(device, e.message ?: "启动异常")
                        // Startup failed，从活动列表中移除
                        activeWifiAdapters.remove(deviceName)
                        isWfbNgLinkStarted = false
                        currentUsbDevice = null
                        // 继续尝试下一个设备
                    }
                } else {
                    if (linkToStart == null) {
                        android.util.Log.w("MainActivity", "⚠️ [refreshWifiAdapters] WfbNgLink 对象为 null，无法启动新设备")
                    } else if (!usbManager!!.hasPermission(device)) {
                        android.util.Log.w("MainActivity", "⚠️ [refreshWifiAdapters] 新设备需要权限，等待权限授予")
                    }
                    // 如果没有权限，继续尝试下一个设备（可能其他设备有权限）
                }
            }
            
            if (activeWifiAdapters.isEmpty()) {
                android.util.Log.w("MainActivity", "⚠️ [refreshWifiAdapters] 未找到兼容的USB WiFi适配器")
            }
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [refreshWifiAdapters] 刷新失败: ${e.message}", e)
        }
    }
    
    private suspend fun startWfbNgLink(wifiChannel: Int, bandWidth: Int = 20) {
        try {
            if (usbManager == null) {
                android.util.Log.w("MainActivity", "⚠️ [WfbNgLink] UsbManager 未初始化")
                return
            }
            
            // 确保 gs.key 文件已复制
            copyGSKey()
            
            // 如果 WfbNgLink 未初始化，先初始化
            // 注意：如果 WfbNgLink 已启动但对象为 null，说明之前的对象被销毁了，需要先清理
            if (wfbNgLink == null) {
                // 如果 isWfbNgLinkStarted 为 true，说明之前的 WfbNgLink 对象被销毁了但状态未清理
                // 这种情况下，spdlog logger 可能仍然存在，导致创建失败
                // 先重置状态，然后创建新对象
                if (isWfbNgLinkStarted) {
                    android.util.Log.w("MainActivity", "⚠️ [WfbNgLink] 对象为 null 但 isWfbNgLinkStarted 为 true，重置状态")
                    isWfbNgLinkStarted = false
                    currentUsbDevice = null
                }
                // 重试创建 WfbNgLink 对象（处理 spdlog logger 冲突）
                var retryCount = 0
                val maxRetries = 3
                var created = false
                
                while (retryCount < maxRetries && !created) {
                    try {
                        if (retryCount > 0) {
                            // 等待一段时间，让之前的 C++ 对象完全清理
                            val waitTime = 500L * retryCount
                            android.util.Log.d("MainActivity", "⏳ [WfbNgLink] 等待 ${waitTime}ms 后重试创建（第 ${retryCount + 1}/${maxRetries} 次）")
                            kotlinx.coroutines.delay(waitTime)
                        }
                        wfbNgLink = WfbNgLink(this)
                        android.util.Log.d("MainActivity", "✅ [WfbNgLink] 已创建")
                        created = true
                    } catch (e: Exception) {
                        val errorMsg = e.message ?: e.toString()
                        android.util.Log.e("MainActivity", "❌ [WfbNgLink] 创建失败（第 ${retryCount + 1}/${maxRetries} 次）: $errorMsg", e)
                        
                        // 检查是否是 spdlog logger 冲突
                        if (errorMsg.contains("already exists", ignoreCase = true) ||
                            errorMsg.contains("spdlog_ex", ignoreCase = true) ||
                            errorMsg.contains("logger", ignoreCase = true)) {
                            retryCount++
                            if (retryCount < maxRetries) {
                                android.util.Log.w("MainActivity", "💡 [WfbNgLink] spdlog logger 冲突，等待后重试...")
                                continue
                            } else {
                                android.util.Log.e("MainActivity", "❌ [WfbNgLink] Logger 已存在，重试 ${maxRetries} 次后仍失败")
                                android.util.Log.w("MainActivity", "💡 [WfbNgLink] 建议：重启应用或等待之前的对象完全清理")
                            }
                        } else {
                            // 其他错误，不重试
                            android.util.Log.w("MainActivity", "💡 [WfbNgLink] 提示：可能需要 libWfbngRtl8812.so 库")
                            return
                        }
                    }
                }
                
                if (!created) {
                    android.util.Log.e("MainActivity", "❌ [WfbNgLink] 创建失败：重试 ${maxRetries} 次后仍失败")
                    return
                }
            }
            
            // 关键：参考 PixelPilot startAdapters()，如果已经在运行就直接返回
            // 但是，如果 isRunning() == true 但 isWfbNgLinkStarted == false，说明状态不一致
            // 如果 activeWifiAdapters 不为空，说明设备已启动，直接同步状态；否则先停止再启动
            if (wfbNgLink?.isRunning() == true) {
                if (!isWfbNgLinkStarted) {
                    // 状态不一致：WfbNgLink 在运行但状态标志为 false
                    // 如果 activeWifiAdapters 不为空，说明设备已启动（可能是 refreshWifiAdapters 启动的），直接同步状态
                    if (activeWifiAdapters.isNotEmpty()) {
                        val firstDevice = activeWifiAdapters.values.first()
                        android.util.Log.d("MainActivity", "💡 [WfbNgLink] 设备已在运行且有活动设备，同步状态标志")
                        isWfbNgLinkStarted = true
                        currentUsbDevice = firstDevice
                        currentWfbChannel = wifiChannel
                        android.util.Log.d("MainActivity", "✅ [WfbNgLink] 状态已同步，设备已启动并正在运行")
                        return
                    } else {
                        // 没有活动设备，说明Initialization failed，先停止再启动
                        android.util.Log.w("MainActivity", "⚠️ [WfbNgLink] 状态不一致：isRunning()=true 但 isWfbNgLinkStarted=false 且No active device，先停止再启动")
                        try {
                            // 停止所有设备
                            wfbNgLink?.stopAll()
                            android.util.Log.d("MainActivity", "✅ [WfbNgLink] 已调用 stopAll()，等待停止完成...")
                            // 等待更长时间，确保停止完成（从200ms增加到500ms）
                            // 同时轮询检查，确保 isRunning() 变为 false
                            var waitCount = 0
                            val maxWaitCount = 10 // 最多等待 10 * 50ms = 500ms
                            while (waitCount < maxWaitCount && wfbNgLink?.isRunning() == true) {
                                kotlinx.coroutines.delay(50)
                                waitCount++
                            }
                            if (wfbNgLink?.isRunning() == true) {
                                android.util.Log.w("MainActivity", "⚠️ [WfbNgLink] 等待 ${maxWaitCount * 50}ms 后仍为运行状态，继续启动流程")
                            } else {
                                android.util.Log.d("MainActivity", "✅ [WfbNgLink] 已确认停止（等待 ${waitCount * 50}ms）")
                            }
                        } catch (e: Exception) {
                            android.util.Log.e("MainActivity", "❌ [WfbNgLink] 停止失败: ${e.message}", e)
                        }
                        // 继续执行启动流程
                    }
                } else if (activeWifiAdapters.isEmpty()) {
                    // 状态一致但没有任何活动的 USB 设备，说明Initialization failed或设备已拔出
                    // 先停止，然后重新启动（如果有设备的话）
                    android.util.Log.w("MainActivity", "⚠️ [WfbNgLink] 已在运行但无活动的 USB 设备，可能Initialization failed，先停止再重新启动")
                    try {
                        wfbNgLink?.stopAll()
                        android.util.Log.d("MainActivity", "✅ [WfbNgLink] 已调用 stopAll()，等待停止完成...")
                        var waitCount = 0
                        val maxWaitCount = 10
                        while (waitCount < maxWaitCount && wfbNgLink?.isRunning() == true) {
                            kotlinx.coroutines.delay(50)
                            waitCount++
                        }
                        if (wfbNgLink?.isRunning() == true) {
                            android.util.Log.w("MainActivity", "⚠️ [WfbNgLink] 等待 ${maxWaitCount * 50}ms 后仍为运行状态，继续启动流程")
                        } else {
                            android.util.Log.d("MainActivity", "✅ [WfbNgLink] 已确认停止（等待 ${waitCount * 50}ms）")
                        }
                        // 重置状态标志
                        isWfbNgLinkStarted = false
                        currentUsbDevice = null
                    } catch (e: Exception) {
                        android.util.Log.e("MainActivity", "❌ [WfbNgLink] 停止失败: ${e.message}", e)
                    }
                    // 继续执行启动流程（如果有设备的话）
                } else {
                    // 状态一致：已在运行且状态标志为 true，且有活动的 USB 设备
                    // 检查当前设备是否匹配，如果不匹配或信道不匹配，需要重新启动
                    val firstDevice = activeWifiAdapters.values.first()
                    val needsRestart = currentUsbDevice != firstDevice || currentWfbChannel != wifiChannel
                    
                    if (needsRestart) {
                        android.util.Log.w("MainActivity", "⚠️ [WfbNgLink] 设备或信道不匹配，需要重新启动")
                        android.util.Log.d("MainActivity", "   当前设备: $currentUsbDevice, 新设备: $firstDevice")
                        android.util.Log.d("MainActivity", "   当前信道: $currentWfbChannel, 新信道: $wifiChannel")
                        try {
                            wfbNgLink?.stopAll()
                            android.util.Log.d("MainActivity", "✅ [WfbNgLink] 已调用 stopAll()，等待停止完成...")
                            var waitCount = 0
                            val maxWaitCount = 10
                            while (waitCount < maxWaitCount && wfbNgLink?.isRunning() == true) {
                                kotlinx.coroutines.delay(50)
                                waitCount++
                            }
                            isWfbNgLinkStarted = false
                            currentUsbDevice = null
                            // 继续执行启动流程
                        } catch (e: Exception) {
                            android.util.Log.e("MainActivity", "❌ [WfbNgLink] 停止失败: ${e.message}", e)
                        }
                    } else {
                        // 设备匹配，直接返回（设备已在工作，不要重新启动）
                        // 参考 PixelPilot：如果设备已启动且匹配，不重新启动，避免中断正在工作的设备
                        android.util.Log.d("MainActivity", "💡 [WfbNgLink] 已在运行且设备匹配，跳过启动（避免中断正在工作的设备）")
                        android.util.Log.d("MainActivity", "✅ [WfbNgLink] 状态已同步")
                        return
                    }
                }
            }
            
            // 从活动列表中启动设备（参考 PixelPilot startAdapters()）
            // 优化：按可靠性从高到低排序设备，优先启动更可靠的设备
            val sortedActiveDevices = activeWifiAdapters.toList().sortedByDescending { (_, device) ->
                val info = deviceReliabilityMap[device.deviceName]
                if (info != null) {
                    info.getReliabilityScore()
                } else {
                    getInitialReliabilityScore(device)
                }
            }
            
            // 使用标签来跳出外层循环，确保第一个设备启动成功后不再尝试其他设备
            deviceLoop@ for ((deviceName, device) in sortedActiveDevices) {
                val score = deviceReliabilityMap[device.deviceName]?.getReliabilityScore() 
                            ?: getInitialReliabilityScore(device)
                android.util.Log.d("MainActivity", "📊 [设备选择] 尝试启动设备: $deviceName, PID=0x${device.productId.toString(16)}, 可靠性分数: ${String.format("%.2f", score)}")
                // 检查权限
                if (!usbManager!!.hasPermission(device)) {
                    android.util.Log.w("MainActivity", "⚠️ [WfbNgLink] 设备需要权限: $deviceName")
                    continue
                }
                
                // 启动设备（参考 PixelPilot startAdapter()）
                // 添加上电序列失败后的重试机制（最多重试2次）
                var retryCount = 0
                val maxRetries = 2
                var startSuccess = false
                
                while (retryCount <= maxRetries && !startSuccess) {
                    try {
                        if (retryCount > 0) {
                            android.util.Log.w("MainActivity", "🔄 [WfbNgLink] 上电序列可能失败，重新启动设备（第 ${retryCount + 1}/${maxRetries + 1} 次）...")
                            // 先停止设备
                            try {
                                wfbNgLink?.stopAll()
                                android.util.Log.d("MainActivity", "✅ [WfbNgLink] 已停止设备，等待清理...")
                                kotlinx.coroutines.delay(1000) // 等待1秒让设备完全停止
                            } catch (e: Exception) {
                                android.util.Log.w("MainActivity", "⚠️ [WfbNgLink] 停止设备失败: ${e.message}")
                            }
                        }
                        
                        android.util.Log.d("MainActivity", "📡 [WfbNgLink] 启动设备: $deviceName, 信道=$wifiChannel, 带宽=$bandWidth MHz")
                        wfbNgLink?.start(wifiChannel, bandWidth, device)
                        
                        // 关键优化：使用轮询机制检查设备状态，而不是固定等待
                        // C++ 端初始化可能需要一些时间，特别是：
                        // 1. 电源序列初始化（可能失败，需要重试）
                        // 2. EFUSE 读取（可能超时，但会使用默认值）
                        // 3. 固件加载
                        // 优化：每100ms检查一次，最多等待2秒，如果设备提前就绪则立即继续（减少延迟）
                        android.util.Log.d("MainActivity", "⏳ [WfbNgLink] 等待设备初始化完成（轮询检查，最多2秒，包含上电序列和 EFUSE 读取时间）...")
                        val linkToCheck = wfbNgLink
                        var deviceReady = false
                        var pollCount = 0
                        val maxPollCount = 20 // 20 * 100ms = 2秒（从3秒减少到2秒）
                        
                        while (pollCount < maxPollCount && !deviceReady) {
                            kotlinx.coroutines.delay(100) // 每100ms检查一次（从200ms减少到100ms，更快检测）
                            pollCount++
                            if (linkToCheck != null && linkToCheck.isRunning()) {
                                // 关键修复：即使 isRunning() 返回 true，也要等待更长时间
                                // 确保设备完全初始化（包括 StartWithMonitorMode 完成）
                                // 如果设备刚启动，至少等待 500ms 确保初始化完成
                                // 这样可以避免 StartWithMonitorMode 失败但 isRunning() 仍返回 true 的情况
                                if (pollCount < 5) {
                                    // 前 500ms 内，即使 isRunning() 返回 true，也继续等待
                                    android.util.Log.d("MainActivity", "⏳ [WfbNgLink] 设备已运行，但等待初始化完成（${pollCount * 100}ms/${5 * 100}ms，确保 StartWithMonitorMode 完成）...")
                                    continue
                                }
                                deviceReady = true
                                val elapsedTime = pollCount * 100
                                android.util.Log.d("MainActivity", "✅ [WfbNgLink] 设备已就绪（${elapsedTime}ms，轮询 ${pollCount} 次）")
                            }
                        }
                        
                        // 检查启动是否成功（通过检查 isRunning() 状态）
                        if (linkToCheck != null && linkToCheck.isRunning()) {
                            // 关键修复：等待一段时间，确保设备完全初始化
                            // 如果 StartWithMonitorMode 失败，设备可能会在短时间内停止
                            // 优化：从500ms减少到300ms，加快启动速度
                            android.util.Log.d("MainActivity", "⏳ [WfbNgLink] 设备已运行，等待 300ms 验证设备状态（确保 StartWithMonitorMode 完成）...")
                            kotlinx.coroutines.delay(300)
                            
                            // 关键修复：不仅检查 activeWifiAdapters，还直接查询 USB 设备列表
                            // 避免在验证期间 refreshWifiAdapters 被调用导致设备被误移除
                            val currentDeviceName = device.deviceName
                            val deviceStillExistsInActiveList = activeWifiAdapters.containsKey(currentDeviceName)
                            // 直接检查USB设备列表，避免lambda变量捕获问题
                            val usbDeviceList = usbManager?.deviceList ?: emptyMap()
                            val deviceStillExistsInUsbManager = usbDeviceList.values.any { it.deviceName == currentDeviceName }
                            val deviceStillRunning = linkToCheck.isRunning()
                            
                            // 关键优化：即使设备在验证期间从 USB 设备列表中消失，只要 isRunning() 返回 true，就认为设备启动成功
                            // 这是因为 EFUSE 读取超时是正常的，设备会使用默认值继续运行
                            // 设备可能在初始化过程中被重新枚举（USB 设备路径改变），但设备本身仍在运行
                            if (deviceStillRunning) {
                                // 设备正在运行，启动成功（即使 USB 设备路径可能已改变）
                                // 如果设备不在 activeWifiAdapters 中，重新添加
                                if (!deviceStillExistsInActiveList) {
                                    if (deviceStillExistsInUsbManager) {
                                        android.util.Log.d("MainActivity", "💡 [WfbNgLink] 设备在验证期间被 refreshWifiAdapters 移除，但设备仍在，重新添加")
                                        activeWifiAdapters[device.deviceName] = device
                                    } else {
                                        // 设备不在 USB 设备列表中，但仍在运行（可能是重新枚举）
                                        android.util.Log.d("MainActivity", "💡 [WfbNgLink] 设备在验证期间从 USB 设备列表中消失，但设备仍在运行（可能是重新枚举），保持设备状态")
                                        // 不添加回 activeWifiAdapters，但保持设备运行状态
                                    }
                                }
                                
                                isWfbNgLinkStarted = true
                                currentUsbDevice = device
                                currentWfbChannel = wifiChannel
                                android.util.Log.d("MainActivity", "✅ [WfbNgLink] 设备已启动并正在运行（已验证）")
                                android.util.Log.d("MainActivity", "💡 [WfbNgLink] 注意：如果日志中出现 EFUSE 读取超时，设备会使用默认值继续运行")
                                android.util.Log.d("MainActivity", "💡 [WfbNgLink] 如果上电序列失败，设备可能无法正常工作，需要重新上电")
                                android.util.Log.d("MainActivity", "💡 [WfbNgLink] 如果 5 秒内未收到数据包，Flutter 端会自动重试")
                                // 记录设备启动成功
                                recordDeviceSuccess(device)
                                startSuccess = true
                                // 关键修复：使用标签跳出外层循环，只启动第一个设备（参考 PixelPilot，通常只有一个设备）
                                break@deviceLoop
                            } else {
                                // 设备在验证期间停止，说明Initialization failed
                                if (!deviceStillExistsInUsbManager) {
                                    android.util.Log.w("MainActivity", "⚠️ [WfbNgLink] 设备在验证期间被拔出且停止运行（USB设备列表中不存在）")
                                } else {
                                    android.util.Log.w("MainActivity", "⚠️ [WfbNgLink] 设备在验证期间停止，初始化可能失败（StartWithMonitorMode 可能失败）")
                                }
                                android.util.Log.w("MainActivity", "💡 [WfbNgLink] 可能原因：rtw_read 错误、USB 通信问题、设备拔出、或硬件故障")
                                // 记录设备Startup failed
                                recordDeviceFailure(device, if (!deviceStillExistsInUsbManager) "设备在验证期间被拔出且停止运行" else "设备在验证期间停止（StartWithMonitorMode 可能失败）")
                                // 继续尝试下一个设备
                                break
                            }
                        } else {
                            android.util.Log.w("MainActivity", "⚠️ [WfbNgLink] Device not running after startup，可能上电序列失败")
                            if (retryCount < maxRetries) {
                                android.util.Log.w("MainActivity", "💡 [WfbNgLink] 将重试启动（上电序列可能失败）")
                                retryCount++
                                continue // 重试
                            } else {
                                android.util.Log.w("MainActivity", "❌ [WfbNgLink] 重试 ${maxRetries} 次后仍失败，可能原因：上电序列失败、EFUSE 读取失败、USB 权限问题、或硬件故障")
                                // 记录设备Startup failed
                                recordDeviceFailure(device, "Device not running after startup（重试${maxRetries}次后仍失败）")
                                // 通知 Flutter 端Initialization failed
                                try {
                                    openIpcChannel?.invokeMethod("onWfbNgLinkInitFailed", mapOf(
                                        "reason" to "Device not running after startup",
                                        "message" to "WfbNgLink hardware initialization failed (retried ${maxRetries} times). Possible causes: power sequence failure, EFUSE read failure, USB permission issue, or hardware fault"
                                    ))
                                    android.util.Log.d("MainActivity", "✅ [WfbNgLink] 已通知 Flutter 端Initialization failed")
                                } catch (e: Exception) {
                                    android.util.Log.w("MainActivity", "⚠️ [WfbNgLink] 通知 Flutter 端失败: ${e.message}")
                                }
                                // 继续尝试下一个设备
                                break
                            }
                        }
                    } catch (e: Exception) {
                        android.util.Log.e("MainActivity", "❌ [WfbNgLink] 启动设备失败: ${e.message}", e)
                        if (retryCount < maxRetries) {
                            android.util.Log.w("MainActivity", "💡 [WfbNgLink] 将重试启动（异常：${e.message}）")
                            retryCount++
                            continue // 重试
                        } else {
                            android.util.Log.e("MainActivity", "❌ [WfbNgLink] 重试 ${maxRetries} 次后仍失败")
                            android.util.Log.e("MainActivity", "💡 [WfbNgLink] 如果错误与 EFUSE 相关，设备可能仍会使用默认值继续运行")
                            // 记录设备Startup failed
                            recordDeviceFailure(device, e.message ?: "启动异常")
                            // 通知 Flutter 端Initialization failed
                            try {
                                val errorMsg = e.message ?: e.toString()
                                openIpcChannel?.invokeMethod("onWfbNgLinkInitFailed", mapOf(
                                    "reason" to "Device startup exception",
                                    "message" to "WfbNgLink startup failed (retried ${maxRetries} times): $errorMsg"
                                ))
                                android.util.Log.d("MainActivity", "✅ [WfbNgLink] 已通知 Flutter 端Initialization failed")
                            } catch (notifyEx: Exception) {
                                android.util.Log.w("MainActivity", "⚠️ [WfbNgLink] 通知 Flutter 端失败: ${notifyEx.message}")
                            }
                            // 继续尝试下一个设备
                            break
                        }
                    }
                }
            }
            
            // 如果没有活动设备，尝试查找新设备
            if (!isWfbNgLinkStarted && activeWifiAdapters.isEmpty()) {
                // 查找 USB 网卡设备
                val usbDevices = usbManager!!.deviceList
                var foundUsbNetworkDevice: UsbDevice? = null
                
                for (device in usbDevices.values) {
                    val vid = device.vendorId
                    val pid = device.productId
                    
                    // 检查是否是 USB 网卡设备（RTL8812AU/BU 等）
                    val isUsbNetworkDevice = vid == 0x0bda || // Realtek (RTL8812AU/BU)
                                            vid == 0x2357 || // TP-Link
                                            vid == 0x148f || // Ralink
                                            vid == 0x07aa || // Corega
                                            vid == 0x2001 || // D-Link
                                            vid == 0x0fe6 || // JCG
                                            vid == 0x0b95 || // ASIX
                                            vid == 0x0df6 || // Sitecom
                                            vid == 0x04e8    // Samsung
                    
                    if (isUsbNetworkDevice) {
                        // 检查权限
                        if (usbManager!!.hasPermission(device)) {
                            foundUsbNetworkDevice = device
                            android.util.Log.d("MainActivity", "✅ [WfbNgLink] 找到 USB 网卡设备: ${device.deviceName}, VID=0x${vid.toString(16)}, PID=0x${pid.toString(16)}")
                            break
                        } else {
                            android.util.Log.w("MainActivity", "⚠️ [WfbNgLink] USB 网卡设备需要权限: ${device.deviceName}")
                        }
                    }
                }
                
                if (foundUsbNetworkDevice != null) {
                    // 添加到活动列表
                    activeWifiAdapters[foundUsbNetworkDevice.deviceName] = foundUsbNetworkDevice
                    
                    // 启动设备（参考 PixelPilot startAdapter()）
                    try {
                        android.util.Log.d("MainActivity", "📡 [WfbNgLink] 启动设备: ${foundUsbNetworkDevice.deviceName}, 信道=$wifiChannel, 带宽=$bandWidth MHz")
                        wfbNgLink?.start(wifiChannel, bandWidth, foundUsbNetworkDevice)
                        
                        // 关键优化：使用轮询机制检查设备状态，而不是固定等待
                        // 优化：每200ms检查一次，最多等待5秒，如果设备提前就绪则立即继续
                        android.util.Log.d("MainActivity", "⏳ [WfbNgLink] 等待设备初始化完成（轮询检查，最多5秒，包含上电序列和 EFUSE 读取时间）...")
                        val linkToCheck = wfbNgLink
                        var deviceReady = false
                        var pollCount = 0
                        val maxPollCount = 25 // 25 * 200ms = 5秒
                        
                        while (pollCount < maxPollCount && !deviceReady) {
                            kotlinx.coroutines.delay(200) // 每200ms检查一次
                            pollCount++
                            if (linkToCheck != null && linkToCheck.isRunning()) {
                                deviceReady = true
                                val elapsedTime = pollCount * 200
                                android.util.Log.d("MainActivity", "✅ [WfbNgLink] 设备已就绪（${elapsedTime}ms，轮询 ${pollCount} 次）")
                            }
                        }
                        
                        // 检查启动是否成功（通过检查 isRunning() 状态）
                        if (linkToCheck != null && linkToCheck.isRunning()) {
                            isWfbNgLinkStarted = true
                            currentUsbDevice = foundUsbNetworkDevice
                            currentWfbChannel = wifiChannel
                            android.util.Log.d("MainActivity", "✅ [WfbNgLink] 设备已启动并正在运行")
                            android.util.Log.d("MainActivity", "💡 [WfbNgLink] 注意：如果日志中出现 EFUSE 读取超时，设备会使用默认值继续运行")
                            android.util.Log.d("MainActivity", "💡 [WfbNgLink] 如果 5 秒内未收到数据包，Flutter 端会自动重试")
                        } else {
                            android.util.Log.w("MainActivity", "⚠️ [WfbNgLink] Device not running after startup，可能Initialization failed")
                            android.util.Log.w("MainActivity", "💡 [WfbNgLink] 可能原因：EFUSE 读取失败、USB 权限问题、或硬件故障")
                            // Startup failed，从活动列表中移除
                            activeWifiAdapters.remove(foundUsbNetworkDevice.deviceName)
                            isWfbNgLinkStarted = false
                            currentUsbDevice = null
                            // 通知 Flutter 端Initialization failed
                            try {
                                openIpcChannel?.invokeMethod("onWfbNgLinkInitFailed", mapOf(
                                    "reason" to "Device not running after startup",
                                    "message" to "WfbNgLink hardware initialization failed. Possible causes: EFUSE read failure, USB permission issue, or hardware fault"
                                ))
                                android.util.Log.d("MainActivity", "✅ [WfbNgLink] 已通知 Flutter 端Initialization failed")
                            } catch (e: Exception) {
                                android.util.Log.w("MainActivity", "⚠️ [WfbNgLink] 通知 Flutter 端失败: ${e.message}")
                            }
                        }
                    } catch (e: Exception) {
                        android.util.Log.e("MainActivity", "❌ [WfbNgLink] 启动设备失败: ${e.message}", e)
                        android.util.Log.e("MainActivity", "💡 [WfbNgLink] 如果错误与 EFUSE 相关，设备可能仍会使用默认值继续运行")
                        // Startup failed，从活动列表中移除
                        activeWifiAdapters.remove(foundUsbNetworkDevice.deviceName)
                        isWfbNgLinkStarted = false
                        currentUsbDevice = null
                        // 通知 Flutter 端Initialization failed
                        try {
                            val errorMsg = e.message ?: e.toString()
                            openIpcChannel?.invokeMethod("onWfbNgLinkInitFailed", mapOf(
                                "reason" to "Device startup exception",
                                "message" to "WfbNgLink Startup failed: $errorMsg"
                            ))
                            android.util.Log.d("MainActivity", "✅ [WfbNgLink] 已通知 Flutter 端Initialization failed")
                        } catch (notifyEx: Exception) {
                            android.util.Log.w("MainActivity", "⚠️ [WfbNgLink] 通知 Flutter 端失败: ${notifyEx.message}")
                        }
                    }
                } else {
                    android.util.Log.w("MainActivity", "⚠️ [WfbNgLink] 未找到已连接 USB WiFi 适配器或需要权限")
                }
            }
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [WfbNgLink] Startup failed: ${e.message}", e)
        }
    }
    
    /// 把一次 WFB 接收窗口统计转给 Flutter。
    ///
    /// 数据源是 `WfbNgLink` 的 500ms Timer → `nativeCallBack` → `WfbNGStats`，
    /// native 每次回调后会 clear_stats()，所以这里拿到的是「上一个窗口」的增量。
    /// 回调线程是 Java Timer 线程，必须切到主线程再动 EventSink。
    private fun publishWfbStats(stats: WfbNGStats?) {
        if (stats == null) return
        if (wfbStatsSink == null) return
        if (isFinishing || isDestroyed) return
        val payload = hashMapOf<String, Any>(
            "pAll" to stats.count_p_all,
            "decErr" to stats.count_p_dec_err,
            "decOk" to stats.count_p_dec_ok,
            "fecRecovered" to stats.count_p_fec_recovered,
            "lost" to stats.count_p_lost,
            "bad" to stats.count_p_bad,
            "override" to stats.count_p_override,
            "outgoing" to stats.count_p_outgoing,
            "intervalMs" to 500,
            "running" to (isWfbNgLinkStarted && wfbNgLink?.isRunning() == true),
            "timestampMs" to System.currentTimeMillis(),
        )
        runOnUiThread {
            // 页面切换时 sink 可能已被置空，回调里再取一次最新值
            wfbStatsSink?.success(payload)
        }
    }

    /// 停止 WfbNgLink
    private fun stopWfbNgLink() {
        try {
            // 关键：无论状态如何，都先重置状态标志，确保完全重置
            val wasStarted = isWfbNgLinkStarted
            val hadDevice = currentUsbDevice != null
            val deviceToStop = currentUsbDevice // 保存设备引用，因为后面会设为 null
            
            // 立即重置状态标志
            isWfbNgLinkStarted = false
            currentUsbDevice = null
            
            if (wasStarted && hadDevice && deviceToStop != null && wfbNgLink != null) {
                try {
                    android.util.Log.d("MainActivity", "📡 [WfbNgLink] 停止 WfbNgLink: ${deviceToStop.deviceName}")
                    wfbNgLink?.stop(deviceToStop)
                    android.util.Log.d("MainActivity", "✅ [WfbNgLink] 已停止")
                } catch (e: Exception) {
                    android.util.Log.e("MainActivity", "❌ [WfbNgLink] 停止失败: ${e.message}", e)
                }
            } else if (wfbNgLink != null && wfbNgLink?.isRunning() == true) {
                // 如果已启动但没有记录设备，尝试停止所有
                android.util.Log.w("MainActivity", "⚠️ [WfbNgLink] 状态不一致，但检测到线程在运行，尝试停止所有设备")
                try {
                    android.util.Log.d("MainActivity", "📡 [WfbNgLink] 停止所有 WfbNgLink")
                    wfbNgLink?.stopAll()
                    android.util.Log.d("MainActivity", "✅ [WfbNgLink] 已停止所有")
                } catch (e: Exception) {
                    android.util.Log.e("MainActivity", "❌ [WfbNgLink] 停止所有失败: ${e.message}", e)
                }
            } else {
                android.util.Log.d("MainActivity", "💡 [WfbNgLink] 设备未运行，无需停止")
            }
            
            // 清理活动适配器列表
            activeWifiAdapters.clear()
            android.util.Log.d("MainActivity", "✅ [WfbNgLink] 状态已完全重置")
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [WfbNgLink] 停止失败: ${e.message}", e)
            // 确保状态被重置
            isWfbNgLinkStarted = false
            currentUsbDevice = null
            activeWifiAdapters.clear()
        }
    }
    
    /// 重新初始化 WfbNgLink（停止后重新启动，用于重新上电）
    /// 注意：不重新创建对象，只重新启动设备，避免 spdlog logger 冲突
    /// 注意：此函数现在在后台线程执行，不阻塞主线程
    private suspend fun restartWfbNgLink() {
        try {
            android.util.Log.d("MainActivity", "🔄 [WfbNgLink] 重新初始化 WfbNgLink（重新上电）")
            
            // 策略：不重新创建对象（避免 spdlog logger 冲突），只重新启动设备
            
            // 1. 如果对象不存在，先创建它
            // 注意：在重置网卡时，stopAllOpenIpcResources(fullyRelease=false) 不会将 wfbNgLink 设为 null
            // 所以这里通常不会执行，除非是第一次创建或异常情况
            if (wfbNgLink == null) {
                android.util.Log.d("MainActivity", "💡 [WfbNgLink] 对象不存在，先创建对象")
                // 等待一段时间，确保之前的 C++ 对象完全清理（如果存在）
                kotlinx.coroutines.delay(500)
                try {
                    wfbNgLink = WfbNgLink(this)
                    android.util.Log.d("MainActivity", "✅ [WfbNgLink] 对象已创建")
                } catch (e: Throwable) {
                    val errorMsg = e.message ?: e.toString()
                    android.util.Log.e("MainActivity", "❌ [WfbNgLink] 创建对象失败: $errorMsg", e)
                    // 如果 logger 已存在，说明之前的对象还没有完全清理
                    if (errorMsg.contains("already exists", ignoreCase = true) ||
                        errorMsg.contains("spdlog_ex", ignoreCase = true) ||
                        errorMsg.contains("logger", ignoreCase = true)) {
                        android.util.Log.e("MainActivity", "❌ [WfbNgLink] Logger 已存在，无法创建新对象")
                        android.util.Log.w("MainActivity", "💡 [WfbNgLink] 等待更长时间后重试...")
                        // 等待更长时间后重试
                        kotlinx.coroutines.delay(2000)
                        try {
                            wfbNgLink = WfbNgLink(this)
                            android.util.Log.d("MainActivity", "✅ [WfbNgLink] 对象已创建（重试成功）")
                        } catch (e2: Throwable) {
                            android.util.Log.e("MainActivity", "❌ [WfbNgLink] 重试创建对象仍然失败: ${e2.message}", e2)
                            android.util.Log.w("MainActivity", "💡 [WfbNgLink] 建议：重启应用以完全清理资源")
                            throw e2 // 重新抛出异常，让调用者处理
                        }
                    } else {
                        throw e // 其他错误直接抛出
                    }
                }
            }
            
            // 2. 停止当前运行的设备（如果正在运行）
            // 使用 stopWfbNgLink() 方法，它有更完善的停止逻辑（包括 stopAll()）
            // 关键：无论是否正在运行，都先重置状态标志，确保完全重置
            android.util.Log.d("MainActivity", "🔄 [WfbNgLink] 重置状态标志（强制重置）")
            isWfbNgLinkStarted = false
            currentUsbDevice = null
            
            if (wfbNgLink != null && wfbNgLink?.isRunning() == true) {
                android.util.Log.d("MainActivity", "📡 [WfbNgLink] 停止当前设备（使用 stopWfbNgLink）")
                stopWfbNgLink()
                android.util.Log.d("MainActivity", "✅ [WfbNgLink] stopWfbNgLink 调用完成")
            } else {
                android.util.Log.d("MainActivity", "💡 [WfbNgLink] 设备未运行，跳过停止步骤")
            }
            
            // 3. 等待设备完全停止（轮询检查，确保线程完全停止）
            // 最多等待5秒，每100ms检查一次
            android.util.Log.d("MainActivity", "⏳ [WfbNgLink] 等待设备完全停止...")
            var waitCount = 0
            val maxWaitCount = 50 // 5秒 = 50 * 100ms（增加等待时间）
            // 使用局部变量存储引用，避免在检查过程中对象状态变化
            val linkToCheck = wfbNgLink
            if (linkToCheck != null) {
                while (linkToCheck.isRunning() && waitCount < maxWaitCount) {
                    delay(100) // 每100ms检查一次
                    waitCount++
                }
                if (linkToCheck.isRunning()) {
                    android.util.Log.w("MainActivity", "⚠️ [WfbNgLink] 等待超时，设备可能仍在运行，放弃重新启动")
                    // 如果等待超时，直接返回，不继续重启，避免崩溃
                    return
                } else {
                    android.util.Log.d("MainActivity", "✅ [WfbNgLink] 设备已完全停止（等待了 ${waitCount * 100}ms）")
                }
            } else {
                android.util.Log.d("MainActivity", "💡 [WfbNgLink] 对象为null，跳过等待")
            }
            
            // 4. 额外等待一段时间，确保native代码完全清理资源（防止崩溃）
            // 即使isRunning()返回false，native线程的资源可能还需要一些时间才能完全释放
            android.util.Log.d("MainActivity", "⏳ [WfbNgLink] 额外等待资源释放（500ms）...")
            delay(500) // 额外等待500ms，让native代码完全清理资源
            android.util.Log.d("MainActivity", "✅ [WfbNgLink] 资源释放等待完成")
            
            // 5. 重新查找 USB 设备并启动
            if (usbManager == null) {
                android.util.Log.w("MainActivity", "⚠️ [WfbNgLink] UsbManager 未初始化")
                return
            }
            
            // 确保 gs.key 文件已复制
            copyGSKey()
            
            // 查找 USB 网卡设备（使用安全调用）
            val usbDevices = usbManager?.deviceList
            var foundUsbNetworkDevice: UsbDevice? = null
            
            if (usbDevices != null) {
                for (device in usbDevices.values) {
                    val vid = device.vendorId
                    val pid = device.productId
                    
                    // 检查是否是 USB 网卡设备（RTL8812AU/BU 等）
                    val isUsbNetworkDevice = vid == 0x0bda || // Realtek (RTL8812AU/BU)
                                            vid == 0x2357 || // TP-Link
                                            vid == 0x148f || // Ralink
                                            vid == 0x07aa || // Corega
                                            vid == 0x2001 || // D-Link
                                            vid == 0x0fe6 || // JCG
                                            vid == 0x0b95 || // ASIX
                                            vid == 0x0df6 || // Sitecom
                                            vid == 0x04e8    // Samsung
                    
                    if (isUsbNetworkDevice) {
                        // 检查权限（使用安全调用）
                        if (usbManager?.hasPermission(device) == true) {
                            foundUsbNetworkDevice = device
                            android.util.Log.d("MainActivity", "✅ [WfbNgLink] 找到 USB 网卡设备: ${device.deviceName}, VID=0x${vid.toString(16)}, PID=0x${pid.toString(16)}")
                            break
                        } else {
                            android.util.Log.w("MainActivity", "⚠️ [WfbNgLink] USB 网卡设备需要权限: ${device.deviceName}")
                        }
                    }
                }
            }
            
            // 6. 重新启动设备
            // 再次检查wfbNgLink是否为null（可能在等待过程中被其他线程设为null）
            val linkToStart = wfbNgLink
            if (foundUsbNetworkDevice != null && linkToStart != null) {
                try {
                    // 读取带宽设置（默认20 MHz）
                    val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                    val bandWidth = getBandWidthFromPrefs(prefs)
                    android.util.Log.d("MainActivity", "📡 [WfbNgLink] 重新启动设备: ${foundUsbNetworkDevice.deviceName}, 信道=$currentWfbChannel, 带宽=$bandWidth MHz")
                    linkToStart.start(currentWfbChannel, bandWidth, foundUsbNetworkDevice)
                    
                    // 关键优化：使用轮询机制检查设备状态，而不是固定等待
                    // 优化：每200ms检查一次，最多等待5秒，如果设备提前就绪则立即继续
                    android.util.Log.d("MainActivity", "⏳ [WfbNgLink] 等待设备重新初始化完成（轮询检查，最多5秒，包含上电序列和 EFUSE 读取时间）...")
                    var deviceReady = false
                    var pollCount = 0
                    val maxPollCount = 25 // 25 * 200ms = 5秒
                    
                    while (pollCount < maxPollCount && !deviceReady) {
                        delay(200) // 每200ms检查一次
                        pollCount++
                        if (linkToStart.isRunning()) {
                            deviceReady = true
                            val elapsedTime = pollCount * 200
                            android.util.Log.d("MainActivity", "✅ [WfbNgLink] 设备已就绪（${elapsedTime}ms，轮询 ${pollCount} 次）")
                        }
                    }
                    
                    // 检查启动是否成功
                    if (linkToStart.isRunning()) {
                        isWfbNgLinkStarted = true
                        currentUsbDevice = foundUsbNetworkDevice
                        android.util.Log.d("MainActivity", "✅ [WfbNgLink] 设备已重新启动并正在运行")
                        android.util.Log.d("MainActivity", "💡 [WfbNgLink] 注意：如果日志中出现 EFUSE 读取超时，设备会使用默认值继续运行")
                    } else {
                        android.util.Log.w("MainActivity", "⚠️ [WfbNgLink] 设备重新启动后未运行，可能上电序列失败")
                        isWfbNgLinkStarted = false
                        currentUsbDevice = null
                    }
                } catch (e: Exception) {
                    android.util.Log.e("MainActivity", "❌ [WfbNgLink] 重新启动设备失败: ${e.message}", e)
                    // 确保状态一致
                    isWfbNgLinkStarted = false
                    currentUsbDevice = null
                    // 不重新抛出异常，记录错误并返回
                }
            } else {
                if (foundUsbNetworkDevice == null) {
                    android.util.Log.w("MainActivity", "⚠️ [WfbNgLink] 未找到 USB 网卡设备")
                }
                if (linkToStart == null) {
                    android.util.Log.w("MainActivity", "⚠️ [WfbNgLink] 对象为 null，无法重新启动")
                }
            }
            
            android.util.Log.d("MainActivity", "✅ [WfbNgLink] 重新初始化完成")
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [WfbNgLink] 重新Initialization failed: ${e.message}", e)
            // 确保状态一致
            isWfbNgLinkStarted = false
            currentUsbDevice = null
        }
    }
    
    /// 启动 VPN 服务（参考 PixelPilot startVpnService()）
    /// 已禁用：不再请求VPN权限，避免弹出VPN权限请求弹窗
    private fun startVpnService() {
        // VPN服务已禁用，不再请求权限
        android.util.Log.d("MainActivity", "💡 [VPN] VPN服务已禁用，跳过权限请求")
        // val VPN_REQUEST_CODE = 100
        // val intent = android.net.VpnService.prepare(this)
        // if (intent != null) {
        //     // 需要用户授权VPN权限
        //     startActivityForResult(intent, VPN_REQUEST_CODE)
        // } else {
        //     // 已有权限，直接启动服务
        //     val serviceIntent = Intent(this, WfbNgVpnService::class.java)
        //     startService(serviceIntent)
        //     android.util.Log.d("MainActivity", "✅ [VPN] VPN服务已启动")
        // }
    }
    
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == 100) {  // VPN_REQUEST_CODE
            if (resultCode == RESULT_OK) {
                // VPN权限已授予，启动VPN服务
                val serviceIntent = Intent(this, WfbNgVpnService::class.java)
                startService(serviceIntent)
                android.util.Log.d("MainActivity", "✅ [VPN] VPN权限已授予，服务已启动")
            } else {
                // VPN权限未授予
                android.util.Log.e("MainActivity", "❌ [VPN] VPN权限未授予")
            }
        }
    }
    
    // ========== GPU监控方法 ==========
    /**
     * 检查GPU占用情况（通过系统API）
     * 在缓冲区阻塞时调用此方法进行诊断
     */
    private fun checkGpuUsage(): Map<String, Any> {
        val gpuInfo = mutableMapOf<String, Any>()
        
        try {
            // 方案1：通过ActivityManager检查运行中的应用
            val activityManager = getSystemService(Context.ACTIVITY_SERVICE) as android.app.ActivityManager
            val runningApps = activityManager.runningAppProcesses
            
            // 统计可能占用GPU的应用
            val gpuIntensiveApps = mutableListOf<String>()
            runningApps?.forEach { processInfo ->
                // 检查是否有其他视频/游戏应用在运行
                val processName = processInfo.processName.lowercase()
                if (processName.contains("video") || processName.contains("game") || 
                    processName.contains("camera") || processName.contains("gallery")) {
                    if (processName != packageName) {
                        gpuIntensiveApps.add(processName)
                    }
                }
            }
            
            gpuInfo["runningGpuIntensiveApps"] = gpuIntensiveApps.size
            gpuInfo["gpuIntensiveAppNames"] = gpuInfo
            
            // 方案2：检查内存使用情况（间接反映GPU压力）
            val memInfo = android.app.ActivityManager.MemoryInfo()
            activityManager.getMemoryInfo(memInfo)
            gpuInfo["totalMemoryMB"] = memInfo.totalMem / (1024 * 1024)
            gpuInfo["availableMemoryMB"] = memInfo.availMem / (1024 * 1024)
            gpuInfo["lowMemory"] = memInfo.lowMemory
            gpuInfo["thresholdMB"] = memInfo.threshold / (1024 * 1024)
            
            // 方案3：检查系统负载（通过Runtime）
            val runtime = Runtime.getRuntime()
            // 修复：maxMemory() 可能返回 Long.MAX_VALUE，需要检查并处理
            val maxMemory = runtime.maxMemory()
            val maxMemoryMB: Any = if (maxMemory != Long.MAX_VALUE && maxMemory > 0) {
                maxMemory / (1024 * 1024)
            } else {
                // 如果 maxMemory 无效，使用 totalMemory 作为估算值
                val totalMem = runtime.totalMemory()
                if (totalMem > 0) {
                    (totalMem * 4) / (1024 * 1024) // 估算为 totalMemory 的 4 倍
                } else {
                    -1L // 使用 -1 表示未知，而不是 null
                }
            }
            gpuInfo["maxMemoryMB"] = maxMemoryMB
            gpuInfo["totalMemoryJvmMB"] = runtime.totalMemory() / (1024 * 1024)
            gpuInfo["freeMemoryJvmMB"] = runtime.freeMemory() / (1024 * 1024)
            gpuInfo["usedMemoryJvmMB"] = (runtime.totalMemory() - runtime.freeMemory()) / (1024 * 1024)
            
            android.util.Log.d("MainActivity", "📊 [GPU监控] 运行中GPU密集型应用: ${gpuIntensiveApps.size} 个")
            android.util.Log.d("MainActivity", "📊 [GPU监控] 系统内存: 总计=${gpuInfo["totalMemoryMB"]}MB, 可用=${gpuInfo["availableMemoryMB"]}MB, 低内存=${gpuInfo["lowMemory"]}")
            val maxMemMB = gpuInfo["maxMemoryMB"]
            val maxMemMBStr = if (maxMemMB is Long && maxMemMB >= 0) "${maxMemMB}MB" else "未知"
            android.util.Log.d("MainActivity", "📊 [GPU监控] JVM内存: 最大=$maxMemMBStr, 已用=${gpuInfo["usedMemoryJvmMB"]}MB")
            
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [GPU监控] 获取GPU信息失败: ${e.message}", e)
            gpuInfo["error"] = e.message ?: "Unknown error"
        }
        
        return gpuInfo
    }

    private fun captureOpenIpcSnapshotPng(surface: Surface): ByteArray? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) {
            return null
        }
        val w = openIpcVideoWidth.coerceAtLeast(1)
        val h = openIpcVideoHeight.coerceAtLeast(1)
        val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val latch = CountDownLatch(1)
        var copyResult = PixelCopy.ERROR_UNKNOWN
        PixelCopy.request(
            surface,
            bitmap,
            { result ->
                copyResult = result
                latch.countDown()
            },
            android.os.Handler(android.os.Looper.getMainLooper()),
        )
        latch.await(3, TimeUnit.SECONDS)
        if (copyResult != PixelCopy.SUCCESS) {
            bitmap.recycle()
            return null
        }
        return try {
            ByteArrayOutputStream().use { out ->
                if (!bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)) {
                    null
                } else {
                    out.toByteArray()
                }
            }
        } finally {
            bitmap.recycle()
        }
    }
    
    // ========== 方案2：直接 SurfaceView（绕过 PlatformView，解决 Android 11 兼容性问题） ==========

    private fun handleOpenIpcVideoRatioChanged(videoW: Int, videoH: Int) {
        if (videoW > 0 && videoH > 0) {
            openIpcVideoWidth = videoW
            openIpcVideoHeight = videoH
            try {
                openIpcTextureEntry?.surfaceTexture()?.setDefaultBufferSize(videoW, videoH)
            } catch (e: Exception) {
                android.util.Log.w("MainActivity", "⚠️ 更新 Texture 缓冲区尺寸失败: ${e.message}")
            }
        }
        markOpenIpcTextureFrameAvailable()
        runOnUiThread {
            try {
                openIpcChannel?.invokeMethod("onVideoRatioChanged", mapOf(
                    "width" to videoW,
                    "height" to videoH
                ))
            } catch (e: Exception) {
                android.util.Log.e("MainActivity", "❌ 发送视频比例失败: ${e.message}", e)
            }
        }
    }

    private fun handleOpenIpcDecodingInfoChanged(decodingInfo: DecodingInfo) {
        markOpenIpcTextureFrameAvailable()
        runOnUiThread {
            try {
                openIpcChannel?.invokeMethod("onDecodingInfoChanged", mapOf(
                    "currentFPS" to decodingInfo.currentFPS,
                    "currentKiloBitsPerSecond" to decodingInfo.currentKiloBitsPerSecond,
                    "avgParsingTime_ms" to decodingInfo.avgParsingTime_ms,
                    "avgWaitForInputBTime_ms" to decodingInfo.avgWaitForInputBTime_ms,
                    "avgHWDecodingTime_ms" to decodingInfo.avgHWDecodingTime_ms
                ))
            } catch (e: Exception) {
                android.util.Log.e("MainActivity", "❌ 发送解码统计信息失败: ${e.message}", e)
            }
        }
    }

    private fun markOpenIpcTextureFrameAvailable() {
        val engine = flutterEngine ?: return
        val entry = openIpcTextureEntry ?: return
        try {
            val jniField = FlutterEngine::class.java.getDeclaredField("flutterJNI")
            jniField.isAccessible = true
            val jni = jniField.get(engine) as FlutterJNI
            jni.markTextureFrameAvailable(entry.id())
        } catch (e: Exception) {
            android.util.Log.w("MainActivity", "⚠️ markTextureFrameAvailable 失败: ${e.message}")
        }
    }

    /// Android 11 OpenIPC：创建 Flutter 可合成的 SurfaceTexture，顶栏/HUD/地图可叠在画面上。
    private fun createOpenIpcFlutterTexture(width: Int, height: Int): Long {
        removeDirectSurfaceView()
        val existing = openIpcTextureEntry
        val existingSurface = openIpcTextureSurface
        if (existing != null && existingSurface != null && existingSurface.isValid) {
            val w = width.coerceAtLeast(1)
            val h = height.coerceAtLeast(1)
            try {
                existing.surfaceTexture().setDefaultBufferSize(w, h)
            } catch (_: Exception) {
            }
            surfaceRegistry[OPENIPC_FLUTTER_TEXTURE_VIEW_ID] = existingSurface
            currentActiveViewId = OPENIPC_FLUTTER_TEXTURE_VIEW_ID
            android.util.Log.d("MainActivity", "✅ [OpenIPC Texture] 复用 textureId=${existing.id()}")
            return existing.id()
        }
        disposeOpenIpcFlutterTexture()
        val engine = flutterEngine ?: throw IllegalStateException("FlutterEngine 未就绪")
        val w = width.coerceAtLeast(1)
        val h = height.coerceAtLeast(1)
        val entry = engine.renderer.createSurfaceTexture()
        val surfaceTexture = entry.surfaceTexture()
        surfaceTexture.setDefaultBufferSize(w, h)
        val surface = Surface(surfaceTexture)
        openIpcTextureEntry = entry
        openIpcTextureSurface = surface
        surfaceRegistry[OPENIPC_FLUTTER_TEXTURE_VIEW_ID] = surface
        currentActiveViewId = OPENIPC_FLUTTER_TEXTURE_VIEW_ID
        android.util.Log.d("MainActivity", "✅ [OpenIPC Texture] 已创建 textureId=${entry.id()} ${w}x$h")
        return entry.id()
    }

    private fun disposeOpenIpcFlutterTexture() {
        val viewId = OPENIPC_FLUTTER_TEXTURE_VIEW_ID
        surfaceRegistry.remove(viewId)
        if (currentActiveViewId == viewId) {
            currentActiveViewId = null
        }
        try {
            openIpcTextureSurface?.release()
        } catch (e: Exception) {
            android.util.Log.w("MainActivity", "⚠️ 释放 OpenIPC Texture Surface 失败: ${e.message}")
        }
        openIpcTextureSurface = null
        try {
            openIpcTextureEntry?.release()
        } catch (e: Exception) {
            android.util.Log.w("MainActivity", "⚠️ 释放 OpenIPC TextureEntry 失败: ${e.message}")
        }
        openIpcTextureEntry = null
    }
    
    /// 创建直接 SurfaceView（使用 WindowManager 添加到窗口，完全绕过 PlatformView）
    /// 坐标由 Flutter 画面区传入（已扣除顶部控制条），与高版本小窗/全屏矩形对齐。
    private fun createDirectSurfaceView(x: Int, y: Int, width: Int, height: Int) {
        val safeWidth = width.coerceAtLeast(1)
        val safeHeight = height.coerceAtLeast(1)
        
        android.util.Log.d("MainActivity", "📹 [方案2] 创建直接 SurfaceView:")
        android.util.Log.d("MainActivity", "   Flutter物理像素: x=$x, y=$y, width=$safeWidth, height=$safeHeight")
        
        // 如果已存在，先移除
        if (directSurfaceContainer != null || directSurfaceView != null) {
            android.util.Log.w("MainActivity", "⚠️ [方案2] 直接 SurfaceView 已存在，先移除")
            removeDirectSurfaceView()
        }
        
        // 初始化 WindowManager
        if (windowManager == null) {
            windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        }
        
        // 创建容器 FrameLayout（包含 SurfaceView 和 FPS 覆盖层）
        // 不再画第二套白边窗口框，边框由 Flutter 高版本样式负责。
        directSurfaceContainer = FrameLayout(this)
        directSurfaceContainer!!.setBackgroundColor(Color.BLACK)
        val cornerRadius = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, 6f, resources.displayMetrics)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            directSurfaceContainer!!.clipToOutline = true
            directSurfaceContainer!!.outlineProvider = object : ViewOutlineProvider() {
                override fun getOutline(view: View, outline: Outline) {
                    outline.setRoundRect(0, 0, view.width, view.height, cornerRadius)
                }
            }
        }
        
        // 创建 SurfaceView
        directSurfaceView = SurfaceView(this)
        directSurfaceHolder = directSurfaceView!!.holder
        
        // 修复：为 SurfaceView 添加圆角裁剪，使其与 AndroidView 样式一致
        // SurfaceView 需要设置 clipToOutline 才能正确显示圆角
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            val surfaceCornerRadius = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, 6f, resources.displayMetrics)
            directSurfaceView!!.clipToOutline = true
            // 使用 post 确保在布局完成后设置 outline
            directSurfaceView!!.post {
                directSurfaceView!!.outlineProvider = object : ViewOutlineProvider() {
                    override fun getOutline(view: View, outline: Outline) {
                        // 修复：SurfaceView 需要完全填满容器，圆角与容器边框对齐（不留边框空间）
                        // 这样背景黑色部分也会跟随圆角
                        outline.setRoundRect(0, 0, view.width, view.height, surfaceCornerRadius)
                    }
                }
            }
        }
        
        // 将 SurfaceView 添加到容器
        val surfaceLayoutParams = FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT,
            FrameLayout.LayoutParams.MATCH_PARENT
        )
        directSurfaceContainer!!.addView(directSurfaceView, surfaceLayoutParams)
        
        // 创建 UI 覆盖层
        createVideoWindowOverlay()
        
        // 拖动/缩放/按钮由 Flutter 顶部栏处理，原生窗只接收双击（全屏切 HUD）。
        directSurfaceContainer!!.setOnTouchListener { _, event ->
            handleVideoWindowTouch(event)
        }
        android.util.Log.d("MainActivity", "✅ [方案2] 已设置触摸监听（仅双击，位置由 Flutter 驱动）")
        
        // 设置 SurfaceHolder 回调
        directSurfaceHolder?.addCallback(object : SurfaceHolder.Callback {
            override fun surfaceCreated(holder: SurfaceHolder) {
                android.util.Log.d("MainActivity", "✅ [方案2] Surface 已创建")
                val surface = holder.surface
                if (surface.isValid) {
                    // 注册 Surface（使用固定的 viewId = -1 表示直接 SurfaceView）
                    val directViewId = -1
                    surfaceRegistry[directViewId] = surface
                    currentActiveViewId = directViewId
                    android.util.Log.d("MainActivity", "✅ [方案2] Surface 已注册: viewId=$directViewId")
                    
                    // 如果 VideoPlayer 已就绪，立即启动
                    if (videoPlayer != null && wfbNgLink != null && wfbNgLink!!.isRunning()) {
                        try {
                            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                            val codec = prefs.getString("flutter.video_openipc_codec", "h265") ?: "h265"
                            tryStartVideoPlayer(surface, directViewId, "createDirectSurfaceView")
                            android.util.Log.d("MainActivity", "✅ [方案2] VideoPlayer 已启动")
                        } catch (e: Exception) {
                            android.util.Log.e("MainActivity", "❌ [方案2] Failed to start VideoPlayer: ${e.message}", e)
                        }
                    } else {
                        android.util.Log.d("MainActivity", "💡 [方案2] VideoPlayer 或 WfbNgLink 未就绪，等待就绪后自动启动")
                    }
                } else {
                    android.util.Log.e("MainActivity", "❌ [方案2] Surface 无效")
                }
            }
            
            override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) {
                android.util.Log.d("MainActivity", "🔄 [方案2] Surface 尺寸变化: ${width}x${height}")
                val surface = holder.surface
                if (surface.isValid) {
                    val directViewId = -1
                    refreshVideoSurface(surface, directViewId, width, height, "createDirectSurfaceView-surfaceChanged")
                }
            }
            
            override fun surfaceDestroyed(holder: SurfaceHolder) {
                android.util.Log.d("MainActivity", "🔌 [方案2] Surface 已销毁")
                val directViewId = -1
                surfaceRegistry.remove(directViewId)
                if (currentActiveViewId == directViewId) {
                    currentActiveViewId = null
                }
            }
        })
        
        // 设置 SurfaceView 参数
        // 修复：使用 OPAQUE 格式，确保视频背景不透明，可以正常显示视频
        // TRANSLUCENT 会导致视频背景透明，无法看到视频内容
        directSurfaceView!!.holder.setFormat(PixelFormat.OPAQUE)
        directSurfaceView!!.holder.setKeepScreenOn(true)
        // 修复：不设置 setZOrderOnTop，让覆盖层按钮可以显示在 SurfaceView 之上
        // 覆盖层会通过 FrameLayout 的层级关系自动显示在最上层
        // directSurfaceView!!.setZOrderOnTop(true)  // 已禁用，避免覆盖层被遮挡
        
        // 创建 WindowManager.LayoutParams
        // 注意：使用调整后的坐标（窗口坐标）
        val params = WindowManager.LayoutParams(
            safeWidth,
            safeHeight,
            WindowManager.LayoutParams.TYPE_APPLICATION,
            WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
            WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS or
            WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED,
            PixelFormat.TRANSLUCENT
        )
        params.gravity = Gravity.TOP or Gravity.START
        params.x = x
        params.y = y
        android.util.Log.d("MainActivity", "📹 [方案2] 窗口位置: x=${params.x}, y=${params.y}, ${safeWidth}x${safeHeight}")
        
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            params.type = WindowManager.LayoutParams.TYPE_APPLICATION
        }
        
        surfaceViewParams = params
        
        // 添加到 WindowManager（使用容器而不是 SurfaceView）
        try {
            windowManager?.addView(directSurfaceContainer, params)
            isDirectSurfaceViewVisible = true
            android.util.Log.d("MainActivity", "✅ [方案2] 视频窗口容器已添加到窗口")
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [方案2] 添加视频窗口容器到窗口失败: ${e.message}", e)
            // 如果 TYPE_APPLICATION 失败，尝试使用 TYPE_APPLICATION_OVERLAY（需要权限）
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                try {
                    params.type = WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
                    windowManager?.addView(directSurfaceContainer, params)
                    isDirectSurfaceViewVisible = true
                    android.util.Log.d("MainActivity", "✅ [方案2] 视频窗口容器已添加到窗口（使用 TYPE_APPLICATION_OVERLAY）")
                } catch (e2: Exception) {
                    android.util.Log.e("MainActivity", "❌ [方案2] 使用 TYPE_APPLICATION_OVERLAY 也失败: ${e2.message}", e2)
                    directSurfaceContainer = null
                    directSurfaceView = null
                    directSurfaceHolder = null
                    surfaceViewParams = null
                }
            } else {
                directSurfaceContainer = null
                directSurfaceView = null
                directSurfaceHolder = null
                surfaceViewParams = null
            }
        }
    }
    
    /// 更新直接 SurfaceView 的位置和大小（跟随 Flutter 画面区）
    private fun updateDirectSurfaceView(x: Int, y: Int, width: Int, height: Int) {
        if (directSurfaceContainer == null || surfaceViewParams == null) {
            android.util.Log.w("MainActivity", "⚠️ [方案2] 视频窗口容器不存在，无法更新")
            return
        }

        val safeWidth = width.coerceAtLeast(1)
        val safeHeight = height.coerceAtLeast(1)
        surfaceViewParams!!.gravity = Gravity.TOP or Gravity.START
        surfaceViewParams!!.x = x
        surfaceViewParams!!.y = y
        surfaceViewParams!!.width = safeWidth
        surfaceViewParams!!.height = safeHeight
        videoWindowPosition = Pair(x, y)
        videoWindowSize = Pair(safeWidth, safeHeight)

        android.util.Log.d("MainActivity", "🔄 [方案2] 更新视频窗口: x=$x, y=$y, ${safeWidth}x$safeHeight")
        
        try {
            windowManager?.updateViewLayout(directSurfaceContainer, surfaceViewParams)
            if (videoWindowState != "minimized") {
                directSurfaceContainer!!.visibility = View.VISIBLE
            }
            android.util.Log.d("MainActivity", "✅ [方案2] 视频窗口已更新")
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [方案2] 更新视频窗口失败: ${e.message}", e)
        }
    }
    
    /// 移除直接 SurfaceView
    private fun removeDirectSurfaceView() {
        // 移除恢复按钮（如果存在）
        removeRestoreButton()
        if (directSurfaceContainer == null && directSurfaceView == null) {
            android.util.Log.d("MainActivity", "💡 [方案2] 视频窗口不存在，无需移除")
            return
        }
        
        android.util.Log.d("MainActivity", "🔌 [方案2] 移除直接 SurfaceView")
        
        try {
            // 停止 VideoPlayer（如果正在使用这个 Surface）
            val directViewId = -1
            if (currentActiveViewId == directViewId && videoPlayer != null) {
                try {
                    videoPlayer?.stopAndRemoveReceiverDecoder()
                    android.util.Log.d("MainActivity", "✅ [方案2] VideoPlayer 已停止")
                } catch (e: Exception) {
                    android.util.Log.w("MainActivity", "⚠️ [方案2] 停止 VideoPlayer 失败: ${e.message}")
                }
            }
            
            // 移除 Surface 注册
            surfaceRegistry.remove(directViewId)
            if (currentActiveViewId == directViewId) {
                currentActiveViewId = null
            }
            
            // 从 WindowManager 移除（使用容器）
            if (directSurfaceContainer != null) {
                windowManager?.removeView(directSurfaceContainer)
            } else if (directSurfaceView != null) {
                windowManager?.removeView(directSurfaceView)
            }
            android.util.Log.d("MainActivity", "✅ [方案2] 视频窗口已从窗口移除")
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [方案2] 移除视频窗口失败: ${e.message}", e)
        } finally {
            directSurfaceContainer = null
            directSurfaceView = null
            directSurfaceHolder = null
            surfaceViewParams = null
            isDirectSurfaceViewVisible = false
            overlayFpsText = null
            overlayLatencyText = null
            overlayStatusText = null
            overlayLoadingView = null
        }
    }
    
    /// 创建视频窗口 UI 覆盖层
    private fun createVideoWindowOverlay() {
        if (directSurfaceContainer == null) return
        
        val container = directSurfaceContainer!!
        
        // 创建覆盖层容器
        val overlayContainer = FrameLayout(this)
        overlayContainer.setBackgroundColor(Color.TRANSPARENT)
        
        // 创建信息显示区域（左上角）
        val infoContainer = LinearLayout(this)
        infoContainer.orientation = LinearLayout.VERTICAL
        infoContainer.setPadding(
            TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, 8f, resources.displayMetrics).toInt(),
            TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, 8f, resources.displayMetrics).toInt(),
            0, 0
        )
        // 修复：信息容器背景设置为透明，只显示文字
        infoContainer.setBackgroundColor(Color.TRANSPARENT)
        
        // FPS 显示
        overlayFpsText = TextView(this)
        overlayFpsText!!.setTextColor(Color.WHITE)
        overlayFpsText!!.textSize = 11f
        overlayFpsText!!.typeface = Typeface.DEFAULT_BOLD
        overlayFpsText!!.setShadowLayer(4f, 0f, 1f, Color.BLACK)
        overlayFpsText!!.text = "帧率 0.0"
        infoContainer.addView(overlayFpsText)
        
        // 延迟显示
        overlayLatencyText = TextView(this)
        overlayLatencyText!!.setTextColor(Color.WHITE)
        overlayLatencyText!!.textSize = 11f
        overlayLatencyText!!.typeface = Typeface.DEFAULT_BOLD
        overlayLatencyText!!.setShadowLayer(4f, 0f, 1f, Color.BLACK)
        overlayLatencyText!!.text = "延迟 0.0 ms"
        infoContainer.addView(overlayLatencyText)
        
        // 连接状态显示
        overlayStatusText = TextView(this)
        overlayStatusText!!.setTextColor(Color.rgb(255, 165, 0)) // 橙色 (ORANGE)
        overlayStatusText!!.textSize = 11f
        overlayStatusText!!.typeface = Typeface.DEFAULT
        overlayStatusText!!.text = "Connecting"
        infoContainer.addView(overlayStatusText)
        
        // 加载视图
        overlayLoadingView = View(this)
        overlayLoadingView!!.setBackgroundColor(Color.argb(76, 0, 0, 0)) // 30% 黑色
        overlayLoadingView!!.visibility = View.GONE
        
        // 添加信息容器到覆盖层
        val infoParams = FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.WRAP_CONTENT,
            FrameLayout.LayoutParams.WRAP_CONTENT,
            Gravity.TOP or Gravity.START
        )
        overlayContainer.addView(infoContainer, infoParams)
        
        // 添加加载视图
        val loadingParams = FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT,
            FrameLayout.LayoutParams.MATCH_PARENT
        )
        overlayContainer.addView(overlayLoadingView, loadingParams)
        
        // 添加覆盖层到容器（仅 FPS/延迟/状态，控制按钮走 Flutter 高版本顶部栏）
        val overlayParams = FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT,
            FrameLayout.LayoutParams.MATCH_PARENT
        )
        container.addView(overlayContainer, overlayParams)
        overlayContainer.isClickable = false
        overlayContainer.isFocusable = false
        
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            overlayContainer.elevation = 10f
        }
    }
    
    /// 创建最小化恢复按钮（参考 AndroidView 的实现）
    private fun createRestoreButton() {
        // 如果已存在，先移除
        removeRestoreButton()
        
        android.util.Log.d("MainActivity", "📹 [恢复按钮] 创建最小化恢复按钮")
        // 创建恢复按钮容器
        restoreButtonContainer = FrameLayout(this)
        restoreButtonContainer!!.setBackgroundColor(Color.TRANSPARENT)
        
        // 创建恢复按钮
        val restoreButton = ImageButton(this)
        restoreButton.setImageResource(android.R.drawable.ic_menu_view)
        restoreButton.setBackgroundColor(Color.argb(204, 33, 150, 243)) // 蓝色背景，80% 不透明
        restoreButton.setColorFilter(Color.WHITE)
        restoreButton.setPadding(
            TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, 16f, resources.displayMetrics).toInt(),
            TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, 16f, resources.displayMetrics).toInt(),
            TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, 16f, resources.displayMetrics).toInt(),
            TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, 16f, resources.displayMetrics).toInt()
        )
        restoreButton.setOnClickListener {
            android.util.Log.d("MainActivity", "✅ [恢复按钮] 恢复按钮被点击，恢复视频窗口")
            videoWindowState = "normal"
            isStateChangedByUser = true  // 标记为用户操作，阻止状态同步覆盖
            // 修复：恢复时，强制设置为屏幕最左下角
            val displayMetricsForRestore = android.util.DisplayMetrics()
            windowManager?.defaultDisplay?.getRealMetrics(displayMetricsForRestore)
            val defaultWidth = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, 200f, resources.displayMetrics).toInt()
            val defaultHeight = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, 150f, resources.displayMetrics).toInt()
            if (surfaceViewParams != null) {
                surfaceViewParams!!.width = if (videoWindowSize != null) videoWindowSize!!.first else defaultWidth
                surfaceViewParams!!.height = if (videoWindowSize != null) videoWindowSize!!.second else defaultHeight
                surfaceViewParams!!.x = 0  // 强制设置为屏幕最左侧
                surfaceViewParams!!.y = displayMetricsForRestore.heightPixels - surfaceViewParams!!.height  // 屏幕最底部
                try {
                    windowManager?.updateViewLayout(directSurfaceContainer, surfaceViewParams)
                } catch (e: Exception) {
                    android.util.Log.e("MainActivity", "❌ [恢复按钮] 更新窗口位置失败: ${e.message}", e)
                }
            }
            directSurfaceContainer!!.visibility = View.VISIBLE
            removeRestoreButton()
            // 通知 Flutter 端
            notifyFlutterWindowStateChanged("normal")
            // 修复：延迟重置标志，确保状态同步不会立即覆盖
            android.os.Handler(android.os.Looper.getMainLooper()).postDelayed({
                isStateChangedByUser = false
            }, 1000)  // 1秒后重置，允许后续的状态同步
        }
        
        // 设置按钮大小（60x60 dp，参考 AndroidView 的实现）
        val buttonSize = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, 60f, resources.displayMetrics).toInt()
        val buttonParams = FrameLayout.LayoutParams(buttonSize, buttonSize)
        buttonParams.gravity = Gravity.BOTTOM or Gravity.START
        // 修复：按钮放在最左下角，左边距为0
        buttonParams.setMargins(
            0,  // 左边距为0，屏幕最左侧
            0,
            0,
            TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, 20f, resources.displayMetrics).toInt()
        )
        restoreButtonContainer!!.addView(restoreButton, buttonParams)
        
        // 创建 WindowManager.LayoutParams
        val displayMetrics = android.util.DisplayMetrics()
        windowManager?.defaultDisplay?.getRealMetrics(displayMetrics)
        
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            } else {
                @Suppress("DEPRECATION")
                WindowManager.LayoutParams.TYPE_PHONE
            },
            WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
            WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED,
            PixelFormat.TRANSLUCENT
        )
        
        // 修复：设置按钮位置为屏幕最左下角
        // 对于 WindowManager.LayoutParams，使用 Gravity.NO_GRAVITY 或 Gravity.TOP|Gravity.START
        // 然后 x 和 y 就是相对于屏幕左上角的绝对坐标
        params.gravity = Gravity.TOP or Gravity.START
        params.x = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, 20f, resources.displayMetrics).toInt()  // 左边距20dp，与AndroidView一致
        params.y = displayMetrics.heightPixels - buttonSize - TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, 20f, resources.displayMetrics).toInt()  // 底部边距20dp
        android.util.Log.d("MainActivity", "📹 [恢复按钮] 按钮位置设置为屏幕左下角: x=${params.x}, y=${params.y}, 屏幕高度=${displayMetrics.heightPixels}, 按钮大小=$buttonSize")
        
        // Android 8.0+ 尝试使用 TYPE_APPLICATION（不需要权限）
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            params.type = WindowManager.LayoutParams.TYPE_APPLICATION
        }
        
        restoreButtonParams = params
        
        // 添加到 WindowManager
        try {
            windowManager?.addView(restoreButtonContainer, params)
            android.util.Log.d("MainActivity", "✅ [恢复按钮] 恢复按钮已添加到窗口")
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [恢复按钮] 添加恢复按钮失败: ${e.message}", e)
            // 如果 TYPE_APPLICATION 失败，尝试使用 TYPE_APPLICATION_OVERLAY
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                try {
                    params.type = WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
                    windowManager?.addView(restoreButtonContainer, params)
                    android.util.Log.d("MainActivity", "✅ [恢复按钮] 恢复按钮已添加到窗口（使用 TYPE_APPLICATION_OVERLAY）")
                } catch (e2: Exception) {
                    android.util.Log.e("MainActivity", "❌ [恢复按钮] 使用 TYPE_APPLICATION_OVERLAY 也失败: ${e2.message}", e2)
                    restoreButtonContainer = null
                    restoreButtonParams = null
                }
            }
        }
    }
    
    /// 移除最小化恢复按钮
    private fun removeRestoreButton() {
        if (restoreButtonContainer != null) {
            try {
                windowManager?.removeView(restoreButtonContainer)
                android.util.Log.d("MainActivity", "🗑️ [恢复按钮] 恢复按钮已移除")
            } catch (e: Exception) {
                android.util.Log.e("MainActivity", "❌ [恢复按钮] 移除恢复按钮失败: ${e.message}", e)
            }
            restoreButtonContainer = null
            restoreButtonParams = null
        }
    }
    
    /// 处理视频窗口触摸：位置/缩放由 Flutter 顶部栏驱动，这里只转发全屏双击。
    private fun handleVideoWindowTouch(event: MotionEvent): Boolean {
        if (directSurfaceContainer == null || surfaceViewParams == null) {
            return false
        }
        when (event.action) {
            MotionEvent.ACTION_UP -> {
                if (videoWindowState != "fullscreen") {
                    lastTapTime = 0
                    return false
                }
                val currentTime = System.currentTimeMillis()
                val timeSinceLastTap = currentTime - lastTapTime
                val distanceFromLastTap = kotlin.math.sqrt(
                    (event.x - lastTapX) * (event.x - lastTapX) + (event.y - lastTapY) * (event.y - lastTapY)
                )
                if (timeSinceLastTap < doubleTapTimeout && distanceFromLastTap < doubleTapDistance) {
                    notifyFlutterDoubleTap()
                    lastTapTime = 0
                    lastTapX = 0f
                    lastTapY = 0f
                    return true
                }
                lastTapTime = currentTime
                lastTapX = event.x
                lastTapY = event.y
            }
        }
        return false
    }

    /// 更新视频窗口状态（从 Flutter 端同步）。几何由 updateDirectSurfaceView 负责。
    private fun updateVideoWindowState(args: Map<*, *>?) {
        if (args == null || directSurfaceContainer == null || surfaceViewParams == null) return
        try {
            val state = args["state"] as? String
            if (state != null) {
                videoWindowState = state
                when (state) {
                    "minimized" -> {
                        directSurfaceContainer!!.visibility = View.GONE
                        removeRestoreButton()
                        showSystemUI()
                    }
                    else -> {
                        directSurfaceContainer!!.visibility = View.VISIBLE
                        removeRestoreButton()
                    }
                }
            }
            updateVideoWindowOverlay(args)
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "Failed to update video window state: ${e.message}", e)
        }
    }

    /// 隐藏系统UI（状态栏和导航栏）- 用于强制全屏
    private fun hideSystemUI() {
        try {
            runOnUiThread {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    // Android 11+ (API 30+)
                    try {
                        val controller = WindowInsetsControllerCompat(window, window.decorView)
                        controller.hide(WindowInsetsCompat.Type.systemBars())
                        controller.systemBarsBehavior = 
                            WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                        android.util.Log.d("MainActivity", "✅ [全屏] 已隐藏系统UI（Android 11+）")
                    } catch (e: Exception) {
                        android.util.Log.w("MainActivity", "⚠️ [全屏] WindowInsetsControllerCompat失败，使用旧API: ${e.message}")
                        // 降级到旧API
                        @Suppress("DEPRECATION")
                        window.decorView.systemUiVisibility = (
                            View.SYSTEM_UI_FLAG_FULLSCREEN
                            or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                            or View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                            or View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                            or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                            or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                        )
                        // 修复：添加系统UI可见性变化监听器，确保全屏时系统UI始终隐藏
                        window.decorView.setOnSystemUiVisibilityChangeListener { visibility ->
                            if (videoWindowState == "fullscreen") {
                                // 如果系统UI显示出来了，立即重新隐藏
                                if (visibility and View.SYSTEM_UI_FLAG_FULLSCREEN == 0) {
                                    android.util.Log.d("MainActivity", "⚠️ [全屏] 检测到系统UI显示，重新隐藏")
                                    android.os.Handler(android.os.Looper.getMainLooper()).postDelayed({
                                        hideSystemUI()
                                    }, 100)
                                }
                            }
                        }
                    }
                } else {
                    // Android 10 及以下
                    @Suppress("DEPRECATION")
                    window.decorView.systemUiVisibility = (
                        View.SYSTEM_UI_FLAG_FULLSCREEN
                        or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                        or View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                        or View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                        or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                        or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                    )
                    android.util.Log.d("MainActivity", "✅ [全屏] 已隐藏系统UI（Android 10及以下）")
                    // 修复：添加系统UI可见性变化监听器，确保全屏时系统UI始终隐藏
                    window.decorView.setOnSystemUiVisibilityChangeListener { visibility ->
                        if (videoWindowState == "fullscreen") {
                            // 如果系统UI显示出来了，立即重新隐藏
                            if (visibility and View.SYSTEM_UI_FLAG_FULLSCREEN == 0) {
                                android.util.Log.d("MainActivity", "⚠️ [全屏] 检测到系统UI显示，重新隐藏")
                                android.os.Handler(android.os.Looper.getMainLooper()).postDelayed({
                                    hideSystemUI()
                                }, 100)
                            }
                        }
                    }
                }
            }
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [全屏] 隐藏系统UI失败: ${e.message}", e)
        }
    }
    
    /// 显示系统UI（状态栏和导航栏）- 用于退出全屏或最小化
    private fun showSystemUI() {
        try {
            runOnUiThread {
                // 修复：清除系统UI可见性变化监听器，避免干扰
                window.decorView.setOnSystemUiVisibilityChangeListener(null)
                
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    // Android 11+ (API 30+)
                    try {
                        val controller = WindowInsetsControllerCompat(window, window.decorView)
                        controller.show(WindowInsetsCompat.Type.systemBars())
                        android.util.Log.d("MainActivity", "✅ [退出全屏/最小化] 已显示系统UI（Android 11+）")
                    } catch (e: Exception) {
                        android.util.Log.w("MainActivity", "⚠️ [退出全屏/最小化] WindowInsetsControllerCompat失败，使用旧API: ${e.message}")
                        // 降级到旧API
                        @Suppress("DEPRECATION")
                        window.decorView.systemUiVisibility = (
                            View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                            or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                            or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                        )
                    }
                } else {
                    // Android 10 及以下
                    @Suppress("DEPRECATION")
                    window.decorView.systemUiVisibility = (
                        View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                        or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                        or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                    )
                    android.util.Log.d("MainActivity", "✅ [退出全屏/最小化] 已显示系统UI（Android 10及以下）")
                }
            }
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [退出全屏/最小化] 显示系统UI失败: ${e.message}", e)
        }
    }
    
    /// 更新视频窗口 UI 覆盖层内容
    private fun updateVideoWindowOverlay(args: Map<*, *>) {
        try {
            // 更新 FPS
            val fps = (args["fps"] as? Number)?.toDouble() ?: 0.0
            overlayFpsText?.text = String.format("帧率 %.1f", fps)
            
            // 更新延迟
            val latency = (args["latency"] as? Number)?.toDouble() ?: 0.0
            overlayLatencyText?.text = String.format("延迟 %.1f ms", latency)
            
            // 更新连接状态
            val status = args["connectionStatus"] as? String ?: "未连接"
            val statusColor = (args["connectionStatusColor"] as? Number)?.toInt() ?: Color.RED
            overlayStatusText?.text = status
            overlayStatusText?.setTextColor(statusColor)
            
            // 更新加载状态
            // 修复：如果视频已经开始播放（FPS > 0），立即隐藏加载视图
            val isLoading = args["isLoading"] as? Boolean ?: false
            val shouldShowLoading = isLoading && fps <= 0.0  // 只有在加载中且视频未播放时才显示
            overlayLoadingView?.visibility = if (shouldShowLoading) View.VISIBLE else View.GONE
            
            // 如果视频已经开始播放，确保加载视图隐藏
            if (fps > 0.0 && overlayLoadingView?.visibility == View.VISIBLE) {
                overlayLoadingView?.visibility = View.GONE
                android.util.Log.d("MainActivity", "✅ [覆盖层] 视频已开始播放，隐藏加载视图 (FPS=$fps)")
            }
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [方案2] 更新 UI 覆盖层失败: ${e.message}", e)
        }
    }
    
    /// 获取状态栏高度（用于坐标转换）
    private fun getStatusBarHeight(): Int {
        var result = 0
        val resourceId = resources.getIdentifier("status_bar_height", "dimen", "android")
        if (resourceId > 0) {
            result = resources.getDimensionPixelSize(resourceId)
        }
        // 如果无法获取，尝试使用 WindowInsets
        if (result == 0 && Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val insets = window.decorView.rootWindowInsets?.getInsets(android.view.WindowInsets.Type.statusBars())
            result = insets?.top ?: 0
        }
        android.util.Log.d("MainActivity", "📏 [方案2] 状态栏高度: $result")
        return result
    }
    
    /// 方案3：通知 Flutter 端窗口位置已改变（拖动/缩放后）
    private fun notifyFlutterPositionChanged() {
        if (directSurfaceContainer == null || surfaceViewParams == null) return
        
        try {
            val screenSize = resources.displayMetrics
            val devicePixelRatio = screenSize.density
            val logicalX = surfaceViewParams!!.x / devicePixelRatio
            val logicalY = surfaceViewParams!!.y / devicePixelRatio
            val logicalWidth = surfaceViewParams!!.width / devicePixelRatio
            val logicalHeight = surfaceViewParams!!.height / devicePixelRatio
            
            // 通过 Platform Channel 通知 Flutter 端更新位置和大小
            flutterEngine?.dartExecutor?.binaryMessenger?.let { messenger ->
                val channel = MethodChannel(messenger, "com.agc.groundcontrol.openipc")
                channel.invokeMethod("onDirectSurfaceViewPositionChanged", mapOf(
                    "x" to logicalX.toDouble(),
                    "y" to logicalY.toDouble(),
                    "width" to logicalWidth.toDouble(),
                    "height" to logicalHeight.toDouble(),
                    "devicePixelRatio" to devicePixelRatio
                ))
                android.util.Log.d("MainActivity", "✅ [通知] 已通知 Flutter 端更新窗口位置: ($logicalX, $logicalY), 大小: ${logicalWidth}x${logicalHeight}")
            }
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [通知] 通知 Flutter 端失败: ${e.message}", e)
        }
    }
    
    /// 通知 Flutter 端双击事件（全屏时切换UI覆盖层）
    private fun notifyFlutterDoubleTap() {
        try {
            flutterEngine?.dartExecutor?.binaryMessenger?.let { messenger ->
                val channel = MethodChannel(messenger, "com.agc.groundcontrol.openipc")
                channel.invokeMethod("onDirectSurfaceViewDoubleTap", null)
                android.util.Log.d("MainActivity", "✅ [双击事件] 已通知 Flutter 端")
            }
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [双击事件] 通知 Flutter 端失败: ${e.message}", e)
        }
    }
    
    /// 方案2：通知 Flutter 端窗口状态已改变（最小化/全屏）
    private fun notifyFlutterWindowStateChanged(state: String) {
        try {
            flutterEngine?.dartExecutor?.binaryMessenger?.let { messenger ->
                val channel = MethodChannel(messenger, "com.agc.groundcontrol.openipc")
                channel.invokeMethod("onDirectSurfaceViewStateChanged", mapOf(
                    "state" to state
                ))
                android.util.Log.d("MainActivity", "✅ [通知] 已通知 Flutter 端更新窗口状态: $state")
            }
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "❌ [通知] 通知 Flutter 端状态变化失败: ${e.message}", e)
        }
    }
}
