package com.agc.groundcontrol.gstreamer

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.Surface
import com.agc.groundcontrol.BuildConfig
import org.freedesktop.gstreamer.GStreamer
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterJNI
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Android 热成像 PIP：独立 GStreamer pipeline / Texture（channel `rtsp_gstreamer_thermal`）。
 * 与主路 [RtspGstreamerAndroid] 并行，不共用 pipeline。
 */
object RtspGstreamerThermalAndroid {
    private const val TAG = "RtspGstreamerThermalAndroid"
    private const val CHANNEL = "com.agc.groundcontrol/rtsp_gstreamer_thermal"

    private val lock = Any()
    private var channel: MethodChannel? = null
    private var flutterEngine: FlutterEngine? = null
    private var appContext: Context? = null
    @Volatile private var nativeLibLoaded = false
    private var surfaceTextureEntry: TextureRegistry.SurfaceTextureEntry? = null
    private var renderSurface: Surface? = null
    private var currentFrameWidth: Int = 640
    private var currentFrameHeight: Int = 480
    private val mainHandler = Handler(Looper.getMainLooper())
    private val gstWorker: ExecutorService =
        Executors.newSingleThreadExecutor { r ->
            Thread(r, "AgcGstThermalWorker").apply { isDaemon = true }
        }
    private val startInFlight = AtomicBoolean(false)
    private var startGeneration = 0
    private var lastFrameNotifyMs: Long = 0L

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

    fun onNativePipelineStopped(reason: String) {
        mainHandler.post {
            try {
                channel?.invokeMethod("onPipelineStopped", reason, null)
            } catch (e: Exception) {
                Log.w(TAG, "onPipelineStopped invoke failed", e)
            }
        }
    }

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
                    "isAvailable" -> {
                        gstWorker.execute {
                            val ok = isRuntimeAvailable()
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
                        val startTimeoutMs =
                            RtspGstreamerAndroid.computeNativeStartTimeoutMs(timeout)
                        Log.i(
                            TAG,
                            "start url=$url forceTcp=$forceTcp lowLatency=$lowLatency timeout=${timeout}s",
                        )
                        if (!startInFlight.compareAndSet(false, true)) {
                            result.error("START_BUSY", "Thermal GStreamer start in progress", null)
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
                            Log.w(TAG, "nativeStart timed out (${startTimeoutMs}ms)")
                            gstWorker.execute {
                                stopLocked(invalidateInFlight = false)
                            }
                            result.error(
                                "START_TIMEOUT",
                                "Thermal GStreamer nativeStart timed out",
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
                                    stopLocked(invalidateInFlight = false)
                                    Thread.sleep(80)
                                    code = AgcGstreamerRtspThermal.nativeStart(
                                        url,
                                        prepared.surface,
                                        lowLatency,
                                        forceTcp,
                                        timeout,
                                    )
                                    if (code != 0) {
                                        nativeErr =
                                            AgcGstreamerRtspThermal.nativeLastError()
                                                ?: "nativeStart failed"
                                        Log.e(TAG, "nativeStart failed code=$code err=$nativeErr")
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
                                                "Thermal GStreamer start cancelled",
                                                null,
                                            )
                                            return@post
                                        }
                                        if (finalCode == 0) {
                                            commitStartLocked(prepared)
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
                    "pullFrameCount" -> {
                        try {
                            val n = if (nativeLibLoaded) {
                                AgcGstreamerRtspThermal.nativePullFrameCount()
                            } else {
                                0L
                            }
                            result.success(n.toInt())
                        } catch (_: Throwable) {
                            result.success(0)
                        }
                    }
                    "stop" -> {
                        gstWorker.execute {
                            stopLocked(invalidateInFlight = true)
                            mainHandler.post { result.success(null) }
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
        // 优先复用主路已 load 的 libgstreamer_android + libagc_gstreamer_android
        if (RtspGstreamerAndroid.isRuntimeAvailableForThermal()) {
            nativeLibLoaded = true
            return true
        }
        return try {
            if (BuildConfig.AGC_GSTREAMER_ANDROID) {
                @Suppress("UNUSED_VARIABLE")
                val gstJavaClass = GStreamer::class.java
                System.loadLibrary("gstreamer_android")
            }
            System.loadLibrary("agc_gstreamer_android")
            nativeLibLoaded = true
            true
        } catch (e: Throwable) {
            Log.e(TAG, "loadLibrary failed", e)
            false
        }
    }

    private fun isRuntimeAvailable(): Boolean {
        if (!BuildConfig.AGC_GSTREAMER_ANDROID) return false
        if (!ensureNativeLoaded()) return false
        // 主路已配置 runtime paths；thermal 复用同一 gst_init
        if (!RtspGstreamerAndroid.isRuntimeAvailableForThermal()) return false
        return try {
            AgcGstreamerRtspThermal.nativeIsRuntimeReady()
        } catch (e: Throwable) {
            Log.e(TAG, "nativeIsRuntimeReady", e)
            false
        }
    }

    private fun createSurfaceForStartLocked(
        engine: FlutterEngine,
        url: String,
        generation: Int,
    ): PreparedStart {
        if (!isRuntimeAvailable()) {
            throw IllegalStateException(
                AgcGstreamerRtspThermal.nativeLastError()
                    ?: "Thermal GStreamer runtime not ready",
            )
        }
        synchronized(lock) {
            currentFrameWidth = 640
            currentFrameHeight = 480
        }
        val entry = engine.renderer.createSurfaceTexture()
        val surfaceTexture = entry.surfaceTexture()
        surfaceTexture.setDefaultBufferSize(640, 480)
        val surface = Surface(surfaceTexture)
        Log.d(TAG, "SurfaceTexture ready (id=${entry.id()} gen=$generation) url=$url")
        return PreparedStart(generation, entry, surface)
    }

    private fun commitStartLocked(prepared: PreparedStart) {
        surfaceTextureEntry = prepared.entry
        renderSurface = prepared.surface
    }

    private fun stopLocked(invalidateInFlight: Boolean = true) {
        if (invalidateInFlight) {
            synchronized(lock) {
                startGeneration++
            }
        }
        startInFlight.set(false)

        val oldSurface: Surface?
        val oldEntry: TextureRegistry.SurfaceTextureEntry?
        synchronized(lock) {
            oldSurface = renderSurface
            oldEntry = surfaceTextureEntry
            renderSurface = null
            surfaceTextureEntry = null
        }

        try {
            if (nativeLibLoaded) {
                AgcGstreamerRtspThermal.nativeStop()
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
