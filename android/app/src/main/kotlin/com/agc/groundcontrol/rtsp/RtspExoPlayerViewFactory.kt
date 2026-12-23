package com.agc.groundcontrol.rtsp

import android.content.Context
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

class RtspExoPlayerViewFactory(
    private val messenger: BinaryMessenger,
    private val methodChannelName: String,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {

    private val views = mutableMapOf<Int, RtspExoPlayerView>()

    fun getView(viewId: Int): RtspExoPlayerView? = views[viewId]

    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val view = RtspExoPlayerView(context, viewId, messenger, this, methodChannelName)
        views[viewId] = view
        val map = args as? Map<*, *>
        if (map != null) {
            val url = map["url"] as? String
            if (!url.isNullOrEmpty()) {
                view.play(
                    url = url,
                    lowLatency = (map["lowLatency"] as? Boolean) ?: true,
                    forceTcp = (map["forceTcp"] as? Boolean) ?: false,
                    timeoutSeconds = (map["timeoutSeconds"] as? Int) ?: 8
                )
            }
        }
        return view
    }

    fun removeView(viewId: Int) {
        views.remove(viewId)
    }

    /** 停止并释放所有 ExoPlayer 视图（用于 stop 未传 viewId 时） */
    fun stopAllViews() {
        views.values.forEach { it.stop() }
    }

    /** 从任意活跃 ExoPlayer 视图抓取一帧（Flutter 截图无 viewId 时） */
    fun captureSnapshotFromAnyView(): ByteArray? {
        for (view in views.values) {
            val bytes = view.captureSnapshot()
            if (bytes != null && bytes.isNotEmpty()) return bytes
        }
        return null
    }
}
