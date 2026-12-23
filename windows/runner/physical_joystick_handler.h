#ifndef RUNNER_PHYSICAL_JOYSTICK_HANDLER_H_
#define RUNNER_PHYSICAL_JOYSTICK_HANDLER_H_

#include <flutter/event_channel.h>
#include <flutter/event_sink.h>
#include <flutter/event_stream_handler_functions.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <atomic>
#include <chrono>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <unordered_map>
#include <vector>

struct IDirectInput8A;
struct IDirectInputDevice8A;
struct DIDEVICEINSTANCEA;

/// Windows 物理手柄：XInput + winmm + DirectInput 8。
class PhysicalJoystickHandler {
 public:
  void Register(flutter::BinaryMessenger* messenger);
  void SetWindowHandle(void* hwnd);
  void Shutdown();

  /// 请求下一次轮询时重建 DirectInput 设备（由 WM_DEVICECHANGE 调用）。
  /// 放在 public：FlutterWindow 在窗口过程里调用。
  void RequestRescan();

 private:
  struct DeviceMeta {
    std::string id;
    std::string name;
    int axis_count = 0;
    int button_count = 0;
    bool is_gamepad = false;
    std::vector<std::string> axis_names;
    std::string controller_profile = "generic";
  };

  struct DeviceState {
    std::vector<double> axes;
    std::vector<int> buttons;
  };

  struct DirectInputDeviceEntry {
    DeviceMeta meta;
    IDirectInputDevice8A* device = nullptr;
    /// 连续 GetDeviceState 失败次数；达到阈值即释放该设备，等下一次重扫再建。
    /// 不在轮询里重新 Acquire —— Acquire 每次都会重开设备的 Calibration
    /// 注册表键且不归还，是句柄持续增长的根源。
    int acquire_failures = 0;
  };

  struct DirectInputEnumContext {
    PhysicalJoystickHandler* handler = nullptr;
    std::vector<DeviceMeta> existing;
    void* hwnd = nullptr;
    IDirectInput8A* direct_input = nullptr;
  };

  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  std::vector<DeviceMeta> DiscoverDevices();
  std::unordered_map<std::string, DeviceState> PollStates();

  void PollLoop();
  void EmitState();

  void EnsureDirectInput();
  void RefreshDirectInputDevices(std::vector<DeviceMeta>& existing);
  void ReleaseDirectInput();
  void AddDirectInputDeviceLocked(IDirectInputDevice8A* device, const DeviceMeta& meta);
  friend class PhysicalJoystickDirectInputHelper;
  static bool IsDuplicateDeviceName(const std::string& name,
                                    const std::vector<DeviceMeta>& existing);
  static std::string DisambiguateDeviceName(
      const std::string& name,
      const std::vector<DeviceMeta>& existing);
  static void RemoveDirectInputXInputShadows(std::vector<DeviceMeta>& devices);
  static bool GuidAlreadyListed(const void* guid,
                                const std::vector<DeviceMeta>& existing);
  static std::string GuidToString(const void* guid);
  static void ExtractDirectInputAxes(const void* joy_state,
                                     int axis_count,
                                     std::vector<double>& axes);
  static void ExtractDirectInputButtons(const void* joy_state,
                                        int button_count,
                                        std::vector<int>& buttons);

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  std::unique_ptr<flutter::EventChannel<flutter::EncodableValue>> event_channel_;
  std::shared_ptr<flutter::EventSink<flutter::EncodableValue>> event_sink_;

  std::atomic<bool> polling_{false};

  /// 外部（WM_DEVICECHANGE）请求重建设备列表。
  std::atomic<bool> rescan_requested_{false};
  std::thread poll_thread_;
  std::mutex sink_mutex_;

  void* window_handle_ = nullptr;
  IDirectInput8A* direct_input_ = nullptr;
  std::vector<DirectInputDeviceEntry> di_entries_;
  std::mutex di_mutex_;
  bool di_com_initialized_ = false;
  std::vector<DeviceMeta> cached_discovered_devices_;
  /// 是否已经真正枚举过（不能用列表是否为空判断：没有游戏控制器时列表本来就空，
  /// 那样每次调用都会重新 EnumDevices，而 EnumDevices 会打开所有 HID 设备的
  /// DirectInput 注册表键且不归还）。
  bool discovery_cached_ = false;
  std::mutex cache_mutex_;
};

#endif  // RUNNER_PHYSICAL_JOYSTICK_HANDLER_H_
