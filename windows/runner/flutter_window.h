#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/event_channel.h>
#include <flutter/event_stream_handler_functions.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <cstdint>
#include <memory>
#include <mutex>
#include <string>
#include <vector>

// 先包含 bluetooth_handler.h（包含 WinRT 头文件）
// 这样可以避免 IUnknown 冲突
#include "bluetooth_handler.h"
// 注意：classic_bluetooth_handler.h 需要在 win32_window.h 之前包含
// 因为它需要在 windows.h 之前包含 winsock2.h
#ifdef AGC_CLASSIC_BT_ENABLED
#include "classic_bluetooth_handler.h"
#endif
// win32_window.h 包含 windows.h，但 classic_bluetooth_handler.h 已经处理了 winsock2 的包含顺序
#include "win32_window.h"
#include "dfu_handler.h"
#include "openipc_handler.h"
#include "rtsp_gstreamer_handler.h"
#include "physical_joystick_handler.h"
#include "physical_joystick_haptic_handler.h"
#include "tts_player_handler.h"
#include "tts_sapi_handler.h"
#include "virtual_serial_bridge_handler.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // DFU Handler
  std::unique_ptr<DfuHandler> dfuHandler_;

  // Bluetooth Handler
  std::unique_ptr<BluetoothHandler> bluetoothHandler_;

#ifdef AGC_CLASSIC_BT_ENABLED
  // Classic Bluetooth Handler (SPP)
  std::unique_ptr<ClassicBluetoothHandler> classicBluetoothHandler_;
#endif

  // Method channels
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> dfuChannel_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> bluetoothChannel_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> classicBtChannel_;

  // Flutter 同步的关闭确认文案（WM_CLOSE MessageBox）
  std::wstring exit_confirm_title_{L"Exit Confirmation"};
  std::wstring exit_confirm_message_{
      L"Are you sure you want to exit the application?"};
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      windows_host_channel_;

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      rtsp_gstreamer_channel_;
  std::unique_ptr<RtspGstreamerHandler> rtsp_gstreamer_handler_;

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      rtsp_gstreamer_thermal_channel_;
  std::unique_ptr<RtspGstreamerHandler> rtsp_gstreamer_thermal_handler_;

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      uvc_input_channel_;

  std::unique_ptr<PhysicalJoystickHandler> physical_joystick_handler_;
  std::unique_ptr<PhysicalJoystickHapticHandler> physical_joystick_haptic_handler_;
  std::unique_ptr<VirtualSerialBridgeHandler> virtual_serial_bridge_handler_;

  std::unique_ptr<OpenIpcHandler> openipc_handler_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> openipc_channel_;

  /// Windows 桌面 SAPI 播报（flutter_tts 依赖的 OneCore 语音包缺失时兜底）。
  std::unique_ptr<TtsSapiHandler> tts_sapi_handler_;

  /// 离线语音包的 WAV 播放（MCI）。
  std::unique_ptr<TtsPlayerHandler> tts_player_handler_;

  /// Win32 窗口所在线程（OnCreate）。MethodChannel 回调可能跑在其它线程，WinRT 扫描必须在 STA/UI 线程创建。
  DWORD ui_thread_id_{0};

  // ---- 串口热插拔（WM_DEVICECHANGE → Dart） ----
  // 背景：Dart 侧 UsbAutoConnectService 每秒轮询一次串口列表，每次都要
  // Isolate.run + SetupAPI 全量枚举，是弱机上线程抖动与句柄增长的来源。
  // 这里用系统设备变更通知替代轮询：插入/拔出立即推事件，Dart 侧只在
  // 事件到来时枚举一次。
  std::unique_ptr<flutter::EventChannel<flutter::EncodableValue>>
      device_events_channel_;
  std::unique_ptr<flutter::EventSink<flutter::EncodableValue>>
      device_events_sink_;
  HDEVNOTIFY device_notify_handle_{nullptr};
  /// HID（摇杆/手柄）设备接口通知，用于触发 DirectInput 重扫。
  HDEVNOTIFY device_notify_hid_{nullptr};
  std::mutex device_events_mutex_;

  void RegisterDeviceChangeNotifications();
  void UnregisterDeviceChangeNotifications();
  void EmitPortsChanged();

  // Windows BLE RX 批处理（与经典蓝牙同思路，避免每包 int 列表打爆 UI）
  void QueueBleRx(HWND hwnd,
                  flutter::BinaryMessenger* messenger,
                  const std::vector<uint8_t>& data);
  void ClearBleRx();
  std::mutex ble_rx_mutex_;
  std::vector<uint8_t> ble_rx_pending_;
  bool ble_rx_posted_ = false;

  // Register method channels
  void RegisterMethodChannels();

  // Handle DFU method calls
  void HandleDfuMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  // Handle Bluetooth method calls
  void HandleBluetoothMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void HandleWindowsHostMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void HandleRtspGstreamerMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void HandleRtspGstreamerThermalMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void HandleUvcInputMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void HandleOpenIpcMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

#ifdef AGC_CLASSIC_BT_ENABLED
  // Handle Classic Bluetooth method calls
  void HandleClassicBluetoothMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  // 读线程只入队并最多投递一条窗口消息，UI 线程再整包交给 Dart。
  void QueueClassicBtRx(HWND hwnd,
                        flutter::BinaryMessenger* messenger,
                        const std::vector<uint8_t>& data);
  void ClearClassicBtRx();

  std::mutex classic_bt_rx_mutex_;
  std::vector<uint8_t> classic_bt_rx_pending_;
  bool classic_bt_rx_posted_ = false;
#endif
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
