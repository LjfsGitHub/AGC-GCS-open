#ifndef RUNNER_RTSP_GSTREAMER_HANDLER_H_
#define RUNNER_RTSP_GSTREAMER_HANDLER_H_

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <flutter_windows.h>

#include <atomic>
#include <cstdint>
#include <memory>
#include <mutex>
#include <string>
#include <vector>

// Pin GST_* to the exe-side bundle and disable crash-prone plugins.
// Safe before Flutter starts. Does not call gst_init.
void PrepareGStreamerRuntimeAtProcessStart();

// Windows：GStreamer + Flutter 外部纹理（RGBA；引擎按 GL_RGBA 上传）
class RtspGstreamerHandler {
 public:
  RtspGstreamerHandler();
  ~RtspGstreamerHandler();

  void SetTextureRegistrar(FlutterDesktopTextureRegistrarRef registrar);

  /// Win32 主窗口句柄；GStreamer start 在后台线程执行，结果经 PostMessage 回主线程。
  void SetMainWindow(HWND hwnd);

  /// 处理 [SetMainWindow] 投递的异步 start 结果（WM_USER+24）。
  bool DispatchMainThreadMessage(UINT message, WPARAM wparam);

  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  static bool GstRuntimeAvailable();

  /// DirectShow / GStreamer 本地视频采集设备（USB 采集卡、摄像头）
  static flutter::EncodableList ListUvcCaptureDevices();

  /// 自上次 pull 以来送入 Flutter 纹理的帧数（供左上角 FPS 统计）
  uint64_t PullFrameCount();

  /// 窗口销毁时停止管线并释放资源。
  void Shutdown();

 private:
  void StopPipeline();
  void StopRecordingPipeline();
  bool StartPipeline(const std::string& uri,
                     bool low_latency,
                     bool force_tcp,
                     int timeout_seconds,
                     std::string* error_out);
  bool StartRecording(const std::string& file_path, std::string* error_out);
  bool StartUvcRecording(const std::string& file_path, std::string* error_out);
  bool CaptureSnapshot(std::vector<uint8_t>* rgba_out,
                       int* width_out,
                       int* height_out,
                       std::string* error_out);

#ifdef AGC_HAVE_GSTREAMER
  typedef struct _GstElement GstElement;
  typedef struct _GstPad GstPad;
  struct GstPipelineState;
  void GstWorkerRun(void* appsink);
  static const FlutterDesktopPixelBuffer* CopyPixelBufferThunk(size_t width,
                                                               size_t height,
                                                               void* user_data);

  std::unique_ptr<GstPipelineState> gst_;
  GstElement* record_pipeline_ = nullptr;
  // UVC 录制分支挂在预览管线的 tee 上，停止时需要显式释放请求的 tee pad。
  GstElement* record_tee_ = nullptr;
  GstPad* record_tee_pad_ = nullptr;
  FlutterDesktopPixelBuffer flutter_buffer_{};
  int64_t texture_id_ = -1;
  std::vector<uint8_t> pixel_buffer_;
  int width_ = 0;
  int height_ = 0;
#endif

  std::string session_uri_;
  bool session_low_latency_ = true;
  bool session_force_tcp_ = false;
  int session_timeout_seconds_ = 10;

  FlutterDesktopTextureRegistrarRef texture_registrar_ = nullptr;
  HWND main_window_ = nullptr;
  std::mutex mutex_;
  std::atomic<uint64_t> frames_presented_{0};
};

#endif  // RUNNER_RTSP_GSTREAMER_HANDLER_H_
