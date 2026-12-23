package com.agc.groundcontrol.gstreamer

import android.view.Surface

/** JNI 入口；对应 libagc_gstreamer_android.so（stub 或 GStreamer 实现）。 */
object AgcGstreamerRtsp {
    /** 插件目录与 APK nativeLibraryDir（主库 .so），须在 nativeIsRuntimeReady 之前调用。 */
    @JvmStatic external fun nativeSetGstRuntimePaths(pluginDir: String, nativeLibDir: String)

    @JvmStatic external fun nativeIsRuntimeReady(): Boolean

    @JvmStatic external fun nativeStart(
        url: String,
        surface: Surface,
        lowLatency: Boolean,
        forceTcp: Boolean,
        timeoutSeconds: Int,
    ): Int

    @JvmStatic external fun nativeStop()

    @JvmStatic external fun nativeStartRecording(
        url: String,
        path: String,
        lowLatency: Boolean,
        forceTcp: Boolean,
        timeoutSeconds: Int,
    ): Int

    @JvmStatic external fun nativeStopRecording()

    @JvmStatic external fun nativeLastError(): String?

    /** 自上次调用以来呈现的帧数（用于 Dart 看门狗，与 Windows pullFrameCount 一致） */
    @JvmStatic external fun nativePullFrameCount(): Long

    /** 由 native 在检测到首帧 caps 时回调，通知 Dart 真实分辨率。 */
    @JvmStatic
    fun onNativeVideoSizeChanged(width: Int, height: Int) {
        RtspGstreamerAndroid.onNativeVideoSizeChanged(width, height)
    }

    /** 由 native 在每帧呈现时回调，驱动 Flutter Texture 刷新。 */
    @JvmStatic
    fun onNativeFramePresented() {
        RtspGstreamerAndroid.onNativeFramePresented()
    }

    /** 由 native 在 pipeline ERROR/EOS 时回调。 */
    @JvmStatic
    fun onNativePipelineStopped(reason: String) {
        RtspGstreamerAndroid.onNativePipelineStopped(reason)
    }
}
