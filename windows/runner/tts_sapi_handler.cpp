#include "tts_sapi_handler.h"

#include <objbase.h>
#include <sapi.h>

#include <flutter/encodable_value.h>
#include <flutter/method_result.h>

#include <algorithm>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <sstream>
#include <thread>

// 注意：Windows SDK 10.0.26100 起不再提供 sapi.lib（sapi.h 仍在）。
// 接口可以用 __uuidof（sapi.h 里是 MIDL_INTERFACE），但 coclass 的 CLSID
// 没有注解，只能写字面 GUID：SpVoice Class / SpObjectTokenCategory Class，
// 两者都由 System32\Speech\Common\sapi.dll 实现。
namespace {

const CLSID kClsidSpVoice = {
    0x96749377, 0x3391, 0x11D2, {0x9E, 0xE3, 0x00, 0xC0, 0x4F, 0x79, 0x73, 0x96}};
const CLSID kClsidSpObjectTokenCategory = {
    0xA910187F, 0x0C7A, 0x45AC, {0x92, 0xCC, 0x59, 0xED, 0xAF, 0xB7, 0x7B, 0x53}};

}  // namespace

namespace {

// 工作线程（隐藏窗口）自定义消息，与 UI 线程消息空间不同，可自由取 WM_APP。
constexpr UINT kMsgSpeak = WM_APP + 11;
constexpr UINT kMsgStop = WM_APP + 12;
constexpr UINT kMsgQuit = WM_APP + 13;
constexpr UINT kMsgNotify = WM_APP + 14;
constexpr UINT_PTR kStatusTimerId = 1;
constexpr wchar_t kWorkerWindowClass[] = L"AgcTtsSapiWorkerWindow";

struct SpeakRequest {
  std::wstring text;
  int rate = 0;
  int volume = 100;
};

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

/// SAPI 的 Language 属性是 LCID 的十六进制字符串（如 "804" = zh-CN）。
/// 中文的 primary language id 固定为 0x04，用低位判断比字符串匹配稳。
bool IsChineseLanguage(const std::string& language) {
  if (language.empty()) return false;
  char* end = nullptr;
  const unsigned long lcid =
      std::strtoul(language.c_str(), &end, 16);  // NOLINT(runtime/int)
  if (end == language.c_str()) return false;
  return (lcid & 0x3FFUL) == 0x04UL;
}

std::string ReadTokenString(ISpObjectToken* token, const wchar_t* key) {
  if (token == nullptr) return std::string();
  ISpDataKey* attributes = nullptr;
  std::string value;
  if (SUCCEEDED(token->OpenKey(L"Attributes", &attributes)) &&
      attributes != nullptr) {
    LPWSTR raw = nullptr;
    if (SUCCEEDED(attributes->GetStringValue(key, &raw)) && raw != nullptr) {
      value = WideToUtf8(raw);
      ::CoTaskMemFree(raw);
    }
    attributes->Release();
  }
  return value;
}

}  // namespace

TtsSapiHandler::TtsSapiHandler() = default;

TtsSapiHandler::~TtsSapiHandler() { Shutdown(); }

void TtsSapiHandler::Register(flutter::BinaryMessenger* messenger,
                              void* main_window) {
  messenger_ = messenger;
  main_window_ = main_window;
  if (messenger_ == nullptr) return;

  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger_, "com.agc.groundcontrol/tts_sapi",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) { HandleMethodCall(call, std::move(result)); });
}

void TtsSapiHandler::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();

  if (method == "probe") {
    const bool ready = EnsureWorker();

    std::lock_guard<std::mutex> lock(voices_mutex_);
    flutter::EncodableList list;
    bool has_chinese = false;
    for (const auto& voice : voices_) {
      flutter::EncodableMap entry;
      entry[flutter::EncodableValue("name")] =
          flutter::EncodableValue(voice.name);
      entry[flutter::EncodableValue("language")] =
          flutter::EncodableValue(voice.language);
      entry[flutter::EncodableValue("gender")] =
          flutter::EncodableValue(voice.gender);
      entry[flutter::EncodableValue("chinese")] =
          flutter::EncodableValue(voice.chinese);
      list.push_back(flutter::EncodableValue(entry));
      has_chinese = has_chinese || voice.chinese;
    }

    flutter::EncodableMap reply;
    reply[flutter::EncodableValue("available")] = flutter::EncodableValue(ready);
    reply[flutter::EncodableValue("voices")] = flutter::EncodableValue(list);
    reply[flutter::EncodableValue("selected")] =
        flutter::EncodableValue(selected_voice_);
    reply[flutter::EncodableValue("hasChinese")] =
        flutter::EncodableValue(has_chinese);
    result->Success(flutter::EncodableValue(reply));
    return;
  }

  if (method == "speak") {
    if (!EnsureWorker()) {
      result->Success(flutter::EncodableValue(false));
      return;
    }
    const auto* arguments =
        std::get_if<flutter::EncodableMap>(call.arguments());
    if (arguments == nullptr) {
      result->Error("BAD_ARGS", "speak 需要 map 参数");
      return;
    }
    std::string text;
    int rate = 0;
    int volume = 100;
    auto text_it = arguments->find(flutter::EncodableValue("text"));
    if (text_it != arguments->end()) {
      if (const auto* value = std::get_if<std::string>(&text_it->second)) {
        text = *value;
      }
    }
    auto rate_it = arguments->find(flutter::EncodableValue("rate"));
    if (rate_it != arguments->end()) {
      if (const auto* value = std::get_if<int32_t>(&rate_it->second)) {
        rate = *value;
      }
    }
    auto volume_it = arguments->find(flutter::EncodableValue("volume"));
    if (volume_it != arguments->end()) {
      if (const auto* value = std::get_if<int32_t>(&volume_it->second)) {
        volume = *value;
      }
    }
    if (text.empty()) {
      result->Success(flutter::EncodableValue(false));
      return;
    }

    auto* request = new SpeakRequest();
    request->text = Utf8ToWide(text);
    request->rate = std::clamp(rate, -10, 10);
    request->volume = std::clamp(volume, 0, 100);
    PostWorkerMessage(kMsgSpeak, 0, reinterpret_cast<LPARAM>(request));
    result->Success(flutter::EncodableValue(true));
    return;
  }

  if (method == "stop") {
    if (worker_ready_) {
      PostWorkerMessage(kMsgStop, 0, 0);
    }
    result->Success(flutter::EncodableValue(true));
    return;
  }

  result->NotImplemented();
}

bool TtsSapiHandler::EnsureWorker() {
  if (worker_ready_.load()) return true;
  if (worker_failed_.load() || shutdown_) return false;

  std::lock_guard<std::mutex> lock(start_mutex_);
  if (worker_ready_.load()) return true;
  if (worker_failed_.load() || shutdown_) return false;

  if (worker_thread_ == nullptr) {
    auto* thread = new std::thread(&TtsSapiHandler::WorkerMain, this);
    worker_thread_ = thread;
  }

  // SAPI 的 CoCreateInstance 通常几十毫秒；最多等 3 秒，避免 UI 线程被拖死。
  for (int i = 0; i < 300; ++i) {
    if (worker_ready_.load()) return true;
    if (worker_failed_.load()) return false;
    std::this_thread::sleep_for(std::chrono::milliseconds(10));
  }
  return worker_ready_.load();
}

void TtsSapiHandler::PostWorkerMessage(UINT message, WPARAM wparam,
                                       LPARAM lparam) {
  const HWND hwnd = worker_hwnd_.load();
  if (hwnd == nullptr) return;
  if (!::PostMessageW(hwnd, message, wparam, lparam) &&
      message == kMsgSpeak) {
    delete reinterpret_cast<SpeakRequest*>(lparam);
  }
}

void TtsSapiHandler::NotifySpeechState(bool speaking) {
  const HWND window = static_cast<HWND>(main_window_);
  if (window == nullptr) return;
  ::PostMessageW(window, kSpeechStateMessage, speaking ? 1 : 0, 0);
}

LRESULT CALLBACK TtsSapiHandler::WorkerProc(HWND hwnd, UINT message,
                                            WPARAM wparam, LPARAM lparam) {
  if (message == WM_NCCREATE) {
    auto* created = reinterpret_cast<CREATESTRUCTW*>(lparam);
    ::SetWindowLongPtrW(hwnd, GWLP_USERDATA,
                        reinterpret_cast<LONG_PTR>(created->lpCreateParams));
    return TRUE;
  }

  auto* self =
      reinterpret_cast<TtsSapiHandler*>(::GetWindowLongPtrW(hwnd, GWLP_USERDATA));
  if (self == nullptr) return ::DefWindowProcW(hwnd, message, wparam, lparam);

  auto* voice = reinterpret_cast<ISpVoice*>(
      ::GetPropW(hwnd, L"AgcTtsVoice"));
  auto* was_running = reinterpret_cast<bool*>(
      ::GetPropW(hwnd, L"AgcTtsWasRunning"));

  switch (message) {
    case kMsgSpeak: {
      auto* request = reinterpret_cast<SpeakRequest*>(lparam);
      if (request != nullptr && voice != nullptr) {
        voice->SetRate(request->rate);
        voice->SetVolume(static_cast<USHORT>(request->volume));
        const HRESULT hr = voice->Speak(
            request->text.c_str(),
            SPF_ASYNC | SPF_PURGEBEFORESPEAK | SPF_IS_NOT_XML, nullptr);
        if (SUCCEEDED(hr)) {
          if (was_running != nullptr) *was_running = true;
          self->NotifySpeechState(true);
        } else {
          char line[128] = {0};
          std::snprintf(line, sizeof(line), "[TTS-SAPI] Speak failed hr=0x%08lX\r\n",
                        static_cast<unsigned long>(hr));
          ::OutputDebugStringA(line);
          std::fputs(line, stderr);
        }
      }
      delete request;
      return 0;
    }
    case kMsgStop: {
      if (voice != nullptr) {
        // 清空队列并停止当前播报。
        voice->Speak(nullptr, SPF_PURGEBEFORESPEAK, nullptr);
      }
      if (was_running != nullptr) *was_running = false;
      self->NotifySpeechState(false);
      return 0;
    }
    case kMsgNotify: {
      if (wparam & SPFEI(SPEI_END_INPUT_STREAM)) {
        if (was_running != nullptr) *was_running = false;
        self->NotifySpeechState(false);
      }
      return 0;
    }
    case WM_TIMER: {
      if (wparam == kStatusTimerId && voice != nullptr) {
        SPVOICESTATUS status{};
        LPWSTR bookmark = nullptr;
        if (SUCCEEDED(voice->GetStatus(&status, &bookmark))) {
          if (bookmark != nullptr) ::CoTaskMemFree(bookmark);
          const bool running = status.dwRunningState == SPRS_IS_SPEAKING;
          // 只上报“由说转为停”的边沿：连续 Speak 之间的 PURGE 不会误报完成。
          if (was_running != nullptr && *was_running && !running) {
            *was_running = false;
            self->NotifySpeechState(false);
          }
        }
      }
      return 0;
    }
    case kMsgQuit:
      ::PostQuitMessage(0);
      return 0;
    default:
      break;
  }
  return ::DefWindowProcW(hwnd, message, wparam, lparam);
}

void TtsSapiHandler::WorkerMain() {
  const HRESULT com_result =
      ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
  if (FAILED(com_result) && com_result != RPC_E_CHANGED_MODE) {
    worker_failed_.store(true);
    return;
  }

  WNDCLASSEXW window_class{};
  window_class.cbSize = sizeof(window_class);
  window_class.lpfnWndProc = &TtsSapiHandler::WorkerProc;
  window_class.hInstance = ::GetModuleHandleW(nullptr);
  window_class.lpszClassName = kWorkerWindowClass;
  ::RegisterClassExW(&window_class);  // 已注册时返回 0，忽略即可

  HWND hwnd = ::CreateWindowExW(0, kWorkerWindowClass, L"", 0, 0, 0, 0, 0,
                                HWND_MESSAGE, nullptr, window_class.hInstance,
                                this);
  if (hwnd == nullptr) {
    worker_failed_.store(true);
    if (SUCCEEDED(com_result)) ::CoUninitialize();
    return;
  }
  worker_hwnd_.store(hwnd);

  ISpVoice* voice = nullptr;
  const HRESULT voice_result = ::CoCreateInstance(
      kClsidSpVoice, nullptr, CLSCTX_ALL, __uuidof(ISpVoice),
      reinterpret_cast<void**>(&voice));
  if (FAILED(voice_result) || voice == nullptr) {
    ::DestroyWindow(hwnd);
    worker_hwnd_.store(nullptr);
    worker_failed_.store(true);
    if (SUCCEEDED(com_result)) ::CoUninitialize();
    return;
  }

  // 隐藏窗口上挂 voice 与状态标记，供窗口过程取用。
  auto* was_running = new bool(false);
  ::SetPropW(hwnd, L"AgcTtsVoice", reinterpret_cast<HANDLE>(voice));
  ::SetPropW(hwnd, L"AgcTtsWasRunning", reinterpret_cast<HANDLE>(was_running));
  voice->SetNotifyWindowMessage(hwnd, kMsgNotify, 0, 0);

  // 枚举语音并优先选中文。ISpVoice 没有 GetVoices，
  // 要经 SpObjectTokenCategory（SPCAT_VOICES）拿枚举器。
  std::vector<VoiceInfo> discovered;
  std::string selected;
  IEnumSpObjectTokens* tokens = nullptr;
  ISpObjectTokenCategory* category = nullptr;
  if (SUCCEEDED(::CoCreateInstance(
          kClsidSpObjectTokenCategory, nullptr, CLSCTX_ALL,
          __uuidof(ISpObjectTokenCategory),
          reinterpret_cast<void**>(&category))) &&
      category != nullptr) {
    if (SUCCEEDED(category->SetId(SPCAT_VOICES, FALSE))) {
      category->EnumTokens(nullptr, nullptr, &tokens);
    }
    category->Release();
  }
  if (tokens != nullptr) {
    ULONG count = 0;
    tokens->GetCount(&count);
    ISpObjectToken* chinese_token = nullptr;
    for (ULONG i = 0; i < count; ++i) {
      ISpObjectToken* token = nullptr;
      if (FAILED(tokens->Item(i, &token)) || token == nullptr) continue;

      VoiceInfo info;
      info.name = ReadTokenString(token, L"Name");
      info.language = ReadTokenString(token, L"Language");
      info.gender = ReadTokenString(token, L"Gender");
      info.chinese = IsChineseLanguage(info.language);
      if (info.name.empty()) {
        LPWSTR id = nullptr;
        if (SUCCEEDED(token->GetId(&id)) && id != nullptr) {
          info.name = WideToUtf8(id);
          ::CoTaskMemFree(id);
        }
      }
      discovered.push_back(info);

      if (info.chinese && chinese_token == nullptr) {
        chinese_token = token;  // 转移所有权，稍后 Release
        selected = info.name;
      } else {
        token->Release();
      }
    }
    tokens->Release();

    if (chinese_token != nullptr) {
      voice->SetVoice(chinese_token);
      chinese_token->Release();
    } else if (!discovered.empty()) {
      selected = discovered.front().name;
    }
  }

  {
    std::lock_guard<std::mutex> lock(voices_mutex_);
    voices_ = std::move(discovered);
    selected_voice_ = selected;
  }

  voice->SetRate(0);
  voice->SetVolume(100);
  ::SetTimer(hwnd, kStatusTimerId, 100, nullptr);

  worker_ready_.store(true);

  MSG msg;
  while (::GetMessageW(&msg, nullptr, 0, 0) > 0) {
    ::TranslateMessage(&msg);
    ::DispatchMessageW(&msg);
  }

  ::KillTimer(hwnd, kStatusTimerId);
  ::RemovePropW(hwnd, L"AgcTtsVoice");
  ::RemovePropW(hwnd, L"AgcTtsWasRunning");
  voice->Release();
  delete was_running;
  ::DestroyWindow(hwnd);
  worker_hwnd_.store(nullptr);
  if (SUCCEEDED(com_result)) ::CoUninitialize();
}

bool TtsSapiHandler::DispatchMainThreadMessage(UINT message, WPARAM wparam,
                                               LPARAM lparam) {
  if (message != kSpeechStateMessage) return false;
  if (channel_ != nullptr) {
    flutter::EncodableMap payload;
    payload[flutter::EncodableValue("speaking")] =
        flutter::EncodableValue(wparam != 0);
    channel_->InvokeMethod("onSpeechState",
                           std::make_unique<flutter::EncodableValue>(payload));
  }
  return true;
}

void TtsSapiHandler::Shutdown() {
  if (shutdown_) return;
  shutdown_ = true;

  const HWND hwnd = worker_hwnd_.load();
  if (hwnd != nullptr) {
    ::PostMessageW(hwnd, kMsgQuit, 0, 0);
  }
  auto* thread = reinterpret_cast<std::thread*>(worker_thread_);
  if (thread != nullptr) {
    if (thread->joinable()) thread->join();
    delete thread;
    worker_thread_ = nullptr;
  }
}
