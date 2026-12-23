// Thermal PIP: second GStreamer RTSP pipeline (Android).
// Uses glimagesink + separate EGL context (create-context=TRUE), same as main path.

#ifndef AGC_GSTREAMER_ANDROID
#error "agc_gstreamer_thermal_android_impl.cpp requires AGC_GSTREAMER_ANDROID"
#endif

#include <android/log.h>
#include <android/native_window_jni.h>
#include <jni.h>

#include <algorithm>
#include <atomic>
#include <cctype>
#include <cstring>
#include <mutex>
#include <string>
#include <thread>

#include <gst/gst.h>
#include <gst/gstbus.h>
#include <gst/gstmessage.h>
#include <gst/video/videooverlay.h>

namespace thermal {

#define AGC_GST_LOGI(...) \
  __android_log_print(ANDROID_LOG_INFO, "AgcGstreamerRtspThermal", __VA_ARGS__)
#define AGC_GST_LOGE(...) \
  __android_log_print(ANDROID_LOG_ERROR, "AgcGstreamerRtspThermal", __VA_ARGS__)

struct RtspSourceOpts {
  bool force_tcp = false;
  bool low_latency = true;
  int timeout_us = 10 * 1000000;
};

std::atomic<uint64_t> g_frames_presented{0};
JavaVM* g_jvm = nullptr;
std::atomic<int> g_reported_video_w{0};
std::atomic<int> g_reported_video_h{0};

jclass g_agc_rtsp_class = nullptr;
jmethodID g_mid_on_video_size = nullptr;
jmethodID g_mid_on_frame_presented = nullptr;
jmethodID g_mid_on_pipeline_stopped = nullptr;

std::mutex g_mutex;
std::string g_last_error;
GstElement* g_pipeline = nullptr;
ANativeWindow* g_native_window = nullptr;
jobject g_surface_global = nullptr;
std::atomic<bool> g_bus_running{false};
std::thread g_bus_thread;

static const char* kDisplayTailLowLatency =
    " ! parsebin name=parse ! decodebin3 name=dec ! queue name=vq "
    "max-size-buffers=3 max-size-time=0 max-size-bytes=0 leaky=downstream "
    " ! glupload ! glcolorconvert ! glimagesink name=vsink sync=false async=false";
static const char* kDisplayTailBuffered =
    " ! parsebin name=parse ! decodebin3 name=dec ! queue name=vq "
    "max-size-buffers=6 max-size-time=0 max-size-bytes=0 leaky=downstream "
    " ! glupload ! glcolorconvert ! glimagesink name=vsink sync=true async=false";
static const char* kDisplayTailFallbackLow =
    " ! parsebin name=parse ! decodebin3 name=dec ! queue name=vq "
    "max-size-buffers=3 max-size-time=0 max-size-bytes=0 leaky=downstream "
    " ! videoconvert ! glimagesink name=vsink sync=false async=false";

bool EnsureJniCache(JNIEnv* env) {
  if (g_agc_rtsp_class && g_mid_on_video_size && g_mid_on_frame_presented &&
      g_mid_on_pipeline_stopped) {
    return true;
  }
  jclass local =
      env->FindClass("com/agc/groundcontrol/gstreamer/AgcGstreamerRtspThermal");
  if (!local) {
    if (env->ExceptionCheck()) {
      env->ExceptionClear();
    }
    AGC_GST_LOGE("FindClass AgcGstreamerRtspThermal failed");
    return false;
  }
  if (g_agc_rtsp_class) {
    env->DeleteGlobalRef(g_agc_rtsp_class);
    g_agc_rtsp_class = nullptr;
  }
  g_agc_rtsp_class = reinterpret_cast<jclass>(env->NewGlobalRef(local));
  env->DeleteLocalRef(local);
  if (!g_agc_rtsp_class) {
    return false;
  }
  g_mid_on_video_size =
      env->GetStaticMethodID(g_agc_rtsp_class, "onNativeVideoSizeChanged", "(II)V");
  g_mid_on_frame_presented =
      env->GetStaticMethodID(g_agc_rtsp_class, "onNativeFramePresented", "()V");
  g_mid_on_pipeline_stopped = env->GetStaticMethodID(
      g_agc_rtsp_class, "onNativePipelineStopped", "(Ljava/lang/String;)V");
  if (env->ExceptionCheck() || !g_mid_on_video_size || !g_mid_on_frame_presented ||
      !g_mid_on_pipeline_stopped) {
    if (env->ExceptionCheck()) {
      env->ExceptionClear();
    }
    return false;
  }
  return true;
}

JNIEnv* GetJniEnv() {
  if (!g_jvm) {
    return nullptr;
  }
  JNIEnv* env = nullptr;
  if (g_jvm->GetEnv(reinterpret_cast<void**>(&env), JNI_VERSION_1_6) == JNI_OK) {
    return env;
  }
  if (g_jvm->AttachCurrentThread(&env, nullptr) == 0) {
    return env;
  }
  return nullptr;
}

void NotifyVideoSize(int w, int h) {
  if (w <= 0 || h <= 0) {
    return;
  }
  if (w == g_reported_video_w.load() && h == g_reported_video_h.load()) {
    return;
  }
  g_reported_video_w.store(w);
  g_reported_video_h.store(h);
  JNIEnv* env = GetJniEnv();
  if (!env || !EnsureJniCache(env)) {
    return;
  }
  env->CallStaticVoidMethod(g_agc_rtsp_class, g_mid_on_video_size, w, h);
  if (env->ExceptionCheck()) {
    env->ExceptionClear();
  }
}

void NotifyFramePresented() {
  g_frames_presented.fetch_add(1, std::memory_order_relaxed);
  JNIEnv* env = GetJniEnv();
  if (!env || !EnsureJniCache(env)) {
    return;
  }
  env->CallStaticVoidMethod(g_agc_rtsp_class, g_mid_on_frame_presented);
  if (env->ExceptionCheck()) {
    env->ExceptionClear();
  }
}

void NotifyPipelineStopped(const std::string& reason) {
  JNIEnv* env = GetJniEnv();
  if (!env || !EnsureJniCache(env)) {
    return;
  }
  jstring jreason = env->NewStringUTF(reason.c_str());
  if (!jreason) {
    return;
  }
  env->CallStaticVoidMethod(g_agc_rtsp_class, g_mid_on_pipeline_stopped, jreason);
  if (env->ExceptionCheck()) {
    env->ExceptionClear();
  }
  env->DeleteLocalRef(jreason);
}

GstPadProbeReturn VideoSizeProbe(GstPad* pad, GstPadProbeInfo* info, gpointer) {
  GstCaps* caps = nullptr;
  bool caps_owned = false;
  if (GST_PAD_PROBE_INFO_TYPE(info) & GST_PAD_PROBE_TYPE_EVENT_DOWNSTREAM) {
    GstEvent* event = GST_PAD_PROBE_INFO_EVENT(info);
    if (GST_EVENT_TYPE(event) != GST_EVENT_CAPS) {
      return GST_PAD_PROBE_OK;
    }
    gst_event_parse_caps(event, &caps);
  } else if (GST_PAD_PROBE_INFO_TYPE(info) & GST_PAD_PROBE_TYPE_BUFFER) {
    caps = gst_pad_get_current_caps(pad);
    caps_owned = caps != nullptr;
  }
  if (!caps) {
    return GST_PAD_PROBE_OK;
  }
  GstStructure* st = gst_caps_get_structure(caps, 0);
  if (st) {
    gint w = 0, h = 0;
    if (gst_structure_get_int(st, "width", &w) && gst_structure_get_int(st, "height", &h)) {
      NotifyVideoSize(static_cast<int>(w), static_cast<int>(h));
    }
  }
  if (caps_owned) {
    gst_caps_unref(caps);
  }
  return GST_PAD_PROBE_OK;
}

GstPadProbeReturn FramePresentedProbe(GstPad*, GstPadProbeInfo*, gpointer) {
  NotifyFramePresented();
  return GST_PAD_PROBE_OK;
}

bool StartsWithIgnoreCase(const std::string& s, const char* prefix) {
  const size_t n = std::strlen(prefix);
  return s.size() >= n && strncasecmp(s.c_str(), prefix, n) == 0;
}

std::string EscapeUriForGst(const std::string& uri) {
  std::string esc;
  esc.reserve(uri.size() + 16);
  for (char c : uri) {
    if (c == '\\' || c == '"') {
      esc.push_back('\\');
    }
    esc.push_back(c);
  }
  return esc;
}

gboolean IsRtspSourceElement(GstElement* source) {
  GstElementFactory* factory = gst_element_get_factory(source);
  if (!factory) {
    return FALSE;
  }
  const gchar* name = gst_plugin_feature_get_name(GST_PLUGIN_FEATURE(factory));
  gst_object_unref(factory);
  return name && (g_strcmp0(name, "rtspsrc") == 0);
}

void OnUriDecodeSourceSetup(GstElement* /*uridecodebin*/,
                            GstElement* source,
                            gpointer user_data) {
  auto* opts = static_cast<RtspSourceOpts*>(user_data);
  if (!opts || !source || !IsRtspSourceElement(source)) {
    return;
  }
  g_object_set(source, "latency", opts->low_latency ? 60 : 180, "tcp-timeout",
               opts->timeout_us, nullptr);
  if (opts->force_tcp) {
    g_object_set(source, "protocols", 4, nullptr);
  }
}

std::string BuildRtspLaunch(const std::string& uri,
                            bool low_latency,
                            bool force_tcp,
                            int timeout_seconds) {
  const std::string esc = EscapeUriForGst(uri);
  const int latency_ms = low_latency ? 60 : 180;
  std::string head =
      std::string("rtspsrc name=rs location=\"") + esc + "\" latency=" +
      std::to_string(latency_ms);
  if (force_tcp) {
    head += " protocols=4";
  }
  head += " tcp-timeout=" + std::to_string(std::max(1, timeout_seconds) * 1000000);
  const char* jitter = low_latency ? "" : " ! rtpjitterbuffer latency=25";
  const char* tail = low_latency ? kDisplayTailLowLatency : kDisplayTailBuffered;
  return head + jitter + tail;
}

std::string BuildRtspLaunchVideoconvertFallback(const std::string& uri,
                                                bool low_latency,
                                                bool force_tcp,
                                                int timeout_seconds) {
  const std::string esc = EscapeUriForGst(uri);
  const int latency_ms = low_latency ? 60 : 180;
  std::string head =
      std::string("rtspsrc name=rs location=\"") + esc + "\" latency=" +
      std::to_string(latency_ms);
  if (force_tcp) {
    head += " protocols=4";
  }
  head += " tcp-timeout=" + std::to_string(std::max(1, timeout_seconds) * 1000000);
  const char* jitter = low_latency ? "" : " ! rtpjitterbuffer latency=25";
  return head + jitter + kDisplayTailFallbackLow;
}

std::string BuildRtspLaunchUridecodebinFallback(const std::string& uri, bool low_latency) {
  const std::string esc = EscapeUriForGst(uri);
  const char* tail =
      low_latency
          ? "queue max-size-buffers=1 max-size-time=0 max-size-bytes=0 leaky=downstream "
            "! glupload ! glcolorconvert ! glimagesink name=vsink sync=false async=false"
          : "queue max-size-buffers=2 max-size-time=0 max-size-bytes=0 leaky=downstream "
            "! glupload ! glcolorconvert ! glimagesink name=vsink sync=true async=false";
  return std::string("uridecodebin name=ud uri=\"") + esc + "\" ! " + tail;
}

void TuneRtspPipeline(GstElement* pipeline,
                      bool low_latency,
                      bool force_tcp,
                      int timeout_seconds,
                      bool is_uridecodebin_fallback) {
  if (!pipeline) {
    return;
  }
  const int timeout_us = std::max(1, timeout_seconds) * 1000000;
  GstElement* rs = gst_bin_get_by_name(GST_BIN(pipeline), "rs");
  if (rs) {
    g_object_set(rs, "latency", low_latency ? 60 : 180, "tcp-timeout", timeout_us, nullptr);
    if (force_tcp) {
      g_object_set(rs, "protocols", 4, nullptr);
    }
    gst_object_unref(rs);
  }
  if (is_uridecodebin_fallback) {
    auto* opts = new RtspSourceOpts();
    opts->force_tcp = force_tcp;
    opts->low_latency = low_latency;
    opts->timeout_us = timeout_us;
    g_object_set_data_full(G_OBJECT(pipeline), "agc_thermal_rtsp_opts", opts,
                          [](gpointer p) { delete static_cast<RtspSourceOpts*>(p); });
    GstElement* ud = gst_bin_get_by_name(GST_BIN(pipeline), "ud");
    if (ud) {
      g_object_set(ud, "use-buffering", FALSE, nullptr);
      g_signal_connect(ud, "source-setup", G_CALLBACK(OnUriDecodeSourceSetup), opts);
      gst_object_unref(ud);
    }
  }
  GstElement* dec = gst_bin_get_by_name(GST_BIN(pipeline), "dec");
  if (dec) {
    g_object_set(dec, "max-size-buffers", low_latency ? 3 : 6, "max-size-time", (guint64)0,
                 "max-size-bytes", (guint)0, nullptr);
    gst_object_unref(dec);
  }
  GstElement* vsink = gst_bin_get_by_name(GST_BIN(pipeline), "vsink");
  if (vsink) {
    GstElementFactory* factory = gst_element_get_factory(vsink);
    const gchar* factory_name =
        factory ? gst_plugin_feature_get_name(GST_PLUGIN_FEATURE(factory)) : nullptr;
    if (factory_name && g_strcmp0(factory_name, "glimagesink") == 0) {
      g_object_set(vsink, "force-aspect-ratio", FALSE, "enable-last-sample", FALSE,
                   "ignore-alpha", TRUE, nullptr);
      if (g_object_class_find_property(G_OBJECT_GET_CLASS(vsink), "create-context")) {
        g_object_set(vsink, "create-context", TRUE, nullptr);
      }
    }
    g_object_set(vsink, "sync", low_latency ? FALSE : TRUE, "async", FALSE, "max-lateness",
                 (gint64)-1, "qos", TRUE, "throttle-time", (guint64)0, nullptr);
    gst_object_unref(vsink);
  }
}

bool WaitPipelinePlaying(GstElement* pipeline, GstBus* bus, std::string* err_out,
                         int timeout_seconds) {
  const guint64 timeout_ns =
      static_cast<guint64>(std::max(3, timeout_seconds)) * GST_SECOND;
  const GstClockTime deadline = gst_util_get_timestamp() + timeout_ns;
  auto remaining_ns = [&]() -> GstClockTime {
    const GstClockTime now = gst_util_get_timestamp();
    return now >= deadline ? 0 : deadline - now;
  };
  if (gst_element_set_state(pipeline, GST_STATE_READY) == GST_STATE_CHANGE_FAILURE) {
    if (err_out) {
      *err_out = "set_state(READY) failed";
    }
    return false;
  }
  gst_element_get_state(pipeline, nullptr, nullptr, 2 * GST_SECOND);
  if (gst_element_set_state(pipeline, GST_STATE_PAUSED) == GST_STATE_CHANGE_FAILURE) {
    if (err_out) {
      *err_out = "set_state(PAUSED) failed";
    }
    return false;
  }
  gst_element_get_state(pipeline, nullptr, nullptr, remaining_ns());
  if (gst_element_set_state(pipeline, GST_STATE_PLAYING) == GST_STATE_CHANGE_FAILURE) {
    if (err_out) {
      *err_out = "set_state(PLAYING) failed";
    }
    return false;
  }
  GstState state = GST_STATE_NULL;
  GstState pending = GST_STATE_VOID_PENDING;
  gst_element_get_state(pipeline, &state, &pending, remaining_ns());
  if (state != GST_STATE_PLAYING && state != GST_STATE_PAUSED) {
    if (err_out) {
      *err_out = "pipeline stuck before PLAYING";
    }
    return false;
  }
  return true;
}

void GstBusLoop(GstBus* bus) {
  while (g_bus_running.load()) {
    GstMessage* msg = gst_bus_timed_pop_filtered(
        bus, 120 * GST_MSECOND,
        static_cast<GstMessageType>(GST_MESSAGE_ERROR | GST_MESSAGE_EOS));
    if (!msg) {
      continue;
    }
    if (GST_MESSAGE_TYPE(msg) == GST_MESSAGE_ERROR) {
      GError* err = nullptr;
      gchar* dbg = nullptr;
      gst_message_parse_error(msg, &err, &dbg);
      g_last_error = err ? err->message : "GStreamer ERROR";
      if (dbg) {
        g_last_error += " | ";
        g_last_error += dbg;
        g_free(dbg);
      }
      if (err) {
        g_error_free(err);
      }
      NotifyPipelineStopped(g_last_error);
      g_bus_running = false;
    } else if (GST_MESSAGE_TYPE(msg) == GST_MESSAGE_EOS) {
      g_last_error = "GStreamer EOS";
      NotifyPipelineStopped(g_last_error);
      g_bus_running = false;
    }
    gst_message_unref(msg);
  }
}

bool TryStartParsedPipeline(GstElement* pipeline,
                            bool low_latency,
                            bool force_tcp,
                            int timeout_seconds,
                            bool is_uridecodebin_fallback) {
  TuneRtspPipeline(pipeline, low_latency, force_tcp, timeout_seconds, is_uridecodebin_fallback);
  if (!g_native_window) {
    g_last_error = "ANativeWindow missing";
    return false;
  }
  GstElement* vsink = gst_bin_get_by_name(GST_BIN(pipeline), "vsink");
  if (!vsink || !GST_IS_VIDEO_OVERLAY(vsink)) {
    if (vsink) {
      gst_object_unref(vsink);
    }
    g_last_error = vsink ? "vsink is not a video overlay" : "vsink not found";
    return false;
  }
  gst_video_overlay_set_window_handle(GST_VIDEO_OVERLAY(vsink), (guintptr)g_native_window);
  GstBus* bus = gst_element_get_bus(pipeline);
  if (!bus) {
    gst_object_unref(vsink);
    g_last_error = "no bus";
    return false;
  }
  std::string play_err;
  const bool ok = WaitPipelinePlaying(pipeline, bus, &play_err, timeout_seconds);
  if (!ok) {
    g_last_error = play_err.empty() ? "pipeline PLAYING failed" : play_err;
    gst_object_unref(bus);
    gst_object_unref(vsink);
    return false;
  }
  gst_video_overlay_set_window_handle(GST_VIDEO_OVERLAY(vsink), (guintptr)g_native_window);
  gst_video_overlay_expose(GST_VIDEO_OVERLAY(vsink));
  GstPad* sink_pad = gst_element_get_static_pad(vsink, "sink");
  if (sink_pad) {
    gst_pad_add_probe(
        sink_pad,
        static_cast<GstPadProbeType>(GST_PAD_PROBE_TYPE_BUFFER |
                                     GST_PAD_PROBE_TYPE_EVENT_DOWNSTREAM),
        VideoSizeProbe, nullptr, nullptr);
    gst_pad_add_probe(sink_pad, GST_PAD_PROBE_TYPE_BUFFER, FramePresentedProbe, nullptr,
                      nullptr);
    gst_object_unref(sink_pad);
  }
  GstElement* vq = gst_bin_get_by_name(GST_BIN(pipeline), "vq");
  if (vq) {
    GstPad* vq_src = gst_element_get_static_pad(vq, "src");
    if (vq_src) {
      gst_pad_add_probe(vq_src, GST_PAD_PROBE_TYPE_BUFFER, FramePresentedProbe, nullptr,
                        nullptr);
      gst_object_unref(vq_src);
    }
    gst_object_unref(vq);
  }
  gst_object_unref(vsink);
  g_pipeline = pipeline;
  g_bus_running = true;
  gst_object_ref(bus);
  g_bus_thread = std::thread([bus]() {
    GstBusLoop(bus);
    gst_object_unref(bus);
  });
  gst_object_unref(bus);
  g_last_error.clear();
  AGC_GST_LOGI("thermal glimagesink pipeline PLAYING");
  return true;
}

void StopPipelineUnlocked(JNIEnv* env) {
  g_bus_running = false;
  if (g_bus_thread.joinable()) {
    g_bus_thread.join();
  }
  g_frames_presented.store(0);
  g_reported_video_w.store(0);
  g_reported_video_h.store(0);
  if (g_pipeline) {
    gst_element_set_state(g_pipeline, GST_STATE_NULL);
    gst_object_unref(g_pipeline);
    g_pipeline = nullptr;
  }
  if (g_native_window) {
    ANativeWindow_release(g_native_window);
    g_native_window = nullptr;
  }
  if (g_surface_global && env) {
    env->DeleteGlobalRef(g_surface_global);
    g_surface_global = nullptr;
  }
}

}  // namespace thermal

extern "C" JNIEXPORT jboolean JNICALL
Java_com_agc_groundcontrol_gstreamer_AgcGstreamerRtspThermal_nativeIsRuntimeReady(JNIEnv* env,
                                                                                    jclass) {
  return thermal::EnsureJniCache(env) ? JNI_TRUE : JNI_FALSE;
}

extern "C" JNIEXPORT jint JNICALL
Java_com_agc_groundcontrol_gstreamer_AgcGstreamerRtspThermal_nativeStart(
    JNIEnv* env,
    jclass,
    jstring jurl,
    jobject jsurface,
    jboolean jlow_latency,
    jboolean jforce_tcp,
    jint jtimeout) {
  std::lock_guard<std::mutex> lk(thermal::g_mutex);
  thermal::StopPipelineUnlocked(env);
  env->GetJavaVM(&thermal::g_jvm);
  if (!thermal::EnsureJniCache(env)) {
    thermal::g_last_error = "JNI cache init failed";
    return -1;
  }
  if (!jurl || !jsurface) {
    thermal::g_last_error = "url or surface is null";
    return -1;
  }
  const char* url_c = env->GetStringUTFChars(jurl, nullptr);
  if (!url_c) {
    thermal::g_last_error = "GetStringUTFChars failed";
    return -1;
  }
  const std::string uri(url_c);
  env->ReleaseStringUTFChars(jurl, url_c);

  if (!thermal::StartsWithIgnoreCase(uri, "rtsp://") &&
      !thermal::StartsWithIgnoreCase(uri, "rtsps://")) {
    thermal::g_last_error = "thermal pipeline supports RTSP only";
    return -1;
  }

  thermal::g_surface_global = env->NewGlobalRef(jsurface);
  if (!thermal::g_surface_global) {
    thermal::g_last_error = "NewGlobalRef(surface) failed";
    return -1;
  }
  thermal::g_native_window =
      ANativeWindow_fromSurface(env, thermal::g_surface_global);
  if (!thermal::g_native_window) {
    env->DeleteGlobalRef(thermal::g_surface_global);
    thermal::g_surface_global = nullptr;
    thermal::g_last_error = "ANativeWindow_fromSurface failed";
    return -1;
  }

  const bool low_latency = jlow_latency == JNI_TRUE;
  const bool force_tcp = jforce_tcp == JNI_TRUE;
  const int timeout_seconds = std::max(1, static_cast<int>(jtimeout));

  const std::string qgc_desc =
      thermal::BuildRtspLaunch(uri, low_latency, force_tcp, timeout_seconds);
  const std::string vc_fallback =
      thermal::BuildRtspLaunchVideoconvertFallback(uri, low_latency, force_tcp, timeout_seconds);
  const std::string uridecode_desc =
      thermal::BuildRtspLaunchUridecodebinFallback(uri, low_latency);
  const char* attempts[3] = {qgc_desc.c_str(), vc_fallback.c_str(), uridecode_desc.c_str()};
  const bool uridecode_attempt[3] = {false, false, true};

  AGC_GST_LOGI("nativeStart thermal url=%s force_tcp=%d low_latency=%d timeout=%ds",
               uri.c_str(), force_tcp ? 1 : 0, low_latency ? 1 : 0, timeout_seconds);

  for (int i = 0; i < 3; ++i) {
    GError* perr = nullptr;
    GstElement* pipeline = gst_parse_launch(attempts[i], &perr);
    if (!pipeline) {
      thermal::g_last_error = perr ? perr->message : "gst_parse_launch failed";
      if (perr) {
        g_error_free(perr);
      }
      continue;
    }
    if (thermal::TryStartParsedPipeline(pipeline, low_latency, force_tcp, timeout_seconds,
                                        uridecode_attempt[i])) {
      AGC_GST_LOGI("thermal pipeline started on attempt %d", i + 1);
      return 0;
    }
    gst_element_set_state(pipeline, GST_STATE_NULL);
    gst_object_unref(pipeline);
  }
  thermal::StopPipelineUnlocked(env);
  return -1;
}

extern "C" JNIEXPORT void JNICALL
Java_com_agc_groundcontrol_gstreamer_AgcGstreamerRtspThermal_nativeStop(JNIEnv* env, jclass) {
  std::lock_guard<std::mutex> lk(thermal::g_mutex);
  thermal::StopPipelineUnlocked(env);
}

extern "C" JNIEXPORT jlong JNICALL
Java_com_agc_groundcontrol_gstreamer_AgcGstreamerRtspThermal_nativePullFrameCount(JNIEnv*, jclass) {
  return static_cast<jlong>(thermal::g_frames_presented.exchange(0));
}

extern "C" JNIEXPORT jstring JNICALL
Java_com_agc_groundcontrol_gstreamer_AgcGstreamerRtspThermal_nativeLastError(JNIEnv* env, jclass) {
  std::lock_guard<std::mutex> lk(thermal::g_mutex);
  return env->NewStringUTF(thermal::g_last_error.empty() ? "" : thermal::g_last_error.c_str());
}
