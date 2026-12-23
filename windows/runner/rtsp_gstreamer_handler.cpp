#include "rtsp_gstreamer_handler.h"

#ifndef _WINSOCKAPI_
#define _WINSOCKAPI_
#endif
#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>

#include <algorithm>
#include <atomic>
#include <cctype>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <memory>
#include <mutex>
#include <string>
#include <thread>

static std::atomic<bool> g_pause_texture_updates{false};

#ifdef AGC_HAVE_GSTREAMER
#pragma warning(push, 0)
#include <gst/app/gstappsink.h>
#include <gst/gst.h>
#include <gst/gstbus.h>
#include <gst/gstdevice.h>
#include <gst/gstdevicemonitor.h>
#include <gst/gstmessage.h>
#include <gst/gstsample.h>
#pragma warning(pop)

struct RtspGstreamerHandler::GstPipelineState {
  GstElement* pipeline = nullptr;
  GstElement* appsink = nullptr;
  std::thread worker;
  std::atomic<bool> running{false};
};

namespace {

std::string ToLower(std::string s) {
  std::transform(s.begin(), s.end(), s.begin(),
                 [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
  return s;
}

bool StartsWithIgnoreCase(const std::string& s, const char* prefix) {
  const size_t n = std::strlen(prefix);
  return s.size() >= n && _strnicmp(s.c_str(), prefix, static_cast<int>(n)) == 0;
}

bool ContainsIgnoreCase(const std::string& s, const char* needle) {
  return ToLower(s).find(ToLower(std::string(needle))) != std::string::npos;
}

std::string BuildRtspLaunch(const std::string& uri,
                            bool low_latency,
                            bool force_tcp,
                            int timeout_seconds) {
  std::string esc;
  esc.reserve(uri.size() + 16);
  for (char c : uri) {
    if (c == '\\' || c == '"') {
      esc.push_back('\\');
    }
    esc.push_back(c);
  }

  const int latency_ms = low_latency ? 25 : 120;
  std::string head = std::string("rtspsrc name=rs location=\"") + esc + "\" latency=" +
                     std::to_string(latency_ms);
  if (force_tcp) {
    head += " protocols=4";  // GST_RTSP_LOWER_TRANS_TCP
  }
  if (low_latency) {
    head += " drop-on-latency=true do-rtcp=true is-live=true";
  }
  head += " tcp-timeout=" + std::to_string(std::max(1, timeout_seconds) * 1000000);
  const char* jitter = low_latency ? "" : " ! rtpjitterbuffer latency=25";
  const char* tail =
      low_latency
          ? " ! parsebin name=parse ! decodebin3 name=dec ! queue max-size-buffers=1 "
            "max-size-time=0 max-size-bytes=0 leaky=downstream ! videoconvert ! "
            "video/x-raw,format=RGBA ! appsink name=outsink emit-signals=false sync=false "
            "max-buffers=1 drop=true"
          : " ! parsebin name=parse ! decodebin3 name=dec ! queue max-size-buffers=2 "
            "max-size-time=0 max-size-bytes=0 leaky=downstream ! videoconvert ! "
            "video/x-raw,format=RGBA ! appsink name=outsink emit-signals=false sync=false "
            "max-buffers=1 drop=true";
  return head + jitter + tail;
}

std::string BuildRtspLaunchUridecodebinFallback(const std::string& uri,
                                                bool low_latency) {
  std::string esc;
  esc.reserve(uri.size() + 16);
  for (char c : uri) {
    if (c == '\\' || c == '"') {
      esc.push_back('\\');
    }
    esc.push_back(c);
  }
  const char* tail =
      low_latency
          ? "queue max-size-buffers=1 max-size-time=0 max-size-bytes=0 leaky=downstream "
            "! videoconvert ! video/x-raw,format=RGBA ! appsink name=outsink "
            "emit-signals=false sync=false max-buffers=1 drop=true"
          : "queue max-size-buffers=2 max-size-time=0 max-size-bytes=0 leaky=downstream "
            "! videoconvert ! video/x-raw,format=RGBA ! appsink name=outsink "
            "emit-signals=false sync=false max-buffers=1 drop=true";
  return std::string("uridecodebin name=ud uri=\"") + esc + "\" ! " + tail;
}

struct RtspSourceOpts {
  bool force_tcp = false;
  int timeout_us = 10000000;
};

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
  g_object_set(source, "latency", 25, "tcp-timeout", opts->timeout_us, nullptr);
  if (opts->force_tcp) {
    g_object_set(source, "protocols", 4, nullptr);
  }
}

void AppendSyncBusError(GstBus* bus, std::string* out) {
  if (!bus || !out) {
    return;
  }
  GstMessage* msg =
      gst_bus_timed_pop_filtered(bus, 0, GST_MESSAGE_ERROR);
  if (!msg) {
    return;
  }
  GError* err = nullptr;
  gchar* dbg = nullptr;
  gst_message_parse_error(msg, &err, &dbg);
  if (err) {
    if (!out->empty()) {
      *out += " | ";
    }
    *out += err->message;
    g_error_free(err);
  }
  if (dbg) {
    if (!out->empty()) {
      *out += " | ";
    }
    *out += dbg;
    g_free(dbg);
  }
  gst_message_unref(msg);
}

bool WaitPipelinePlaying(GstElement* pipeline,
                         GstBus* bus,
                         std::string* err_out,
                         int timeout_seconds) {
  const guint64 timeout_ns =
      static_cast<guint64>(std::max(3, timeout_seconds)) * GST_SECOND;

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

  if (gst_element_set_state(pipeline, GST_STATE_PAUSED) == GST_STATE_CHANGE_FAILURE) {
    return fail("set_state(PAUSED) failed");
  }
  gst_element_get_state(pipeline, &state, &pending, timeout_ns);

  if (gst_element_set_state(pipeline, GST_STATE_PLAYING) == GST_STATE_CHANGE_FAILURE) {
    return fail("set_state(PLAYING) failed");
  }

  const GstStateChangeReturn wait_ret =
      gst_element_get_state(pipeline, &state, &pending, timeout_ns);
  if (wait_ret == GST_STATE_CHANGE_FAILURE) {
    return fail("pipeline failed to go PLAYING");
  }

  // 直播 RTSP 常返回 NO_PREROLL；PAUSED/PLAYING 均可继续
  if (state != GST_STATE_PLAYING && state != GST_STATE_PAUSED) {
    if (err_out) {
      *err_out = std::string("pipeline stuck in state ") +
                 gst_element_state_get_name(state);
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

bool TryStartRtspParsedPipeline(GstElement* pipeline,
                                int timeout_seconds,
                                std::string* error_out,
                                GstElement** appsink_out) {
  GstElement* appsink = gst_bin_get_by_name(GST_BIN(pipeline), "outsink");
  if (!appsink) {
    if (error_out) {
      *error_out = "appsink 'outsink' not found";
    }
    return false;
  }

  GstBus* bus = gst_element_get_bus(pipeline);
  const bool ok = WaitPipelinePlaying(pipeline, bus, error_out, timeout_seconds);
  if (bus) {
    gst_object_unref(bus);
  }
  if (!ok) {
    gst_object_unref(appsink);
    return false;
  }
  *appsink_out = appsink;
  return true;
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

std::string EscapeGstProperty(const std::string& value) {
  std::string esc;
  esc.reserve(value.size() + 8);
  for (char c : value) {
    if (c == '\\' || c == '"') {
      esc.push_back('\\');
    }
    esc.push_back(c);
  }
  return esc;
}

std::string BuildUvcLaunch(const std::string& device_name, bool low_latency) {
  const std::string esc = EscapeGstProperty(device_name);
  // UVC/DirectShow 输出的是未压缩视频，不需要 decodebin3。多一级 decodebin3
  // 会在部分虚拟摄像头驱动上停在 PAUSED/空帧，表现为“已连接但帧率 0”。
  const char* queue = low_latency
                          ? "queue max-size-buffers=1 max-size-time=0 "
                            "max-size-bytes=0 leaky=downstream"
                          : "queue max-size-buffers=2 max-size-time=0 "
                            "max-size-bytes=0 leaky=downstream";
  // tee 让「预览 appsink」和「录制分支」共享同一路采集；UVC 设备只允许单生产者，
  // 不能为录制再开一条 dshowvideosrc 管线，所以录制必须从预览管线分叉。
  return std::string("dshowvideosrc device-name=\"") + esc + "\" ! " + queue +
         " ! videoconvert ! video/x-raw,format=RGBA ! tee name=vt"
         " ! queue ! appsink name=outsink "
         "emit-signals=false sync=false max-buffers=1 drop=true";
}

std::string BuildUdpTcpLaunch(const std::string& uri) {
  if (ContainsIgnoreCase(uri, "tcp://")) {
    return "tcpclientsrc name=tcp ! queue ! parsebin name=parse ! decodebin3 name=dec "
           "! queue max-size-buffers=2 leaky=downstream ! videoconvert ! "
           "video/x-raw,format=RGBA ! appsink name=outsink emit-signals=false sync=false "
           "max-buffers=1 drop=true";
  }
  if (ContainsIgnoreCase(uri, "mpegts://")) {
    return "udpsrc name=udp ! queue ! parsebin name=parse ! decodebin3 name=dec "
           "! queue max-size-buffers=2 leaky=downstream ! videoconvert ! "
           "video/x-raw,format=RGBA ! appsink name=outsink emit-signals=false sync=false "
           "max-buffers=1 drop=true";
  }
  const bool h265 = ContainsIgnoreCase(uri, "udp265://");
  const char* caps =
      h265 ? "application/x-rtp,media=(string)video,clock-rate=(int)90000,encoding-name="
             "(string)H265"
           : "application/x-rtp,media=(string)video,clock-rate=(int)90000,encoding-name="
             "(string)H264";
  return std::string("udpsrc name=udp caps=\"") + caps +
         "\" ! queue ! parsebin name=parse ! decodebin3 name=dec "
         "! queue max-size-buffers=2 leaky=downstream ! videoconvert ! "
         "video/x-raw,format=RGBA ! appsink name=outsink emit-signals=false sync=false "
         "max-buffers=1 drop=true";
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
    if (encoder != nullptr && std::strcmp(encoder, "h264remux") == 0) {
      return head +
             " ! rtpjitterbuffer ! rtph264depay ! h264parse config-interval=-1 ! queue "
             "! mp4mux ! filesink name=rfsink";
    }
    if (encoder != nullptr && std::strcmp(encoder, "h265remux") == 0) {
      return head +
             " ! rtpjitterbuffer ! rtph265depay ! h265parse ! queue "
             "! mp4mux ! filesink name=rfsink";
    }
    return head + " ! decodebin3 ! videoconvert ! " + std::string(encoder) +
           " ! h264parse ! mp4mux ! filesink name=rfsink";
  }
  if (ContainsIgnoreCase(uri, "tcp://")) {
    return "tcpclientsrc name=rtcp ! queue ! parsebin ! decodebin3 ! videoconvert ! " +
           std::string(encoder) + " ! h264parse ! mp4mux ! filesink name=rfsink";
  }
  if (ContainsIgnoreCase(uri, "mpegts://")) {
    return "udpsrc name=rudp ! queue ! parsebin ! decodebin3 ! videoconvert ! " +
           std::string(encoder) + " ! h264parse ! mp4mux ! filesink name=rfsink";
  }
  if (ContainsIgnoreCase(uri, "udp://") || ContainsIgnoreCase(uri, "udp265://")) {
    const bool h265 = ContainsIgnoreCase(uri, "udp265://");
    if (h265 && encoder != nullptr && std::strcmp(encoder, "h264remux") == 0) {
      const char* caps =
          "application/x-rtp,media=(string)video,clock-rate=(int)90000,encoding-name="
          "(string)H265";
      return std::string("udpsrc name=rudp caps=\"") + caps +
             "\" ! queue ! rtph265depay ! h265parse ! queue "
             "! mp4mux ! filesink name=rfsink";
    }
    if (!h265 && encoder != nullptr && std::strcmp(encoder, "h264remux") == 0) {
      const char* caps =
          "application/x-rtp,media=(string)video,clock-rate=(int)90000,encoding-name="
          "(string)H264";
      return std::string("udpsrc name=rudp caps=\"") + caps +
             "\" ! queue ! rtph264depay ! h264parse config-interval=-1 ! queue "
             "! mp4mux ! filesink name=rfsink";
    }
    const bool h265_stream = ContainsIgnoreCase(uri, "udp265://");
    const char* caps =
        h265_stream ? "application/x-rtp,media=(string)video,clock-rate=(int)90000,encoding-name="
                        "(string)H265"
                    : "application/x-rtp,media=(string)video,clock-rate=(int)90000,encoding-name="
                        "(string)H264";
    return std::string("udpsrc name=rudp caps=\"") + caps +
           "\" ! queue ! parsebin ! decodebin3 ! videoconvert ! " + std::string(encoder) +
           " ! h264parse ! mp4mux ! filesink name=rfsink";
  }
  if (StartsWithIgnoreCase(uri, "uvc://")) {
    const std::string device = ParseUvcDeviceFromUri(uri);
    if (device.empty()) {
      return {};
    }
    return std::string("dshowvideosrc device-name=\"") + EscapeGstProperty(device) +
           "\" ! decodebin3 ! videoconvert ! " + std::string(encoder) +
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

bool SetRecordUriOnSource(GstElement* pipeline, const std::string& uri) {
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
    GstElement* tcp = gst_bin_get_by_name(GST_BIN(pipeline), "rtcp");
    if (!tcp) {
      return false;
    }
    g_object_set(tcp, "host", host.c_str(), "port", port, nullptr);
    gst_object_unref(tcp);
    return true;
  }
  if (ContainsIgnoreCase(uri, "udp://") || ContainsIgnoreCase(uri, "udp265://") ||
      ContainsIgnoreCase(uri, "mpegts://")) {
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
    GstElement* udp = gst_bin_get_by_name(GST_BIN(pipeline), "rudp");
    if (!udp) {
      return false;
    }
    const std::string udp_uri = "udp://" + host + ":" + std::to_string(port);
    g_object_set(udp, "uri", udp_uri.c_str(), nullptr);
    gst_object_unref(udp);
    return true;
  }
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

std::filesystem::path GetExeDirectory() {
  char exe_path[MAX_PATH] = {};
  const DWORD len = GetModuleFileNameA(nullptr, exe_path, MAX_PATH);
  if (len == 0 || len >= MAX_PATH) {
    return {};
  }
  return std::filesystem::path(exe_path).parent_path();
}

int CountPluginsInDir(const std::filesystem::path& plugins_dir) {
  if (plugins_dir.empty()) {
    return 0;
  }
  std::error_code ec;
  if (!std::filesystem::is_directory(plugins_dir, ec)) {
    return 0;
  }
  int count = 0;
  for (const auto& entry :
       std::filesystem::recursive_directory_iterator(
           plugins_dir, std::filesystem::directory_options::skip_permission_denied,
           ec)) {
    if (ec) {
      break;
    }
    if (entry.is_regular_file(ec)) {
      const auto ext = entry.path().extension().string();
      if (ext == ".dll" || ext == ".DLL") {
        ++count;
      }
    }
  }
  return count;
}

bool PluginDirHasFiles(const std::filesystem::path& plugins_dir) {
  return CountPluginsInDir(plugins_dir) > 0;
}

struct GStreamerRuntimeLayout {
  std::filesystem::path plugins_dir;
  std::filesystem::path bin_dir;
};

GStreamerRuntimeLayout ResolveGStreamerRuntime() {
  GStreamerRuntimeLayout layout;
  const auto exe_dir = GetExeDirectory();
  if (exe_dir.empty()) {
    return layout;
  }
  // Never fall back to the machine-wide GStreamer install. gst_init scans
  // every plugin there (gstpython/nvcodec/d3d12) and can abort the process.
  layout.plugins_dir = exe_dir / "gstreamer" / "lib" / "gstreamer-1.0";
  layout.bin_dir = exe_dir / "gstreamer" / "bin";
  return layout;
}

bool GStreamerRuntimeReady() {
  return PluginDirHasFiles(ResolveGStreamerRuntime().plugins_dir);
}

flutter::EncodableMap BuildGStreamerDiagnostics() {
  flutter::EncodableMap m;
#ifdef AGC_HAVE_GSTREAMER
  m[flutter::EncodableValue("compiled")] = flutter::EncodableValue(true);
#else
  m[flutter::EncodableValue("compiled")] = flutter::EncodableValue(false);
#endif

  const auto exe_dir = GetExeDirectory();
  m[flutter::EncodableValue("exeDir")] =
      flutter::EncodableValue(exe_dir.string());

  const auto bundled_plugins =
      exe_dir / "gstreamer" / "lib" / "gstreamer-1.0";
  m[flutter::EncodableValue("bundledPluginsDir")] =
      flutter::EncodableValue(bundled_plugins.string());
  m[flutter::EncodableValue("bundledPluginCount")] =
      flutter::EncodableValue(CountPluginsInDir(bundled_plugins));

  const auto layout = ResolveGStreamerRuntime();
  m[flutter::EncodableValue("resolvedPluginsDir")] =
      flutter::EncodableValue(layout.plugins_dir.string());
  m[flutter::EncodableValue("resolvedPluginCount")] =
      flutter::EncodableValue(CountPluginsInDir(layout.plugins_dir));
  m[flutter::EncodableValue("ready")] =
      flutter::EncodableValue(PluginDirHasFiles(layout.plugins_dir));

  const std::filesystem::path system_plugins =
      "C:\\Program Files\\gstreamer\\1.0\\msvc_x86_64\\lib\\gstreamer-1.0";
  m[flutter::EncodableValue("systemPluginsDir")] =
      flutter::EncodableValue(system_plugins.string());
  m[flutter::EncodableValue("systemPluginCount")] =
      flutter::EncodableValue(CountPluginsInDir(system_plugins));

  return m;
}

bool IsPlaybackGStreamerPluginFile(const std::filesystem::path& path);

bool IsDangerousGStreamerPluginFile(const std::filesystem::path& path) {
  std::string name = path.filename().string();
  for (char& c : name) {
    c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
  }
  static const char* kDangerous[] = {
      "gstpython.dll",         "gstdecklink.dll", "gstjack.dll",
      "gstges.dll",            "gstnvcodec.dll",  "gstd3d12.dll",
      "gstqsv.dll",            "gstamfcodec.dll", "gstwebview2.dll",
      "gstasio.dll",           "gstwinks.dll",
      "gstwinscreencap.dll",   "gstndi.dll",      "gstfrei0r.dll",
      "gstladspa.dll",         "gstaws.dll",
      "gstelevenlabs.dll",     "gstopengl.dll",   "gstwebrtc.dll",
      "gstwebrtcdsp.dll",      "gstwebrtchttp.dll", "gstwin32ipc.dll",
      "gstd3d.dll",            "gstcamerabin.dll", "gstrfbsrc.dll",
  };
  for (const char* item : kDangerous) {
    if (name == item) {
      return true;
    }
  }
  return false;
}

void DisablePluginFile(const std::filesystem::path& path) {
  std::error_code ec;
  auto dst = path;
  dst += ".off";
  // 只做改名隔离，不删除原 DLL；删除会让已打包的插件永久丢失。
  if (!std::filesystem::exists(path, ec)) {
    return;
  }
  std::filesystem::remove(dst, ec);
  std::filesystem::rename(path, dst, ec);
}

void DisableDangerousGStreamerPlugins(const std::filesystem::path& plugins_dir) {
  if (plugins_dir.empty()) {
    return;
  }
  std::error_code ec;
  if (!std::filesystem::is_directory(plugins_dir, ec)) {
    return;
  }
  for (const auto& entry : std::filesystem::directory_iterator(plugins_dir, ec)) {
    if (ec || !entry.is_regular_file(ec)) {
      continue;
    }
    const auto ext = entry.path().extension().string();
    if (ext != ".dll" && ext != ".DLL") {
      continue;
    }
    if (IsPlaybackGStreamerPluginFile(entry.path())) {
      continue;
    }
    DisablePluginFile(entry.path());
  }
}

bool IsPlaybackGStreamerPluginFile(const std::filesystem::path& path) {
  std::string name = path.filename().string();
  for (char& c : name) {
    c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
  }
  static const char* kPlayback[] = {
      "gstcoreelements.dll",      "gstapp.dll",
      "gstplayback.dll",          "gsttypefindfunctions.dll",
      "gstpbtypes.dll",           "gstrtsp.dll",
      "gstrtp.dll",               "gstrtpmanager.dll",
      "gstrtpmanagerbad.dll",     "gstudp.dll",
      "gsttcp.dll",               "gstvideoparsersbad.dll",
      "gstvideoconvertscale.dll", "gstd3d11.dll",
      "gstopenh264.dll",          "gstisomp4.dll",
      "gstautodetect.dll",        "gstgio.dll",
      "gstmpegtsdemux.dll",       "gstrawparse.dll",
      "gstlegacyrawparse.dll",    "gstcodectimestamper.dll",
      "gstaudioconvert.dll",      "gstaudioresample.dll",
      "gstaudioparsers.dll",      "gstopus.dll",
      "gstopusparse.dll",         "gstvolume.dll",
      "gstdirectshow.dll",        "gstmediafoundation.dll",
  };
  for (const char* item : kPlayback) {
    if (name == item) {
      return true;
    }
  }
  return false;
}

int CopyRegularFiles(const std::filesystem::path& src_dir,
                     const std::filesystem::path& dst_dir,
                     bool playback_plugins_only) {
  if (src_dir.empty() || dst_dir.empty()) {
    return 0;
  }
  std::error_code ec;
  std::filesystem::create_directories(dst_dir, ec);
  int copied = 0;
  for (const auto& entry : std::filesystem::directory_iterator(src_dir, ec)) {
    if (ec) {
      break;
    }
    if (!entry.is_regular_file(ec)) {
      continue;
    }
    if (IsDangerousGStreamerPluginFile(entry.path())) {
      continue;
    }
    if (playback_plugins_only && !IsPlaybackGStreamerPluginFile(entry.path())) {
      continue;
    }
    const auto dst = dst_dir / entry.path().filename();
    std::filesystem::copy_file(
        entry.path(), dst,
        std::filesystem::copy_options::overwrite_existing, ec);
    if (!ec) {
      ++copied;
    }
  }
  return copied;
}

// 将系统/已解析路径的 GStreamer 插件与 DLL 同步到 exe 旁（安装包漏拷或 MSI 后修复）
bool SyncBundledPluginsToExeDir() {
  const auto exe_dir = GetExeDirectory();
  if (exe_dir.empty()) {
    return false;
  }

  const auto bundled_plugins = exe_dir / "gstreamer" / "lib" / "gstreamer-1.0";
  DisableDangerousGStreamerPlugins(bundled_plugins);
  if (CountPluginsInDir(bundled_plugins) >= 15) {
    return true;
  }

  const std::filesystem::path system_root =
      "C:\\Program Files\\gstreamer\\1.0\\msvc_x86_64";
  const auto system_plugins = system_root / "lib" / "gstreamer-1.0";
  const auto system_bin = system_root / "bin";

  std::filesystem::path src_plugins;
  std::filesystem::path src_bin;
  if (CountPluginsInDir(system_plugins) >= 50) {
    src_plugins = system_plugins;
    src_bin = system_bin;
  } else {
    const auto layout = ResolveGStreamerRuntime();
    if (CountPluginsInDir(layout.plugins_dir) >= 50 &&
        layout.plugins_dir != bundled_plugins) {
      src_plugins = layout.plugins_dir;
      src_bin = layout.bin_dir;
    } else {
      return false;
    }
  }

  const int plugin_copied =
      CopyRegularFiles(src_plugins, bundled_plugins, true);
  const auto bundled_bin = exe_dir / "gstreamer" / "bin";
  CopyRegularFiles(src_bin, bundled_bin, false);
  CopyRegularFiles(src_bin, exe_dir, false);
  const auto optional_dir =
      exe_dir / "gstreamer" / "lib" / "gstreamer-1.0-optional";
  const auto dshow_src = src_plugins / "gstdirectshow.dll";
  if (std::filesystem::exists(dshow_src)) {
    std::error_code ec;
    std::filesystem::create_directories(optional_dir, ec);
    std::filesystem::copy_file(
        dshow_src, optional_dir / "gstdirectshow.dll",
        std::filesystem::copy_options::overwrite_existing, ec);
  }

  return plugin_copied >= 50 ||
         CountPluginsInDir(bundled_plugins) >= 100;
}

void ConfigureGStreamerRuntime() {
  // Some Windows systems carry G_DEBUG=fatal-warnings/fatal-criticals from
  // developer environments. If GStreamer inherits that, ordinary plugin
  // warnings can become a GLib process abort with a native MessageBox before
  // Flutter receives a recoverable error.
  _putenv_s("G_DEBUG", "");
  _putenv_s("GST_DEBUG_NO_COLOR", "1");
  _putenv_s("GST_REGISTRY_FORK", "no");
  _putenv_s("GST_PLUGIN_FEATURE_RANK",
            "nvcodec:NONE;d3d12videodec:NONE;nvh264dec:NONE;nvh265dec:NONE");

  const auto layout = ResolveGStreamerRuntime();
  DisableDangerousGStreamerPlugins(layout.plugins_dir);

  if (PluginDirHasFiles(layout.plugins_dir)) {
    const std::string plugins = layout.plugins_dir.string();
    _putenv_s("GST_PLUGIN_SYSTEM_PATH_1_0", plugins.c_str());
    _putenv_s("GST_PLUGIN_SYSTEM_PATH", plugins.c_str());
    _putenv_s("GST_PLUGIN_PATH_1_0", plugins.c_str());
    _putenv_s("GST_PLUGIN_PATH", plugins.c_str());
  } else {
    // Empty string disables the compiled-in default (Program Files\gstreamer).
    _putenv_s("GST_PLUGIN_SYSTEM_PATH_1_0", "");
    _putenv_s("GST_PLUGIN_SYSTEM_PATH", "");
    _putenv_s("GST_PLUGIN_PATH_1_0", "");
    _putenv_s("GST_PLUGIN_PATH", "");
  }

  if (!layout.bin_dir.empty() && std::filesystem::exists(layout.bin_dir)) {
    char* old_path = nullptr;
    size_t old_len = 0;
    _dupenv_s(&old_path, &old_len, "PATH");
    std::string new_path = layout.bin_dir.string();
    if (old_path && old_path[0] != '\0') {
      new_path += ";";
      new_path += old_path;
    }
    free(old_path);
    _putenv_s("PATH", new_path.c_str());

    const auto scanner = layout.bin_dir / "gst-plugin-scanner.exe";
    if (std::filesystem::exists(scanner)) {
      _putenv_s("GST_PLUGIN_SCANNER_1_0", scanner.string().c_str());
    }
  }

  char* local_app_data = nullptr;
  size_t local_app_data_len = 0;
  if (_dupenv_s(&local_app_data, &local_app_data_len, "LOCALAPPDATA") == 0 &&
      local_app_data != nullptr && local_app_data[0] != '\0') {
    std::error_code ec;
    const auto registry_dir =
        std::filesystem::path(local_app_data) / "AGC" / "GStreamer";
    std::filesystem::create_directories(registry_dir, ec);
    if (!ec) {
      // v2: old registries may still list system gstpython/nvcodec paths.
      const auto registry_file =
          registry_dir / "registry-msvc-x86_64-bundled-v2.bin";
      _putenv_s("GST_REGISTRY_1_0", registry_file.string().c_str());
    }
  }
  free(local_app_data);
}

void InitializeGStreamerOnce() {
  static std::once_flag gst_once;
  std::call_once(gst_once, []() {
    ConfigureGStreamerRuntime();
    if (!GStreamerRuntimeReady()) {
      return;
    }
    GError* err = nullptr;
    if (!gst_init_check(nullptr, nullptr, &err)) {
      if (err) {
        g_error_free(err);
      }
    }
  });
}

}  // namespace

void PrepareGStreamerRuntimeAtProcessStart() {
  ConfigureGStreamerRuntime();
}

const FlutterDesktopPixelBuffer* RtspGstreamerHandler::CopyPixelBufferThunk(
    size_t width,
    size_t height,
    void* user_data) {
  auto* self = static_cast<RtspGstreamerHandler*>(user_data);
  std::lock_guard<std::mutex> lk(self->mutex_);
  if (self->pixel_buffer_.empty() || self->width_ <= 0 || self->height_ <= 0) {
    return nullptr;
  }
  self->flutter_buffer_.buffer = self->pixel_buffer_.data();
  self->flutter_buffer_.width = static_cast<size_t>(self->width_);
  self->flutter_buffer_.height = static_cast<size_t>(self->height_);
  (void)width;
  (void)height;
  self->flutter_buffer_.release_callback = nullptr;
  self->flutter_buffer_.release_context = nullptr;
  return &self->flutter_buffer_;
}

#else
void PrepareGStreamerRuntimeAtProcessStart() {}
#endif  // AGC_HAVE_GSTREAMER

RtspGstreamerHandler::RtspGstreamerHandler() = default;

RtspGstreamerHandler::~RtspGstreamerHandler() {
  Shutdown();
}

void RtspGstreamerHandler::Shutdown() {
  StopRecordingPipeline();
  StopPipeline();
}

void RtspGstreamerHandler::SetTextureRegistrar(FlutterDesktopTextureRegistrarRef registrar) {
  texture_registrar_ = registrar;
}

namespace {

constexpr UINT kGstreamerStartResultMessage = WM_USER + 24;

struct GstreamerStartAsyncResult {
  flutter::MethodResult<flutter::EncodableValue>* result;
  bool ok;
  std::string error;
  int64_t texture_id;
};

}  // namespace

void RtspGstreamerHandler::SetMainWindow(HWND hwnd) {
  main_window_ = hwnd;
}

bool RtspGstreamerHandler::DispatchMainThreadMessage(UINT message, WPARAM wparam) {
  if (message != kGstreamerStartResultMessage) {
    return false;
  }
  auto* info = reinterpret_cast<GstreamerStartAsyncResult*>(wparam);
  if (!info) {
    return true;
  }
  auto* result = info->result;
  if (result) {
    try {
      if (info->ok) {
        flutter::EncodableMap out;
        out[flutter::EncodableValue("textureId")] =
            flutter::EncodableValue(info->texture_id);
        out[flutter::EncodableValue("ok")] = flutter::EncodableValue(true);
        result->Success(flutter::EncodableValue(out));
      } else {
        result->Error("START_FAILED", info->error, flutter::EncodableValue());
      }
    } catch (...) {
    }
    delete result;
  }
  delete info;
  return true;
}

uint64_t RtspGstreamerHandler::PullFrameCount() {
  return frames_presented_.exchange(0);
}

bool RtspGstreamerHandler::GstRuntimeAvailable() {
#ifdef AGC_HAVE_GSTREAMER
  return GStreamerRuntimeReady();
#else
  return false;
#endif
}

flutter::EncodableList RtspGstreamerHandler::ListUvcCaptureDevices() {
  flutter::EncodableList list;
#ifdef AGC_HAVE_GSTREAMER
  if (!GStreamerRuntimeReady()) {
    return list;
  }
  InitializeGStreamerOnce();

  GstDeviceMonitor* monitor = gst_device_monitor_new();
  if (!monitor) {
    return list;
  }
  gst_device_monitor_add_filter(monitor, "Video/Source", nullptr);
  gst_device_monitor_start(monitor);
  GList* devices = gst_device_monitor_get_devices(monitor);
  for (GList* node = devices; node != nullptr; node = node->next) {
    GstDevice* device = GST_DEVICE(node->data);
    if (!device) {
      continue;
    }
    gchar* display_name = gst_device_get_display_name(device);
    const std::string name = display_name ? display_name : "Video Device";
    if (display_name) {
      g_free(display_name);
    }
    flutter::EncodableMap entry;
    entry[flutter::EncodableValue("id")] = flutter::EncodableValue(name);
    entry[flutter::EncodableValue("name")] = flutter::EncodableValue(name);
    entry[flutter::EncodableValue("hasPermission")] = flutter::EncodableValue(true);
    list.push_back(flutter::EncodableValue(entry));
  }
  if (devices) {
    g_list_free_full(devices, (GDestroyNotify)gst_object_unref);
  }
  gst_device_monitor_stop(monitor);
  gst_object_unref(monitor);
#endif
  return list;
}

void RtspGstreamerHandler::StopPipeline() {
  StopRecordingPipeline();
  session_uri_.clear();
#ifdef AGC_HAVE_GSTREAMER
  std::unique_ptr<GstPipelineState> local;
  int64_t tex_id = -1;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    if (!gst_) {
      return;
    }
    gst_->running = false;
    local = std::move(gst_);
    tex_id = texture_id_;
    texture_id_ = -1;
    pixel_buffer_.clear();
    width_ = height_ = 0;
  }
  if (local && local->worker.joinable()) {
    local->worker.join();
  }
  if (local && local->pipeline) {
    gst_element_set_state(local->pipeline, GST_STATE_NULL);
    gst_object_unref(local->pipeline);
    local->pipeline = nullptr;
    local->appsink = nullptr;
  }
  if (texture_registrar_ && tex_id >= 0) {
    FlutterDesktopTextureRegistrarUnregisterExternalTexture(texture_registrar_, tex_id,
                                                            nullptr, nullptr);
  }
#endif
}

#ifndef AGC_HAVE_GSTREAMER
void RtspGstreamerHandler::StopRecordingPipeline() {}
#endif

#ifdef AGC_HAVE_GSTREAMER

void RtspGstreamerHandler::GstWorkerRun(void* appsink_ptr) {
  GstElement* appsink = static_cast<GstElement*>(appsink_ptr);
  GstAppSink* sink = GST_APP_SINK(appsink);
  while (gst_ && gst_->running.load()) {
    GstSample* sample =
        gst_app_sink_try_pull_sample(sink, 100 * GST_MSECOND);
    if (!sample) {
      continue;
    }
    if (g_pause_texture_updates.load(std::memory_order_relaxed)) {
      gst_sample_unref(sample);
      continue;
    }
    GstBuffer* buffer = gst_sample_get_buffer(sample);
    GstCaps* caps = gst_sample_get_caps(sample);
    if (!buffer || !caps) {
      gst_sample_unref(sample);
      continue;
    }
    GstStructure* st = gst_caps_get_structure(caps, 0);
    if (!st) {
      gst_sample_unref(sample);
      continue;
    }
    gint w = 0, h = 0;
    if (!gst_structure_get_int(st, "width", &w) ||
        !gst_structure_get_int(st, "height", &h) || w <= 0 || h <= 0) {
      gst_sample_unref(sample);
      continue;
    }

    const gsize expected = static_cast<gsize>(w) * static_cast<gsize>(h) * 4u;
    GstMapInfo map;
    if (!gst_buffer_map(buffer, &map, GST_MAP_READ)) {
      gst_sample_unref(sample);
      continue;
    }

    if (map.size >= expected) {
      std::lock_guard<std::mutex> lk(mutex_);
      pixel_buffer_.resize(expected);
      memcpy(pixel_buffer_.data(), map.data, expected);
      width_ = w;
      height_ = h;
    }
    gst_buffer_unmap(buffer, &map);
    gst_sample_unref(sample);

    int64_t tid = -1;
    {
      std::lock_guard<std::mutex> lk(mutex_);
      tid = texture_id_;
    }
    if (texture_registrar_ && tid >= 0) {
      FlutterDesktopTextureRegistrarMarkExternalTextureFrameAvailable(
          texture_registrar_, tid);
      frames_presented_.fetch_add(1, std::memory_order_relaxed);
    }
  }
}

bool RtspGstreamerHandler::StartPipeline(const std::string& uri,
                                       bool low_latency,
                                       bool force_tcp,
                                       int timeout_seconds,
                                       std::string* error_out) {
  if (!texture_registrar_) {
    *error_out = "Texture registrar not set";
    return false;
  }

  if (!GStreamerRuntimeReady()) {
    *error_out =
        "GStreamer plugins not found (bundled or system). Reinstall AGC with the "
        "latest installer, or run scripts/setup_gstreamer_windows.ps1.";
    return false;
  }

  InitializeGStreamerOnce();

  StopPipeline();
  frames_presented_.store(0);

  GstElement* pipeline = nullptr;
  GstElement* appsink = nullptr;
  std::string last_err;

  if (StartsWithIgnoreCase(uri, "rtsp://") || StartsWithIgnoreCase(uri, "rtsps://")) {
    const std::string qgc_desc =
        BuildRtspLaunch(uri, low_latency, force_tcp, timeout_seconds);
    const std::string fallback_desc =
        BuildRtspLaunchUridecodebinFallback(uri, low_latency);
    const char* attempts[2] = {qgc_desc.c_str(), fallback_desc.c_str()};
    const bool use_uridecodebin[2] = {false, true};

    for (int i = 0; i < 2; ++i) {
      GError* perr = nullptr;
      GstElement* candidate = gst_parse_launch(attempts[i], &perr);
      if (!candidate) {
        last_err = perr ? perr->message : "gst_parse_launch failed";
        if (perr) {
          g_error_free(perr);
        }
        continue;
      }

      RtspSourceOpts src_opts;
      src_opts.force_tcp = force_tcp;
      src_opts.timeout_us = std::max(1, timeout_seconds) * 1000000;
      if (use_uridecodebin[i]) {
        GstElement* ud = gst_bin_get_by_name(GST_BIN(candidate), "ud");
        if (ud) {
          g_signal_connect(ud, "source-setup", G_CALLBACK(OnUriDecodeSourceSetup),
                           &src_opts);
          gst_object_unref(ud);
        }
      }

      std::string play_err;
      GstElement* sink = nullptr;
      if (TryStartRtspParsedPipeline(candidate, timeout_seconds, &play_err,
                                     &sink)) {
        pipeline = candidate;
        appsink = sink;
        break;
      }
      last_err = play_err.empty() ? "pipeline failed to go PLAYING" : play_err;
      gst_element_set_state(candidate, GST_STATE_NULL);
      gst_object_unref(candidate);
    }

    if (!pipeline || !appsink) {
      *error_out = last_err.empty() ? "pipeline failed to go PLAYING" : last_err;
      return false;
    }
  } else {
    std::string desc;
    bool needs_socket_props = false;
    if (StartsWithIgnoreCase(uri, "uvc://")) {
      const std::string device = ParseUvcDeviceFromUri(uri);
      if (device.empty()) {
        *error_out = "Invalid uvc:// URI (missing device id)";
        return false;
      }
      desc = BuildUvcLaunch(device, low_latency);
    } else if (ContainsIgnoreCase(uri, "udp://") || ContainsIgnoreCase(uri, "udp265://") ||
               ContainsIgnoreCase(uri, "mpegts://") || ContainsIgnoreCase(uri, "tcp://")) {
      desc = BuildUdpTcpLaunch(uri);
      needs_socket_props = true;
    } else {
      *error_out =
          "Unsupported URI (use rtsp://, uvc://, udp://, udp265://, mpegts://, tcp://)";
      return false;
    }

    GError* err = nullptr;
    pipeline = gst_parse_launch(desc.c_str(), &err);
    if (!pipeline) {
      *error_out = err ? err->message : "gst_parse_launch failed";
      if (err) {
        g_error_free(err);
      }
      return false;
    }

    if (needs_socket_props && !SetUdpTcpUriOnSource(pipeline, uri)) {
      gst_object_unref(pipeline);
      *error_out = "Failed to set udp/tcp uri on pipeline";
      return false;
    }

    std::string play_err;
    if (!TryStartRtspParsedPipeline(pipeline, timeout_seconds, &play_err,
                                    &appsink)) {
      gst_element_set_state(pipeline, GST_STATE_NULL);
      gst_object_unref(pipeline);
      *error_out = play_err.empty() ? "pipeline failed to go PLAYING" : play_err;
      return false;
    }
  }

  int64_t new_tex = -1;
  {
    std::lock_guard<std::mutex> lk(mutex_);
    gst_ = std::make_unique<GstPipelineState>();
    gst_->pipeline = pipeline;
    gst_->appsink = appsink;

    if (texture_registrar_) {
      FlutterDesktopPixelBufferTextureConfig cfg{};
      cfg.callback = &RtspGstreamerHandler::CopyPixelBufferThunk;
      cfg.user_data = this;
      FlutterDesktopTextureInfo info{};
      info.type = kFlutterDesktopPixelBufferTexture;
      info.pixel_buffer_config = cfg;
      new_tex = FlutterDesktopTextureRegistrarRegisterExternalTexture(texture_registrar_,
                                                                      &info);
      if (new_tex < 0) {
        gst_->running = false;
        gst_object_unref(appsink);
        gst_element_set_state(pipeline, GST_STATE_NULL);
        gst_object_unref(pipeline);
        gst_.reset();
        *error_out = "RegisterExternalTexture failed";
        return false;
      }
      texture_id_ = new_tex;
    }
  }

  gst_->running = true;
  gst_->worker = std::thread([this, appsink]() { this->GstWorkerRun(appsink); });

  session_uri_ = uri;
  session_low_latency_ = low_latency;
  session_force_tcp_ = force_tcp;
  session_timeout_seconds_ = timeout_seconds;
  return true;
}

void RtspGstreamerHandler::StopRecordingPipeline() {
#ifdef AGC_HAVE_GSTREAMER
  GstElement* local = nullptr;
  GstElement* tee = nullptr;
  GstPad* tee_pad = nullptr;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    local = record_pipeline_;
    record_pipeline_ = nullptr;
    tee = record_tee_;
    record_tee_ = nullptr;
    tee_pad = record_tee_pad_;
    record_tee_pad_ = nullptr;
  }
  if (!local) {
    if (tee_pad) {
      gst_object_unref(tee_pad);
    }
    if (tee) {
      gst_object_unref(tee);
    }
    return;
  }
  if (tee != nullptr) {
    // UVC：录制分支挂在预览管线的 tee 上，先发 EOS 让 mp4mux 写完 moov，
    // 再置 NULL 并从父 bin 移除，最后归还请求的 tee pad。
    GstPad* branch_sink = gst_element_get_static_pad(local, "sink");
    if (branch_sink) {
      gst_pad_send_event(branch_sink, gst_event_new_eos());
      gst_object_unref(branch_sink);
    }
    GstBus* bus = nullptr;
    // 分支自己没有 bus，必须一路找到顶层管线再取，否则会拿到没有 poll 的 bus
    // （gst_bus_timed_pop_filtered 会断言失败，进而跳过 EOS 等待、mp4 收不了尾）。
    GstElement* top = GST_ELEMENT(gst_object_ref(local));
    for (;;) {
      GstObject* parent_obj = gst_object_get_parent(GST_OBJECT(top));
      if (!parent_obj) {
        break;
      }
      gst_object_unref(top);
      top = GST_ELEMENT(parent_obj);
    }
    if (top) {
      bus = gst_element_get_bus(top);
    }
    if (bus) {
      const GstClockTime deadline =
          gst_util_get_timestamp() + 8 * static_cast<GstClockTime>(GST_SECOND);
      while (gst_util_get_timestamp() < deadline) {
        const GstClockTime remaining = deadline - gst_util_get_timestamp();
        GstMessage* msg = gst_bus_timed_pop_filtered(
            bus, remaining,
            static_cast<GstMessageType>(GST_MESSAGE_EOS | GST_MESSAGE_ERROR));
        if (!msg) {
          break;
        }
        const GstMessageType t = GST_MESSAGE_TYPE(msg);
        gst_message_unref(msg);
        if (t == GST_MESSAGE_EOS || t == GST_MESSAGE_ERROR) {
          break;
        }
      }
      gst_object_unref(bus);
    }
    if (top) {
      gst_object_unref(top);
    }
    gst_element_get_state(local, nullptr, nullptr, 3 * GST_SECOND);
    gst_element_set_state(local, GST_STATE_NULL);
    GstElement* parent = GST_ELEMENT(gst_object_get_parent(GST_OBJECT(local)));
    if (parent) {
      gst_bin_remove(GST_BIN(parent), local);
      gst_object_unref(parent);
    }
    gst_object_unref(local);
    if (tee_pad) {
      gst_element_release_request_pad(tee, tee_pad);
      gst_object_unref(tee_pad);
    }
    gst_object_unref(tee);
    return;
  }
  FinalizeAndReleaseRecordingPipeline(local);
#endif
}

bool RtspGstreamerHandler::StartRecording(const std::string& file_path,
                                          std::string* error_out) {
#ifdef AGC_HAVE_GSTREAMER
  if (!GStreamerRuntimeReady()) {
    *error_out = "GStreamer runtime not ready";
    return false;
  }
  if (session_uri_.empty()) {
    *error_out = "No active stream for recording";
    return false;
  }
  if (StartsWithIgnoreCase(session_uri_, "uvc://")) {
    return StartUvcRecording(file_path, error_out);
  }
  StopRecordingPipeline();

  InitializeGStreamerOnce();

  const char* encoders[] = {
      "h264remux",
      "h265remux",
      "x264enc tune=zerolatency speed-preset=ultrafast bitrate=4000 key-int-max=30",
      "openh264enc bitrate=4000000",
      "avenc_h264 bitrate=4000000",
  };
  GstElement* rp = nullptr;
  std::string parse_errors;
  for (const char* enc : encoders) {
    const std::string desc = BuildRecordLaunch(session_uri_, session_low_latency_,
                                               session_force_tcp_, session_timeout_seconds_, enc);
    if (desc.empty()) {
      *error_out = "Unsupported URI for recording";
      return false;
    }
    GError* err = nullptr;
    rp = gst_parse_launch(desc.c_str(), &err);
    if (rp) {
      break;
    }
    if (err) {
      parse_errors += err->message;
      parse_errors += " | ";
      g_error_free(err);
    }
  }
  if (!rp) {
    *error_out = parse_errors.empty() ? "record gst_parse_launch failed" : parse_errors;
    return false;
  }
  GstElement* fsink = gst_bin_get_by_name(GST_BIN(rp), "rfsink");
  if (!fsink) {
    gst_object_unref(rp);
    *error_out = "record filesink not found";
    return false;
  }
  g_object_set(fsink, "location", std::filesystem::path(file_path).string().c_str(), nullptr);
  gst_object_unref(fsink);

  if (!SetRecordUriOnSource(rp, session_uri_)) {
    gst_element_set_state(rp, GST_STATE_NULL);
    gst_object_unref(rp);
    *error_out = "Failed to set record udp/tcp uri";
    return false;
  }

  gst_element_set_state(rp, GST_STATE_PLAYING);
  const GstStateChangeReturn sret =
      gst_element_get_state(rp, nullptr, nullptr, 10 * GST_SECOND);
  if (sret == GST_STATE_CHANGE_FAILURE) {
    gst_element_set_state(rp, GST_STATE_NULL);
    gst_object_unref(rp);
    *error_out = "record pipeline failed to go PLAYING";
    return false;
  }
  {
    std::lock_guard<std::mutex> lock(mutex_);
    record_pipeline_ = rp;
  }
  return true;
#else
  *error_out = "GStreamer not compiled in";
  return false;
#endif
}

bool RtspGstreamerHandler::StartUvcRecording(const std::string& file_path,
                                             std::string* error_out) {
#ifdef AGC_HAVE_GSTREAMER
  GstElement* pipe = nullptr;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    if (!gst_ || !gst_->pipeline) {
      *error_out = "No active USB video preview to record";
      return false;
    }
    pipe = GST_ELEMENT(gst_object_ref(gst_->pipeline));
  }
  GstElement* tee = gst_bin_get_by_name(GST_BIN(pipe), "vt");
  if (!tee) {
    gst_object_unref(pipe);
    *error_out = "USB video pipeline has no tee; rebuild the app to enable UVC recording";
    return false;
  }

  const std::string loc =
      EscapeGstProperty(std::filesystem::path(file_path).string());
  // 只录视频轨。openh264enc 随包可用；x264/avenc 作为其他构建环境的备选。
  const char* encoders[] = {
      "openh264enc bitrate=4000000",
      "x264enc tune=zerolatency speed-preset=ultrafast bitrate=4000 key-int-max=30",
      "avenc_h264 bitrate=4000000",
  };
  std::string errs;
  for (const char* enc : encoders) {
    const std::string desc =
        std::string("queue ! videoconvert ! video/x-raw,format=I420 ! ") + enc +
        " ! h264parse ! mp4mux ! filesink name=rfsink location=\"" +
        loc + "\"";
    GError* err = nullptr;
    GstElement* branch = gst_parse_bin_from_description(desc.c_str(), TRUE, &err);
    if (!branch) {
      if (err) {
        errs += err->message;
        errs += " | ";
        std::fprintf(stderr, "[uvc-rec] parse_bin failed (%s): %s\n", enc,
                     err->message);
        g_error_free(err);
      }
      continue;
    }
    gst_element_set_name(branch, "uvcrec");
    gst_bin_add(GST_BIN(pipe), branch);
    // gst_bin_add 会 sink 掉 parse_bin 的浮动引用，这里再自持一份；
    // 否则 StopRecordingPipeline 里 bin_remove 之后又 unref 会重复释放
    // （表现为退出时 gst_object_unref: ref_count > 0 failed）。
    gst_object_ref(branch);
    // 动态分支的标准接法：先 PAUSED，激活两侧 pad 再 link，最后 PLAYING。
    // 顺序反了或 pad 未激活时，tee 推流会阻塞，表现为预览卡死 + 录制 0 字节。
    gst_element_set_state(branch, GST_STATE_PAUSED);
    GstPad* sink_pad = gst_element_get_static_pad(branch, "sink");
    GstPad* tee_pad = gst_element_request_pad_simple(tee, "src_%u");
    if (tee_pad) {
      gst_pad_set_active(tee_pad, TRUE);
    }
    if (sink_pad) {
      gst_pad_set_active(sink_pad, TRUE);
    }
    const bool linked = sink_pad && tee_pad &&
                        gst_pad_link(tee_pad, sink_pad) == GST_PAD_LINK_OK;
    if (sink_pad) {
      gst_object_unref(sink_pad);
    }
    std::fprintf(stderr, "[uvc-rec] %s link=%d tee_pad=%p\n", enc,
                 linked ? 1 : 0, static_cast<void*>(tee_pad));
    if (!linked) {
      if (tee_pad) {
        gst_element_release_request_pad(tee, tee_pad);
        gst_object_unref(tee_pad);
      }
      gst_element_set_state(branch, GST_STATE_NULL);
      gst_bin_remove(GST_BIN(pipe), branch);
      gst_object_unref(branch);
      continue;
    }
    gst_element_set_state(branch, GST_STATE_PLAYING);
    GstState cur = GST_STATE_VOID_PENDING;
    GstState pending = GST_STATE_VOID_PENDING;
    const GstStateChangeReturn sr =
        gst_element_get_state(branch, &cur, &pending, 3 * GST_SECOND);
    std::fprintf(stderr, "[uvc-rec] %s state ret=%d cur=%d pending=%d\n", enc,
                 static_cast<int>(sr), static_cast<int>(cur),
                 static_cast<int>(pending));
    {
      std::lock_guard<std::mutex> lock(mutex_);
      record_pipeline_ = branch;
      record_tee_ = tee;
      record_tee_pad_ = tee_pad;
    }
    gst_object_unref(pipe);
    return true;
  }

  gst_object_unref(tee);
  gst_object_unref(pipe);
  *error_out = errs.empty() ? "No usable H.264 encoder for USB recording" : errs;
  return false;
#else
  *error_out = "GStreamer not compiled in";
  return false;
#endif
}

bool RtspGstreamerHandler::CaptureSnapshot(std::vector<uint8_t>* rgba_out,
                                           int* width_out,
                                           int* height_out,
                                           std::string* error_out) {
#ifdef AGC_HAVE_GSTREAMER
  std::lock_guard<std::mutex> lock(mutex_);
  if (width_ <= 0 || height_ <= 0 || pixel_buffer_.empty()) {
    *error_out = "No video frame available yet";
    return false;
  }
  const gsize expected =
      static_cast<gsize>(width_) * static_cast<gsize>(height_) * 4u;
  if (pixel_buffer_.size() < expected) {
    *error_out = "Frame buffer size mismatch";
    return false;
  }
  *rgba_out = pixel_buffer_;
  *width_out = width_;
  *height_out = height_;
  return true;
#else
  *error_out = "GStreamer not compiled in";
  return false;
#endif
}

#endif  // AGC_HAVE_GSTREAMER

void RtspGstreamerHandler::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();

  if (method == "isAvailable") {
#ifdef AGC_HAVE_GSTREAMER
    result->Success(flutter::EncodableValue(GStreamerRuntimeReady()));
#else
    result->Success(flutter::EncodableValue(false));
#endif
    return;
  }

  if (method == "diagnoseRuntime") {
#ifdef AGC_HAVE_GSTREAMER
    result->Success(flutter::EncodableValue(BuildGStreamerDiagnostics()));
#else
    flutter::EncodableMap m;
    m[flutter::EncodableValue("runtimeReady")] = flutter::EncodableValue(false);
    m[flutter::EncodableValue("compiled")] = flutter::EncodableValue(false);
    m[flutter::EncodableValue("reason")] =
        flutter::EncodableValue("GStreamer not compiled in");
    result->Success(flutter::EncodableValue(m));
#endif
    return;
  }

  if (method == "ensureBundledPlugins") {
#ifdef AGC_HAVE_GSTREAMER
    const bool ok = SyncBundledPluginsToExeDir();
    flutter::EncodableMap m;
    m[flutter::EncodableValue("ok")] = flutter::EncodableValue(ok);
    m[flutter::EncodableValue("bundledPluginCount")] =
        flutter::EncodableValue(CountPluginsInDir(
            GetExeDirectory() / "gstreamer" / "lib" / "gstreamer-1.0"));
    result->Success(flutter::EncodableValue(m));
#else
    flutter::EncodableMap m;
    m[flutter::EncodableValue("ok")] = flutter::EncodableValue(false);
    m[flutter::EncodableValue("bundledPluginCount")] = flutter::EncodableValue(0);
    m[flutter::EncodableValue("reason")] =
        flutter::EncodableValue("GStreamer not compiled in");
    result->Success(flutter::EncodableValue(m));
#endif
    return;
  }

  if (method == "pullFrameCount") {
    result->Success(flutter::EncodableValue(static_cast<int64_t>(PullFrameCount())));
    return;
  }

  if (method == "setPauseTextureUpdates") {
    bool pause = false;
    if (const auto* flag = std::get_if<bool>(call.arguments())) {
      pause = *flag;
    }
    g_pause_texture_updates.store(pause, std::memory_order_relaxed);
    result->Success();
    return;
  }

  if (method == "stop") {
    StopPipeline();
    result->Success();
    return;
  }

  if (method == "stopRecording") {
    StopRecordingPipeline();
    result->Success();
    return;
  }

  if (method == "supportsRecording") {
#ifdef AGC_HAVE_GSTREAMER
    const bool ok = GStreamerRuntimeReady() && !session_uri_.empty();
    result->Success(flutter::EncodableValue(ok));
#else
    result->Success(flutter::EncodableValue(false));
#endif
    return;
  }

  if (method == "captureSnapshot") {
#ifdef AGC_HAVE_GSTREAMER
    std::vector<uint8_t> rgba;
    int w = 0;
    int h = 0;
    std::string err;
    if (!CaptureSnapshot(&rgba, &w, &h, &err)) {
      result->Error("SNAPSHOT_FAILED", err, flutter::EncodableValue());
      return;
    }
    flutter::EncodableMap out;
    out[flutter::EncodableValue("width")] = flutter::EncodableValue(w);
    out[flutter::EncodableValue("height")] = flutter::EncodableValue(h);
    out[flutter::EncodableValue("rgba")] = flutter::EncodableValue(rgba);
    result->Success(flutter::EncodableValue(out));
#else
    result->Error("NO_GSTREAMER", "GStreamer not available", flutter::EncodableValue());
#endif
    return;
  }

  if (method == "startRecording") {
#ifdef AGC_HAVE_GSTREAMER
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    if (!args) {
      result->Error("BAD_ARGS", "Expected map", flutter::EncodableValue());
      return;
    }
    auto it_path = args->find(flutter::EncodableValue("path"));
    if (it_path == args->end()) {
      result->Error("BAD_ARGS", "Missing path", flutter::EncodableValue());
      return;
    }
    const auto* path_ptr = std::get_if<std::string>(&it_path->second);
    if (!path_ptr || path_ptr->empty()) {
      result->Error("BAD_ARGS", "Invalid path", flutter::EncodableValue());
      return;
    }
    std::string err;
    if (!StartRecording(*path_ptr, &err)) {
      result->Error("START_REC_FAILED", err, flutter::EncodableValue());
      return;
    }
    result->Success();
#else
    result->Error("NO_GSTREAMER", "GStreamer not available", flutter::EncodableValue());
#endif
    return;
  }

  if (method != "start") {
    result->NotImplemented();
    return;
  }

#ifndef AGC_HAVE_GSTREAMER
  result->Error(
      "NO_GSTREAMER",
      "This build has no GStreamer. Install GStreamer MSVC x64 dev, set "
      "GSTREAMER_1_0_ROOT_MSVC_X86_64, and rebuild Windows runner.",
      flutter::EncodableValue());
  return;
#else
  const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
  if (!args) {
    result->Error("BAD_ARGS", "Expected map", flutter::EncodableValue());
    return;
  }
  auto it_url = args->find(flutter::EncodableValue("url"));
  if (it_url == args->end()) {
    result->Error("BAD_ARGS", "Missing url", flutter::EncodableValue());
    return;
  }
  const auto* url_ptr = std::get_if<std::string>(&it_url->second);
  if (!url_ptr || url_ptr->empty()) {
    result->Error("BAD_ARGS", "Invalid url", flutter::EncodableValue());
    return;
  }
  bool low_latency = true;
  bool force_tcp = false;
  int timeout_seconds = 10;
  auto it_ll = args->find(flutter::EncodableValue("lowLatency"));
  if (it_ll != args->end()) {
    const auto* b = std::get_if<bool>(&it_ll->second);
    if (b) {
      low_latency = *b;
    }
  }
  auto it_ft = args->find(flutter::EncodableValue("forceTcp"));
  if (it_ft != args->end()) {
    const auto* b = std::get_if<bool>(&it_ft->second);
    if (b) {
      force_tcp = *b;
    }
  }
  auto it_to = args->find(flutter::EncodableValue("timeoutSeconds"));
  if (it_to != args->end()) {
    const auto* i = std::get_if<int32_t>(&it_to->second);
    if (i) {
      timeout_seconds = *i;
    }
  }

  std::string err;
  const std::string url = *url_ptr;
  auto* result_ptr = result.release();
  const HWND hwnd = main_window_;
  std::thread([this, url, low_latency, force_tcp, timeout_seconds, result_ptr,
               hwnd]() {
    std::string pipeline_err;
    const bool ok =
        StartPipeline(url, low_latency, force_tcp, timeout_seconds, &pipeline_err);
    int64_t tid = -1;
    if (ok) {
      std::lock_guard<std::mutex> lk(mutex_);
      tid = texture_id_;
    }
    auto* info = new GstreamerStartAsyncResult{
        result_ptr, ok, pipeline_err, tid};
    if (hwnd) {
      PostMessage(hwnd, kGstreamerStartResultMessage,
                  reinterpret_cast<WPARAM>(info), 0);
      return;
    }
    if (result_ptr) {
      try {
        if (ok) {
          flutter::EncodableMap out;
          out[flutter::EncodableValue("textureId")] =
              flutter::EncodableValue(tid);
          out[flutter::EncodableValue("ok")] = flutter::EncodableValue(true);
          result_ptr->Success(flutter::EncodableValue(out));
        } else {
          result_ptr->Error("START_FAILED", pipeline_err,
                            flutter::EncodableValue());
        }
      } catch (...) {
      }
      delete result_ptr;
    }
    delete info;
  }).detach();
#endif
}
