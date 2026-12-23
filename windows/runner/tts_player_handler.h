#ifndef RUNNER_TTS_PLAYER_HANDLER_H_
#define RUNNER_TTS_PLAYER_HANDLER_H_

#include <windows.h>

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/method_result.h>
#include <flutter/standard_method_codec.h>

#include <memory>
#include <string>

/// 离线 TTS 的 WAV 播放（MCI / winmm）。
///
/// 为什么不用第三方播放库：audioplayers_windows 在本工程的 WIL/SDK 组合下
/// 编译不过（wil/resource.h 的 GDI 资源包装被裁剪），而这里只需要播一段
/// 本地 WAV，MCI 的 open/play/status 足够，且零依赖。
class TtsPlayerHandler {
 public:
  TtsPlayerHandler();
  ~TtsPlayerHandler();

  void Register(flutter::BinaryMessenger* messenger, void* main_window);
  void Shutdown();

  bool DispatchMainThreadMessage(UINT message, WPARAM wparam, LPARAM lparam);

  /// 播放结束（或被 stop）通知（UI 线程）。
  static constexpr UINT kPlaybackStateMessage = WM_USER + 31;

 private:
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  bool OpenAndPlay(const std::wstring& path);
  void StopAndClose();
  void PollPlaybackState();

  flutter::BinaryMessenger* messenger_ = nullptr;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  void* main_window_ = nullptr;

  bool opened_ = false;
  bool playing_ = false;
  UINT_PTR timer_id_ = 0;
  static constexpr UINT_PTR kPollTimerId = 2;

  static constexpr wchar_t kAlias[] = L"agc_tts_wav";
};

#endif  // RUNNER_TTS_PLAYER_HANDLER_H_
