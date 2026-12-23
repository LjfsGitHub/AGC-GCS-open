#include "physical_joystick_haptic_handler.h"
#include "physical_joystick_profile_registry.h"

#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <XInput.h>
#include <dinput.h>
#include <objbase.h>

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdlib>
#include <cstring>
#include <functional>
#include <thread>
#include <vector>

#pragma comment(lib, "xinput.lib")
#pragma comment(lib, "dinput8.lib")
#pragma comment(lib, "dxguid.lib")

namespace {

double Clamp01(double v) {
  return std::max(0.0, std::min(1.0, v));
}

WORD MotorSpeed(double v) {
  return static_cast<WORD>(Clamp01(v) * 65535.0);
}

bool ParseXInputIndex(const std::string& device_id, int& out_index) {
  const std::string prefix = "xinput:";
  if (device_id.rfind(prefix, 0) != 0) return false;
  out_index = std::atoi(device_id.c_str() + prefix.size());
  return out_index >= 0 && out_index < static_cast<int>(XUSER_MAX_COUNT);
}

bool ParseDirectInputGuid(const std::string& device_id, GUID& out_guid) {
  const std::string prefix = "dinput:";
  if (device_id.rfind(prefix, 0) != 0) return false;
  const std::string guid_str = device_id.substr(prefix.size());
  // Format: xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
  unsigned long data1 = 0;
  unsigned int data2 = 0, data3 = 0;
  unsigned int b0 = 0, b1 = 0, b2 = 0, b3 = 0, b4 = 0, b5 = 0, b6 = 0, b7 = 0;
  if (sscanf_s(guid_str.c_str(),
               "%08lx-%04x-%04x-%02x%02x-%02x%02x%02x%02x%02x%02x",
               &data1, &data2, &data3, &b0, &b1, &b2, &b3, &b4, &b5, &b6,
               &b7) != 11) {
    return false;
  }
  out_guid.Data1 = data1;
  out_guid.Data2 = static_cast<WORD>(data2);
  out_guid.Data3 = static_cast<WORD>(data3);
  out_guid.Data4[0] = static_cast<BYTE>(b0);
  out_guid.Data4[1] = static_cast<BYTE>(b1);
  out_guid.Data4[2] = static_cast<BYTE>(b2);
  out_guid.Data4[3] = static_cast<BYTE>(b3);
  out_guid.Data4[4] = static_cast<BYTE>(b4);
  out_guid.Data4[5] = static_cast<BYTE>(b5);
  out_guid.Data4[6] = static_cast<BYTE>(b6);
  out_guid.Data4[7] = static_cast<BYTE>(b7);
  return true;
}

std::string GetStringArg(const flutter::EncodableMap* map, const char* key) {
  if (map == nullptr) return {};
  const auto it = map->find(flutter::EncodableValue(key));
  if (it == map->end() || !std::holds_alternative<std::string>(it->second)) {
    return {};
  }
  return std::get<std::string>(it->second);
}

double GetDoubleArg(const flutter::EncodableMap* map,
                    const char* key,
                    double fallback = 0.0) {
  if (map == nullptr) return fallback;
  const auto it = map->find(flutter::EncodableValue(key));
  if (it == map->end()) return fallback;
  if (std::holds_alternative<double>(it->second)) {
    return std::get<double>(it->second);
  }
  if (std::holds_alternative<int>(it->second)) {
    return static_cast<double>(std::get<int>(it->second));
  }
  return fallback;
}

int GetIntArg(const flutter::EncodableMap* map,
              const char* key,
              int fallback = 0) {
  if (map == nullptr) return fallback;
  const auto it = map->find(flutter::EncodableValue(key));
  if (it == map->end()) return fallback;
  if (std::holds_alternative<int>(it->second)) {
    return std::get<int>(it->second);
  }
  if (std::holds_alternative<double>(it->second)) {
    return static_cast<int>(std::get<double>(it->second));
  }
  return fallback;
}

bool GetBoolArg(const flutter::EncodableMap* map,
                const char* key,
                bool fallback = false) {
  if (map == nullptr) return fallback;
  const auto it = map->find(flutter::EncodableValue(key));
  if (it == map->end()) return fallback;
  if (std::holds_alternative<bool>(it->second)) {
    return std::get<bool>(it->second);
  }
  return fallback;
}

std::string ToLowerAscii(std::string value) {
  for (char& c : value) {
    c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
  }
  return value;
}

std::string DetectControllerProfile(const std::string& name) {
  const std::string lower = ToLowerAscii(name);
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

std::string ReadDirectInputProductName(IDirectInputDevice8A* device) {
  if (device == nullptr) return {};
  DIPROPSTRING name_prop{};
  name_prop.diph.dwSize = sizeof(DIPROPSTRING);
  name_prop.diph.dwHeaderSize = sizeof(DIPROPHEADER);
  name_prop.diph.dwObj = 0;
  name_prop.diph.dwHow = DIPH_DEVICE;
  if (FAILED(device->GetProperty(DIPROP_PRODUCTNAME, &name_prop.diph))) {
    return {};
  }
  std::wstring ws(name_prop.wsz);
  if (ws.empty()) return {};
  const int len = WideCharToMultiByte(CP_UTF8, 0, ws.c_str(), -1, nullptr, 0,
                                      nullptr, nullptr);
  if (len <= 1) return {};
  std::string out(static_cast<size_t>(len - 1), '\0');
  WideCharToMultiByte(CP_UTF8, 0, ws.c_str(), -1, out.data(), len, nullptr,
                      nullptr);
  return out;
}

double ApplyIntensityFloor(double intensity, bool is_playstation) {
  if (is_playstation && intensity > 0.001 && intensity < 0.08) {
    return 0.08;
  }
  return intensity;
}

bool IsXInputBackend(const std::string& backend) {
  return backend == "xinput" || backend == "xinput_ps";
}

bool IsDirectInputRumbleBackend(const std::string& backend) {
  return backend == "dinput" || backend == "dinput_ps" ||
         backend == "dinput_merged";
}

bool UpdateAxisPeriodicEffect(IDirectInputDevice8A* device,
                              IDirectInputEffect*& slot,
                              DWORD axis_offset,
                              double intensity) {
  if (device == nullptr) return false;
  intensity = Clamp01(intensity);
  if (intensity <= 0.001) {
    if (slot != nullptr) {
      slot->Stop();
    }
    return true;
  }

  DIPERIODIC periodic{};
  periodic.dwMagnitude =
      static_cast<DWORD>(intensity * static_cast<double>(DI_FFNOMINALMAX));
  periodic.lOffset = 0;
  periodic.dwPhase = 0;
  periodic.dwPeriod =
      static_cast<DWORD>(10000 / std::max(1.0, intensity * 20.0));

  if (slot == nullptr) {
    DIEFFECT eff{};
    eff.dwSize = sizeof(eff);
    eff.dwFlags = DIEFF_CARTESIAN | DIEFF_OBJECTOFFSETS;
    eff.dwDuration = INFINITE;
    eff.dwSamplePeriod = 0;
    eff.dwGain = DI_FFNOMINALMAX;
    eff.dwTriggerButton = DIEB_NOTRIGGER;
    eff.cAxes = 1;
    DWORD axes[1] = {axis_offset};
    LONG direction[1] = {0};
    eff.rgdwAxes = axes;
    eff.rglDirection = direction;
    eff.cbTypeSpecificParams = sizeof(periodic);
    eff.lpvTypeSpecificParams = &periodic;
    if (FAILED(device->CreateEffect(GUID_Sine, &eff, &slot, nullptr))) {
      slot = nullptr;
      return false;
    }
  }

  DIEFFECT eff{};
  eff.dwSize = sizeof(eff);
  eff.dwFlags = DIEFF_CARTESIAN | DIEFF_OBJECTOFFSETS;
  eff.cbTypeSpecificParams = sizeof(periodic);
  eff.lpvTypeSpecificParams = &periodic;
  slot->SetParameters(&eff, DIEP_TYPESPECIFICPARAMS | DIEP_START);
  slot->Start(1, 0);
  return true;
}

}  // namespace

void PlayPattern(const std::string& pattern,
                 double left,
                 double right,
                 const std::function<void(double, double)>& apply) {
  if (pattern == "tripleHeavy") {
    for (int i = 0; i < 3; ++i) {
      apply(left, right);
      Sleep(100);
      apply(0, 0);
      Sleep(70);
    }
    return;
  }
  if (pattern == "doubleLight") {
    for (int i = 0; i < 2; ++i) {
      apply(left, right);
      Sleep(70);
      apply(0, 0);
      Sleep(50);
    }
    return;
  }
  if (pattern == "lightPulse") {
    apply(left, right);
    Sleep(60);
    apply(0, 0);
    return;
  }
  if (pattern == "heavyPulse") {
    apply(left, right);
    Sleep(180);
    apply(0, 0);
    return;
  }
  if (pattern == "mediumPulse") {
    apply(left, right);
    Sleep(120);
    apply(0, 0);
    return;
  }
  if (pattern == "periodicMedium") {
    apply(left, right);
    Sleep(150);
    apply(0, 0);
    return;
  }
  apply(left, right);
}

void PhysicalJoystickHapticHandler::Register(
    flutter::BinaryMessenger* messenger) {
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "com.agc.groundcontrol/physical_joystick_haptic",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) { HandleMethodCall(call, std::move(result)); });

  continuous_running_.store(true);
  continuous_thread_ = std::thread([this]() { ContinuousLoop(); });
}

void PhysicalJoystickHapticHandler::SetWindowHandle(void* hwnd) {
  hwnd_ = hwnd;
}

void PhysicalJoystickHapticHandler::Shutdown() {
  continuous_running_.store(false);
  if (continuous_thread_.joinable()) {
    continuous_thread_.join();
  }
  std::lock_guard<std::mutex> lock(devices_mutex_);
  for (auto& entry : devices_) {
    StopDeviceLocked(*entry.second);
    if (entry.second->device) {
      entry.second->device->Release();
    }
    entry.second->device = nullptr;
  }
  devices_.clear();
  if (direct_input_) {
    direct_input_->Release();
    direct_input_ = nullptr;
  }
}

void PhysicalJoystickHapticHandler::EnsureDirectInput() {
  if (direct_input_ != nullptr) return;
  DirectInput8Create(GetModuleHandle(nullptr), DIRECTINPUT_VERSION,
                     IID_IDirectInput8A,
                     reinterpret_cast<void**>(&direct_input_), nullptr);
}

PhysicalJoystickHapticHandler::FfbDevice*
PhysicalJoystickHapticHandler::EnsureDevice(const std::string& device_id) {
  {
    std::lock_guard<std::mutex> lock(devices_mutex_);
    const auto it = devices_.find(device_id);
    if (it != devices_.end()) {
      return it->second.get();
    }
  }

  auto dev = std::make_unique<FfbDevice>();
  dev->id = device_id;

  int xinput_index = -1;
  if (ParseXInputIndex(device_id, xinput_index)) {
    dev->backend = "xinput";
    dev->xinput_index = xinput_index;
    dev->controller_profile =
        PhysicalJoystickProfileRegistry::Get(device_id);
    dev->is_playstation =
        dev->controller_profile.rfind("playstation_", 0) == 0;
    std::lock_guard<std::mutex> lock(devices_mutex_);
    FfbDevice* raw = dev.get();
    devices_[device_id] = std::move(dev);
    return raw;
  }

  GUID guid{};
  if (ParseDirectInputGuid(device_id, guid)) {
    EnsureDirectInput();
    if (direct_input_ != nullptr) {
      IDirectInputDevice8A* device = nullptr;
      if (SUCCEEDED(direct_input_->CreateDevice(guid, &device, nullptr))) {
        if (SUCCEEDED(device->SetDataFormat(&c_dfDIJoystick2))) {
          const HWND hwnd =
              hwnd_ != nullptr ? static_cast<HWND>(hwnd_) : GetDesktopWindow();
          if (SUCCEEDED(device->SetCooperativeLevel(
                  hwnd, DISCL_EXCLUSIVE | DISCL_BACKGROUND))) {
            if (SUCCEEDED(device->Acquire())) {
              dev->backend = "dinput";
              dev->device = device;
              const std::string product_name =
                  ReadDirectInputProductName(device);
              dev->controller_profile = DetectControllerProfile(product_name);
              dev->is_playstation =
                  dev->controller_profile.rfind("playstation_", 0) == 0;
            } else {
              device->Release();
            }
          } else {
            device->Release();
          }
        } else {
          device->Release();
        }
      }
    }
  }

  if (dev->backend.empty()) {
    dev->backend = "none";
  }

  std::lock_guard<std::mutex> lock(devices_mutex_);
  FfbDevice* raw = dev.get();
  devices_[device_id] = std::move(dev);
  return raw;
}

void PhysicalJoystickHapticHandler::StopDeviceLocked(FfbDevice& dev) {
  dev.continuous.active = false;
  dev.continuous.left = 0;
  dev.continuous.right = 0;
  if (IsXInputBackend(dev.backend) && dev.xinput_index >= 0) {
    ApplyXInputRumble(dev.xinput_index, 0, 0);
  }
  if (dev.device != nullptr) {
    if (dev.periodic_effect != nullptr) {
      dev.periodic_effect->Stop();
    }
    if (dev.periodic_effect_left != nullptr) {
      dev.periodic_effect_left->Stop();
    }
    if (dev.periodic_effect_right != nullptr) {
      dev.periodic_effect_right->Stop();
    }
    if (dev.spring_effect != nullptr) {
      dev.spring_effect->Stop();
    }
  }
}

void PhysicalJoystickHapticHandler::ApplyXInputRumble(int index,
                                                      double left,
                                                      double right) {
  const auto floor_apply = [](double v) {
    if (v > 0.001 && v < 0.06) return 0.06;
    return v;
  };
  XINPUT_VIBRATION vibe{};
  vibe.wLeftMotorSpeed = MotorSpeed(floor_apply(left));
  vibe.wRightMotorSpeed = MotorSpeed(floor_apply(right));
  XInputSetState(static_cast<DWORD>(index), &vibe);
}

void PhysicalJoystickHapticHandler::ApplyDirectInputPeriodic(FfbDevice& dev,
                                                             double left,
                                                             double right) {
  if (dev.device == nullptr) return;
  left = ApplyIntensityFloor(Clamp01(left), dev.is_playstation);
  right = ApplyIntensityFloor(Clamp01(right), dev.is_playstation);

  if (dev.is_playstation) {
    const bool left_ok = UpdateAxisPeriodicEffect(
        dev.device, dev.periodic_effect_left, DIJOFS_X, left);
    const bool right_ok = UpdateAxisPeriodicEffect(
        dev.device, dev.periodic_effect_right, DIJOFS_Y, right);
    if (left_ok && right_ok &&
        (left > 0.001 || right > 0.001)) {
      dev.dual_rumble = true;
      dev.backend = "dinput_ps";
      if (dev.periodic_effect != nullptr) {
        dev.periodic_effect->Stop();
      }
      return;
    }
    dev.dual_rumble = false;
  }

  const double intensity = Clamp01((left + right) * 0.5);
  if (intensity <= 0.001) {
    if (dev.periodic_effect != nullptr) {
      dev.periodic_effect->Stop();
    }
    if (dev.periodic_effect_left != nullptr) {
      dev.periodic_effect_left->Stop();
    }
    if (dev.periodic_effect_right != nullptr) {
      dev.periodic_effect_right->Stop();
    }
    return;
  }

  dev.backend = dev.is_playstation ? "dinput_merged" : "dinput";

  if (dev.periodic_effect == nullptr) {
    DIEFFECT eff{};
    eff.dwSize = sizeof(eff);
    eff.dwFlags = DIEFF_CARTESIAN | DIEFF_OBJECTOFFSETS;
    eff.dwDuration = INFINITE;
    eff.dwSamplePeriod = 0;
    eff.dwGain = DI_FFNOMINALMAX;
    eff.dwTriggerButton = DIEB_NOTRIGGER;
    eff.cAxes = 2;
    DWORD axes[2] = {DIJOFS_X, DIJOFS_Y};
    LONG direction[2] = {0, 0};
    eff.rgdwAxes = axes;
    eff.rglDirection = direction;

    DIPERIODIC periodic{};
    periodic.dwMagnitude =
        static_cast<DWORD>(intensity * static_cast<double>(DI_FFNOMINALMAX));
    periodic.lOffset = 0;
    periodic.dwPhase = 0;
    periodic.dwPeriod =
        static_cast<DWORD>(10000 / std::max(1.0, intensity * 20.0));

    eff.cbTypeSpecificParams = sizeof(periodic);
    eff.lpvTypeSpecificParams = &periodic;

    if (FAILED(dev.device->CreateEffect(GUID_Sine, &eff, &dev.periodic_effect,
                                        nullptr))) {
      dev.periodic_effect = nullptr;
      return;
    }
  }

  DIPERIODIC periodic{};
  periodic.dwMagnitude =
      static_cast<DWORD>(intensity * static_cast<double>(DI_FFNOMINALMAX));
  periodic.lOffset = 0;
  periodic.dwPhase = 0;
  periodic.dwPeriod =
      static_cast<DWORD>(10000 / std::max(1.0, intensity * 20.0));
  DIEFFECT eff{};
  eff.dwSize = sizeof(eff);
  eff.dwFlags = DIEFF_CARTESIAN | DIEFF_OBJECTOFFSETS;
  eff.cbTypeSpecificParams = sizeof(periodic);
  eff.lpvTypeSpecificParams = &periodic;
  dev.periodic_effect->SetParameters(&eff,
                                     DIEP_TYPESPECIFICPARAMS | DIEP_START);
  dev.periodic_effect->Start(1, 0);
}

void PhysicalJoystickHapticHandler::ApplyDirectInputSpring(
    FfbDevice& dev,
    double magnitude,
    double dir_x,
    double dir_y) {
  if (dev.device == nullptr) return;
  const LONG fx = static_cast<LONG>(dir_x * DI_FFNOMINALMAX);
  const LONG fy = static_cast<LONG>(dir_y * DI_FFNOMINALMAX);

  if (dev.spring_effect == nullptr) {
    DIEFFECT eff{};
    eff.dwSize = sizeof(eff);
    eff.dwFlags = DIEFF_CARTESIAN | DIEFF_OBJECTOFFSETS;
    eff.dwDuration = INFINITE;
    eff.dwSamplePeriod = 0;
    eff.dwGain = static_cast<DWORD>(Clamp01(magnitude / 10000.0) * DI_FFNOMINALMAX);
    eff.dwTriggerButton = DIEB_NOTRIGGER;
    eff.cAxes = 2;
    DWORD axes[2] = {DIJOFS_X, DIJOFS_Y};
    LONG dir[2] = {0, 0};
    eff.rgdwAxes = axes;
    eff.rglDirection = dir;

    DICONDITION spring{};
    spring.lOffset = 0;
    spring.lPositiveCoefficient = static_cast<LONG>(magnitude);
    spring.lNegativeCoefficient = static_cast<LONG>(magnitude);
    spring.dwPositiveSaturation = DI_FFNOMINALMAX;
    spring.dwNegativeSaturation = DI_FFNOMINALMAX;
    spring.lDeadBand = 0;

    eff.cbTypeSpecificParams = sizeof(spring);
    eff.lpvTypeSpecificParams = &spring;

    if (FAILED(dev.device->CreateEffect(GUID_Spring, &eff, &dev.spring_effect,
                                        nullptr))) {
      dev.spring_effect = nullptr;
      return;
    }
  }

  DICONDITION spring{};
  spring.lOffset = 0;
  spring.lPositiveCoefficient = static_cast<LONG>(magnitude);
  spring.lNegativeCoefficient = static_cast<LONG>(magnitude);
  spring.dwPositiveSaturation = DI_FFNOMINALMAX;
  spring.dwNegativeSaturation = DI_FFNOMINALMAX;
  spring.lDeadBand = 0;

  DIEFFECT eff{};
  eff.dwSize = sizeof(eff);
  eff.dwFlags = DIEFF_CARTESIAN | DIEFF_OBJECTOFFSETS;
  eff.cAxes = 2;
  DWORD axes[2] = {DIJOFS_X, DIJOFS_Y};
  LONG dir[2] = {fx, fy};
  eff.rgdwAxes = axes;
  eff.rglDirection = dir;
  eff.cbTypeSpecificParams = sizeof(spring);
  eff.lpvTypeSpecificParams = &spring;
  dev.spring_effect->SetParameters(&eff, DIEP_TYPESPECIFICPARAMS | DIEP_DIRECTION |
                                             DIEP_START);
  dev.spring_effect->Start(1, 0);
}

flutter::EncodableMap PhysicalJoystickHapticHandler::CapabilitiesFor(
    const std::string& device_id) {
  flutter::EncodableMap map;
  int xinput_index = -1;
  if (ParseXInputIndex(device_id, xinput_index)) {
    const std::string profile =
        PhysicalJoystickProfileRegistry::Get(device_id);
    const bool is_ps = profile.rfind("playstation_", 0) == 0;
    map[flutter::EncodableValue("supportsRumble")] =
        flutter::EncodableValue(true);
    map[flutter::EncodableValue("supportsForceFeedback")] =
        flutter::EncodableValue(false);
    map[flutter::EncodableValue("motorCount")] = flutter::EncodableValue(2);
    map[flutter::EncodableValue("backend")] = flutter::EncodableValue(
        is_ps ? "xinput_ps" : "xinput");
    map[flutter::EncodableValue("controllerProfile")] =
        flutter::EncodableValue(profile);
    return map;
  }
  GUID guid{};
  if (ParseDirectInputGuid(device_id, guid)) {
    FfbDevice* dev = EnsureDevice(device_id);
    const bool is_ps = dev != nullptr && dev->is_playstation;
    map[flutter::EncodableValue("supportsRumble")] =
        flutter::EncodableValue(true);
    map[flutter::EncodableValue("supportsForceFeedback")] =
        flutter::EncodableValue(true);
    map[flutter::EncodableValue("motorCount")] =
        flutter::EncodableValue(is_ps ? 2 : 1);
    map[flutter::EncodableValue("backend")] = flutter::EncodableValue(
        is_ps ? (dev != nullptr && dev->dual_rumble ? "dinput_ps"
                                                     : "dinput_merged")
              : "dinput");
    map[flutter::EncodableValue("controllerProfile")] = flutter::EncodableValue(
        dev != nullptr ? dev->controller_profile : "generic");
    return map;
  }
  map[flutter::EncodableValue("supportsRumble")] =
      flutter::EncodableValue(false);
  map[flutter::EncodableValue("supportsForceFeedback")] =
      flutter::EncodableValue(false);
  map[flutter::EncodableValue("motorCount")] = flutter::EncodableValue(0);
  map[flutter::EncodableValue("backend")] = flutter::EncodableValue("none");
  return map;
}

void PhysicalJoystickHapticHandler::ContinuousLoop() {
  while (continuous_running_.load()) {
    std::vector<FfbDevice*> active;
    {
      std::lock_guard<std::mutex> lock(devices_mutex_);
      for (auto& entry : devices_) {
        if (entry.second->continuous.active) {
          active.push_back(entry.second.get());
        }
      }
    }
    for (FfbDevice* dev : active) {
      const double left = dev->continuous.left;
      const double right = dev->continuous.right;
      if (IsXInputBackend(dev->backend) && dev->xinput_index >= 0) {
        ApplyXInputRumble(dev->xinput_index, left, right);
      } else if (IsDirectInputRumbleBackend(dev->backend)) {
        ApplyDirectInputPeriodic(*dev, left, right);
      }
    }
    std::this_thread::sleep_for(std::chrono::milliseconds(25));
  }
}

void PhysicalJoystickHapticHandler::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const auto* args =
      std::get_if<flutter::EncodableMap>(call.arguments());

  if (call.method_name() == "isSupported") {
    result->Success(flutter::EncodableValue(true));
    return;
  }

  if (call.method_name() == "queryCapabilities") {
    const std::string device_id = GetStringArg(args, "deviceId");
    result->Success(
        flutter::EncodableValue(CapabilitiesFor(device_id)));
    return;
  }

  if (call.method_name() == "playRumble") {
    const std::string device_id = GetStringArg(args, "deviceId");
    const double left = GetDoubleArg(args, "left");
    const double right = GetDoubleArg(args, "right");
    const int duration_ms = GetIntArg(args, "durationMs", 200);
    const std::string pattern = GetStringArg(args, "pattern");
    FfbDevice* dev = EnsureDevice(device_id);
    if (dev == nullptr) {
      result->Success();
      return;
    }

    const auto apply = [dev, this](double l, double r) {
      if (IsXInputBackend(dev->backend) && dev->xinput_index >= 0) {
        ApplyXInputRumble(dev->xinput_index, l, r);
      } else if (IsDirectInputRumbleBackend(dev->backend)) {
        ApplyDirectInputPeriodic(*dev, l, r);
      }
    };

    std::thread([apply, pattern, left, right, duration_ms]() {
      PlayPattern(pattern, left, right, apply);
      if (duration_ms > 0) {
        Sleep(static_cast<DWORD>(duration_ms));
      }
      apply(0, 0);
    }).detach();

    result->Success();
    return;
  }

  if (call.method_name() == "setContinuousRumble") {
    const std::string device_id = GetStringArg(args, "deviceId");
    const double left = GetDoubleArg(args, "left");
    const double right = GetDoubleArg(args, "right");
    const bool tri_axis = GetBoolArg(args, "triAxis", false);
    const double axis_x = GetDoubleArg(args, "axisX", -1.0);
    const double axis_y = GetDoubleArg(args, "axisY", -1.0);
    const double axis_z = GetDoubleArg(args, "axisZ", -1.0);
    FfbDevice* dev = EnsureDevice(device_id);
    if (dev != nullptr) {
      if (tri_axis && axis_x >= 0.0 && axis_y >= 0.0 && axis_z >= 0.0) {
        dev->continuous.left =
            Clamp01(axis_x + axis_z * 0.35);
        dev->continuous.right =
            Clamp01(axis_y + axis_z * 0.35);
      } else {
        dev->continuous.left = left;
        dev->continuous.right = right;
      }
      dev->continuous.active =
          (dev->continuous.left > 0.001 || dev->continuous.right > 0.001);
      if (!dev->continuous.active) {
        std::lock_guard<std::mutex> lock(devices_mutex_);
        StopDeviceLocked(*dev);
      }
    }
    result->Success();
    return;
  }

  if (call.method_name() == "setForceEffect") {
    const std::string device_id = GetStringArg(args, "deviceId");
    const std::string type = GetStringArg(args, "type");
    const double magnitude = GetDoubleArg(args, "magnitude");
    const double dir_x = GetDoubleArg(args, "directionX");
    const double dir_y = GetDoubleArg(args, "directionY");
    FfbDevice* dev = EnsureDevice(device_id);
    if (dev != nullptr && IsDirectInputRumbleBackend(dev->backend)) {
      if (type == "spring") {
        ApplyDirectInputSpring(*dev, magnitude, dir_x, dir_y);
      } else if (type == "periodic") {
        ApplyDirectInputPeriodic(*dev, magnitude, magnitude);
      }
    }
    result->Success();
    return;
  }

  if (call.method_name() == "stopAll") {
    const std::string device_id = GetStringArg(args, "deviceId");
    std::lock_guard<std::mutex> lock(devices_mutex_);
    const auto it = devices_.find(device_id);
    if (it != devices_.end()) {
      StopDeviceLocked(*it->second);
    }
    result->Success();
    return;
  }

  if (call.method_name() == "stopAllDevices") {
    std::lock_guard<std::mutex> lock(devices_mutex_);
    for (auto& entry : devices_) {
      StopDeviceLocked(*entry.second);
    }
    result->Success();
    return;
  }

  result->NotImplemented();
}
