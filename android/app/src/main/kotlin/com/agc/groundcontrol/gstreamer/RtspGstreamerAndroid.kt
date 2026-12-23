package com.agc.groundcontrol.gstreamer

import android.content.Context
import android.graphics.Bitmap
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.PixelCopy
import android.view.Surface
import com.agc.groundcontrol.BuildConfig
import com.agc.groundcontrol.uvc.UvcDirectCaptureManager
import java.io.ByteArrayOutputStream
import java.util.concurrent.CountDownLatch
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import org.freedesktop.gstreamer.GStreamer
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterJNI
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry

/**
 * Android：与 Windows 共用 MethodChannel `com.agc.groundcontrol/rtsp_gstreamer`。
 * 须在 [android/local.properties] 配置 `gstreamer.android.root` 并重新打 APK；
 * Gradle 会将主库 .so 打入 jniLibs、插件打入 assets，首次播放前解压到 filesDir。
 */
object RtspGstreamerAndroid {
    private const val TAG = "RtspGstreamerAndroid"
    private const val CHANNEL = "com.agc.groundcontrol/rtsp_gstreamer"

    /** 3 路 pipeline 回退 + RTSP 协商 + 首帧等待；与 Dart timeoutSeconds 对齐。 */
    internal fun computeNativeStartTimeoutMs(timeoutSeconds: Int): Long {
        val t = timeoutSeconds.coerceIn(3, 60)
        return maxOf(15_000L, (t * 3L + 18L) * 1000L)
    }

    private val lock = Any()
    private var channel: MethodChannel? = null
    private var flutterEngine: FlutterEngine? = null
    private var appContext: Context? = null
    @Volatile private var nativeLibLoaded = false
    @Volatile private var gstPathsConfigured = false
    /** getRuntimeStatus 探测结果缓存（在 gstWorker 计算后写入），避免重复跨线程探测。 */
    @Volatile private var cachedRuntimeStatus: Map<String, Any?>? = null
    private var surfaceTextureEntry: TextureRegistry.SurfaceTextureEntry? = null
    private var renderSurface: Surface? = null
    private var currentUrl: String? = null
    private var currentLowLatency: Boolean = true
    private var currentForceTcp: Boolean = false
    private var currentTimeoutSeconds: Int = 10
    private var currentFrameWidth: Int = 1920
    private var currentFrameHeight: Int = 1080
    private val mainHandler = Handler(Looper.getMainLooper())
    /** 单线程执行 nativeStart，避免阻塞 Flutter 主线程（MethodChannel 在主线程）。 */
    private val gstWorker: ExecutorService =
        Executors.newSingleThreadExecutor { r ->
            Thread(r, "AgcGstRtspWorker").apply { isDaemon = true }
        }
    private val startInFlight = AtomicBoolean(false)
    /** stop 时递增，用于丢弃仍在 worker 中的过期 start。 */
    private var startGeneration = 0
    private var lastFrameNotifyMs: Long = 0L
    @Volatile private var directUvcActive = false

    private data class PreparedStart(
        val generation: Int,
        val entry: TextureRegistry.SurfaceTextureEntry,
        val surface: Surface,
    ) {
        fun release() {
            try {
                surface.release()
            } catch (_: Exception) {
            }
            try {
                entry.release()
            } catch (_: Exception) {
            }
        }
    }

    fun onNativeVideoSizeChanged(width: Int, height: Int) {
        if (width <= 0 || height <= 0) return
        synchronized(lock) {
            currentFrameWidth = width
            currentFrameHeight = height
        }
        mainHandler.post {
            synchronized(lock) {
                surfaceTextureEntry?.surfaceTexture()?.setDefaultBufferSize(width, height)
            }
            try {
                channel?.invokeMethod(
                    "onVideoSizeChanged",
                    mapOf("width" to width, "height" to height),
                    null,
                )
            } catch (e: Exception) {
                Log.w(TAG, "onVideoSizeChanged invoke failed", e)
            }
        }
    }

    /** glimagesink 写入 Surface 后须通知 Flutter 纹理刷新，否则先正常后黑屏。 */
    fun onNativeFramePresented() {
        mainHandler.post {
            notifyFlutterTextureFrameAvailable()
            val now = System.currentTimeMillis()
            if (now - lastFrameNotifyMs < 400) return@post
            lastFrameNotifyMs = now
            try {
                channel?.invokeMethod("onFrame", null, null)
            } catch (e: Exception) {
                Log.w(TAG, "onFrame invoke failed", e)
            }
        }
    }

    /** 外部 Surface 产帧时 SurfaceTexture.OnFrameAvailable 不一定触发，需显式 mark。 */
    private fun notifyFlutterTextureFrameAvailable() {
        val engine = flutterEngine ?: return
        val entry = synchronized(lock) { surfaceTextureEntry } ?: return
        val textureId = entry.id()
        try {
            val jniField = FlutterEngine::class.java.getDeclaredField("flutterJNI")
            jniField.isAccessible = true
            val jni = jniField.get(engine) as FlutterJNI
            jni.markTextureFrameAvailable(textureId)
        } catch (e: Exception) {
            Log.w(TAG, "markTextureFrameAvailable failed", e)
        }
    }

    /** GStreamer bus ERROR/EOS：通知 Dart 立即重连，避免 pipeline 已停但画面仅黑屏无反馈。 */
    fun onNativePipelineStopped(reason: String) {
        mainHandler.post {
            try {
                channel?.invokeMethod("onPipelineStopped", reason, null)
            } catch (e: Exception) {
                Log.w(TAG, "onPipelineStopped invoke failed", e)
            }
        }
    }

    /**
     * 每次 [configureFlutterEngine] 都要重新绑定。
     * USB 权限弹窗或采集卡插入会让 Activity 重建出新的 FlutterEngine；
     * 若沿用上一次的 MethodChannel，Dart 调用 start 会得到 MissingPluginException。
     */
    fun attach(engine: FlutterEngine, context: Context) {
        synchronized(lock) {
            appContext = context.applicationContext
            flutterEngine = engine
            try {
                channel?.setMethodCallHandler(null)
            } catch (_: Exception) {
            }
            val ch = MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
            ch.setMethodCallHandler { call, result ->
                when (call.method) {
                    "getRuntimeStatus" -> {
                        // 首次会触发 System.loadLibrary + gst_init，绝不能在 Flutter 主线程
                        // 同步执行（部分 ROM 上很慢甚至挂起，会卡死启动 → ANR）。
                        // 改在 gstWorker 执行并缓存结果，主线程仅回传缓存或异步结果。
                        val cached = cachedRuntimeStatus
                        if (cached != null) {
                            result.success(cached)
                        } else {
                            gstWorker.execute {
                                val status = buildRuntimeStatus()
                                cachedRuntimeStatus = status
                                mainHandler.post { result.success(status) }
                            }
                        }
                    }
                    "isAvailable" -> {
                        gstWorker.execute {
                            val ok = isRuntimeAvailable()
                            mainHandler.post { result.success(ok) }
                        }
                    }
                    "supportsRecording" -> {
                        val url = currentUrl
                        gstWorker.execute {
                            val ok = isRuntimeAvailable() && !url.isNullOrBlank()
                            mainHandler.post { result.success(ok) }
                        }
                    }
                    "start" -> {
                        @Suppress("UNCHECKED_CAST")
                        val args = call.arguments as? Map<String, Any?>
                        val url = args?.get("url") as? String
                        if (url.isNullOrBlank()) {
                            result.error("BAD_ARGS", "Missing url", null)
                            return@setMethodCallHandler
                        }
                        val lowLatency = args["lowLatency"] as? Boolean ?: true
                        val forceTcp = args["forceTcp"] as? Boolean ?: false
                        val timeout = (args["timeoutSeconds"] as? Number)?.toInt() ?: 10

                        if (UvcDirectCaptureManager.isDirectUvcUrl(url)) {
                            startDirectUvc(
                                engine = engine,
                                url = url,
                                lowLatency = lowLatency,
                                forceTcp = forceTcp,
                                timeout = timeout,
                                result = result,
                            )
                            return@setMethodCallHandler
                        }

                        val startTimeoutMs = computeNativeStartTimeoutMs(timeout)
                        Log.i(
                            TAG,
                            "start url=$url forceTcp=$forceTcp lowLatency=$lowLatency timeout=${timeout}s nativeDeadline=${startTimeoutMs}ms",
                        )
                        if (!startInFlight.compareAndSet(false, true)) {
                            result.error("START_BUSY", "GStreamer start already in progress", null)
                            return@setMethodCallHandler
                        }
                        var startTimedOut = false
                        val startTimeoutRunnable = Runnable {
                            if (!startInFlight.get()) return@Runnable
                            startTimedOut = true
                            synchronized(lock) {
                                startGeneration++
                            }
                            startInFlight.set(false)
                            Log.w(TAG, "nativeStart timed out (${startTimeoutMs}ms), cancelling")
                            gstWorker.execute {
                                stopLocked(invalidateInFlight = false)
                            }
                            result.error(
                                "START_TIMEOUT",
                                "GStreamer nativeStart timed out (${startTimeoutMs / 1000}s)",
                                null,
                            )
                        }
                        try {
                            val myGeneration = synchronized(lock) {
                                startGeneration++
                                startGeneration
                            }
                            val prepared = createSurfaceForStartLocked(engine, url, myGeneration)
                            mainHandler.postDelayed(startTimeoutRunnable, startTimeoutMs)
                            gstWorker.execute {
                                var code = -1
                                var nativeErr: String? = null
                                try {
                                    // 仅 teardown 旧 pipeline；勿递增 generation（已在 start 入口分配 myGeneration）
                                    stopLocked(invalidateInFlight = false)
                                    // 等待 SurfaceTexture 就绪后再绑定 glimagesink
                                    Thread.sleep(80)
                                    code = AgcGstreamerRtsp.nativeStart(
                                        url,
                                        prepared.surface,
                                        lowLatency,
                                        forceTcp,
                                        timeout,
                                    )
                                    if (code != 0) {
                                        nativeErr =
                                            AgcGstreamerRtsp.nativeLastError() ?: "nativeStart failed"
                                        Log.e(
                                            TAG,
                                            "nativeStart failed code=$code forceTcp=$forceTcp err=$nativeErr",
                                        )
                                    } else {
                                        Log.i(TAG, "nativeStart ok forceTcp=$forceTcp")
                                    }
                                } catch (t: Throwable) {
                                    nativeErr = t.message ?: t.javaClass.simpleName
                                    code = -1
                                }
                                val finalCode = code
                                val finalErr = nativeErr
                                mainHandler.post {
                                    mainHandler.removeCallbacks(startTimeoutRunnable)
                                    if (startTimedOut) {
                                        prepared.release()
                                        return@post
                                    }
                                    startInFlight.set(false)
                                    synchronized(lock) {
                                        if (prepared.generation != startGeneration) {
                                            prepared.release()
                                            result.error(
                                                "START_CANCELLED",
                                                "GStreamer start cancelled",
                                                null,
                                            )
                                            return@post
                                        }
                                        if (finalCode == 0) {
                                            commitStartLocked(
                                                prepared,
                                                url,
                                                lowLatency,
                                                forceTcp,
                                                timeout,
                                            )
                                            result.success(
                                                mapOf(
                                                    "textureId" to prepared.entry.id(),
                                                    "ok" to true,
                                                ),
                                            )
                                        } else {
                                            prepared.release()
                                            result.error(
                                                "START_FAILED",
                                                finalErr ?: "nativeStart failed",
                                                null,
                                            )
                                        }
                                    }
                                }
                            }
                        } catch (e: Exception) {
                            mainHandler.removeCallbacks(startTimeoutRunnable)
                            startInFlight.set(false)
                            Log.e(TAG, "start failed", e)
                            result.error("START_FAILED", e.message, null)
                        }
                    }
                    "captureSnapshot" -> {
                        try {
                            val bytes = captureSnapshotLocked()
                            if (bytes != null && bytes.isNotEmpty()) {
                                result.success(bytes)
                            } else {
                                result.error(
                                    "SNAPSHOT_FAILED",
                                    "No frame available from GStreamer surface",
                                    null,
                                )
                            }
                        } catch (e: Exception) {
                            Log.e(TAG, "captureSnapshot failed", e)
                            result.error("SNAPSHOT_FAILED", e.message, null)
                        }
                    }
                    "pullFrameCount" -> {
                        try {
                            if (directUvcActive) {
                                result.success(UvcDirectCaptureManager.pullFrameCount())
                                return@setMethodCallHandler
                            }
                            val n = if (nativeLibLoaded) {
                                AgcGstreamerRtsp.nativePullFrameCount()
                            } else {
                                0L
                            }
                            result.success(n.toInt())
                        } catch (e: Throwable) {
                            result.success(0)
                        }
                    }
                    "stop", "stopRecording" -> {
                        if (call.method == "stopRecording") {
                            try {
                                if (nativeLibLoaded) {
                                    AgcGstreamerRtsp.nativeStopRecording()
                                }
                                result.success(null)
                            } catch (e: Throwable) {
                                result.error("STOP_REC_FAILED", e.message, null)
                            }
                            return@setMethodCallHandler
                        }
                        gstWorker.execute {
                            stopLocked(invalidateInFlight = true)
                            mainHandler.post { result.success(null) }
                        }
                    }
                    "startRecording" -> {
                        val args = call.arguments as? Map<String, Any?>
                        val path = args?.get("path") as? String
                        if (path.isNullOrBlank()) {
                            result.error("BAD_ARGS", "Missing recording path", null)
                            return@setMethodCallHandler
                        }
                        val url = currentUrl
                        if (url.isNullOrBlank()) {
                            result.error("NO_STREAM", "No active stream url for recording", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val code = AgcGstreamerRtsp.nativeStartRecording(
                                url,
                                path,
                                currentLowLatency,
                                currentForceTcp,
                                currentTimeoutSeconds,
                            )
                            if (code == 0) {
                                result.success(null)
                            } else {
                                result.error("START_REC_FAILED", AgcGstreamerRtsp.nativeLastError(), null)
                            }
                        } catch (e: Throwable) {
                            result.error("START_REC_FAILED", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
            channel = ch
            Log.i(
                TAG,
                "Registered $CHANNEL engine=${System.identityHashCode(engine)} (AGC_GSTREAMER_ANDROID=${BuildConfig.AGC_GSTREAMER_ANDROID})",
            )
        }
    }

    fun detach(engine: FlutterEngine) {
        synchronized(lock) {
            if (flutterEngine != null && flutterEngine !== engine) return
            try {
                channel?.setMethodCallHandler(null)
            } catch (_: Exception) {
            }
            channel = null
            if (flutterEngine === engine) flutterEngine = null
        }
    }

    private fun ensureNativeLoaded(): Boolean {
        if (nativeLibLoaded) return true
        return try {
            if (BuildConfig.AGC_GSTREAMER_ANDROID) {
                // libgstreamer_android.so 的 JNI_OnLoad 需要 dex 中存在此类，否则 loadLibrary 直接 abort
                @Suppress("UNUSED_VARIABLE")
                val gstJavaClass = GStreamer::class.java
                System.loadLibrary("gstreamer_android")
            }
            System.loadLibrary("agc_gstreamer_android")
            nativeLibLoaded = true
            true
        } catch (e: ClassNotFoundException) {
            Log.e(
                TAG,
                "org.freedesktop.gstreamer.GStreamer 未打入 APK，请用最新 release 包重新安装",
                e,
            )
            false
        } catch (e: UnsatisfiedLinkError) {
            Log.e(TAG, "loadLibrary failed (need gstreamer_android + agc_gstreamer_android in APK)", e)
            false
        }
    }

    /** libgstreamer_android.so 由 ndk-build 静态编入插件；此处仅设置 nativeLibraryDir。 */
    private fun ensureGstRuntimePaths(): Boolean {
        if (!BuildConfig.AGC_GSTREAMER_ANDROID) {
            Log.w(TAG, "APK 未编入 GStreamer（local.properties 无 gstreamer.android.root）")
            return false
        }
        if (gstPathsConfigured) return true
        val ctx = appContext ?: return false
        val nativeLibDir = ctx.applicationInfo.nativeLibraryDir
        if (nativeLibDir.isNullOrBlank()) {
            Log.e(TAG, "nativeLibraryDir is empty")
            return false
        }
        if (!ensureNativeLoaded()) return false
        return try {
            AgcGstreamerRtsp.nativeSetGstRuntimePaths("", nativeLibDir)
            gstPathsConfigured = true
            Log.i(TAG, "GStreamer ready (monolithic libgstreamer_android), nativeLib=$nativeLibDir")
            true
        } catch (e: Throwable) {
            Log.e(TAG, "nativeSetGstRuntimePaths", e)
            false
        }
    }

    private fun buildRuntimeStatus(): Map<String, Any?> {
        val compiled = BuildConfig.AGC_GSTREAMER_ANDROID
        if (!compiled) {
            return mapOf(
                "compiledInApk" to false,
                "available" to false,
                "error" to "stub APK (no gstreamer.android.root at build time)",
            )
        }
        val ok = isRuntimeAvailable()
        val err = if (ok) "" else (AgcGstreamerRtsp.nativeLastError() ?: "gst_init failed")
        return mapOf(
            "compiledInApk" to true,
            "available" to ok,
            "error" to err,
        )
    }

    private fun isRuntimeAvailable(): Boolean {
        if (!ensureGstRuntimePaths()) return false
        return try {
            AgcGstreamerRtsp.nativeIsRuntimeReady()
        } catch (e: Throwable) {
            Log.e(TAG, "nativeIsRuntimeReady", e)
            false
        }
    }

    /** 热成像第二路复用主路 GStreamer runtime（plugin path / gst_init）。 */
    internal fun isRuntimeAvailableForThermal(): Boolean = isRuntimeAvailable()

    /** USB 直采（UVCAndroid）：不依赖 GStreamer ahcsrc。 */
    private fun startDirectUvc(
        engine: FlutterEngine,
        url: String,
        lowLatency: Boolean,
        forceTcp: Boolean,
        timeout: Int,
        result: MethodChannel.Result,
    ) {
        val usbName = UvcDirectCaptureManager.parseUsbDeviceNameFromUrl(url)
        if (usbName.isNullOrBlank()) {
            result.error("BAD_ARGS", "Invalid usb-direct UVC url", null)
            return
        }
        val ctx = appContext
        if (ctx == null) {
            result.error("START_FAILED", "Application context unavailable", null)
            return
        }
        if (!startInFlight.compareAndSet(false, true)) {
            result.error("START_BUSY", "Video start already in progress", null)
            return
        }
        val startTimeoutMs = computeNativeStartTimeoutMs(timeout)
        var startTimedOut = false
        val startTimeoutRunnable = Runnable {
            if (!startInFlight.get()) return@Runnable
            startTimedOut = true
            synchronized(lock) { startGeneration++ }
            startInFlight.set(false)
            UvcDirectCaptureManager.stop()
            directUvcActive = false
            result.error(
                "START_TIMEOUT",
                "USB direct capture timed out (${startTimeoutMs / 1000}s)",
                null,
            )
        }
        try {
            val myGeneration = synchronized(lock) {
                startGeneration++
                startGeneration
            }
            val prepared = createSurfaceTextureForVideo(engine, url, myGeneration)
            mainHandler.postDelayed(startTimeoutRunnable, startTimeoutMs)
            gstWorker.execute {
                stopLocked(invalidateInFlight = false)
                UvcDirectCaptureManager.stop()
                Thread.sleep(80)
                var err: String? = null
                val ok = UvcDirectCaptureManager.start(
                    context = ctx,
                    usbDeviceName = usbName,
                    surface = prepared.surface,
                    onFramePresented = { onNativeFramePresented() },
                    onError = { msg -> err = msg },
                )
                mainHandler.post {
                    mainHandler.removeCallbacks(startTimeoutRunnable)
                    if (startTimedOut) {
                        prepared.release()
                        return@post
                    }
                    startInFlight.set(false)
                    synchronized(lock) {
                        if (prepared.generation != startGeneration) {
                            UvcDirectCaptureManager.stop()
                            directUvcActive = false
                            prepared.release()
                            result.error("START_CANCELLED", "USB direct capture cancelled", null)
                            return@post
                        }
                        if (ok) {
                            directUvcActive = true
                            commitStartLocked(prepared, url, lowLatency, forceTcp, timeout)
                            Log.i(TAG, "USB direct UVC started device=$usbName")
                            result.success(
                                mapOf(
                                    "textureId" to prepared.entry.id(),
                                    "ok" to true,
                                ),
                            )
                        } else {
                            directUvcActive = false
                            prepared.release()
                            result.error(
                                "START_FAILED",
                                err ?: "USB direct capture failed",
                                null,
                            )
                        }
                    }
                }
            }
        } catch (e: Exception) {
            mainHandler.removeCallbacks(startTimeoutRunnable)
            startInFlight.set(false)
            directUvcActive = false
            Log.e(TAG, "startDirectUvc failed", e)
            result.error("START_FAILED", e.message, null)
        }
    }

    /** 创建 SurfaceTexture（直采路径无需 GStreamer runtime）。 */
    private fun createSurfaceTextureForVideo(
        engine: FlutterEngine,
        url: String,
        generation: Int,
    ): PreparedStart {
        synchronized(lock) {
            currentFrameWidth = 1920
            currentFrameHeight = 1080
        }
        val entry = engine.renderer.createSurfaceTexture()
        val surfaceTexture = entry.surfaceTexture()
        surfaceTexture.setDefaultBufferSize(1920, 1080)
        val surface = Surface(surfaceTexture)
        Log.d(TAG, "SurfaceTexture ready (id=${entry.id()} gen=$generation) url=$url")
        return PreparedStart(generation, entry, surface)
    }

    /** 主线程：创建 SurfaceTexture（GStreamer 路径需 runtime 就绪）。 */
    private fun createSurfaceForStartLocked(
        engine: FlutterEngine,
        url: String,
        generation: Int,
    ): PreparedStart {
        if (!isRuntimeAvailable()) {
            throw IllegalStateException(
                AgcGstreamerRtsp.nativeLastError()
                    ?: "GStreamer runtime not ready (stub APK, missing plugins, or init failed)",
            )
        }
        return createSurfaceTextureForVideo(engine, url, generation)
    }

    private fun commitStartLocked(
        prepared: PreparedStart,
        url: String,
        lowLatency: Boolean,
        forceTcp: Boolean,
        timeoutSeconds: Int,
    ) {
        surfaceTextureEntry = prepared.entry
        renderSurface = prepared.surface
        currentUrl = url
        currentLowLatency = lowLatency
        currentForceTcp = forceTcp
        currentTimeoutSeconds = timeoutSeconds
    }

    private fun captureSnapshotLocked(): ByteArray? {
        val surface = renderSurface ?: return null
        if (surfaceTextureEntry == null) return null
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) {
            return null
        }
        val w = currentFrameWidth.coerceAtLeast(1)
        val h = currentFrameHeight.coerceAtLeast(1)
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
            Handler(Looper.getMainLooper()),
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

    /**
     * @param invalidateInFlight true 时递增 [startGeneration] 以丢弃进行中的 start；
     *   start 前清理旧 pipeline 时应传 false（generation 已在 start 入口分配）。
     */
    private fun stopLocked(invalidateInFlight: Boolean = true) {
        if (invalidateInFlight) {
            synchronized(lock) {
                startGeneration++
            }
        }
        startInFlight.set(false)
        if (directUvcActive) {
            directUvcActive = false
            try {
                UvcDirectCaptureManager.stop()
            } catch (e: Throwable) {
                Log.w(TAG, "UvcDirectCaptureManager.stop", e)
            }
        }

        val oldSurface: Surface?
        val oldEntry: TextureRegistry.SurfaceTextureEntry?
        synchronized(lock) {
            oldSurface = renderSurface
            oldEntry = surfaceTextureEntry
            renderSurface = null
            surfaceTextureEntry = null
            currentUrl = null
        }

        try {
            if (nativeLibLoaded) {
                AgcGstreamerRtsp.nativeStopRecording()
                AgcGstreamerRtsp.nativeStop()
            }
        } catch (e: Throwable) {
            Log.w(TAG, "nativeStop", e)
        }
        try {
            oldSurface?.release()
        } catch (_: Exception) {
        }
        try {
            oldEntry?.release()
        } catch (_: Exception) {
        }
    }
}
