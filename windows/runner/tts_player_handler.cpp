#include "tts_player_handler.h"

// MCI（mciSendStringW / MCIERROR）在 mmsystem.h；windows.h 默认不展开它。
#include <mmsystem.h>

#include <flutter/encodable_value.h>
#include <flutter/method_result.h>

#include <cstdio>

#pragma comment(lib, "winmm.lib")

namespace {

std::wstring Utf8ToWide(const std::string& text) {
  if (text.empty()) return std::wstring();
  const int length = ::MultiByteToWideChar(CP_UTF8, 0, text.data(),
                                           static_cast<int>(text.size()),
                                           nullptr, 0);
  if (length <= 0) return std::wstring();
  std::wstring result(static_cast<size_t>(length), L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, text.data(), static_cast<int>(text.size()),
                        result.data(), length);
  return result;
}

std::string WideToUtf8(const std::wstring& text) {
  if (text.empty()) return std::string();
  const int length = ::WideCharToMultiByte(CP_UTF8, 0, text.data(),
                                           static_cast<int>(text.size()),
                                           nullptr, 0, nullptr, nullptr);
  if (length <= 0) return std::string();
  std::string result(static_cast<size_t>(length), '\0');
  ::WideCharToMultiByte(CP_UTF8, 0, text.data(), static_cast<int>(text.size()),
                        result.data(), length, nullptr, nullptr);
  return result;
}

MCIERROR SendMci(const std::wstring& command, std::wstring* out = nullptr) {
  wchar_t buffer[256] = {0};
  const MCIERROR error =
      ::mciSendStringW(command.c_str(), out != nullptr ? buffer : nullptr,
                       out != nullptr ? 256 : 0, nullptr);
  if (out != nullptr) *out = buffer;
  return error;
}

}  // namespace

TtsPlayerHandler::TtsPlayerHandler() = default;

TtsPlayerHandler::~TtsPlayerHandler() { StopAndClose(); }

void TtsPlayerHandler::Register(flutter::BinaryMessenger* messenger,
                                void* main_window) {
  messenger_ = messenger;
  main_window_ = main_window;
  if (messenger_ == nullptr) return;

  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger_, "com.agc.groundcontrol/tts_player",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) { HandleMethodCall(call, std::move(result)); });
}

void TtsPlayerHandler::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();

  if (method == "play") {
    const auto* arguments = std::get_if<flutter::EncodableMap>(call.arguments());
    std::string path;
    if (arguments != nullptr) {
      auto it = arguments->find(flutter::EncodableValue("path"));
      if (it != arguments->end()) {
        if (const auto* value = std::get_if<std::string>(&it->second)) {
          path = *value;
        }
      }
    }
    if (path.empty()) {
      result->Success(flutter::EncodableValue(false));
      return;
    }
    const bool ok = OpenAndPlay(Utf8ToWide(path));
    result->Success(flutter::EncodableValue(ok));
    return;
  }

  if (method == "stop") {
    StopAndClose();
    result->Success(flutter::EncodableValue(true));
    return;
  }

  result->NotImplemented();
}

bool TtsPlayerHandler::OpenAndPlay(const std::wstring& path) {
  StopAndClose();

  std::wstring command = L"open \"";
  command += path;
  command += L"\" type waveaudio alias ";
  command += kAlias;
  MCIERROR error = SendMci(command);
  if (error != 0) {
    // 有些系统对 waveaudio 的 type 关键字敏感，去掉再试一次。
    command = L"open \"";
    command += path;
    command += L"\" alias ";
    command += kAlias;
    error = SendMci(command);
  }
  if (error != 0) {
    char line[128] = {0};
    std::snprintf(line, sizeof(line), "[TTS-PLAYER] open failed mci=%ld\r\n",
                  static_cast<long>(error));
    ::OutputDebugStringA(line);
    std::fputs(line, stderr);
    return false;
  }
  opened_ = true;

  error = SendMci(L"play " + std::wstring(kAlias));
  if (error != 0) {
    StopAndClose();
    return false;
  }
  playing_ = true;

  if (main_window_ != nullptr && timer_id_ == 0) {
    timer_id_ = ::SetTimer(static_cast<HWND>(main_window_), kPollTimerId, 80,
                           nullptr);
  }
  return true;
}

void TtsPlayerHandler::StopAndClose() {
  if (!opened_) {
    playing_ = false;
    return;
  }
  SendMci(L"stop " + std::wstring(kAlias));
  SendMci(L"close " + std::wstring(kAlias));
  opened_ = false;
  playing_ = false;
  if (timer_id_ != 0 && main_window_ != nullptr) {
    ::KillTimer(static_cast<HWND>(main_window_), timer_id_);
  }
  timer_id_ = 0;
}

void TtsPlayerHandler::PollPlaybackState() {
  if (!opened_) return;
  std::wstring mode;
  if (SendMci(L"status " + std::wstring(kAlias) + L" mode", &mode) != 0) {
    return;
  }
  // 播完（stopped）后清理并通知 Dart。
  if (mode.rfind(L"playing", 0) != 0 && mode.rfind(L"paused", 0) != 0) {
    StopAndClose();
    if (main_window_ != nullptr) {
      ::PostMessageW(static_cast<HWND>(main_window_), kPlaybackStateMessage, 1,
                     0);
    }
  }
}

bool TtsPlayerHandler::DispatchMainThreadMessage(UINT message, WPARAM wparam,
                                                 LPARAM lparam) {
  if (message == WM_TIMER && timer_id_ != 0 && wparam == timer_id_) {
    PollPlaybackState();
    return true;
  }
  if (message != kPlaybackStateMessage) return false;
  if (channel_ != nullptr) {
    flutter::EncodableMap payload;
    payload[flutter::EncodableValue("completed")] =
        flutter::EncodableValue(wparam != 0);
    channel_->InvokeMethod("onComplete",
                           std::make_unique<flutter::EncodableValue>(payload));
  }
  return true;
}

void TtsPlayerHandler::Shutdown() {
  StopAndClose();
  channel_.reset();
}
