#include "physical_joystick_handler.h"
#include "physical_joystick_profile_registry.h"

#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <XInput.h>
#include <mmsystem.h>
#include <dinput.h>
#include <objbase.h>

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cctype>
#include <cstdio>
#include <sstream>

#include <setupapi.h>
#include <hidsdi.h>
#include <hidpi.h>
#include <initguid.h>

#pragma comment(lib, "xinput.lib")
#pragma comment(lib, "winmm.lib")
#pragma comment(lib, "dinput8.lib")
#pragma comment(lib, "dxguid.lib")
#pragma comment(lib, "setupapi.lib")
#pragma comment(lib, "hid.lib")

#ifndef GUID_DEVINTERFACE_HID
DEFINE_GUID(GUID_DEVINTERFACE_HID_LOCAL, 0x4D1E55B2, 0xF16F, 0x11CF, 0x88, 0xCB, 0x00,
            0x11, 0x11, 0x00, 0x00, 0x30);
#define GUID_DEVINTERFACE_HID_REF GUID_DEVINTERFACE_HID_LOCAL
#else
#define GUID_DEVINTERFACE_HID_REF GUID_DEVINTERFACE_HID
#endif

namespace {

double NormalizeMiniMax(DWORD value, DWORD min_v, DWORD max_v) {
  if (max_v <= min_v) return 0.0;
  const double t = (static_cast<double>(value) - min_v) / (max_v - min_v);
  return std::max(-1.0, std::min(1.0, t * 2.0 - 1.0));
}

double NormalizeDirectInputAxis(long value) {
  return std::max(-1.0, std::min(1.0, static_cast<double>(value) / 32767.0));
}

std::string Utf8FromTchar(const TCHAR* text) {
  if (text == nullptr || text[0] == TEXT('\0')) {
    return {};
  }
#ifdef UNICODE
  const int size =
      WideCharToMultiByte(CP_UTF8, 0, text, -1, nullptr, 0, nullptr, nullptr);
  if (size <= 1) {
    return {};
  }
  std::string out(static_cast<size_t>(size - 1), '\0');
  WideCharToMultiByte(CP_UTF8, 0, text, -1, out.data(), size, nullptr, nullptr);
  return out;
#else
  return std::string(text);
#endif
}

std::string Utf8FromWide(const wchar_t* text) {
  if (text == nullptr || text[0] == L'\0') {
    return {};
  }
  const int size =
      WideCharToMultiByte(CP_UTF8, 0, text, -1, nullptr, 0, nullptr, nullptr);
  if (size <= 1) {
    return {};
  }
  std::string out(static_cast<size_t>(size - 1), '\0');
  WideCharToMultiByte(CP_UTF8, 0, text, -1, out.data(), size, nullptr, nullptr);
  return out;
}

std::string ToLowerAscii(std::string value) {
  for (char& c : value) {
    c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
  }
  return value;
}

int WinmmAxisCount(const JOYCAPS& caps) {
  int count = 2;
  if (caps.wCaps & JOYCAPS_HASZ) count++;
  if (caps.wCaps & JOYCAPS_HASR) count++;
  if (caps.wCaps & JOYCAPS_HASU) count++;
  if (caps.wCaps & JOYCAPS_HASV) count++;
  return count;
}

void AppendWinmmAxes(const JOYCAPS& caps,
                     const JOYINFOEX& info,
                     std::vector<double>& axes) {
  axes.push_back(NormalizeMiniMax(info.dwXpos, caps.wXmin, caps.wXmax));
  axes.push_back(NormalizeMiniMax(info.dwYpos, caps.wYmin, caps.wYmax));
  if (caps.wCaps & JOYCAPS_HASZ) {
    axes.push_back(NormalizeMiniMax(info.dwZpos, caps.wZmin, caps.wZmax));
  }
  if (caps.wCaps & JOYCAPS_HASR) {
    axes.push_back(NormalizeMiniMax(info.dwRpos, caps.wRmin, caps.wRmax));
  }
  if (caps.wCaps & JOYCAPS_HASU) {
    axes.push_back(NormalizeMiniMax(info.dwUpos, caps.wUmin, caps.wUmax));
  }
  if (caps.wCaps & JOYCAPS_HASV) {
    axes.push_back(NormalizeMiniMax(info.dwVpos, caps.wVmin, caps.wVmax));
  }
}

bool IsSupportedDirectInputType(DWORD dev_type) {
  const DWORD type = dev_type & 0xFF;
  return type == DI8DEVTYPE_JOYSTICK || type == DI8DEVTYPE_FLIGHT ||
         type == DI8DEVTYPE_GAMEPAD || type == DI8DEVTYPE_DRIVING ||
         type == DI8DEVTYPE_DEVICE;
}

std::vector<std::string> StandardDirectInputAxisNames(int count) {
  static const char* kNames[] = {"X", "Y", "Z", "Rx", "Ry", "Rz",
                                 "Slider1", "Slider2", "VSlider1", "VSlider2",
                                 "ASlider1", "ASlider2", "FSlider1", "FSlider2"};
  const int max_n = static_cast<int>(sizeof(kNames) / sizeof(kNames[0]));
  std::vector<std::string> out;
  out.reserve(static_cast<size_t>(count));
  for (int i = 0; i < count; ++i) {
    out.push_back(i < max_n ? kNames[i] : ("Axis" + std::to_string(i)));
  }
  return out;
}

std::vector<std::string> WinmmAxisNames(const JOYCAPS& caps) {
  std::vector<std::string> names = {"X", "Y"};
  if (caps.wCaps & JOYCAPS_HASZ) names.push_back("Z");
  if (caps.wCaps & JOYCAPS_HASR) names.push_back("R");
  if (caps.wCaps & JOYCAPS_HASU) names.push_back("U");
  if (caps.wCaps & JOYCAPS_HASV) names.push_back("V");
  return names;
}

std::vector<std::string> XInputAxisNames() {
  return {"Left X", "Left Y", "Right X", "Right Y", "Left Trigger", "Right Trigger"};
}

bool StringListContainsName(const std::string& name,
                            const std::vector<std::string>& names) {
  if (name.empty()) return false;
  const std::string lower = ToLowerAscii(name);
  for (const auto& n : names) {
    if (ToLowerAscii(n) == lower) {
      return true;
    }
  }
  return false;
}

/// 枚举 HID 游戏手柄/摇杆的产品名（用于 XInput 等无 tszProductName 的后端）。
std::vector<std::string> EnumerateHidGameControllerProductNames(
    const std::vector<std::string>& skip_names) {
  std::vector<std::string> names;
  HDEVINFO dev_info = SetupDiGetClassDevs(
      &GUID_DEVINTERFACE_HID_REF, nullptr, nullptr,
      DIGCF_PRESENT | DIGCF_DEVICEINTERFACE);
  if (dev_info == INVALID_HANDLE_VALUE) {
    return names;
  }

  SP_DEVICE_INTERFACE_DATA if_data{};
  if_data.cbSize = sizeof(if_data);
  for (DWORD idx = 0;
       SetupDiEnumDeviceInterfaces(dev_info, nullptr, &GUID_DEVINTERFACE_HID_REF,
                                   idx, &if_data);
       ++idx) {
    DWORD req = 0;
    SetupDiGetDeviceInterfaceDetail(dev_info, &if_data, nullptr, 0, &req, nullptr);
    if (req == 0) continue;

    std::vector<BYTE> buf(req);
    auto* detail = reinterpret_cast<PSP_DEVICE_INTERFACE_DETAIL_DATA>(buf.data());
    detail->cbSize = sizeof(SP_DEVICE_INTERFACE_DETAIL_DATA);
    SP_DEVINFO_DATA dev_data{};
    dev_data.cbSize = sizeof(dev_data);
    if (!SetupDiGetDeviceInterfaceDetail(dev_info, &if_data, detail, req, nullptr,
                                         &dev_data)) {
      continue;
    }

    HANDLE handle = CreateFile(detail->DevicePath, 0,
                               FILE_SHARE_READ | FILE_SHARE_WRITE, nullptr,
                               OPEN_EXISTING, 0, nullptr);
    if (handle == INVALID_HANDLE_VALUE) {
      continue;
    }

    PHIDP_PREPARSED_DATA preparsed = nullptr;
    if (!HidD_GetPreparsedData(handle, &preparsed)) {
      CloseHandle(handle);
      continue;
    }

    HIDP_CAPS caps{};
    const bool caps_ok =
        (HidP_GetCaps(preparsed, &caps) == HIDP_STATUS_SUCCESS);
    HidD_FreePreparsedData(preparsed);
    if (!caps_ok) {
      CloseHandle(handle);
      continue;
    }

    const bool is_controller =
        caps.UsagePage == 0x01 && (caps.Usage == 0x04 || caps.Usage == 0x05);
    if (!is_controller) {
      CloseHandle(handle);
      continue;
    }

    WCHAR product[256] = {};
    if (!HidD_GetProductString(handle, product, sizeof(product))) {
      CloseHandle(handle);
      continue;
    }
    CloseHandle(handle);

    const std::string utf8 = Utf8FromWide(product);
    if (utf8.empty() || StringListContainsName(utf8, skip_names) ||
        StringListContainsName(utf8, names)) {
      continue;
    }
    names.push_back(utf8);
  }

  SetupDiDestroyDeviceInfoList(dev_info);
  return names;
}

}  // namespace

void PhysicalJoystickHandler::SetWindowHandle(void* hwnd) {
  window_handle_ = hwnd;
}

void PhysicalJoystickHandler::Register(flutter::BinaryMessenger* messenger) {
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "com.agc.groundcontrol/physical_joystick",
      &flutter::StandardMethodCodec::GetInstance());

  channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) { HandleMethodCall(call, std::move(result)); });

  event_channel_ = std::make_unique<flutter::EventChannel<flutter::EncodableValue>>(
      messenger, "com.agc.groundcontrol/physical_joystick_events",
      &flutter::StandardMethodCodec::GetInstance());

  auto handler = std::make_unique<flutter::StreamHandlerFunctions<flutter::EncodableValue>>(
      [this](const flutter::EncodableValue* arguments,
             std::unique_ptr<flutter::EventSink<flutter::EncodableValue>>&& events)
          -> std::unique_ptr<flutter::StreamHandlerError<flutter::EncodableValue>> {
        std::lock_guard<std::mutex> lock(sink_mutex_);
        event_sink_ = std::shared_ptr<flutter::EventSink<flutter::EncodableValue>>(
            events.release(), [](flutter::EventSink<flutter::EncodableValue>* p) { delete p; });
        return nullptr;
      },
      [this](const flutter::EncodableValue* arguments)
          -> std::unique_ptr<flutter::StreamHandlerError<flutter::EncodableValue>> {
        std::lock_guard<std::mutex> lock(sink_mutex_);
        event_sink_.reset();
        return nullptr;
      });

  event_channel_->SetStreamHandler(std::move(handler));
}

void PhysicalJoystickHandler::Shutdown() {
  polling_.store(false);
  if (poll_thread_.joinable()) {
    poll_thread_.join();
  }
  ReleaseDirectInput();
  std::lock_guard<std::mutex> lock(sink_mutex_);
  event_sink_.reset();
  event_channel_.reset();
  channel_.reset();
}

void PhysicalJoystickHandler::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();
  if (method == "isSupported") {
    result->Success(flutter::EncodableValue(true));
    return;
  }
  if (method == "discoverDevices") {
    auto devices = DiscoverDevices();
    flutter::EncodableList list;
    for (const auto& d : devices) {
      flutter::EncodableMap m;
      m[flutter::EncodableValue("id")] = flutter::EncodableValue(d.id);
      m[flutter::EncodableValue("name")] = flutter::EncodableValue(d.name);
      m[flutter::EncodableValue("axisCount")] = flutter::EncodableValue(d.axis_count);
      m[flutter::EncodableValue("buttonCount")] = flutter::EncodableValue(d.button_count);
      m[flutter::EncodableValue("isGamepad")] = flutter::EncodableValue(d.is_gamepad);
      m[flutter::EncodableValue("enabled")] = flutter::EncodableValue(true);
      flutter::EncodableList axis_names;
      for (const auto& n : d.axis_names) {
        axis_names.push_back(flutter::EncodableValue(n));
      }
      m[flutter::EncodableValue("axisNames")] = flutter::EncodableValue(axis_names);
      if (d.controller_profile != "generic") {
        m[flutter::EncodableValue("controllerProfile")] =
            flutter::EncodableValue(d.controller_profile);
      }
      list.push_back(flutter::EncodableValue(m));
    }
    result->Success(flutter::EncodableValue(list));
    return;
  }
  if (method == "startPolling") {
    if (!polling_.load()) {
      std::vector<DeviceMeta> rediscover;
      RefreshDirectInputDevices(rediscover);
    }
    if (!polling_.exchange(true)) {
      poll_thread_ = std::thread([this]() { PollLoop(); });
    }
    result->Success();
    return;
  }
  if (method == "stopPolling") {
    polling_.store(false);
    if (poll_thread_.joinable()) {
      poll_thread_.join();
    }
    result->Success();
    return;
  }
  result->NotImplemented();
}

namespace {

std::string ToLowerAsciiCopy(std::string value) {
  for (char& c : value) {
    c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
  }
  return value;
}

std::string DetectControllerProfile(const std::string& name) {
  const std::string lower = ToLowerAsciiCopy(name);
  if (lower.find("dualsense") != std::string::npos) {
    return "playstation_dualsense";
  }
  if (lower.find("dualshock") != std::string::npos ||
      lower.find("playstation") != std::string::npos ||
      lower.find(" ps4") != std::string::npos ||
      lower.find(" ps5") != std::string::npos ||
      (lower.find("wireless controller") != std::string::npos &&
       lower.find("xbox") == std::string::npos)) {
    return "playstation_ds4";
  }
  return "generic";
}

}  // namespace

namespace {

std::string BaseDeviceName(std::string name) {
  const auto pos = name.rfind(" (");
  if (pos != std::string::npos && name.size() > pos + 2 && name.back() == ')') {
    return name.substr(0, pos);
  }
  return name;
}

}  // namespace

void PhysicalJoystickHandler::RemoveDirectInputXInputShadows(
    std::vector<DeviceMeta>& devices) {
  bool has_xinput = false;
  for (const auto& d : devices) {
    if (d.id.rfind("xinput:", 0) == 0) {
      has_xinput = true;
      break;
    }
  }
  if (!has_xinput) {
    return;
  }

  devices.erase(
      std::remove_if(
          devices.begin(), devices.end(),
          [](const DeviceMeta& d) {
            if (d.id.rfind("dinput:", 0) != 0) {
              return false;
            }
            const std::string lower =
                ToLowerAsciiCopy(BaseDeviceName(d.name));
            return lower.find("xbox") != std::string::npos ||
                   lower.find("xinput") != std::string::npos;
          }),
      devices.end());
}

bool PhysicalJoystickHandler::IsDuplicateDeviceName(
    const std::string& name,
    const std::vector<DeviceMeta>& existing) {
  const std::string lower = ToLowerAsciiCopy(BaseDeviceName(name));
  if (lower.empty()) {
    return false;
  }
  for (const auto& d : existing) {
    if (ToLowerAsciiCopy(BaseDeviceName(d.name)) == lower) {
      return true;
    }
  }
  return false;
}

std::string PhysicalJoystickHandler::DisambiguateDeviceName(
    const std::string& name,
    const std::vector<DeviceMeta>& existing) {
  if (name.empty()) {
    return name;
  }
  const std::string lower = ToLowerAsciiCopy(name);
  int same = 0;
  for (const auto& d : existing) {
    if (ToLowerAsciiCopy(BaseDeviceName(d.name)) == lower) {
      ++same;
    }
  }
  if (same == 0) {
    return name;
  }
  return name + " (" + std::to_string(same + 1) + ")";
}

bool PhysicalJoystickHandler::GuidAlreadyListed(
    const void* guid,
    const std::vector<DeviceMeta>& existing) {
  if (guid == nullptr) {
    return false;
  }
  const std::string id = "dinput:" + GuidToString(guid);
  for (const auto& d : existing) {
    if (d.id == id) {
      return true;
    }
  }
  return false;
}

std::string PhysicalJoystickHandler::GuidToString(const void* guid) {
  const auto* g = static_cast<const GUID*>(guid);
  char buf[64];
  std::snprintf(
      buf, sizeof(buf),
      "%08lX-%04hX-%04hX-%02hhX%02hhX-%02hhX%02hhX%02hhX%02hhX%02hhX%02hhX",
      g->Data1, g->Data2, g->Data3, g->Data4[0], g->Data4[1], g->Data4[2], g->Data4[3],
      g->Data4[4], g->Data4[5], g->Data4[6], g->Data4[7]);
  return std::string(buf);
}

void PhysicalJoystickHandler::EnsureDirectInput() {
  if (direct_input_ != nullptr) {
    return;
  }
  if (!di_com_initialized_) {
    if (SUCCEEDED(CoInitializeEx(nullptr, COINIT_MULTITHREADED))) {
      di_com_initialized_ = true;
    }
  }
  DirectInput8Create(GetModuleHandle(nullptr), DIRECTINPUT_VERSION,
                     IID_IDirectInput8A,
                     reinterpret_cast<void**>(&direct_input_), nullptr);
}

void PhysicalJoystickHandler::ReleaseDirectInput() {
  {
    std::lock_guard<std::mutex> lock(di_mutex_);
    for (auto& entry : di_entries_) {
      if (entry.device != nullptr) {
        entry.device->Unacquire();
        entry.device->Release();
        entry.device = nullptr;
      }
    }
    di_entries_.clear();
  }
  if (direct_input_ != nullptr) {
    direct_input_->Release();
    direct_input_ = nullptr;
  }
  if (di_com_initialized_) {
    CoUninitialize();
    di_com_initialized_ = false;
  }
}

class PhysicalJoystickDirectInputHelper {
 public:
  static BOOL CALLBACK Callback(const DIDEVICEINSTANCEA* instance, void* context) {
    auto* ctx = static_cast<PhysicalJoystickHandler::DirectInputEnumContext*>(context);
    if (ctx == nullptr || ctx->handler == nullptr || ctx->direct_input == nullptr ||
        instance == nullptr) {
      return DIENUM_CONTINUE;
    }

    if (!IsSupportedDirectInputType(instance->dwDevType)) {
      return DIENUM_CONTINUE;
    }

    const std::string name = instance->tszProductName;
    const std::string lower = ToLowerAsciiCopy(name);
    if (lower.find("xinput") != std::string::npos ||
        lower.find("vjoy") != std::string::npos) {
      return DIENUM_CONTINUE;
    }

    if (PhysicalJoystickHandler::GuidAlreadyListed(&instance->guidInstance,
                                                   ctx->existing)) {
      return DIENUM_CONTINUE;
    }

    IDirectInputDevice8A* device = nullptr;
    if (FAILED(ctx->direct_input->CreateDevice(instance->guidInstance, &device, nullptr))) {
      return DIENUM_CONTINUE;
    }

    if (FAILED(device->SetDataFormat(&c_dfDIJoystick2))) {
      device->Release();
      return DIENUM_CONTINUE;
    }

    const HWND hwnd =
        ctx->hwnd != nullptr ? static_cast<HWND>(ctx->hwnd) : GetDesktopWindow();
    if (FAILED(device->SetCooperativeLevel(hwnd, DISCL_BACKGROUND | DISCL_NONEXCLUSIVE))) {
      device->Release();
      return DIENUM_CONTINUE;
    }

    DIDEVCAPS caps{};
    caps.dwSize = sizeof(caps);
    if (FAILED(device->GetCapabilities(&caps))) {
      device->Release();
      return DIENUM_CONTINUE;
    }

    const int axis_count = static_cast<int>(caps.dwAxes);
    const int button_count = static_cast<int>(caps.dwButtons);
    if (axis_count <= 0 && button_count <= 0) {
      device->Release();
      return DIENUM_CONTINUE;
    }

    device->Acquire();

    PhysicalJoystickHandler::DeviceMeta meta;
    meta.id = "dinput:" + PhysicalJoystickHandler::GuidToString(&instance->guidInstance);
    meta.name = name.empty() ? ("DirectInput " + meta.id)
                             : PhysicalJoystickHandler::DisambiguateDeviceName(
                                   name, ctx->existing);
    meta.axis_count = std::max(axis_count, 0);
    meta.button_count = std::max(button_count, 0);
    meta.axis_names = StandardDirectInputAxisNames(meta.axis_count);
    meta.is_gamepad =
        (instance->dwDevType & 0xFF) == DI8DEVTYPE_GAMEPAD ||
        (instance->dwDevType & 0xFF) == DI8DEVTYPE_DRIVING;
    meta.controller_profile = DetectControllerProfile(meta.name);

    ctx->handler->AddDirectInputDeviceLocked(device, meta);
    ctx->existing.push_back(meta);

    return DIENUM_CONTINUE;
  }
};

void PhysicalJoystickHandler::AddDirectInputDeviceLocked(IDirectInputDevice8A* device,
                                                        const DeviceMeta& meta) {
  if (device == nullptr) {
    return;
  }
  DirectInputDeviceEntry entry;
  entry.meta = meta;
  entry.device = device;
  std::lock_guard<std::mutex> lock(di_mutex_);
  di_entries_.push_back(std::move(entry));
}

void PhysicalJoystickHandler::RefreshDirectInputDevices(
    std::vector<DeviceMeta>& existing) {
  EnsureDirectInput();
  if (direct_input_ == nullptr) {
    return;
  }

  {
    std::lock_guard<std::mutex> lock(di_mutex_);
    for (auto& entry : di_entries_) {
      if (entry.device != nullptr) {
        entry.device->Unacquire();
        entry.device->Release();
        entry.device = nullptr;
      }
    }
    di_entries_.clear();
  }

  DirectInputEnumContext ctx;
  ctx.handler = this;
  ctx.existing = existing;
  ctx.hwnd = window_handle_;
  ctx.direct_input = direct_input_;
  direct_input_->EnumDevices(DI8DEVCLASS_GAMECTRL,
                             PhysicalJoystickDirectInputHelper::Callback, &ctx,
                             DIEDFL_ATTACHEDONLY);
  existing = std::move(ctx.existing);
}

void PhysicalJoystickHandler::ExtractDirectInputAxes(const void* joy_state,
                                                     int axis_count,
                                                     std::vector<double>& axes) {
  const auto* js = static_cast<const DIJOYSTATE2*>(joy_state);
  const long* axis_values[] = {
      &js->lX,         &js->lY,         &js->lZ,         &js->lRx,
      &js->lRy,        &js->lRz,        &js->rglSlider[0], &js->rglSlider[1],
      &js->rglVSlider[0], &js->rglVSlider[1], &js->rglASlider[0], &js->rglASlider[1],
      &js->rglFSlider[0], &js->rglFSlider[1],
  };
  const int max_axes = static_cast<int>(sizeof(axis_values) / sizeof(axis_values[0]));
  const int count = std::min(std::max(axis_count, 0), max_axes);
  axes.clear();
  axes.reserve(static_cast<size_t>(count));
  for (int i = 0; i < count; ++i) {
    axes.push_back(NormalizeDirectInputAxis(*axis_values[i]));
  }
}

void PhysicalJoystickHandler::ExtractDirectInputButtons(const void* joy_state,
                                                        int button_count,
                                                        std::vector<int>& buttons) {
  const auto* js = static_cast<const DIJOYSTATE2*>(joy_state);
  const int count = std::min(std::max(button_count, 0), 128);
  buttons.assign(static_cast<size_t>(count), 0);
  for (int i = 0; i < count; ++i) {
    buttons[static_cast<size_t>(i)] = js->rgbButtons[i] & 0x80 ? 1 : 0;
  }
}

std::vector<PhysicalJoystickHandler::DeviceMeta> PhysicalJoystickHandler::DiscoverDevices() {
  // 缓存优先：Dart 侧 GamepadManager.startAutoDiscover 每 2 秒调一次本方法。
  // 旧实现每次都 RefreshDirectInputDevices() → IDirectInput8::EnumDevices，
  // 而 EnumDevices 会打开所有 HID 设备的
  //   HKCU\...\DirectInput\VID_xxxx&PID_xxxx\Calibration
  // 注册表键来确定设备类型，这些键由 DirectInput 内部缓存、不随枚举结束归还。
  // 实测每 2 秒泄漏约 16 个 Key 句柄（≈8 个/秒、2.8 万/小时），是句柄持续
  // 上涨的真正主因。
  //
  // 注意：不能用「列表是否为空」判断是否枚举过——没有游戏控制器时列表本来就
  // 是空的，那样每次调用都会重新枚举。必须用独立的 discovery_cached_ 标志。
  const bool force_rescan = rescan_requested_.exchange(false);
  if (!force_rescan) {
    std::lock_guard<std::mutex> lock(cache_mutex_);
    if (discovery_cached_) {
      return cached_discovered_devices_;
    }
  }

  std::vector<DeviceMeta> out;

  if (polling_.load()) {
    {
      std::lock_guard<std::mutex> lock(di_mutex_);
      out.reserve(di_entries_.size());
      for (const auto& entry : di_entries_) {
        // 已因连续失败被摘掉的设备不再上报。
        if (entry.device == nullptr) continue;
        out.push_back(entry.meta);
      }
    }
  } else {
    // DirectInput 优先：GUID 稳定，适合多飞行摇杆/油门/脚舵同时接入。
    RefreshDirectInputDevices(out);
  }

  const UINT joy_count = joyGetNumDevs();
  for (UINT j = 0; j < joy_count; ++j) {
    JOYCAPS caps{};
    if (joyGetDevCaps(j, &caps, sizeof(caps)) != JOYERR_NOERROR) {
      continue;
    }
    DeviceMeta d;
    d.id = "winmm:" + std::to_string(j);
    d.name = Utf8FromTchar(caps.szPname);
    if (d.name.empty()) {
      d.name = "Joystick " + std::to_string(j + 1);
    }
    // 已在 DirectInput 中出现的同名设备不再用 winmm 槽位（winmm 索引会随插拔顺序变化）。
    if (IsDuplicateDeviceName(d.name, out)) {
      continue;
    }
    d.name = PhysicalJoystickHandler::DisambiguateDeviceName(d.name, out);
    d.axis_count = WinmmAxisCount(caps);
    d.button_count = caps.wNumButtons;
    d.is_gamepad = false;
    d.axis_names = WinmmAxisNames(caps);
    d.controller_profile = DetectControllerProfile(d.name);
    out.push_back(d);
  }

  std::vector<std::string> skip_names;
  skip_names.reserve(out.size());
  for (const auto& d : out) {
    skip_names.push_back(d.name);
  }
  const std::vector<std::string> hid_product_names =
      EnumerateHidGameControllerProductNames(skip_names);
  size_t hid_name_idx = 0;

  for (DWORD i = 0; i < XUSER_MAX_COUNT; ++i) {
    XINPUT_STATE state{};
    if (XInputGetState(i, &state) == ERROR_SUCCESS) {
      DeviceMeta d;
      d.id = "xinput:" + std::to_string(i);
      if (hid_name_idx < hid_product_names.size()) {
        d.name = hid_product_names[hid_name_idx++];
      } else {
        d.name = "XInput Controller " + std::to_string(i + 1);
      }
      d.axis_count = 6;
      d.button_count = 15;
      d.is_gamepad = true;
      d.axis_names = XInputAxisNames();
      d.controller_profile = DetectControllerProfile(d.name);
      out.push_back(d);
    }
  }

  RemoveDirectInputXInputShadows(out);

  PhysicalJoystickProfileRegistry::Clear();
  for (const auto& d : out) {
    PhysicalJoystickProfileRegistry::Set(d.id, d.controller_profile);
  }

  {
    std::lock_guard<std::mutex> lock(cache_mutex_);
    cached_discovered_devices_ = out;
    discovery_cached_ = true;
  }
  return out;
}

std::unordered_map<std::string, PhysicalJoystickHandler::DeviceState>
PhysicalJoystickHandler::PollStates() {
  std::unordered_map<std::string, DeviceState> states;

  for (DWORD i = 0; i < XUSER_MAX_COUNT; ++i) {
    XINPUT_STATE xs{};
    if (XInputGetState(i, &xs) != ERROR_SUCCESS) continue;
    const auto& g = xs.Gamepad;
    DeviceState st;
    st.axes = {
        g.sThumbLX / 32767.0,
        g.sThumbLY / 32767.0,
        g.sThumbRX / 32767.0,
        g.sThumbRY / 32767.0,
        g.bLeftTrigger / 255.0 * 2.0 - 1.0,
        g.bRightTrigger / 255.0 * 2.0 - 1.0,
    };
    st.buttons.resize(15, 0);
    const WORD b = g.wButtons;
    for (int bit = 0; bit < 15; ++bit) {
      st.buttons[bit] = (b & (1 << bit)) ? 1 : 0;
    }
    states["xinput:" + std::to_string(i)] = std::move(st);
  }

  const UINT joy_count = joyGetNumDevs();
  for (UINT j = 0; j < joy_count; ++j) {
    JOYCAPS caps{};
    if (joyGetDevCaps(j, &caps, sizeof(caps)) != JOYERR_NOERROR) continue;

    JOYINFOEX info{};
    info.dwSize = sizeof(info);
    info.dwFlags = JOY_RETURNALL;
    if (joyGetPosEx(j, &info) != JOYERR_NOERROR) continue;

    DeviceState st;
    AppendWinmmAxes(caps, info, st.axes);
    if (st.axes.empty()) {
      st.axes = {0.0, 0.0};
    }

    st.buttons.resize(caps.wNumButtons, 0);
    for (UINT btn = 0; btn < caps.wNumButtons; ++btn) {
      st.buttons[btn] = (info.dwButtons & (1u << btn)) ? 1 : 0;
    }
    states["winmm:" + std::to_string(j)] = std::move(st);
  }

  std::lock_guard<std::mutex> lock(di_mutex_);
  for (auto& entry : di_entries_) {
    if (entry.device == nullptr) continue;
    DIJOYSTATE2 js{};
    HRESULT hr = entry.device->GetDeviceState(sizeof(js), &js);
    if (hr == DIERR_INPUTLOST || hr == DIERR_NOTACQUIRED) {
      // 不再重新 Acquire。
      //
      // DirectInput 的 Acquire() 每次都会重新打开设备的
      //   HKCU\...\DirectInput\VID_xxxx&PID_xxxx\Calibration
      // 注册表键（3 个），而 Release/Unacquire 都不归还。设备一旦长期
      // 拿不到（被独占、已拔出、虚拟手柄异常），按 25Hz 或 2s 重试都是
      // 持续泄漏：实测限流到 2s 仍有 5 设备 × 3 键 ÷ 2s ≈ 8 个/秒。
      // 这里改为"拿不到就计数，连续失败即摘掉该设备"；插回时
      // WM_DEVICECHANGE → RequestRescan() 会重新枚举并 Acquire 一次。
      if (++entry.acquire_failures >= 5) {
        entry.device->Unacquire();
        entry.device->Release();
        entry.device = nullptr;
      }
      continue;
    }
    entry.acquire_failures = 0;
    DeviceState st;
    ExtractDirectInputAxes(&js, entry.meta.axis_count, st.axes);
    ExtractDirectInputButtons(&js, entry.meta.button_count, st.buttons);
    states[entry.meta.id] = std::move(st);
  }

  return states;
}

void PhysicalJoystickHandler::RequestRescan() {
  rescan_requested_.store(true);
}

void PhysicalJoystickHandler::PollLoop() {
  while (polling_.load()) {
    // 重建 DirectInput 设备只在"设备真的变化"时做，不再定时重建。
    //
    // IDirectInput8::CreateDevice 会打开设备的
    //   HKCU\...\DirectInput\VID_xxxx&PID_xxxx\Calibration\0
    // 注册表键，而 Release() 并不归还它（键由 DirectInput 对象内部缓存）。
    // 旧实现 `tick % 50`（每 2 秒）无条件 Refresh 一次，实测每 2 秒泄漏
    // 约 16 个 Key 句柄（5 个 HID 设备 × 3 个键）≈ 8 个/秒、2.8 万/小时，
    // 是"句柄持续上涨"的主因。
    //
    // 现在只由 WM_DEVICECHANGE → RequestRescan() 触发（见 flutter_window.cpp），
    // 插拔摇杆仍是即时的；未插拔时全程零枚举、零泄漏。
    if (rescan_requested_.exchange(false)) {
      std::vector<DeviceMeta> rediscover;
      RefreshDirectInputDevices(rediscover);
      std::lock_guard<std::mutex> lock(cache_mutex_);
      cached_discovered_devices_.clear();
      discovery_cached_ = false;
    }
    EmitState();
    std::this_thread::sleep_for(std::chrono::milliseconds(40));
  }
}

void PhysicalJoystickHandler::EmitState() {
  std::shared_ptr<flutter::EventSink<flutter::EncodableValue>> sink;
  {
    std::lock_guard<std::mutex> lock(sink_mutex_);
    sink = event_sink_;
  }
  if (!sink) return;

  const auto states = PollStates();
  flutter::EncodableMap devices;
  for (const auto& entry : states) {
    flutter::EncodableList axes;
    for (double v : entry.second.axes) {
      axes.push_back(flutter::EncodableValue(v));
    }
    flutter::EncodableList buttons;
    for (int b : entry.second.buttons) {
      buttons.push_back(flutter::EncodableValue(b));
    }
    flutter::EncodableMap item;
    item[flutter::EncodableValue("axes")] = flutter::EncodableValue(axes);
    item[flutter::EncodableValue("buttons")] = flutter::EncodableValue(buttons);
    devices[flutter::EncodableValue(entry.first)] = flutter::EncodableValue(item);
  }

  flutter::EncodableMap root;
  root[flutter::EncodableValue("devices")] = flutter::EncodableValue(devices);
  sink->Success(flutter::EncodableValue(root));
}
