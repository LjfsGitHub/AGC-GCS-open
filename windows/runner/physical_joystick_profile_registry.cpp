#include "physical_joystick_profile_registry.h"

std::mutex PhysicalJoystickProfileRegistry::mutex_;
std::unordered_map<std::string, std::string>
    PhysicalJoystickProfileRegistry::profiles_;

void PhysicalJoystickProfileRegistry::Set(const std::string& device_id,
                                          const std::string& controller_profile) {
  std::lock_guard<std::mutex> lock(mutex_);
  profiles_[device_id] = controller_profile;
}

std::string PhysicalJoystickProfileRegistry::Get(
    const std::string& device_id) {
  std::lock_guard<std::mutex> lock(mutex_);
  const auto it = profiles_.find(device_id);
  if (it == profiles_.end()) return "generic";
  return it->second;
}

void PhysicalJoystickProfileRegistry::Clear() {
  std::lock_guard<std::mutex> lock(mutex_);
  profiles_.clear();
}
