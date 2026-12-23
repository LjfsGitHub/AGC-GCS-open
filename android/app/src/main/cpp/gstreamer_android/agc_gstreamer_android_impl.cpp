// Optional build: set gstreamer.android.root in local.properties and pass -DAGC_GSTREAMER_ANDROID=ON
// from Gradle. Requires GStreamer "Android universal" layout per ABI under the root.

#ifndef AGC_GSTREAMER_ANDROID
#error "agc_gstreamer_android_impl.cpp must only be compiled with AGC_GSTREAMER_ANDROID defined"
#endif

#include <android/log.h>
#include <android/native_window_jni.h>
#include <jni.h>

#include <algorithm>
#include <atomic>
#include <cctype>
#include <cstdlib>
#include <cstring>
#include <memory>
#include <mutex>
#include <string>
#include <chrono>
#include <thread>

#include <strings.h>

#include <gst/gst.h>
#include <gst/gstbus.h>
#include <gst/gstmessage.h>
#include <gst/video/videooverlay.h>

struct RtspSourceOpts {
  bool force_tcp = false;
  bool low_latency = true;
  int timeout_us = 10 * 1000000;
};

namespace {

#define AGC_GST_LOGI(...) __android_log_print(ANDROID_LOG_INFO, "AgcGstreamerRtsp", __VA_ARGS__)
#define AGC_GST_LOGE(...) __android_log_print(ANDROID_LOG_ERROR, "AgcGstreamerRtsp", __VA_ARGS__)

std::atomic<uint64_t> g_frames_presented{0};

JavaVM* g_jvm = nullptr;
std::atomic<int> g_reported_video_w{0};
std::atomic<int> g_reported_video_h{0};

// GStreamer pad probe 在 native 线程回调；FindClass 必须用主线程缓存的全局 jclass。
jclass g_agc_rtsp_class = nullptr;
jmethodID g_mid_on_video_size = nullptr;
jmethodID g_mid_on_frame_presented = nullptr;
jmethodID g_mid_on_pipeline_stopped = nullptr;

bool EnsureAgcRtspJniCache(JNIEnv* env) {
  if (g_agc_rtsp_class != nullptr && g_mid_on_video_size != nullptr &&
      g_mid_on_frame_presented != nullptr && g_mid_on_pipeline_stopped != nullptr) {
    return true;
  }
  jclass local = env->FindClass("com/agc/groundcontrol/gstreamer/AgcGstreamerRtsp");
  if (!local) {
    if (env->ExceptionCheck()) {
      env->ExceptionClear();
    }
    AGC_GST_LOGE("FindClass AgcGstreamerRtsp failed");
    return false;
  }
  if (g_agc_rtsp_class) {
    env->DeleteGlobalRef(g_agc_rtsp_class);
    g_agc_rtsp_class = nullptr;
  }
  g_agc_rtsp_class = reinterpret_cast<jclass>(env->NewGlobalRef(local));
  env->DeleteLocalRef(local);
  if (!g_agc_rtsp_class) {
    AGC_GST_LOGE("NewGlobalRef AgcGstreamerRtsp failed");
    return false;
  }
  g_mid_on_video_size =
      env->GetStaticMethodID(g_agc_rtsp_class, "onNativeVideoSizeChanged", "(II)V");
  g_mid_on_frame_presented =
      env->GetStaticMethodID(g_agc_rtsp_class, "onNativeFramePresented", "()V");
  g_mid_on_pipeline_stopped = env->GetStaticMethodID(g_agc_rtsp_class, "onNativePipelineStopped",
                                                     "(Ljava/lang/String;)V");
  if (env->ExceptionCheck() || !g_mid_on_video_size || !g_mid_on_frame_presented ||
      !g_mid_on_pipeline_stopped) {
    if (env->ExceptionCheck()) {
      env->ExceptionClear();
    }
    AGC_GST_LOGE("GetStaticMethodID AgcGstreamerRtsp callbacks failed");
    return false;
  }
  return true;
}

void NotifyAndroidVideoSize(int w, int h) {
  if (w <= 0 || h <= 0) {
    return;
  }
  const int prev_w = g_reported_video_w.load();
  const int prev_h = g_reported_video_h.load();
  if (w == prev_w && h == prev_h) {
    return;
  }
  g_reported_video_w.store(w);
  g_reported_video_h.store(h);

  JavaVM* jvm = g_jvm;
  if (!jvm) {
    return;
  }

  JNIEnv* env = nullptr;
  const jint attach = jvm->GetEnv(reinterpret_cast<void**>(&env), JNI_VERSION_1_6);
  if (attach == JNI_EDETACHED) {
    if (jvm->AttachCurrentThread(&env, nullptr) != 0 || !env) {
      return;
    }
  } else if (attach != JNI_OK || !env) {
    return;
  }

  if (!EnsureAgcRtspJniCache(env)) {
    return;
  }
  env->CallStaticVoidMethod(g_agc_rtsp_class, g_mid_on_video_size, static_cast<jint>(w),
                            static_cast<jint>(h));
  if (env->ExceptionCheck()) {
    env->ExceptionClear();
  }
}

JNIEnv* GetJniEnv() {
  JavaVM* jvm = g_jvm;
  if (!jvm) {
    return nullptr;
  }
  JNIEnv* env = nullptr;
  if (jvm->GetEnv(reinterpret_cast<void**>(&env), JNI_VERSION_1_6) == JNI_OK) {
    return env;
  }
  if (jvm->AttachCurrentThread(&env, nullptr) == 0) {
    return env;
  }
  return nullptr;
}

void NotifyAndroidFramePresented() {
  JNIEnv* env = GetJniEnv();
  if (!env) {
    return;
  }

  if (!EnsureAgcRtspJniCache(env)) {
    return;
  }
  env->CallStaticVoidMethod(g_agc_rtsp_class, g_mid_on_frame_presented);
  if (env->ExceptionCheck()) {
    env->ExceptionClear();
  }
}

void NotifyAndroidPipelineStopped(const std::string& reason) {
  JNIEnv* env = GetJniEnv();
  if (!env) {
    return;
  }
  if (!EnsureAgcRtspJniCache(env)) {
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
      NotifyAndroidVideoSize(static_cast<int>(w), static_cast<int>(h));
    }
  }
  if (caps_owned) {
    gst_caps_unref(caps);
  }
  return GST_PAD_PROBE_OK;
}

GstPadProbeReturn FramePresentedProbe(GstPad*, GstPadProbeInfo*, gpointer) {
  g_frames_presented.fetch_add(1, std::memory_order_relaxed);
  NotifyAndroidFramePresented();
  return GST_PAD_PROBE_OK;
}

bool WaitPipelinePlaying(GstElement* pipeline, GstBus* bus, std::string* err_out,
                         int timeout_seconds);
bool WaitForFirstFrame(int timeout_seconds, std::string* err_out);
void GstBusLoop(GstBus* bus);

std::mutex g_mutex;
std::string g_gst_plugin_dir;
std::string g_gst_native_lib_dir;
std::string g_last_error;
GstElement* g_pipeline = nullptr;
GstElement* g_record_pipeline = nullptr;
bool g_record_via_tee = false;
GstElement* g_record_tee = nullptr;
GstElement* g_record_vq = nullptr;
GstElement* g_record_vcs = nullptr;
GstPad* g_record_tee_display_pad = nullptr;
GstPad* g_record_tee_record_pad = nullptr;
ANativeWindow* g_native_window = nullptr;
jobject g_surface_global = nullptr;
std::atomic<bool> g_bus_running{false};
std::thread g_bus_thread;

std::string ToLower(std::string s) {
  std::transform(s.begin(), s.end(), s.begin(),
                 [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
  return s;
}

bool StartsWithIgnoreCase(const std::string& s, const char* prefix) {
  const size_t n = std::strlen(prefix);
  return s.size() >= n && strncasecmp(s.c_str(), prefix, n) == 0;
}

bool ContainsIgnoreCase(const std::string& s, const char* needle) {
  return ToLower(s).find(ToLower(std::string(needle))) != std::string::npos;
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

int HexDigit(char c) {
  if (c >= '0' && c <= '9') {
    return c - '0';
  }
  if (c >= 'a' && c <= 'f') {
    return 10 + (c - 'a');
  }
  if (c >= 'A' && c <= 'F') {
    return 10 + (c - 'A');
  }
  return -1;
}

std::string UrlDecodePercent(const std::string& encoded) {
  std::string out;
  out.reserve(encoded.size());
  for (size_t i = 0; i < encoded.size(); ++i) {
    const char c = encoded[i];
    if (c == '%' && i + 2 < encoded.size()) {
      const int hi = HexDigit(encoded[i + 1]);
      const int lo = HexDigit(encoded[i + 2]);
      if (hi >= 0 && lo >= 0) {
        out.push_back(static_cast<char>((hi << 4) | lo));
        i += 2;
        continue;
      }
    }
    out.push_back(c == '+' ? ' ' : c);
  }
  return out;
}

std::string ParseUvcDeviceFromUri(const std::string& uri) {
  if (!StartsWithIgnoreCase(uri, "uvc://")) {
    return {};
  }
  return UrlDecodePercent(uri.substr(6));
}

// Android：glimagesink 需 glupload/glccolorconvert，避免 videoconvertscale 在部分机型上解码正常但无画面。
// Windows 使用 appsink+RGBA（见 rtsp_gstreamer_handler.cpp）。
static const char* kAndroidDisplayTailLowLatency =
    " ! parsebin name=parse ! decodebin3 name=dec ! queue name=vq "
    "max-size-buffers=3 max-size-time=0 max-size-bytes=0 leaky=downstream "
    " ! glupload ! glcolorconvert ! glimagesink name=vsink sync=false async=false";
static const char* kAndroidDisplayTailBuffered =
    " ! parsebin name=parse ! decodebin3 name=dec ! queue name=vq "
    "max-size-buffers=6 max-size-time=0 max-size-bytes=0 leaky=downstream "
    " ! glupload ! glcolorconvert ! glimagesink name=vsink sync=true async=false";
static const char* kAndroidDisplayTailFallbackLow =
    " ! parsebin name=parse ! decodebin3 name=dec ! queue name=vq "
    "max-size-buffers=3 max-size-time=0 max-size-bytes=0 leaky=downstream "
    " ! videoconvert ! glimagesink name=vsink sync=false async=false";

std::string ResolveAhcsrcDeviceIndex(const std::string& device_spec) {
  if (device_spec.empty()) {
    return {};
  }
  if (StartsWithIgnoreCase(device_spec, "usb-direct:")) {
    return {};
  }
  bool all_digits = true;
  for (char c : device_spec) {
    if (c < '0' || c > '9') {
      all_digits = false;
      break;
    }
  }
  if (all_digits) {
    return device_spec;
  }
  if (StartsWithIgnoreCase(device_spec, "/dev/video")) {
    const std::string tail = device_spec.substr(10);
    if (!tail.empty()) {
      return tail;
    }
  }
  return {};
}

std::string BuildUvcLaunch(const std::string& device_spec, bool low_latency) {
  const std::string idx = ResolveAhcsrcDeviceIndex(device_spec);
  if (idx.empty()) {
    return {};
  }
  const char* pre_queue = low_latency
      ? "queue max-size-buffers=1 max-size-time=0 max-size-bytes=0 leaky=downstream"
      : "queue max-size-buffers=2 max-size-time=0 max-size-bytes=0 leaky=downstream";
  const char* vq = low_latency
      ? "queue name=vq max-size-buffers=1 max-size-time=0 max-size-bytes=0 leaky=downstream"
      : "queue name=vq max-size-buffers=2 max-size-time=0 max-size-bytes=0 leaky=downstream";
  // Android 官方 SDK 不含 video4linux2；USB/外接摄像头走 ahcsrc（androidmedia 插件）
  return std::string("ahcsrc device=") + idx + " ! " + pre_queue + " ! " + vq +
         " ! glupload ! glcolorconvert ! glimagesink name=vsink sync=false async=false";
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
  const char* tail = low_latency ? kAndroidDisplayTailLowLatency : kAndroidDisplayTailBuffered;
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
  return head + jitter + kAndroidDisplayTailFallbackLow;
}

std::string BuildRtspLaunchUridecodebinFallback(const std::string& uri,
                                                bool low_latency) {
  const std::string esc = EscapeUriForGst(uri);
  const char* tail =
      low_latency
          ? "queue max-size-buffers=1 max-size-time=0 max-size-bytes=0 leaky=downstream "
            "! glupload ! glcolorconvert ! glimagesink name=vsink sync=false async=false"
          : "queue max-size-buffers=2 max-size-time=0 max-size-bytes=0 leaky=downstream "
            "! glupload ! glcolorconvert ! glimagesink name=vsink sync=true async=false";
  return std::string("uridecodebin name=ud uri=\"") + esc + "\" ! " + tail;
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
    g_object_set_data_full(G_OBJECT(pipeline), "agc_rtsp_opts", opts,
                          [](gpointer p) { delete static_cast<RtspSourceOpts*>(p); });
    GstElement* ud = gst_bin_get_by_name(GST_BIN(pipeline), "ud");
    if (ud) {
      g_object_set(ud, "use-buffering", FALSE, nullptr);
      if (g_object_class_find_property(G_OBJECT_GET_CLASS(ud), "buffer-duration")) {
        g_object_set(ud, "buffer-duration", (gint64)0, nullptr);
      }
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

bool TryStartParsedPipeline(GstElement* pipeline,
                            JNIEnv* env,
                            bool low_latency,
                            bool force_tcp,
                            int timeout_seconds,
                            bool is_uridecodebin_fallback) {
  TuneRtspPipeline(pipeline, low_latency, force_tcp, timeout_seconds, is_uridecodebin_fallback);

  if (!g_native_window) {
    g_last_error = "ANativeWindow missing before pipeline start";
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
  const bool ok =
      WaitPipelinePlaying(pipeline, bus, &play_err, timeout_seconds);
  if (!ok) {
    g_last_error = play_err.empty() ? "pipeline failed to go PLAYING" : play_err;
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
  // GL 路径下 vsink sink 可能收不到 BUFFER probe；在解码后 raw 队列上再挂一份。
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

  // 与 QGC 一致：PLAYING 即返回；glimagesink 异步刷新 SurfaceTexture。
  // glupload/GL 路径下 sink pad 的 BUFFER probe 可能不计数，WaitForFirstFrame 会导致
  // nativeStart 长时间阻塞且 MediaCodec 已在解码但 Flutter 仍转圈。
  g_last_error.clear();
  AGC_GST_LOGI("pipeline PLAYING, SurfaceTexture render async");
  return true;
}

std::string BuildUdpTcpLaunch(const std::string& uri, bool low_latency) {
  const char* pre_queue = low_latency
      ? "queue max-size-buffers=1 max-size-time=0 max-size-bytes=0 leaky=downstream"
      : "queue";
  const char* post_queue = low_latency
      ? "queue max-size-buffers=1 max-size-time=0 max-size-bytes=0 leaky=downstream"
      : "queue max-size-buffers=2 max-size-time=0 max-size-bytes=0 leaky=downstream";
  if (ContainsIgnoreCase(uri, "tcp://")) {
    return std::string("tcpclientsrc name=tcp ! ") + pre_queue +
           " ! parsebin name=parse ! decodebin3 name=dec ! " + post_queue +
           " ! glupload ! glcolorconvert ! glimagesink name=vsink sync=false";
  }
  if (ContainsIgnoreCase(uri, "mpegts://")) {
    return std::string("udpsrc name=udp ! ") + pre_queue +
           " ! parsebin name=parse ! decodebin3 name=dec ! " + post_queue +
           " ! glupload ! glcolorconvert ! glimagesink name=vsink sync=false";
  }
  const bool h265 = ContainsIgnoreCase(uri, "udp265://");
  const char* caps =
      h265 ? "application/x-rtp,media=(string)video,clock-rate=(int)90000,encoding-name="
             "(string)H265"
           : "application/x-rtp,media=(string)video,clock-rate=(int)90000,encoding-name="
             "(string)H264";
  return std::string("udpsrc name=udp caps=\"") + caps +
         "\" ! " + pre_queue +
         " ! parsebin name=parse ! decodebin3 name=dec ! " + post_queue +
         " ! glupload ! glcolorconvert ! glimagesink name=vsink sync=false";
}

std::string BuildRecordLaunch(const std::string& uri,
                              bool low_latency,
                              bool force_tcp,
                              int timeout_seconds,
                              const char* encoder) {
  const int latency_ms = low_latency ? 25 : 100;
  if (StartsWithIgnoreCase(uri, "rtsp://") || StartsWithIgnoreCase(uri, "rtsps://")) {
    std::string esc;
    esc.reserve(uri.size() + 16);
    for (char c : uri) {
      if (c == '\\' || c == '"') {
        esc.push_back('\\');
      }
      esc.push_back(c);
    }
    std::string head = std::string("rtspsrc name=rrs location=\"") + esc + "\" latency=" +
                       std::to_string(latency_ms);
    if (force_tcp) {
      head += " protocols=4";
    }
    head += " tcp-timeout=" + std::to_string(std::max(1, timeout_seconds) * 1000000);
    // 与播放 pipeline 一致：rtspsrc → parsebin → decodebin3，避免 rtph264depay 无法接动态 pad
    if (encoder != nullptr && std::strcmp(encoder, "h264remux") == 0) {
      return head +
             " ! parsebin ! video/x-h264 ! h264parse config-interval=-1 ! queue "
             "! mp4mux ! filesink name=rfsink";
    }
    if (encoder != nullptr && std::strcmp(encoder, "h265remux") == 0) {
      return head +
             " ! parsebin ! video/x-h265 ! h265parse ! queue "
             "! mp4mux ! filesink name=rfsink";
    }
    return head +
           " ! parsebin ! decodebin3 ! videoconvert ! " + std::string(encoder) +
           " ! h264parse ! mp4mux ! filesink name=rfsink";
  }

  if (ContainsIgnoreCase(uri, "tcp://")) {
    return "tcpclientsrc name=rtcp ! queue ! parsebin ! decodebin3 ! videoconvert "
           "! " + std::string(encoder) +
           " ! h264parse ! mp4mux ! filesink name=rfsink";
  }
  if (ContainsIgnoreCase(uri, "mpegts://")) {
    return "udpsrc name=rudp ! queue ! parsebin ! decodebin3 ! videoconvert "
           "! " + std::string(encoder) +
           " ! h264parse ! mp4mux ! filesink name=rfsink";
  }
  if (ContainsIgnoreCase(uri, "udp://") || ContainsIgnoreCase(uri, "udp265://")) {
    if (ContainsIgnoreCase(uri, "udp265://") && encoder != nullptr &&
        std::strcmp(encoder, "h265remux") == 0) {
      const char* caps =
          "application/x-rtp,media=(string)video,clock-rate=(int)90000,encoding-name="
          "(string)H265";
      return std::string("udpsrc name=rudp caps=\"") + caps +
             "\" ! queue ! rtph265depay ! h265parse ! queue "
             "! mp4mux ! filesink name=rfsink";
    }
    if (ContainsIgnoreCase(uri, "udp://") && encoder != nullptr &&
        std::strcmp(encoder, "h264remux") == 0) {
      const char* caps =
          "application/x-rtp,media=(string)video,clock-rate=(int)90000,encoding-name="
          "(string)H264";
      return std::string("udpsrc name=rudp caps=\"") + caps +
             "\" ! queue ! rtph264depay ! h264parse config-interval=-1 ! queue "
             "! mp4mux ! filesink name=rfsink";
    }
    const bool h265 = ContainsIgnoreCase(uri, "udp265://");
    const char* caps =
        h265 ? "application/x-rtp,media=(string)video,clock-rate=(int)90000,encoding-name="
               "(string)H265"
             : "application/x-rtp,media=(string)video,clock-rate=(int)90000,encoding-name="
               "(string)H264";
    return std::string("udpsrc name=rudp caps=\"") + caps +
           "\" ! queue ! parsebin ! decodebin3 ! videoconvert "
           "! " + std::string(encoder) +
           " ! h264parse ! mp4mux ! filesink name=rfsink";
  }
  if (StartsWithIgnoreCase(uri, "uvc://")) {
    const std::string device = ParseUvcDeviceFromUri(uri);
    if (device.empty()) {
      return {};
    }
    const std::string idx = ResolveAhcsrcDeviceIndex(device);
    return std::string("ahcsrc device=") + idx +
           " ! queue ! videoconvert ! " + std::string(encoder) +
           " ! h264parse ! mp4mux ! filesink name=rfsink";
  }
  return "";
}

void FinalizeAndReleaseRecordingPipeline(GstElement* pipeline) {
  if (!pipeline) {
    return;
  }
  gst_element_send_event(pipeline, gst_event_new_eos());

  GstBus* bus = gst_element_get_bus(pipeline);
  if (bus) {
    bool done = false;
    const GstClockTime deadline =
        gst_util_get_timestamp() + 8 * static_cast<GstClockTime>(GST_SECOND);
    while (!done && gst_util_get_timestamp() < deadline) {
      const GstClockTime remaining = deadline - gst_util_get_timestamp();
      GstMessage* msg = gst_bus_timed_pop_filtered(
          bus, remaining,
          static_cast<GstMessageType>(GST_MESSAGE_EOS | GST_MESSAGE_ERROR));
      if (!msg) {
        break;
      }
      const GstMessageType t = GST_MESSAGE_TYPE(msg);
      if (t == GST_MESSAGE_EOS || t == GST_MESSAGE_ERROR) {
        done = true;
      }
      gst_message_unref(msg);
    }
    gst_object_unref(bus);
  }

  gst_element_get_state(pipeline, nullptr, nullptr, 3 * GST_SECOND);
  gst_element_set_state(pipeline, GST_STATE_NULL);
  gst_object_unref(pipeline);
}

void StopRecordingTeeUnlocked() {
  if (!g_record_via_tee || !g_pipeline) {
    return;
  }

  if (g_record_pipeline) {
    GstElement* mux = gst_bin_get_by_name(GST_BIN(g_record_pipeline), "rec_mux");
    if (mux) {
      gst_element_send_event(mux, gst_event_new_eos());
      gst_object_unref(mux);
    } else {
      gst_element_send_event(g_record_pipeline, gst_event_new_eos());
    }
    GstBus* bus = gst_element_get_bus(g_pipeline);
    if (bus) {
      gst_bus_timed_pop_filtered(
          bus, 5 * GST_SECOND,
          static_cast<GstMessageType>(GST_MESSAGE_ERROR | GST_MESSAGE_EOS));
      gst_object_unref(bus);
    }
    gst_element_set_state(g_record_pipeline, GST_STATE_NULL);
    gst_bin_remove(GST_BIN(g_pipeline), g_record_pipeline);
    gst_object_unref(g_record_pipeline);
    g_record_pipeline = nullptr;
  }

  if (g_record_tee && g_record_vq && g_record_vcs) {
    if (g_record_tee_display_pad) {
      gst_element_release_request_pad(g_record_tee, g_record_tee_display_pad);
      gst_object_unref(g_record_tee_display_pad);
      g_record_tee_display_pad = nullptr;
    }
    if (g_record_tee_record_pad) {
      gst_element_release_request_pad(g_record_tee, g_record_tee_record_pad);
      gst_object_unref(g_record_tee_record_pad);
      g_record_tee_record_pad = nullptr;
    }
    gst_element_unlink(g_record_vq, g_record_tee);
    gst_element_link(g_record_vq, g_record_vcs);
    gst_element_set_state(g_record_tee, GST_STATE_NULL);
    gst_bin_remove(GST_BIN(g_pipeline), g_record_tee);
    gst_object_unref(g_record_tee);
    g_record_tee = nullptr;
    gst_object_unref(g_record_vq);
    gst_object_unref(g_record_vcs);
    g_record_vq = nullptr;
    g_record_vcs = nullptr;
  }
  g_record_via_tee = false;
}

GstElement* TryMakeH264Encoder(std::string* err_out) {
  struct Cand {
    const char* launch;
  };
  const Cand cands[] = {
      {"x264enc tune=zerolatency speed-preset=ultrafast bitrate=4000 key-int-max=30"},
      {"openh264enc bitrate=4000000"},
      {"avenc_h264 bitrate=4000000"},
  };
  std::string errors;
  for (const auto& c : cands) {
    GError* e = nullptr;
    GstElement* enc = gst_parse_launch(c.launch, &e);
    if (enc) {
      return enc;
    }
    if (e) {
      errors += e->message;
      errors += " | ";
      g_error_free(e);
    }
  }
  if (err_out) {
    *err_out = errors.empty() ? "no H.264 encoder plugin available" : errors;
  }
  return nullptr;
}

bool StartRecordingFromPlaybackTee(const std::string& path, std::string* err_out) {
  if (!g_pipeline) {
    if (err_out) {
      *err_out = "no active playback pipeline";
    }
    return false;
  }

  GstElement* vq = gst_bin_get_by_name(GST_BIN(g_pipeline), "vq");
  if (!vq) {
    if (err_out) {
      *err_out = "tee record unsupported on current playback graph (missing vq)";
    }
    return false;
  }

  GstPad* vq_src = gst_element_get_static_pad(vq, "src");
  GstPad* vcs_sink = gst_pad_get_peer(vq_src);
  if (!vcs_sink) {
    gst_object_unref(vq_src);
    gst_object_unref(vq);
    if (err_out) {
      *err_out = "vq is not linked downstream";
    }
    return false;
  }
  GstElement* vcs = gst_pad_get_parent_element(vcs_sink);
  if (!vcs) {
    gst_object_unref(vcs_sink);
    gst_object_unref(vq_src);
    gst_object_unref(vq);
    if (err_out) {
      *err_out = "failed to resolve downstream of vq";
    }
    return false;
  }

  if (!gst_pad_unlink(vq_src, vcs_sink)) {
    gst_object_unref(vcs);
    gst_object_unref(vcs_sink);
    gst_object_unref(vq_src);
    gst_object_unref(vq);
    if (err_out) {
      *err_out = "failed to unlink vq from display branch";
    }
    return false;
  }

  GstElement* tee = gst_element_factory_make("tee", "rec_tee");
  GstElement* record_bin = gst_bin_new("record_bin");
  GstElement* rec_queue = gst_element_factory_make("queue", "rec_queue");
  GstElement* rec_convert = gst_element_factory_make("videoconvert", "rec_convert");
  GstElement* rec_parse = gst_element_factory_make("h264parse", "rec_parse");
  GstElement* rec_mux = gst_element_factory_make("mp4mux", "rec_mux");
  GstElement* rec_sink = gst_element_factory_make("filesink", "rfsink");
  std::string enc_err;
  GstElement* rec_enc = TryMakeH264Encoder(&enc_err);

  if (!tee || !record_bin || !rec_queue || !rec_convert || !rec_enc || !rec_parse ||
      !rec_mux || !rec_sink) {
    if (rec_enc) {
      gst_object_unref(rec_enc);
    }
    if (tee) {
      gst_object_unref(tee);
    }
    if (record_bin) {
      gst_object_unref(record_bin);
    }
    gst_object_unref(vcs);
    gst_pad_link(vq_src, vcs_sink);
    gst_object_unref(vcs_sink);
    gst_object_unref(vq_src);
    gst_object_unref(vq);
    if (err_out) {
      *err_out = enc_err.empty() ? "failed to create tee record elements" : enc_err;
    }
    return false;
  }

  g_object_set(rec_sink, "location", path.c_str(), nullptr);
  g_object_set(rec_queue, "max-size-buffers", 30, "max-size-time", (guint64)0,
               "max-size-bytes", (guint)0, "leaky", 2, nullptr);

  gst_bin_add_many(GST_BIN(record_bin), rec_queue, rec_convert, rec_enc, rec_parse, rec_mux,
                   rec_sink, nullptr);
  if (!gst_element_link_many(rec_queue, rec_convert, rec_enc, rec_parse, rec_mux, rec_sink,
                             nullptr)) {
    gst_object_unref(vcs);
    gst_pad_link(vq_src, vcs_sink);
    gst_object_unref(vcs_sink);
    gst_object_unref(vq_src);
    gst_object_unref(vq);
    gst_object_unref(tee);
    gst_object_unref(record_bin);
    if (err_out) {
      *err_out = "failed to link record branch";
    }
    return false;
  }

  gst_bin_add(GST_BIN(g_pipeline), tee);
  gst_bin_add(GST_BIN(g_pipeline), record_bin);

  if (!gst_element_link(vq, tee)) {
    gst_bin_remove(GST_BIN(g_pipeline), record_bin);
    gst_bin_remove(GST_BIN(g_pipeline), tee);
    gst_object_unref(vcs);
    gst_pad_link(vq_src, vcs_sink);
    gst_object_unref(vcs_sink);
    gst_object_unref(vq_src);
    gst_object_unref(vq);
    if (err_out) {
      *err_out = "failed to link vq to tee";
    }
    return false;
  }

  GstPad* tee_disp = gst_element_request_pad_simple(tee, "src_%u");
  GstPad* tee_rec = gst_element_request_pad_simple(tee, "src_%u");
  GstPad* rec_queue_sink = gst_element_get_static_pad(rec_queue, "sink");
  if (!tee_disp || !tee_rec || !rec_queue_sink ||
      gst_pad_link(tee_disp, vcs_sink) != GST_PAD_LINK_OK ||
      gst_pad_link(tee_rec, rec_queue_sink) != GST_PAD_LINK_OK) {
    if (tee_disp) {
      gst_object_unref(tee_disp);
    }
    if (tee_rec) {
      gst_object_unref(tee_rec);
    }
    if (rec_queue_sink) {
      gst_object_unref(rec_queue_sink);
    }
    gst_element_unlink(vq, tee);
    gst_bin_remove(GST_BIN(g_pipeline), record_bin);
    gst_bin_remove(GST_BIN(g_pipeline), tee);
    gst_pad_link(vq_src, vcs_sink);
    gst_object_unref(vcs);
    gst_object_unref(vcs_sink);
    gst_object_unref(vq_src);
    gst_object_unref(vq);
    if (err_out) {
      *err_out = "failed to link tee branches";
    }
    return false;
  }
  gst_object_unref(rec_queue_sink);

  gst_element_sync_state_with_parent(tee);
  gst_element_sync_state_with_parent(record_bin);

  g_record_via_tee = true;
  g_record_tee = tee;
  g_record_vq = vq;
  g_record_vcs = vcs;
  g_record_tee_display_pad = tee_disp;
  g_record_tee_record_pad = tee_rec;
  g_record_pipeline = record_bin;

  gst_object_unref(vcs_sink);
  gst_object_unref(vq_src);
  return true;
}

bool SetUdpTcpUriOnSource(GstElement* pipeline, const std::string& uri) {
  std::string host;
  int port = 0;
  if (ContainsIgnoreCase(uri, "tcp://")) {
    size_t pos = uri.find("://");
    if (pos == std::string::npos) {
      return false;
    }
    std::string rest = uri.substr(pos + 3);
    size_t colon = rest.find(':');
    if (colon == std::string::npos) {
      return false;
    }
    host = rest.substr(0, colon);
    port = std::atoi(rest.substr(colon + 1).c_str());
    GstElement* tcp = gst_bin_get_by_name(GST_BIN(pipeline), "tcp");
    if (!tcp) {
      return false;
    }
    g_object_set(tcp, "host", host.c_str(), "port", port, nullptr);
    gst_object_unref(tcp);
    return true;
  }

  size_t pos = uri.find("://");
  if (pos == std::string::npos) {
    return false;
  }
  std::string rest = uri.substr(pos + 3);
  size_t colon = rest.find(':');
  if (colon == std::string::npos) {
    return false;
  }
  host = rest.substr(0, colon);
  port = std::atoi(rest.substr(colon + 1).c_str());

  GstElement* udp = gst_bin_get_by_name(GST_BIN(pipeline), "udp");
  if (!udp) {
    return false;
  }
  const std::string udp_uri = "udp://" + host + ":" + std::to_string(port);
  g_object_set(udp, "uri", udp_uri.c_str(), nullptr);
  gst_object_unref(udp);
  return true;
}

bool SetRecordUriOnSource(GstElement* pipeline, const std::string& uri) {
  std::string host;
  int port = 0;
  if (ContainsIgnoreCase(uri, "tcp://")) {
    size_t pos = uri.find("://");
    if (pos == std::string::npos) return false;
    std::string rest = uri.substr(pos + 3);
    size_t colon = rest.find(':');
    if (colon == std::string::npos) return false;
    host = rest.substr(0, colon);
    port = std::atoi(rest.substr(colon + 1).c_str());
    GstElement* tcp = gst_bin_get_by_name(GST_BIN(pipeline), "rtcp");
    if (!tcp) return false;
    g_object_set(tcp, "host", host.c_str(), "port", port, nullptr);
    gst_object_unref(tcp);
    return true;
  }
  if (ContainsIgnoreCase(uri, "udp://") || ContainsIgnoreCase(uri, "udp265://") ||
      ContainsIgnoreCase(uri, "mpegts://")) {
    size_t pos = uri.find("://");
    if (pos == std::string::npos) return false;
    std::string rest = uri.substr(pos + 3);
    size_t colon = rest.find(':');
    if (colon == std::string::npos) return false;
    host = rest.substr(0, colon);
    port = std::atoi(rest.substr(colon + 1).c_str());
    GstElement* udp = gst_bin_get_by_name(GST_BIN(pipeline), "rudp");
    if (!udp) return false;
    const std::string udp_uri = "udp://" + host + ":" + std::to_string(port);
    g_object_set(udp, "uri", udp_uri.c_str(), nullptr);
    gst_object_unref(udp);
    return true;
  }
  return true;
}

void AppendSyncBusError(GstBus* bus, std::string* out) {
  if (!bus || !out) {
    return;
  }
  GstMessage* msg = gst_bus_timed_pop_filtered(
      bus, 0, static_cast<GstMessageType>(GST_MESSAGE_ERROR | GST_MESSAGE_WARNING));
  if (!msg) {
    return;
  }
  if (GST_MESSAGE_TYPE(msg) == GST_MESSAGE_ERROR) {
    GError* err = nullptr;
    gchar* dbg = nullptr;
    gst_message_parse_error(msg, &err, &dbg);
    if (err) {
      *out = err->message;
      g_error_free(err);
    }
    if (dbg) {
      if (!out->empty()) {
        *out += " | ";
      }
      *out += dbg;
      g_free(dbg);
    }
  } else {
    GError* err = nullptr;
    gchar* dbg = nullptr;
    gst_message_parse_warning(msg, &err, &dbg);
    if (err) {
      *out = err->message;
      g_error_free(err);
    }
    if (dbg) {
      g_free(dbg);
    }
  }
  gst_message_unref(msg);
}

bool WaitPipelinePlaying(GstElement* pipeline, GstBus* bus, std::string* err_out,
                         int timeout_seconds) {
  const guint64 timeout_ns =
      static_cast<guint64>(std::max(3, timeout_seconds)) * GST_SECOND;
  const GstClockTime deadline = gst_util_get_timestamp() + timeout_ns;

  auto remaining_ns = [&]() -> GstClockTime {
    const GstClockTime now = gst_util_get_timestamp();
    if (now >= deadline) {
      return 0;
    }
    return deadline - now;
  };

  auto fail = [&](const char* msg) -> bool {
    if (err_out) {
      *err_out = msg;
      AppendSyncBusError(bus, err_out);
    }
    return false;
  };

  GstState state = GST_STATE_NULL;
  GstState pending = GST_STATE_VOID_PENDING;

  if (gst_element_set_state(pipeline, GST_STATE_READY) == GST_STATE_CHANGE_FAILURE) {
    return fail("set_state(READY) failed");
  }
  gst_element_get_state(pipeline, &state, &pending, 2 * GST_SECOND);

  const GstStateChangeReturn pause_ret =
      gst_element_set_state(pipeline, GST_STATE_PAUSED);
  if (pause_ret == GST_STATE_CHANGE_FAILURE) {
    return fail("set_state(PAUSED) failed");
  }
  gst_element_get_state(pipeline, &state, &pending, remaining_ns());

  const GstStateChangeReturn play_ret =
      gst_element_set_state(pipeline, GST_STATE_PLAYING);
  if (play_ret == GST_STATE_CHANGE_FAILURE) {
    return fail("set_state(PLAYING) failed");
  }

  const GstStateChangeReturn wait_ret =
      gst_element_get_state(pipeline, &state, &pending, remaining_ns());

  if (wait_ret == GST_STATE_CHANGE_FAILURE) {
    return fail("pipeline failed to go PLAYING");
  }

  // 直播 RTSP 常返回 NO_PREROLL；PAUSED/PLAYING 均可继续
  if (state != GST_STATE_PLAYING && state != GST_STATE_PAUSED) {
    if (err_out) {
      *err_out = "pipeline stuck in state ";
      *err_out += gst_element_state_get_name(state);
      AppendSyncBusError(bus, err_out);
    }
    return false;
  }

  GstMessage* err_msg = gst_bus_timed_pop_filtered(bus, 0, GST_MESSAGE_ERROR);
  if (err_msg) {
    if (err_out) {
      GError* err = nullptr;
      gchar* dbg = nullptr;
      gst_message_parse_error(err_msg, &err, &dbg);
      if (err) {
        *err_out = err->message;
        g_error_free(err);
      } else {
        *err_out = "pipeline error after preroll";
      }
      if (dbg) {
        if (!err_out->empty()) {
          *err_out += " | ";
        }
        *err_out += dbg;
        g_free(dbg);
      }
    }
    gst_message_unref(err_msg);
    return false;
  }
  return true;
}

bool WaitForFirstFrame(int timeout_seconds, std::string* err_out) {
  const auto deadline = std::chrono::steady_clock::now() +
                        std::chrono::seconds(std::max(3, timeout_seconds));
  while (std::chrono::steady_clock::now() < deadline) {
    if (g_frames_presented.load(std::memory_order_relaxed) > 0) {
      AGC_GST_LOGI("first video frame received");
      return true;
    }
    if (!g_bus_running.load(std::memory_order_relaxed)) {
      if (err_out) {
        std::lock_guard<std::mutex> lk(g_mutex);
        *err_out = g_last_error.empty() ? "pipeline stopped before first frame"
                                        : g_last_error;
      }
      return false;
    }
    std::this_thread::sleep_for(std::chrono::milliseconds(40));
  }
  if (err_out) {
    *err_out = "no video frame within timeout";
  }
  AGC_GST_LOGE("no video frame within %ds", std::max(3, timeout_seconds));
  return false;
}

void GstBusLoop(GstBus* bus) {
  while (g_bus_running.load()) {
    GstMessage* msg =
        gst_bus_timed_pop_filtered(bus, 120 * GST_MSECOND,
                                   static_cast<GstMessageType>(GST_MESSAGE_ERROR | GST_MESSAGE_EOS));
    if (!msg) {
      continue;
    }
    switch (GST_MESSAGE_TYPE(msg)) {
      case GST_MESSAGE_ERROR: {
        GError* err = nullptr;
        gchar* dbg = nullptr;
        gst_message_parse_error(msg, &err, &dbg);
        // 不在此处抢 g_mutex，避免与 nativeStart 中 StopPipeline 的 join 形成死锁
        if (err) {
          g_last_error = err->message;
        } else {
          g_last_error = "GStreamer ERROR";
        }
        if (dbg) {
          g_last_error += " | ";
          g_last_error += dbg;
        }
        if (err) {
          g_error_free(err);
        }
        if (dbg) {
          g_free(dbg);
        }
        NotifyAndroidPipelineStopped(g_last_error);
        g_bus_running = false;
        break;
      }
      case GST_MESSAGE_EOS:
        g_last_error = "GStreamer EOS";
        NotifyAndroidPipelineStopped(g_last_error);
        g_bus_running = false;
        break;
      default:
        break;
    }
    gst_message_unref(msg);
  }
}

void StopPipelineUnlocked(JNIEnv* env) {
  g_frames_presented.store(0);
  g_reported_video_w.store(0);
  g_reported_video_h.store(0);
  g_bus_running = false;
  if (g_bus_thread.joinable()) {
    g_bus_thread.join();
  }

  StopRecordingTeeUnlocked();
  if (g_record_pipeline) {
    FinalizeAndReleaseRecordingPipeline(g_record_pipeline);
    g_record_pipeline = nullptr;
  }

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

}  // namespace

// 由 ndk-build 生成的 libgstreamer_android.so 导出；须在 gst_init 前调用以注册静态插件
extern "C" void gst_init_static_plugins(void);

extern "C" JNIEXPORT void JNICALL
Java_com_agc_groundcontrol_gstreamer_AgcGstreamerRtsp_nativeSetGstRuntimePaths(JNIEnv* env,
                                                                      jclass,
                                                                      jstring jplugin_dir,
                                                                      jstring jnative_lib_dir) {
  std::lock_guard<std::mutex> lk(g_mutex);
  g_gst_plugin_dir.clear();
  g_gst_native_lib_dir.clear();
  if (jplugin_dir != nullptr) {
    const char* c = env->GetStringUTFChars(jplugin_dir, nullptr);
    if (c != nullptr) {
      g_gst_plugin_dir = c;
      env->ReleaseStringUTFChars(jplugin_dir, c);
    }
  }
  if (jnative_lib_dir != nullptr) {
    const char* c = env->GetStringUTFChars(jnative_lib_dir, nullptr);
    if (c != nullptr) {
      g_gst_native_lib_dir = c;
      env->ReleaseStringUTFChars(jnative_lib_dir, c);
    }
  }
}

extern "C" JNIEXPORT jboolean JNICALL
Java_com_agc_groundcontrol_gstreamer_AgcGstreamerRtsp_nativeIsRuntimeReady(JNIEnv* env, jclass) {
  if (!EnsureAgcRtspJniCache(env)) {
    return JNI_FALSE;
  }
  static std::atomic<bool> inited{false};
  if (inited.load()) {
    return JNI_TRUE;
  }

  if (!g_gst_plugin_dir.empty()) {
    g_setenv("GST_PLUGIN_SYSTEM_PATH_1_0", g_gst_plugin_dir.c_str(), 1);
  }
  if (!g_gst_native_lib_dir.empty()) {
    const char* ld = getenv("LD_LIBRARY_PATH");
    if (ld != nullptr && ld[0] != '\0') {
      g_setenv("LD_LIBRARY_PATH", (g_gst_native_lib_dir + ":" + ld).c_str(), 1);
    } else {
      g_setenv("LD_LIBRARY_PATH", g_gst_native_lib_dir.c_str(), 1);
    }
  }

  gst_init_static_plugins();

  GError* err = nullptr;
  if (!gst_init_check(nullptr, nullptr, &err)) {
    std::lock_guard<std::mutex> lk(g_mutex);
    g_last_error = err ? err->message : "gst_init_check failed";
    if (err) {
      g_error_free(err);
    }
    return JNI_FALSE;
  }
  inited.store(true);
  return JNI_TRUE;
}

extern "C" JNIEXPORT jint JNICALL
Java_com_agc_groundcontrol_gstreamer_AgcGstreamerRtsp_nativeStart(JNIEnv* env,
                                                         jclass,
                                                         jstring jurl,
                                                         jobject jsurface,
                                                         jboolean jlow_latency,
                                                         jboolean jforce_tcp,
                                                         jint jtimeout) {
  std::lock_guard<std::mutex> lk(g_mutex);
  StopPipelineUnlocked(env);
  g_reported_video_w.store(0);
  g_reported_video_h.store(0);
  env->GetJavaVM(&g_jvm);
  if (!EnsureAgcRtspJniCache(env)) {
    g_last_error = "AgcGstreamerRtsp JNI cache init failed";
    return -1;
  }

  if (!jurl || !jsurface) {
    g_last_error = "url or surface is null";
    return -1;
  }

  const char* url_c = env->GetStringUTFChars(jurl, nullptr);
  if (!url_c) {
    g_last_error = "GetStringUTFChars failed";
    return -1;
  }
  const std::string uri(url_c);
  env->ReleaseStringUTFChars(jurl, url_c);

  g_surface_global = env->NewGlobalRef(jsurface);
  if (!g_surface_global) {
    g_last_error = "NewGlobalRef(surface) failed";
    return -1;
  }

  g_native_window = ANativeWindow_fromSurface(env, g_surface_global);
  if (!g_native_window) {
    env->DeleteGlobalRef(g_surface_global);
    g_surface_global = nullptr;
    g_last_error = "ANativeWindow_fromSurface failed";
    return -1;
  }

  const bool low_latency = jlow_latency == JNI_TRUE;
  const bool force_tcp = jforce_tcp == JNI_TRUE;
  const int timeout_seconds = std::max(1, static_cast<int>(jtimeout));

  const bool is_rtsp =
      StartsWithIgnoreCase(uri, "rtsp://") || StartsWithIgnoreCase(uri, "rtsps://");

  if (is_rtsp) {
    const std::string qgc_desc =
        BuildRtspLaunch(uri, low_latency, force_tcp, timeout_seconds);
    const std::string convert_desc =
        BuildRtspLaunchVideoconvertFallback(uri, low_latency, force_tcp, timeout_seconds);
    const std::string fallback_desc =
        BuildRtspLaunchUridecodebinFallback(uri, low_latency);
    // glupload 主路径 → videoconvert 回退 → uridecodebin
    const char* attempts[3] = {qgc_desc.c_str(), convert_desc.c_str(),
                               fallback_desc.c_str()};
    const bool fallback_flags[3] = {false, false, true};

    AGC_GST_LOGI("nativeStart RTSP url=%s force_tcp=%d low_latency=%d timeout=%ds",
                 uri.c_str(), force_tcp ? 1 : 0, low_latency ? 1 : 0,
                 timeout_seconds);

    for (int i = 0; i < 3; ++i) {
      GError* perr = nullptr;
      AGC_GST_LOGI("RTSP pipeline attempt %d: %s", i + 1, attempts[i]);
      GstElement* pipeline = gst_parse_launch(attempts[i], &perr);
      if (!pipeline) {
        g_last_error = perr ? perr->message : "gst_parse_launch failed";
        AGC_GST_LOGE("gst_parse_launch failed: %s", g_last_error.c_str());
        if (perr) {
          g_error_free(perr);
        }
        continue;
      }
      if (TryStartParsedPipeline(pipeline, env, low_latency, force_tcp, timeout_seconds,
                                 fallback_flags[i])) {
        AGC_GST_LOGI("RTSP pipeline started on attempt %d", i + 1);
        return 0;
      }
      AGC_GST_LOGE("pipeline attempt %d failed: %s", i + 1, g_last_error.c_str());
      gst_element_set_state(pipeline, GST_STATE_NULL);
      gst_object_unref(pipeline);
    }
    StopPipelineUnlocked(env);
    return -1;
  }

  std::string desc;
  bool needs_socket_props = false;
  if (StartsWithIgnoreCase(uri, "uvc://")) {
    const std::string device = ParseUvcDeviceFromUri(uri);
    if (device.empty()) {
      g_last_error = "Invalid uvc:// URI (missing device id)";
      StopPipelineUnlocked(env);
      return -1;
    }
    if (StartsWithIgnoreCase(device, "usb-direct:")) {
      g_last_error =
          "usb-direct capture must use UVCAndroid path (not ahcsrc GStreamer)";
      StopPipelineUnlocked(env);
      return -1;
    }
    desc = BuildUvcLaunch(device, low_latency);
    if (desc.empty()) {
      g_last_error = "Invalid UVC device id for ahcsrc (use usb-direct on Android)";
      StopPipelineUnlocked(env);
      return -1;
    }
  } else if (ContainsIgnoreCase(uri, "udp://") || ContainsIgnoreCase(uri, "udp265://") ||
             ContainsIgnoreCase(uri, "mpegts://") || ContainsIgnoreCase(uri, "tcp://")) {
    desc = BuildUdpTcpLaunch(uri, low_latency);
    needs_socket_props = true;
  } else {
    g_last_error =
        "Unsupported URI (use rtsp://, uvc://, udp://, udp265://, mpegts://, tcp://)";
    StopPipelineUnlocked(env);
    return -1;
  }

  GError* perr = nullptr;
  GstElement* pipeline = gst_parse_launch(desc.c_str(), &perr);
  if (!pipeline) {
    g_last_error = perr ? perr->message : "gst_parse_launch failed";
    if (perr) {
      g_error_free(perr);
    }
    StopPipelineUnlocked(env);
    return -1;
  }

  if (needs_socket_props && !SetUdpTcpUriOnSource(pipeline, uri)) {
    gst_object_unref(pipeline);
    g_last_error = "Failed to set udp/tcp uri on pipeline";
    StopPipelineUnlocked(env);
    return -1;
  }

  TuneRtspPipeline(pipeline, low_latency, force_tcp, timeout_seconds, false);
  if (!TryStartParsedPipeline(pipeline, env, low_latency, force_tcp, timeout_seconds, false)) {
    gst_element_set_state(pipeline, GST_STATE_NULL);
    gst_object_unref(pipeline);
    StopPipelineUnlocked(env);
    return -1;
  }
  return 0;
}

extern "C" JNIEXPORT void JNICALL Java_com_agc_groundcontrol_gstreamer_AgcGstreamerRtsp_nativeStop(JNIEnv* env,
                                                                                            jclass) {
  std::lock_guard<std::mutex> lk(g_mutex);
  StopPipelineUnlocked(env);
}

extern "C" JNIEXPORT jint JNICALL
Java_com_agc_groundcontrol_gstreamer_AgcGstreamerRtsp_nativeStartRecording(JNIEnv* env,
                                                                  jclass,
                                                                  jstring jurl,
                                                                  jstring jpath,
                                                                  jboolean jlow_latency,
                                                                  jboolean jforce_tcp,
                                                                  jint jtimeout) {
  std::lock_guard<std::mutex> lk(g_mutex);
  if (!jurl || !jpath) {
    g_last_error = "record url/path is null";
    return -1;
  }
  const char* url_c = env->GetStringUTFChars(jurl, nullptr);
  const char* path_c = env->GetStringUTFChars(jpath, nullptr);
  if (!url_c || !path_c) {
    if (url_c) env->ReleaseStringUTFChars(jurl, url_c);
    if (path_c) env->ReleaseStringUTFChars(jpath, path_c);
    g_last_error = "GetStringUTFChars failed";
    return -1;
  }
  const std::string uri(url_c);
  const std::string path(path_c);
  env->ReleaseStringUTFChars(jurl, url_c);
  env->ReleaseStringUTFChars(jpath, path_c);

  if (g_record_pipeline) {
    if (g_record_via_tee) {
      StopRecordingTeeUnlocked();
    } else {
      FinalizeAndReleaseRecordingPipeline(g_record_pipeline);
      g_record_pipeline = nullptr;
    }
  }

  // 播放 pipeline 已在运行时：从解码支路 tee 录制，避免第二条 RTSP 连接失败
  if (g_pipeline) {
    std::string tee_err;
    if (StartRecordingFromPlaybackTee(path, &tee_err)) {
      g_last_error.clear();
      return 0;
    }
    g_last_error = tee_err.empty() ? "tee recording failed" : tee_err;
    return -1;
  }

  const bool low_latency = jlow_latency == JNI_TRUE;
  const bool force_tcp = jforce_tcp == JNI_TRUE;
  const int timeout_seconds = std::max(1, static_cast<int>(jtimeout));
  GstElement* rp = nullptr;
  GError* err = nullptr;
  const char* encoders[] = {
      "h264remux",
      "h265remux",
      "x264enc tune=zerolatency speed-preset=ultrafast bitrate=4000 key-int-max=30",
      "openh264enc bitrate=4000000",
      "avenc_h264 bitrate=4000000",
  };
  std::string parse_errors;
  for (const char* enc : encoders) {
    const std::string desc = BuildRecordLaunch(uri, low_latency, force_tcp, timeout_seconds, enc);
    if (desc.empty()) {
      g_last_error = "Unsupported URI for recording";
      return -1;
    }
    err = nullptr;
    rp = gst_parse_launch(desc.c_str(), &err);
    if (rp) {
      break;
    }
    if (err) {
      parse_errors += "[";
      parse_errors += enc;
      parse_errors += "] ";
      parse_errors += err->message;
      parse_errors += " | ";
      g_error_free(err);
    }
  }
  if (!rp) {
    g_last_error = parse_errors.empty() ? "record gst_parse_launch failed" : parse_errors;
    return -1;
  }
  GstElement* fsink = gst_bin_get_by_name(GST_BIN(rp), "rfsink");
  if (!fsink) {
    gst_object_unref(rp);
    g_last_error = "record filesink not found";
    return -1;
  }
  g_object_set(fsink, "location", path.c_str(), nullptr);
  gst_object_unref(fsink);

  if (!SetRecordUriOnSource(rp, uri)) {
    gst_element_set_state(rp, GST_STATE_NULL);
    gst_object_unref(rp);
    g_last_error = "Failed to set record udp/tcp uri";
    return -1;
  }

  GstBus* bus = gst_element_get_bus(rp);
  std::string play_err;
  const bool ok = WaitPipelinePlaying(rp, bus, &play_err, 15);
  if (bus) {
    gst_object_unref(bus);
  }
  if (!ok) {
    gst_element_set_state(rp, GST_STATE_NULL);
    gst_object_unref(rp);
    g_last_error = play_err.empty() ? "record pipeline failed to go PLAYING" : play_err;
    return -1;
  }
  g_record_pipeline = rp;
  g_last_error.clear();
  return 0;
}

extern "C" JNIEXPORT void JNICALL
Java_com_agc_groundcontrol_gstreamer_AgcGstreamerRtsp_nativeStopRecording(JNIEnv*, jclass) {
  std::lock_guard<std::mutex> lk(g_mutex);
  if (g_record_via_tee) {
    StopRecordingTeeUnlocked();
    return;
  }
  if (g_record_pipeline) {
    FinalizeAndReleaseRecordingPipeline(g_record_pipeline);
    g_record_pipeline = nullptr;
  }
}

extern "C" JNIEXPORT jlong JNICALL
Java_com_agc_groundcontrol_gstreamer_AgcGstreamerRtsp_nativePullFrameCount(JNIEnv*, jclass) {
  return static_cast<jlong>(g_frames_presented.exchange(0));
}

extern "C" JNIEXPORT jstring JNICALL
Java_com_agc_groundcontrol_gstreamer_AgcGstreamerRtsp_nativeLastError(JNIEnv* env, jclass) {
  std::lock_guard<std::mutex> lk(g_mutex);
  if (g_last_error.empty()) {
    return env->NewStringUTF("");
  }
  return env->NewStringUTF(g_last_error.c_str());
}
