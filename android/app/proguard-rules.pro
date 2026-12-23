# ProGuard rules for AGC-Flutter
# 华为设备兼容性规则

# 保留所有原生方法（JNI）
-keepclasseswithmembernames class * {
    native <methods>;
}

# 保留所有JNI接口
-keepclasseswithmembernames,includedescriptorclasses class * {
    native <methods>;
}

# 保留所有Kotlin类（避免混淆导致反射失败）
-keep class kotlin.** { *; }
-keep class kotlin.Metadata { *; }
-dontwarn kotlin.**

# 保留Flutter相关类
-keep class io.flutter.** { *; }
-dontwarn io.flutter.**

# 保留所有原生库（libWfbngRtl8812.so, libVideoPlayer.so等）
-keep class com.agc.groundcontrol.** { *; }
# ndk-build 的 libgstreamer_android.so 在 loadLibrary 时 JNI_OnLoad 依赖此类
-keep class org.freedesktop.gstreamer.GStreamer { *; }
-keepclassmembers class org.freedesktop.gstreamer.GStreamer { *; }
# GStreamer pad probe 从 native 线程回调 Kotlin（Release 不可混淆/裁剪）
-keep class com.agc.groundcontrol.gstreamer.AgcGstreamerRtsp { *; }
-keepclassmembers class com.agc.groundcontrol.gstreamer.AgcGstreamerRtsp {
    public static void onNativeVideoSizeChanged(int, int);
    public static void onNativeFramePresented();
}
-keep class com.agc.groundcontrol.gstreamer.AgcGstreamerRtspThermal { *; }
-keepclassmembers class com.agc.groundcontrol.gstreamer.AgcGstreamerRtspThermal {
    public static void onNativeVideoSizeChanged(int, int);
    public static void onNativeFramePresented();
    public static void onNativePipelineStopped(java.lang.String);
}
-keep class com.agc.groundcontrol.gstreamer.RtspGstreamerAndroid { *; }
-keep class com.agc.groundcontrol.gstreamer.RtspGstreamerThermalAndroid { *; }
-keep class com.agc.groundcontrol.uvc.UvcDirectCaptureManager { *; }
-keep class com.herohan.uvcapp.** { *; }
-keep class com.serenegiant.usb.** { *; }
-keepclassmembers class * implements com.serenegiant.usb.IButtonCallback { *; }
-keepclassmembers class * implements com.serenegiant.usb.IFrameCallback { *; }
-keepclassmembers class * implements com.serenegiant.usb.IStatusCallback { *; }
-keep class com.geehe.** { *; }

# 保留USB相关类（华为设备需要）
-keep class android.hardware.usb.** { *; }
-keep class * implements android.hardware.usb.UsbDeviceConnection { *; }

# 保留视频播放相关类
-keep class com.agc.groundcontrol.ipc.video.** { *; }
-keep class com.agc.groundcontrol.ipc.wfb.** { *; }

# 保留MainActivity和所有Activity
-keep class com.agc.groundcontrol.MainActivity { *; }
-keep class * extends android.app.Activity { *; }
-keep class * extends android.app.Fragment { *; }

# 保留所有序列化类（用于SharedPreferences等）
-keepclassmembers class * implements java.io.Serializable {
    static final long serialVersionUID;
    private static final java.io.ObjectStreamField[] serialPersistentFields;
    private void writeObject(java.io.ObjectOutputStream);
    private void readObject(java.io.ObjectInputStream);
    java.lang.Object writeReplace();
    java.lang.Object readResolve();
}

# 保留Parcelable实现类
-keep class * implements android.os.Parcelable {
    public static final android.os.Parcelable$Creator *;
}

# 保留枚举类
-keepclassmembers enum * {
    public static **[] values();
    public static ** valueOf(java.lang.String);
}

# 保留反射使用的类和方法
-keepattributes Signature
-keepattributes *Annotation*
-keepattributes EnclosingMethod
-keepattributes InnerClasses

# 保留R类（资源类）
-keepclassmembers class **.R$* {
    public static <fields>;
}

# 华为设备特殊规则：保留所有原生库接口
-keep class * extends android.content.BroadcastReceiver { *; }
-keep class * extends android.app.Service { *; }

# 保留MethodChannel相关类（Flutter与Android通信）
-keep class io.flutter.plugin.common.** { *; }
-keep class io.flutter.embedding.engine.** { *; }

# 保留蓝牙相关类（华为设备需要）
-keep class android.bluetooth.** { *; }
-dontwarn android.bluetooth.**

# 保留位置服务相关类
-keep class android.location.** { *; }
-dontwarn android.location.**

# 保留网络相关类
-keep class android.net.** { *; }
-dontwarn android.net.**

# 保留所有异常类（用于错误报告）
-keep public class * extends java.lang.Exception

# 不警告缺失的类（某些库可能在某些设备上不可用）
-dontwarn javax.annotation.**
-dontwarn javax.inject.**
-dontwarn org.checkerframework.**

# 优化配置（华为设备性能优化）
-optimizationpasses 5
-allowaccessmodification
-repackageclasses ''

# 华为设备兼容性：保留所有JNI方法名
-keepclasseswithmembernames class * {
    native <methods>;
}

# 保留所有原生库的JNI接口
-keepclasseswithmembernames class * {
    @com.agc.groundcontrol.** <methods>;
}

# 不混淆原生库的类名（避免JNI调用失败）
-keepnames class com.agc.groundcontrol.** { *; }
-keepnames class com.geehe.** { *; }

# 保留flutter_gl插件相关类（避免3D视图崩溃）
-keep class com.futouapp.flutter_gl.** { *; }
-keep class com.futouapp.threeegl.** { *; }
-keep class io.flutter.plugins.flutter_gl.** { *; }
-dontwarn com.futouapp.threeegl.**

# 保留Kotlin Companion对象（flutter_gl需要）
-keepclassmembers class * {
    public static ** Companion;
}
-keepclassmembers class *$Companion {
    *;
}

# Release：移除 Kotlin/Java Log 调用（logcat 静默）
-assumenosideeffects class android.util.Log {
    public static *** v(...);
    public static *** d(...);
    public static *** i(...);
    public static *** w(...);
    public static *** e(...);
    public static *** wtf(...);
    public static *** println(...);
    public static *** getStackTraceString(...);
    public static boolean isLoggable(...);
}

# 特别保留ThreeEgl的Companion对象（修复NoSuchFieldError和R8混淆问题）
-keep class com.futouapp.threeegl.ThreeEgl {
    public static ** Companion;
    public static ** INSTANCE;
    *;
}
-keep class com.futouapp.threeegl.ThreeEgl$Companion {
    *;
}
-keepclassmembers class com.futouapp.threeegl.ThreeEgl$Companion {
    *;
}

# 保留flutter_gl的CustomRender类
-keep class com.futouapp.flutter_gl.flutter_gl.CustomRender { *; }
-keepclassmembers class com.futouapp.flutter_gl.flutter_gl.CustomRender {
    *;
}

