#ifndef RUNNER_PHYSICAL_JOYSTICK_HAPTIC_HANDLER_H_
#define RUNNER_PHYSICAL_JOYSTICK_HAPTIC_HANDLER_H_

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <atomic>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <unordered_map>

struct IDirectInput8A;
struct IDirectInputDevice8A;
struct IDirectInputEffect;

/// Windows 物理手柄力反馈/震动输出（XInput rumble + DirectInput FFB）。
class PhysicalJoystickHapticHandler {
 public:
  void Register(flutter::BinaryMessenger* messenger);
  void SetWindowHandle(void* hwnd);
  void Shutdown();

 private:
  struct ContinuousState {
    double left = 0;
    double right = 0;
    bool active = false;
  };

  struct FfbDevice {
    std::string id;
    std::string backend;
    std::string controller_profile = "generic";
    bool is_playstation = false;
    int xinput_index = -1;
    IDirectInputDevice8A* device = nullptr;
    IDirectInputEffect* periodic_effect = nullptr;
    IDirectInputEffect* periodic_effect_left = nullptr;
    IDirectInputEffect* periodic_effect_right = nullptr;
    IDirectInputEffect* spring_effect = nullptr;
    bool dual_rumble = false;
    ContinuousState continuous;
  };

  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  FfbDevice* EnsureDevice(const std::string& device_id);
  void StopDeviceLocked(FfbDevice& dev);
  void ApplyXInputRumble(int index, double left, double right);
  void ApplyDirectInputPeriodic(FfbDevice& dev, double left, double right);
  void ApplyDirectInputSpring(FfbDevice& dev,
                              double magnitude,
                              double dir_x,
                              double dir_y);

  flutter::EncodableMap CapabilitiesFor(const std::string& device_id);

  void ContinuousLoop();
  void EnsureDirectInput();

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  void* hwnd_ = nullptr;
  IDirectInput8A* direct_input_ = nullptr;

  std::mutex devices_mutex_;
  std::unordered_map<std::string, std::unique_ptr<FfbDevice>> devices_;

  std::mutex continuous_mutex_;
  std::atomic<bool> continuous_running_{false};
  std::thread continuous_thread_;
};

#endif  // RUNNER_PHYSICAL_JOYSTICK_HAPTIC_HANDLER_H_
