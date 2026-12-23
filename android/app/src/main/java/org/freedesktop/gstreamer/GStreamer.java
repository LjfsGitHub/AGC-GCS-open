package org.freedesktop.gstreamer;

import android.content.Context;

/**
 * ndk-build 生成的 libgstreamer_android.so 在 JNI_OnLoad 时会查找此类。
 * 必须由 APK 打入 dex（见 proguard -keep）；不在此类中 loadLibrary。
 */
public final class GStreamer {
    private GStreamer() {}

    /** 可选；1.26 构建可能无对应 JNI 符号，由 agc_gstreamer_android 侧 gst_init 完成。 */
    private static native void nativeInit(Context context) throws Exception;

    public static void init(Context context) throws Exception {
        try {
            nativeInit(context);
        } catch (UnsatisfiedLinkError ignored) {
            // no-op
        }
    }
}
