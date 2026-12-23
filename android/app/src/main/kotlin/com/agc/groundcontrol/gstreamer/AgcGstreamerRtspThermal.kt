package com.agc.groundcontrol.gstreamer

import android.view.Surface

/** JNI 入口：热成像 PIP 第二路 GStreamer pipeline（与主路 [AgcGstreamerRtsp] 独立）。 */
object AgcGstreamerRtspThermal {
    @JvmStatic external fun nativeIsRuntimeReady(): Boolean

    @JvmStatic external fun nativeStart(
        url: String,
        surface: Surface,
        lowLatency: Boolean,
        forceTcp: Boolean,
        timeoutSeconds: Int,
    ): Int

    @JvmStatic external fun nativeStop()

    @JvmStatic external fun nativeLastError(): String?

    @JvmStatic external fun nativePullFrameCount(): Long

    @JvmStatic
    fun onNativeVideoSizeChanged(width: Int, height: Int) {
        RtspGstreamerThermalAndroid.onNativeVideoSizeChanged(width, height)
    }

    @JvmStatic
    fun onNativeFramePresented() {
        RtspGstreamerThermalAndroid.onNativeFramePresented()
    }

    @JvmStatic
    fun onNativePipelineStopped(reason: String) {
        RtspGstreamerThermalAndroid.onNativePipelineStopped(reason)
    }
}
