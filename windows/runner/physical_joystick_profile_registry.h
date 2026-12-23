#ifndef RUNNER_PHYSICAL_JOYSTICK_PROFILE_REGISTRY_H_
#define RUNNER_PHYSICAL_JOYSTICK_PROFILE_REGISTRY_H_

#include <mutex>
#include <string>
#include <unordered_map>

/// 共享设备 controllerProfile（joystick discover → haptic query）。
class PhysicalJoystickProfileRegistry {
 public:
  static void Set(const std::string& device_id,
                  const std::string& controller_profile);
  static std::string Get(const std::string& device_id);
  static void Clear();

 private:
  static std::mutex mutex_;
  static std::unordered_map<std::string, std::string> profiles_;
};

#endif  // RUNNER_PHYSICAL_JOYSTICK_PROFILE_REGISTRY_H_
