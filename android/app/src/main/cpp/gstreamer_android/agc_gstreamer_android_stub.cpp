// Default build: no GStreamer Android SDK. JNI stub returns isRuntimeReady=false.

#include <jni.h>

extern "C" JNIEXPORT void JNICALL
Java_com_agc_groundcontrol_gstreamer_AgcGstreamerRtsp_nativeSetGstRuntimePaths(JNIEnv*,
                                                                      jclass,
                                                                      jstring,
                                                                      jstring) {}

extern "C" JNIEXPORT jboolean JNICALL
Java_com_agc_groundcontrol_gstreamer_AgcGstreamerRtsp_nativeIsRuntimeReady(JNIEnv*, jclass) {
  return JNI_FALSE;
}

extern "C" JNIEXPORT jint JNICALL
Java_com_agc_groundcontrol_gstreamer_AgcGstreamerRtsp_nativeStart(JNIEnv*,
                                                         jclass,
                                                         jstring,
                                                         jobject,
                                                         jboolean,
                                                         jboolean,
                                                         jint) {
  return -1;
}

extern "C" JNIEXPORT void JNICALL Java_com_agc_groundcontrol_gstreamer_AgcGstreamerRtsp_nativeStop(JNIEnv*, jclass) {}

extern "C" JNIEXPORT jlong JNICALL
Java_com_agc_groundcontrol_gstreamer_AgcGstreamerRtsp_nativePullFrameCount(JNIEnv*, jclass) {
  return 0;
}

extern "C" JNIEXPORT jstring JNICALL
Java_com_agc_groundcontrol_gstreamer_AgcGstreamerRtsp_nativeLastError(JNIEnv* env, jclass) {
  return env->NewStringUTF(
      "GStreamer Android not enabled in this APK. Set gstreamer.android.root in "
      "android/local.properties to your GStreamer Android universal tree, then rebuild. "
      "See docs/ for the QGC alignment plan.");
}

// --- Thermal PIP (second pipeline) stubs ---

extern "C" JNIEXPORT jboolean JNICALL
Java_com_agc_groundcontrol_gstreamer_AgcGstreamerRtspThermal_nativeIsRuntimeReady(JNIEnv*, jclass) {
  return JNI_FALSE;
}

extern "C" JNIEXPORT jint JNICALL
Java_com_agc_groundcontrol_gstreamer_AgcGstreamerRtspThermal_nativeStart(JNIEnv*,
                                                                         jclass,
                                                                         jstring,
                                                                         jobject,
                                                                         jboolean,
                                                                         jboolean,
                                                                         jint) {
  return -1;
}

extern "C" JNIEXPORT void JNICALL
Java_com_agc_groundcontrol_gstreamer_AgcGstreamerRtspThermal_nativeStop(JNIEnv*, jclass) {}

extern "C" JNIEXPORT jlong JNICALL
Java_com_agc_groundcontrol_gstreamer_AgcGstreamerRtspThermal_nativePullFrameCount(JNIEnv*, jclass) {
  return 0;
}

extern "C" JNIEXPORT jstring JNICALL
Java_com_agc_groundcontrol_gstreamer_AgcGstreamerRtspThermal_nativeLastError(JNIEnv* env, jclass) {
  return env->NewStringUTF(
      "GStreamer Android not enabled in this APK (thermal pipeline stub).");
}
