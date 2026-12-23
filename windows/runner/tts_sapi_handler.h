#ifndef RUNNER_TTS_SAPI_HANDLER_H_
#define RUNNER_TTS_SAPI_HANDLER_H_

#include <windows.h>

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/method_result.h>
#include <flutter/standard_method_codec.h>

#include <atomic>
#include <memory>
#include <mutex>
#include <string>
#include <vector>

/// Windows 桌面 SAPI（Speech API 5）语音播报桥。
///
/// 背景：flutter_tts 的 Windows 实现走 WinRT `Windows.Media.SpeechSynthesis`，
/// 依赖 OneCore 语音包（C:\Windows\Speech_OneCore\Engines\TTS）。大量 OEM /
/// 精简版 Windows 平板只裁掉这一套，桌面 SAPI（C:\Windows\Speech\Engines\TTS，
/// 典型为 Microsoft Huihui）仍在，于是应用表现为“语音组件不可用”。
///
/// 这里直接调 `ISpVoice`，把这类设备的播报能力捞回来。SAPI 是 COM 组件且
/// 非线程安全，因此所有 voice 调用都在本类自己的 STA 工作线程 + 消息循环里
/// 执行，UI 线程只投递消息。
class TtsSapiHandler {
 public:
  TtsSapiHandler();
  ~TtsSapiHandler();

  /// 在 UI 线程调用。main_window 用于接收播报状态通知（PostMessage）。
  void Register(flutter::BinaryMessenger* messenger, void* main_window);
  void Shutdown();

  /// UI 线程窗口消息分发（SAPI 播报状态变化）。返回 true 表示已处理。
  bool DispatchMainThreadMessage(UINT message, WPARAM wparam, LPARAM lparam);

  /// 播报状态变化窗口消息（UI 线程）。避开项目已占用的 WM_USER+1..23。
  static constexpr UINT kSpeechStateMessage = WM_USER + 30;

 private:
  struct VoiceInfo {
    std::string name;
    std::string language;
    std::string gender;
    bool chinese = false;
  };

  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  /// 懒启动工作线程；返回线程是否就绪（含 ISpVoice 创建成功）。
  bool EnsureWorker();
  void WorkerMain();
  void PostWorkerMessage(UINT message, WPARAM wparam, LPARAM lparam);
  void NotifySpeechState(bool speaking);

  static LRESULT CALLBACK WorkerProc(HWND hwnd, UINT message, WPARAM wparam,
                                     LPARAM lparam);

  flutter::BinaryMessenger* messenger_ = nullptr;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  void* main_window_ = nullptr;

  std::atomic<bool> worker_ready_{false};
  std::atomic<bool> worker_failed_{false};
  std::atomic<HWND> worker_hwnd_{nullptr};
  bool shutdown_ = false;

  std::mutex start_mutex_;
  std::mutex voices_mutex_;
  std::vector<VoiceInfo> voices_;
  std::string selected_voice_;

  void* worker_thread_ = nullptr;  // std::thread*，避免头文件拉进 <thread>
};

#endif  // RUNNER_TTS_SAPI_HANDLER_H_
