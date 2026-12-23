package com.agc.groundcontrol.rtsp

import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** 绑定 ExoPlayer RTSP 的 MethodChannel（主路与热成像 PIP 各用独立 channel） */
object RtspExoPlayerMethodChannel {
    fun attach(
        messenger: BinaryMessenger,
        channelName: String,
        factory: RtspExoPlayerViewFactory,
    ) {
        val channel = MethodChannel(messenger, channelName)
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    val viewId = call.argument<Int>("viewId")
                    val url = call.argument<String>("url")
                    if (viewId != null && !url.isNullOrEmpty()) {
                        val view = factory.getView(viewId)
                        if (view != null) {
                            view.play(
                                url = url,
                                lowLatency = call.argument<Boolean>("lowLatency") ?: true,
                                forceTcp = call.argument<Boolean>("forceTcp") ?: false,
                                timeoutSeconds = call.argument<Int>("timeoutSeconds") ?: 8,
                            )
                            result.success(viewId)
                        } else {
                            result.error("VIEW_NOT_FOUND", "View $viewId not found", null)
                        }
                    } else {
                        result.error("INVALID_ARGS", "viewId and url required", null)
                    }
                }
                "stop" -> {
                    val viewId = call.argument<Int>("viewId")
                    if (viewId != null) {
                        factory.getView(viewId)?.stop()
                    } else {
                        factory.stopAllViews()
                    }
                    result.success(null)
                }
                "captureSnapshot" -> {
                    val viewId = call.argument<Int>("viewId")
                    val bytes = if (viewId != null) {
                        factory.getView(viewId)?.captureSnapshot()
                    } else {
                        factory.captureSnapshotFromAnyView()
                    }
                    if (bytes != null && bytes.isNotEmpty()) {
                        result.success(bytes)
                    } else {
                        result.error("SNAPSHOT_FAILED", "No frame available", null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}
