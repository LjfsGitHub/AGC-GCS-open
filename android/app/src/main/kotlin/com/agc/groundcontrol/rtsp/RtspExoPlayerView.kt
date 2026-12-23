package com.agc.groundcontrol.rtsp

import android.content.Context
import android.graphics.Bitmap
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.TextureView
import android.widget.FrameLayout
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.rtsp.RtspMediaSource
import io.flutter.plugin.platform.PlatformView
import java.io.ByteArrayOutputStream

/**
 * ExoPlayer RTSP 平台视图。
 * 使用 TextureView（Flutter PlatformView 下比 SurfaceView 稳定，避免低延迟模式闪退）。
 */
@UnstableApi
class RtspExoPlayerView(
    context: Context,
    private val viewId: Int,
    private val messenger: io.flutter.plugin.common.BinaryMessenger,
    private val factory: RtspExoPlayerViewFactory,
    private val methodChannelName: String,
) : PlatformView, Player.Listener {

    companion object {
        private const val TAG = "RtspExoPlayerView"
    }

    private val container = FrameLayout(context)
    private val textureView = TextureView(context)
    private var exoPlayer: ExoPlayer? = null

    private val channel = io.flutter.plugin.common.MethodChannel(
        messenger,
        methodChannelName,
        io.flutter.plugin.common.StandardMethodCodec.INSTANCE,
    )

    private val mainHandler = Handler(Looper.getMainLooper())

    private var pendingUrl: String? = null
    private var pendingLowLatency: Boolean = true
    private var pendingForceTcp: Boolean = false
    private var pendingTimeoutSeconds: Int = 10
    private var lastFrameNotifyMs: Long = 0L
    private var disposed: Boolean = false

    init {
        container.addView(
            textureView,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT,
            ),
        )
        textureView.surfaceTextureListener = object : TextureView.SurfaceTextureListener {
            override fun onSurfaceTextureAvailable(
                surface: android.graphics.SurfaceTexture,
                width: Int,
                height: Int,
            ) {
                if (disposed) return
                val url = pendingUrl
                if (!url.isNullOrEmpty()) {
                    startPlayback(url, pendingLowLatency, pendingForceTcp, pendingTimeoutSeconds)
                    pendingUrl = null
                }
            }

            override fun onSurfaceTextureSizeChanged(
                surface: android.graphics.SurfaceTexture,
                width: Int,
                height: Int,
            ) {
            }

            override fun onSurfaceTextureDestroyed(surface: android.graphics.SurfaceTexture): Boolean {
                releasePlayer()
                return true
            }

            override fun onSurfaceTextureUpdated(surface: android.graphics.SurfaceTexture) {
                val now = System.currentTimeMillis()
                if (now - lastFrameNotifyMs < 400) return
                lastFrameNotifyMs = now
                invokeOnMain("onFrame", null)
            }
        }
    }

    private fun invokeOnMain(method: String, arguments: Any?) {
        mainHandler.post {
            if (disposed) return@post
            try {
                channel.invokeMethod(method, arguments, null)
            } catch (_: Exception) {
            }
        }
    }

    fun play(url: String, lowLatency: Boolean, forceTcp: Boolean, timeoutSeconds: Int) {
        if (disposed) return
        pendingUrl = url
        pendingLowLatency = lowLatency
        pendingForceTcp = forceTcp
        pendingTimeoutSeconds = timeoutSeconds
        if (textureView.isAvailable) {
            startPlayback(url, lowLatency, forceTcp, timeoutSeconds)
            pendingUrl = null
        } else {
            invokeOnMain("onStateChanged", "connecting")
        }
    }

    private fun buildLoadControl(lowLatency: Boolean): DefaultLoadControl {
        return try {
            if (lowLatency) {
                // 尽量贴近 QGC：极小缓冲（Media3 RTSP 仍比 GStreamer 慢，但明显优于默认 ~2.5s）
                DefaultLoadControl.Builder()
                    .setBufferDurationsMs(16, 64, 8, 24)
                    .setBackBuffer(0, false)
                    .setPrioritizeTimeOverSizeThresholds(true)
                    .build()
            } else {
                // 非低延迟：仍限制上限，避免 ExoPlayer 默认超大缓冲
                DefaultLoadControl.Builder()
                    .setBufferDurationsMs(80, 250, 32, 80)
                    .setBackBuffer(0, false)
                    .setPrioritizeTimeOverSizeThresholds(true)
                    .build()
            }
        } catch (e: IllegalArgumentException) {
            Log.w(TAG, "Custom LoadControl rejected, fallback: ${e.message}")
            DefaultLoadControl.Builder()
                .setBufferDurationsMs(50, 150, 20, 50)
                .setBackBuffer(0, false)
                .build()
        }
    }

    private fun startPlayback(
        url: String,
        lowLatency: Boolean,
        forceTcp: Boolean,
        timeoutSeconds: Int,
    ) {
        releasePlayer()
        val ctx = container.context

        try {
            val renderersFactory = DefaultRenderersFactory(ctx)
                .setExtensionRendererMode(DefaultRenderersFactory.EXTENSION_RENDERER_MODE_OFF)
            val player = ExoPlayer.Builder(ctx, renderersFactory)
                .setLoadControl(buildLoadControl(lowLatency))
                .build()
                .apply {
                addListener(this@RtspExoPlayerView)
                playWhenReady = true
                repeatMode = Player.REPEAT_MODE_OFF
                videoScalingMode = C.VIDEO_SCALING_MODE_SCALE_TO_FIT
                try {
                    trackSelectionParameters = trackSelectionParameters
                        .buildUpon()
                        .setTrackTypeDisabled(C.TRACK_TYPE_AUDIO, true)
                        .build()
                } catch (e: Exception) {
                    Log.w(TAG, "Disable audio track failed: ${e.message}")
                }
                setVideoTextureView(textureView)
            }
            exoPlayer = player

            val mediaItem = MediaItem.fromUri(url)
            val rtpTimeoutMs = if (lowLatency) {
                minOf(2000L, maxOf(800L, timeoutSeconds * 250L))
            } else {
                minOf(5000L, timeoutSeconds * 1000L)
            }
            val rtspFactory = RtspMediaSource.Factory()
                .setForceUseRtpTcp(forceTcp)
                .setTimeoutMs(rtpTimeoutMs)
            V4RtspCompatSocketFactory.forUrlOrNull(url)?.let { socketFactory ->
                rtspFactory.setSocketFactory(socketFactory)
                Log.i(TAG, "Enabled isolated V4 SDP compatibility for $url")
            }
            val rtspMediaSource = rtspFactory.createMediaSource(mediaItem)

            player.setMediaSource(rtspMediaSource)
            player.prepare()
            player.playWhenReady = true

            invokeOnMain("onStateChanged", "connecting")
        } catch (e: Exception) {
            Log.e(TAG, "startPlayback failed (lowLatency=$lowLatency)", e)
            releasePlayer()
            invokeOnMain("onError", e.message ?: e.javaClass.simpleName)
            invokeOnMain("onStateChanged", "idle")
        }
    }

    fun stop() {
        if (disposed) return
        pendingUrl = null
        releasePlayer()
        invokeOnMain("onStateChanged", "stopped")
    }

    fun captureSnapshot(): ByteArray? {
        if (!textureView.isAvailable) return null
        val bitmap = textureView.bitmap ?: return null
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

    private fun releasePlayer() {
        val player = exoPlayer ?: return
        exoPlayer = null
        try {
            player.clearVideoTextureView(textureView)
        } catch (e: Exception) {
            Log.w(TAG, "clearVideoTextureView: ${e.message}")
            try {
                player.clearVideoSurface()
            } catch (_: Exception) {
            }
        }
        try {
            player.removeListener(this)
            player.release()
        } catch (e: Exception) {
            Log.w(TAG, "releasePlayer: ${e.message}")
        }
    }

    override fun onVideoSizeChanged(videoSize: androidx.media3.common.VideoSize) {
        var width = videoSize.width
        var height = videoSize.height
        when (videoSize.unappliedRotationDegrees) {
            90, 270 -> {
                width = videoSize.height
                height = videoSize.width
            }
        }
        if (width > 0 && height > 0) {
            invokeOnMain(
                "onVideoSizeChanged",
                mapOf("width" to width, "height" to height),
            )
        }
    }

    override fun onPlaybackStateChanged(playbackState: Int) {
        val state = when (playbackState) {
            Player.STATE_READY -> "ready"
            Player.STATE_ENDED -> "ended"
            Player.STATE_BUFFERING -> "buffering"
            Player.STATE_IDLE -> "idle"
            else -> "unknown"
        }
        invokeOnMain("onStateChanged", state)
    }

    override fun onPlayerError(error: PlaybackException) {
        val detail = error.cause?.message ?: error.message ?: "Unknown error"
        invokeOnMain("onError", detail)
    }

    override fun getView(): android.view.View = container

    override fun dispose() {
        disposed = true
        mainHandler.removeCallbacksAndMessages(null)
        releasePlayer()
        factory.removeView(viewId)
    }
}
