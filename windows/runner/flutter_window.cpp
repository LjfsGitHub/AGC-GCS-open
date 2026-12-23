// 先包含 flutter_window.h（它包含 bluetooth_handler.h，其中包含 WinRT 头文件）
#include "flutter_window.h"

#include <optional>
#include <thread>
#include <iostream>
#include <atomic>
#include <mutex>
#include <set>

// 现在可以安全地包含 windows.h，因为 WinRT 头文件已经通过 flutter_window.h 包含
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
// 确保 _WINSOCKAPI_ 已定义，防止 windows.h 包含 winsock.h
// 注意：classic_bluetooth_handler.h 已经在 flutter_window.h 中包含，它需要 winsock2.h
#ifndef _WINSOCKAPI_
#define _WINSOCKAPI_
#endif
#include <windows.h>
#include <dbt.h>

#include "flutter/generated_plugin_registrant.h"
#include <flutter_windows.h>

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  
  // Initialize DFU handler and Bluetooth handler, register method channels
  dfuHandler_ = std::make_unique<DfuHandler>();
  bluetoothHandler_ = std::make_unique<BluetoothHandler>();
#ifdef AGC_CLASSIC_BT_ENABLED
  classicBluetoothHandler_ = std::make_unique<ClassicBluetoothHandler>();
#endif

  // 设置主线程窗口句柄和线程ID（用于事件回调的线程封送）
  HWND hwnd = GetHandle();
  DWORD mainThreadId = GetCurrentThreadId();
  ui_thread_id_ = mainThreadId;
  if (hwnd) {
    bluetoothHandler_->SetMainThreadWindow(hwnd, static_cast<uint32_t>(mainThreadId));
#ifdef AGC_CLASSIC_BT_ENABLED
    classicBluetoothHandler_->SetMainThreadWindow(hwnd);
#endif
  }
  
  RegisterMethodChannels();
  RegisterDeviceChangeNotifications();
  
  // 记录主线程ID（用于调试）
  std::wcout << L"[FlutterWindow] Main thread ID: " << mainThreadId << std::endl;
  
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  UnregisterDeviceChangeNotifications();
  {
    std::lock_guard<std::mutex> lock(device_events_mutex_);
    device_events_sink_.reset();
  }
  device_events_channel_.reset();
  // 先断开 MethodChannel，避免销毁引擎后 Dart 仍回调原生。
  bluetoothChannel_.reset();
#ifdef AGC_CLASSIC_BT_ENABLED
  classicBtChannel_.reset();
#endif
  dfuChannel_.reset();
  windows_host_channel_.reset();
  rtsp_gstreamer_channel_.reset();
  rtsp_gstreamer_thermal_channel_.reset();
  uvc_input_channel_.reset();
  openipc_channel_.reset();

  // 停止 GStreamer/OpenIPC 管线（尽量快速释放视频/USB 资源）。
  if (rtsp_gstreamer_handler_) {
    rtsp_gstreamer_handler_->Shutdown();
  }
  if (rtsp_gstreamer_thermal_handler_) {
    rtsp_gstreamer_thermal_handler_->Shutdown();
  }
  rtsp_gstreamer_handler_.reset();
  rtsp_gstreamer_thermal_handler_.reset();
  openipc_handler_.reset();

  if (physical_joystick_handler_) {
    physical_joystick_handler_->Shutdown();
    physical_joystick_handler_.reset();
  }
  if (physical_joystick_haptic_handler_) {
    physical_joystick_haptic_handler_->Shutdown();
    physical_joystick_haptic_handler_.reset();
  }
  if (virtual_serial_bridge_handler_) {
    virtual_serial_bridge_handler_->Shutdown();
    virtual_serial_bridge_handler_.reset();
  }

  // SAPI 播报线程要先退出（voice 的 Speak 是异步的，直接销毁引擎会留悬挂 COM 对象）。
  if (tts_sapi_handler_) {
    tts_sapi_handler_->Shutdown();
    tts_sapi_handler_.reset();
  }
  if (tts_player_handler_) {
    tts_player_handler_->Shutdown();
    tts_player_handler_.reset();
  }

  // 不在此析构 BLE/DFU/经典蓝牙：其析构可能阻塞在 WinRT/libusb 线程 join。
  // main() 在消息循环结束后调用 ExitProcess(0) 强制结束进程并释放单实例 Mutex。
#ifdef AGC_CLASSIC_BT_ENABLED
  classicBluetoothHandler_.release();
#endif
  bluetoothHandler_.release();
  dfuHandler_.release();

  if (flutter_controller_) {
    flutter_controller_.reset();
  }

  Win32Window::OnDestroy();
}

// 串口设备接口类 GUID {86E0D1E0-8089-11D0-9CE4-08003E301F73}
// 本地定义，避免为 devguid.h 引入 initguid.h（该头文件已被其它 TU 使用）。
static const GUID kAgcGuidDevInterfaceComPort = {
    0x86E0D1E0, 0x8089, 0x11D0,
    {0x9C, 0xE4, 0x08, 0x00, 0x3E, 0x30, 0x1F, 0x73}};

// HID 设备接口类 GUID {4D1E55B2-F16F-11CF-88CB-001111000030}
static const GUID kAgcGuidDevInterfaceHid = {
    0x4D1E55B2, 0xF16F, 0x11CF,
    {0x88, 0xCB, 0x00, 0x11, 0x11, 0x00, 0x00, 0x30}};

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  if (rtsp_gstreamer_handler_ &&
      rtsp_gstreamer_handler_->DispatchMainThreadMessage(message, wparam)) {
    return 0;
  }
  if (rtsp_gstreamer_thermal_handler_ &&
      rtsp_gstreamer_thermal_handler_->DispatchMainThreadMessage(message,
                                                                 wparam)) {
    return 0;
  }
  if (virtual_serial_bridge_handler_ &&
      virtual_serial_bridge_handler_->DispatchMainThreadMessage(message,
                                                                wparam)) {
    return 0;
  }
  if (tts_sapi_handler_ &&
      tts_sapi_handler_->DispatchMainThreadMessage(message, wparam, lparam)) {
    return 0;
  }
  if (tts_player_handler_ &&
      tts_player_handler_->DispatchMainThreadMessage(message, wparam, lparam)) {
    return 0;
  }

  switch (message) {
    case WM_CLOSE: {
      // Show confirmation dialog（文案由 Flutter 按当前语言通过 MethodChannel 同步）
      int result = MessageBoxW(
          hwnd,
          exit_confirm_message_.c_str(),
          exit_confirm_title_.c_str(),
          MB_YESNO | MB_ICONQUESTION | MB_DEFBUTTON2);
      
      // If user clicks "Yes", immediately terminate the process.
      // Graceful WinRT/GStreamer teardown can block indefinitely and leave a
      // zombie process that holds the single-instance mutex.
      if (result == IDYES) {
        ::ExitProcess(0);
      }
      return 0;
    }
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
    case WM_DEVICECHANGE: {
      // 串口热插拔：只在插入/拔出时通知 Dart，避免它每秒枚举一次 SetupAPI。
      if (wparam == DBT_DEVICEARRIVAL || wparam == DBT_DEVICEREMOVECOMPLETE) {
        // 只关心端口类/设备接口类，忽略 U 盘等卷事件，减少无谓枚举。
        auto* header = reinterpret_cast<DEV_BROADCAST_HDR*>(lparam);
        const bool relevant =
            header == nullptr || header->dbch_devicetype == DBT_DEVTYP_PORT ||
            header->dbch_devicetype == DBT_DEVTYP_DEVICEINTERFACE;
        if (relevant) {
          EmitPortsChanged();
          // 摇杆/手柄插拔：只对 HID 类事件让 DirectInput 重扫一次。
          // 每次重扫都会 EnumDevices 一遍（会打开所有 HID 设备的
          // DirectInput 注册表键且不归还），所以不能对任意设备事件都重扫。
          if (physical_joystick_handler_ &&
              header != nullptr &&
              header->dbch_devicetype == DBT_DEVTYP_DEVICEINTERFACE) {
            const auto* iface =
                reinterpret_cast<DEV_BROADCAST_DEVICEINTERFACE_W*>(header);
            if (IsEqualGUID(iface->dbcc_classguid, kAgcGuidDevInterfaceHid)) {
              physical_joystick_handler_->RequestRescan();
            }
          }
        }
      }
      break;
    }
    case WM_USER + 1: {
      // 处理蓝牙设备发现消息（在主线程上）
      auto* deviceInfo = reinterpret_cast<BleDeviceInfo*>(wparam);
      auto* messenger = reinterpret_cast<flutter::BinaryMessenger*>(lparam);
      
      if (deviceInfo && messenger && bluetoothChannel_) {
        flutter::EncodableMap deviceMap;
        deviceMap[flutter::EncodableValue("deviceId")] = flutter::EncodableValue(deviceInfo->deviceId);
        deviceMap[flutter::EncodableValue("deviceName")] = flutter::EncodableValue(deviceInfo->deviceName);
        deviceMap[flutter::EncodableValue("rssi")] = flutter::EncodableValue(deviceInfo->rssi);
        deviceMap[flutter::EncodableValue("isConnectable")] = flutter::EncodableValue(deviceInfo->isConnectable);
        
        class EmptyMethodResult : public flutter::MethodResult<flutter::EncodableValue> {
         public:
          void SuccessInternal(const flutter::EncodableValue* result) override {}
          void ErrorInternal(const std::string& error_code,
                            const std::string& error_message,
                            const flutter::EncodableValue* error_details) override {}
          void NotImplementedInternal() override {}
        };
        
        bluetoothChannel_->InvokeMethod("onDeviceFound",
            std::make_unique<flutter::EncodableValue>(deviceMap),
            std::make_unique<EmptyMethodResult>());
        
        delete deviceInfo;
      }
      return 0;
    }
    case WM_USER + 2: {
      // 处理蓝牙连接状态变化消息（在主线程上）
      auto* state = reinterpret_cast<BleConnectionState*>(wparam);
      auto* messenger = reinterpret_cast<flutter::BinaryMessenger*>(lparam);
      
      if (state && messenger && bluetoothChannel_) {
        flutter::EncodableMap stateMap;
        std::string stateStr;
        switch (*state) {
          case BleConnectionState::Disconnected:
            stateStr = "disconnected";
            std::wcout << L"[FlutterWindow] ⚠️ WM_USER+2: Received Disconnected state change!" << std::endl;
            break;
          case BleConnectionState::Connecting:
            stateStr = "connecting";
            break;
          case BleConnectionState::Connected:
            stateStr = "connected";
            break;
          case BleConnectionState::Error:
            stateStr = "error";
            break;
        }
        stateMap[flutter::EncodableValue("state")] = flutter::EncodableValue(stateStr);
        
        std::wcout << L"[FlutterWindow] 📤 Sending connection state change to Flutter: " << stateStr.c_str() << std::endl;
        
        class EmptyMethodResult : public flutter::MethodResult<flutter::EncodableValue> {
         public:
          void SuccessInternal(const flutter::EncodableValue* result) override {}
          void ErrorInternal(const std::string& error_code,
                            const std::string& error_message,
                            const flutter::EncodableValue* error_details) override {}
          void NotImplementedInternal() override {}
        };
        
        bluetoothChannel_->InvokeMethod("onConnectionStateChanged",
            std::make_unique<flutter::EncodableValue>(stateMap),
            std::make_unique<EmptyMethodResult>());
        
        delete state;
      } else {
        std::wcout << L"[FlutterWindow] ⚠️ WM_USER+2: Invalid parameters, state=" << (state ? L"valid" : L"null") 
                   << L", messenger=" << (messenger ? L"valid" : L"null") 
                   << L", channel=" << (bluetoothChannel_ ? L"valid" : L"null") << std::endl;
      }
      return 0;
    }
    case WM_USER + 3: {
      // BLE RX 批处理：一次取出一块 Uint8List，避免每包拆成 int 列表打爆 UI。
      constexpr size_t kMaxChunk = 16 * 1024;
      std::vector<uint8_t> batch;
      bool more = false;
      {
        std::lock_guard<std::mutex> lock(ble_rx_mutex_);
        if (ble_rx_pending_.size() > kMaxChunk) {
          batch.assign(ble_rx_pending_.begin(),
                       ble_rx_pending_.begin() + static_cast<std::ptrdiff_t>(kMaxChunk));
          ble_rx_pending_.erase(
              ble_rx_pending_.begin(),
              ble_rx_pending_.begin() + static_cast<std::ptrdiff_t>(kMaxChunk));
          ble_rx_posted_ = true;
          more = true;
        } else {
          batch.swap(ble_rx_pending_);
          ble_rx_posted_ = false;
        }
      }

      if (!batch.empty() && bluetoothChannel_) {
        class EmptyMethodResult : public flutter::MethodResult<flutter::EncodableValue> {
         public:
          void SuccessInternal(const flutter::EncodableValue* result) override {}
          void ErrorInternal(const std::string& error_code,
                            const std::string& error_message,
                            const flutter::EncodableValue* error_details) override {}
          void NotImplementedInternal() override {}
        };

        bluetoothChannel_->InvokeMethod(
            "onDataReceived",
            std::make_unique<flutter::EncodableValue>(std::move(batch)),
            std::make_unique<EmptyMethodResult>());
      }

      if (more && !PostMessage(hwnd, WM_USER + 3, 0, lparam)) {
        std::lock_guard<std::mutex> lock(ble_rx_mutex_);
        ble_rx_posted_ = false;
      }
      return 0;
    }
    case WM_USER + 4: {
      // 处理连接结果消息（在主线程上）
      auto* resultInfo = reinterpret_cast<std::pair<flutter::MethodResult<flutter::EncodableValue>*, bool>*>(wparam);
      
      if (resultInfo) {
        // 使用局部变量保存result指针，然后立即清空resultInfo->first，防止重复调用
        auto* result = resultInfo->first;
        resultInfo->first = nullptr;  // 立即清空，防止重复调用
        
        if (result) {
          // 使用静态集合跟踪已处理的result，防止重复调用
          static std::mutex resultMutex;
          static std::set<flutter::MethodResult<flutter::EncodableValue>*> processedResults;
          
          {
            std::lock_guard<std::mutex> lock(resultMutex);
            // 检查是否已经处理过这个result
            if (processedResults.find(result) != processedResults.end()) {
              std::wcout << L"[FlutterWindow] ⚠️ Result already processed, ignoring duplicate call, result=" << std::hex << result << std::dec << std::endl;
              delete result;
              delete resultInfo;
              return 0;
            }
            // 标记为已处理
            processedResults.insert(result);
            std::wcout << L"[FlutterWindow] 📥 Processing connection result, result=" << std::hex << result << std::dec << L", success=" << (resultInfo->second ? L"true" : L"false") << std::endl;
          }
          
          try {
            if (resultInfo->second) {
              result->Success(flutter::EncodableValue(true));
              std::wcout << L"[FlutterWindow] ✅ Called result->Success()" << std::endl;
            } else {
              result->Error("CONNECTION_FAILED", "Failed to connect to device");
              std::wcout << L"[FlutterWindow] ❌ Called result->Error()" << std::endl;
            }
          } catch (const std::exception& e) {
            std::wcout << L"[FlutterWindow] ⚠️ Exception calling result in WM_USER+4: " << e.what() << std::endl;
          } catch (...) {
            std::wcout << L"[FlutterWindow] ⚠️ Unknown exception calling result in WM_USER+4" << std::endl;
          }
          
          // 从集合中移除（在删除之前）
          {
            std::lock_guard<std::mutex> lock(resultMutex);
            processedResults.erase(result);
          }
          
          // 清理result
          delete result;
        } else {
          std::wcout << L"[FlutterWindow] ⚠️ result is nullptr in WM_USER+4" << std::endl;
        }
        // 清理resultInfo
        delete resultInfo;
      } else {
        std::wcout << L"[FlutterWindow] ⚠️ resultInfo is nullptr in WM_USER+4" << std::endl;
      }
      return 0;
    }

    case WM_USER + 20: {
      // DFU progress update (marshal to platform thread)
      auto* progress = reinterpret_cast<double*>(wparam);
      if (progress && dfuChannel_) {
        class EmptyMethodResult : public flutter::MethodResult<flutter::EncodableValue> {
         public:
          void SuccessInternal(const flutter::EncodableValue* result) override {}
          void ErrorInternal(const std::string& error_code,
                            const std::string& error_message,
                            const flutter::EncodableValue* error_details) override {}
          void NotImplementedInternal() override {}
        };

        dfuChannel_->InvokeMethod(
            "onProgress",
            std::make_unique<flutter::EncodableValue>(*progress),
            std::make_unique<EmptyMethodResult>());
      }
      delete progress;
      return 0;
    }

    case WM_USER + 21: {
      // DFU status update (marshal to platform thread)
      struct DfuStatusMsg {
        std::string state;
        int status;
        std::string errorMessage;
      };

      auto* msg = reinterpret_cast<DfuStatusMsg*>(wparam);
      if (msg && dfuChannel_) {
        flutter::EncodableMap statusMap;
        statusMap[flutter::EncodableValue("state")] = flutter::EncodableValue(msg->state);
        statusMap[flutter::EncodableValue("status")] = flutter::EncodableValue(static_cast<int32_t>(msg->status));
        if (!msg->errorMessage.empty()) {
          statusMap[flutter::EncodableValue("errorMessage")] = flutter::EncodableValue(msg->errorMessage);
        }

        class EmptyMethodResult : public flutter::MethodResult<flutter::EncodableValue> {
         public:
          void SuccessInternal(const flutter::EncodableValue* result) override {}
          void ErrorInternal(const std::string& error_code,
                            const std::string& error_message,
                            const flutter::EncodableValue* error_details) override {}
          void NotImplementedInternal() override {}
        };

        dfuChannel_->InvokeMethod(
            "onStatus",
            std::make_unique<flutter::EncodableValue>(statusMap),
            std::make_unique<EmptyMethodResult>());
      }
      delete msg;
      return 0;
    }

    case WM_USER + 22: {
      // DFU upload final result (marshal to platform thread)
      struct DfuUploadResult {
        flutter::MethodResult<flutter::EncodableValue>* result;
        bool success;
        std::string errorMessage;
      };

      auto* info = reinterpret_cast<DfuUploadResult*>(wparam);
      if (!info) return 0;

      auto* result = info->result;
      if (result) {
        try {
          if (info->success) {
            result->Success(flutter::EncodableValue(true));
          } else {
            flutter::EncodableMap errorDetails;
            errorDetails[flutter::EncodableValue("message")] = flutter::EncodableValue(info->errorMessage);
            result->Error("UPLOAD_FAILED",
                          info->errorMessage.empty() ? "Firmware upload failed" : info->errorMessage,
                          flutter::EncodableValue(errorDetails));
          }
        } catch (...) {
          // ignore
        }
        delete result;
      }

      delete info;
      return 0;
    }

    case WM_USER + 23: {
      // 在主线程启动 BLE 扫描：WinRT BluetoothLEAdvertisementWatcher 必须在 STA/UI 线程创建，
      // Flutter MethodChannel 可能在工作线程调用 HandleBluetoothMethodCall。
      struct BleStartScanRequest {
        flutter::MethodResult<flutter::EncodableValue>* result;
        flutter::BinaryMessenger* messenger;
      };
      auto* req = reinterpret_cast<BleStartScanRequest*>(wparam);
      if (!req) {
        return 0;
      }
      flutter::MethodResult<flutter::EncodableValue>* scan_result = req->result;
      flutter::BinaryMessenger* scan_messenger = req->messenger;
      delete req;

      if (!scan_result) {
        return 0;
      }
      if (!bluetoothHandler_) {
        scan_result->Error("UNAVAILABLE", "Bluetooth handler not ready");
        return 0;
      }

      HWND post_hwnd = GetHandle();
      bool scan_ok = false;
      try {
        scan_ok = bluetoothHandler_->StartScan(
            [post_hwnd, scan_messenger](const BleDeviceInfo& device) {
              if (post_hwnd) {
                auto* device_info = new BleDeviceInfo(device);
                PostMessage(post_hwnd, WM_USER + 1, reinterpret_cast<WPARAM>(device_info),
                            reinterpret_cast<LPARAM>(scan_messenger));
              }
            });
      } catch (const std::exception& e) {
        scan_result->Error("SCAN_FAILED", e.what());
        return 0;
      } catch (...) {
        scan_result->Error("SCAN_FAILED", "Unknown error starting BLE scan");
        return 0;
      }

      try {
        scan_result->Success(flutter::EncodableValue(scan_ok));
      } catch (...) {
      }
      return 0;
    }

#ifdef AGC_CLASSIC_BT_ENABLED
    case WM_CLASSICBT_PAIR_REQUEST: {
      auto* request = reinterpret_cast<ClassicBtPairRequest*>(wparam);
      if (request && request->handler) {
        request->result = request->handler->PairDeviceOnMainThread(
            request->address, request->timeoutSeconds);
      }
      if (request && request->doneEvent) {
        SetEvent(request->doneEvent);
      }
      return 0;
    }
    case WM_USER + 12: {
      // 处理经典蓝牙(SPP)设备发现消息（在主线程上）
      auto* deviceInfo = reinterpret_cast<ClassicBtDeviceInfo*>(wparam);
      auto* messenger = reinterpret_cast<flutter::BinaryMessenger*>(lparam);

      if (deviceInfo && messenger && classicBtChannel_) {
        flutter::EncodableMap deviceMap;
        deviceMap[flutter::EncodableValue("name")] = flutter::EncodableValue(deviceInfo->deviceName);
        deviceMap[flutter::EncodableValue("address")] = flutter::EncodableValue(deviceInfo->deviceId);
        deviceMap[flutter::EncodableValue("type")] = flutter::EncodableValue("Classic");

        class EmptyMethodResult : public flutter::MethodResult<flutter::EncodableValue> {
         public:
          void SuccessInternal(const flutter::EncodableValue* result) override {}
          void ErrorInternal(const std::string& error_code,
                            const std::string& error_message,
                            const flutter::EncodableValue* error_details) override {}
          void NotImplementedInternal() override {}
        };

        classicBtChannel_->InvokeMethod("onDeviceFound",
            std::make_unique<flutter::EncodableValue>(deviceMap),
            std::make_unique<EmptyMethodResult>());

        delete deviceInfo;
      }
      return 0;
    }
    case WM_USER + 13: {
      // 处理经典蓝牙(SPP)连接状态变化（在主线程上）
      auto* connected = reinterpret_cast<bool*>(wparam);
      auto* messenger = reinterpret_cast<flutter::BinaryMessenger*>(lparam);

      if (connected && messenger && classicBtChannel_) {
        flutter::EncodableValue connectedValue(*connected);

        class EmptyMethodResult : public flutter::MethodResult<flutter::EncodableValue> {
         public:
          void SuccessInternal(const flutter::EncodableValue* result) override {}
          void ErrorInternal(const std::string& error_code,
                            const std::string& error_message,
                            const flutter::EncodableValue* error_details) override {}
          void NotImplementedInternal() override {}
        };

        classicBtChannel_->InvokeMethod("onConnectionStateChanged",
            std::make_unique<flutter::EncodableValue>(connectedValue),
            std::make_unique<EmptyMethodResult>());

        delete connected;
      }
      return 0;
    }
    case WM_USER + 14: {
      // 读线程已把字节并进 classic_bt_rx_pending_。这里一次取出一块 Uint8List，
      // 避免每个 recv 都把上千个 int 丢进 UI 消息队列（拉参时队列会满，进度卡住）。
      constexpr size_t kMaxChunk = 16 * 1024;
      std::vector<uint8_t> batch;
      bool more = false;
      {
        std::lock_guard<std::mutex> lock(classic_bt_rx_mutex_);
        if (classic_bt_rx_pending_.size() > kMaxChunk) {
          batch.assign(classic_bt_rx_pending_.begin(),
                       classic_bt_rx_pending_.begin() + static_cast<std::ptrdiff_t>(kMaxChunk));
          classic_bt_rx_pending_.erase(
              classic_bt_rx_pending_.begin(),
              classic_bt_rx_pending_.begin() + static_cast<std::ptrdiff_t>(kMaxChunk));
          classic_bt_rx_posted_ = true;
          more = true;
        } else {
          batch.swap(classic_bt_rx_pending_);
          classic_bt_rx_posted_ = false;
        }
      }

      if (!batch.empty() && classicBtChannel_) {
        class EmptyMethodResult : public flutter::MethodResult<flutter::EncodableValue> {
         public:
          void SuccessInternal(const flutter::EncodableValue* result) override {}
          void ErrorInternal(const std::string& error_code,
                            const std::string& error_message,
                            const flutter::EncodableValue* error_details) override {}
          void NotImplementedInternal() override {}
        };

        classicBtChannel_->InvokeMethod(
            "onDataReceived",
            std::make_unique<flutter::EncodableValue>(std::move(batch)),
            std::make_unique<EmptyMethodResult>());
      }

      if (more && !PostMessage(hwnd, WM_USER + 14, 0, lparam)) {
        std::lock_guard<std::mutex> lock(classic_bt_rx_mutex_);
        classic_bt_rx_posted_ = false;
      }
      return 0;
    }
    case WM_USER + 15: {
      // 处理经典蓝牙(SPP)连接结果（在主线程上）
      struct ClassicBtConnectResult {
        flutter::MethodResult<flutter::EncodableValue>* result;
        bool success;
        std::string errorMessage;
      };

      auto* info = reinterpret_cast<ClassicBtConnectResult*>(wparam);
      if (!info) return 0;

      auto* result = info->result;
      if (result) {
        // 防止重复调用 result（debug 环境偶发）
        static std::mutex resultMutex;
        static std::set<flutter::MethodResult<flutter::EncodableValue>*> processedResults;

        bool alreadyProcessed = false;
        {
          std::lock_guard<std::mutex> lock(resultMutex);
          if (processedResults.find(result) != processedResults.end()) {
            alreadyProcessed = true;
          } else {
            processedResults.insert(result);
          }
        }

        if (!alreadyProcessed) {
          try {
            if (info->success) {
              result->Success(flutter::EncodableValue(true));
            } else {
              flutter::EncodableMap errorDetails;
              errorDetails[flutter::EncodableValue("message")] = flutter::EncodableValue(info->errorMessage);
              result->Error("CONNECTION_FAILED", info->errorMessage, flutter::EncodableValue(errorDetails));
            }
          } catch (...) {
            // ignore
          }

          {
            std::lock_guard<std::mutex> lock(resultMutex);
            processedResults.erase(result);
          }
        }

        delete result;
      }

      delete info;
      return 0;
    }
#endif  // AGC_CLASSIC_BT_ENABLED
    case WM_USER + 7: {
      // 在主线程上处理设备发现的 WinRT 对象访问（从非主线程封送过来）
      struct AdvertisementData {
        uint64_t address;
        int rssi;
        bool isConnectable;
        std::string deviceName;
      };
      
      auto* adData = reinterpret_cast<AdvertisementData*>(wparam);
      if (!adData) return 0;
      
      // 验证当前在主线程（调试用）
      DWORD currentThreadId = GetCurrentThreadId();
      std::wcout << L"[FlutterWindow] WM_USER+7: Processing advertisement on thread: " << currentThreadId << std::endl;
      
      // 在主线程上处理设备信息
      bluetoothHandler_->ProcessAdvertisementOnMainThread(
          adData->address, 
          adData->rssi, 
          adData->isConnectable, 
          adData->deviceName);
      
      delete adData;
      return 0;
    }
    case WM_USER + 8: {
      // 在主线程上处理数据接收（从非主线程封送过来）
      auto* data = reinterpret_cast<std::vector<uint8_t>*>(wparam);
      if (!data) return 0;
      
      // 性能修复：原来每个 BLE notify 都在 UI 消息泵线程无条件
      // std::wcout + std::endl（强制 flush），release 也执行 —— 几百包/秒
      // 时直接把消息泵拖住，是 Windows 端 BLE 卡顿的独立原因。
      // 同项目 bluetooth_handler.cpp 早已对同类日志限流，这里补上。
      // 仅 debug 构建、每 500 包打一行采样。
      {
        static std::atomic<unsigned long> sampleCounter{0};
        const auto n = ++sampleCounter;
        if ((n % 500) == 1) {
          std::wcout << L"[FlutterWindow] WM_USER+8: sample on thread: "
                     << GetCurrentThreadId() << std::endl;
        }
      }
      
      // 在主线程上处理数据
      if (bluetoothHandler_) {
        bluetoothHandler_->ProcessDataReceivedOnMainThread(*data);
      }
      
      delete data;
      return 0;
    }
    case WM_USER + 9: {
      // 在主线程上处理扫描停止事件（从非主线程封送过来）
      struct WatcherStoppedData {
        int error;  // 使用 int 存储错误代码
      };
      
      auto* stoppedData = reinterpret_cast<WatcherStoppedData*>(wparam);
      if (!stoppedData) return 0;
      
      // 验证当前在主线程（调试用）
      DWORD currentThreadId = GetCurrentThreadId();
      std::wcout << L"[FlutterWindow] WM_USER+9: Processing watcher stopped on thread: " << currentThreadId << std::endl;
      
      // 在主线程上处理扫描停止事件
      std::wcout << L"[FlutterWindow] 📴 Watcher stopped on main thread" << std::endl;
      if (stoppedData->error != 0) {  // 0 表示 Success
        std::wcout << L"[FlutterWindow] ⚠️ Watcher stopped with error: " << stoppedData->error << std::endl;
      }
      
      delete stoppedData;
      return 0;
    }
    case WM_USER + 10: {
      // 在主线程上停止扫描（从非主线程封送过来）
      DWORD currentThreadId = GetCurrentThreadId();
      std::wcout << L"[FlutterWindow] WM_USER+10: Stopping scan on thread: " << currentThreadId << std::endl;
      
      if (bluetoothHandler_) {
        bluetoothHandler_->StopScanOnMainThread();
      }
      return 0;
    }
    case WM_USER + 11: {
      // 在主线程上清理连接（从非主线程封送过来）
      DWORD currentThreadId = GetCurrentThreadId();
      std::wcout << L"[FlutterWindow] WM_USER+11: Cleaning up connection on thread: " << currentThreadId << std::endl;
      
      if (bluetoothHandler_) {
        bluetoothHandler_->CleanupConnectionOnMainThread();
      }
      return 0;
    }
    case WM_USER + 6: {
      // 在主线程上执行WinRT连接操作（确保所有WinRT对象在正确的线程上下文）
      struct ConnectRequest {
        std::string deviceId;
        flutter::MethodResult<flutter::EncodableValue>* result;
        flutter::BinaryMessenger* messenger;
      };
      
      auto* connectReq = reinterpret_cast<ConnectRequest*>(wparam);
      if (!connectReq) return 0;
      
      HWND mainHwnd = GetHandle();
      flutter::BinaryMessenger* mainMessenger = connectReq->messenger;
      
      // 验证当前在主线程（调试用）
      DWORD currentThreadId = GetCurrentThreadId();
      std::wcout << L"[FlutterWindow] WM_USER+6: Executing WinRT connect on thread: " << currentThreadId << std::endl;
      
      // 在主线程上直接执行WinRT操作
      // 注意：虽然这会短暂阻塞消息循环，但WinRT操作必须在主线程执行
      // 连接操作通常很快（几秒内），可以接受
      bool success = false;
      try {
        success = bluetoothHandler_->ConnectDevice(
          connectReq->deviceId,
          [mainHwnd, mainMessenger](BleConnectionState state) {
            // 使用 Windows 消息在主线程上发送连接状态变化事件
            if (mainHwnd) {
              try {
                auto* stateInfo = new BleConnectionState(state);
                PostMessage(mainHwnd, WM_USER + 2, reinterpret_cast<WPARAM>(stateInfo),
                           reinterpret_cast<LPARAM>(mainMessenger));
              } catch (...) {
                // 忽略回调中的错误
              }
            }
          },
          [this, mainHwnd, mainMessenger](const std::vector<uint8_t>& data) {
            try {
              QueueBleRx(mainHwnd, mainMessenger, data);
            } catch (...) {
              // 忽略回调中的错误
            }
          });
      } catch (const std::exception& e) {
        std::wcout << L"[FlutterWindow] ❌ Exception in ConnectDevice: " << e.what() << std::endl;
        success = false;
      } catch (...) {
        std::wcout << L"[FlutterWindow] ❌ Unknown exception in ConnectDevice" << std::endl;
        success = false;
      }
      
      // 发送结果（使用std::unique_ptr确保安全）
      // 注意：result 只能被调用一次，所以我们需要确保它只在一个地方被调用
      if (connectReq->result) {
        std::wcout << L"[FlutterWindow] 📤 Sending connection result via WM_USER+4, success=" << (success ? L"true" : L"false") << L", result=" << std::hex << connectReq->result << std::dec << std::endl;
        auto* resultInfo = new std::pair<flutter::MethodResult<flutter::EncodableValue>*, bool>(connectReq->result, success);
        connectReq->result = nullptr;  // 防止在delete connectReq时重复删除
        PostMessage(mainHwnd, WM_USER + 4, reinterpret_cast<WPARAM>(resultInfo), 0);
      } else {
        std::wcout << L"[FlutterWindow] ⚠️ connectReq->result is nullptr, skipping result send" << std::endl;
      }
      
      delete connectReq;
      return 0;
    }
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}

namespace {

// Flutter StandardMethodCodec 列表元素可能是 int32 / int64 / double；只解码 int32 会静默跳过其它类型，
// 导致 YMODEM 等二进制帧变短、设备仍可能 ACK 但 Flash 与 bin 不一致。
bool EncodableListToByteVector(const flutter::EncodableList& data_list,
                               std::vector<uint8_t>& out) {
  out.clear();
  out.reserve(data_list.size());
  for (const auto& item : data_list) {
    if (const auto* v32 = std::get_if<int32_t>(&item)) {
      out.push_back(static_cast<uint8_t>(*v32));
    } else if (const auto* v64 = std::get_if<int64_t>(&item)) {
      out.push_back(static_cast<uint8_t>(*v64));
    } else if (const auto* vd = std::get_if<double>(&item)) {
      out.push_back(static_cast<uint8_t>(static_cast<int64_t>(*vd)));
    } else {
      return false;
    }
  }
  return true;
}

}  // namespace

static std::wstring Utf8ToWideForExitConfirm(const std::string& utf8) {
  if (utf8.empty()) {
    return std::wstring();
  }
  int len = ::MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, utf8.c_str(),
                                  -1, nullptr, 0);
  if (len <= 0) {
    return std::wstring();
  }
  std::wstring wide(static_cast<size_t>(len - 1), L'\0');
  if (::MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, utf8.c_str(), -1,
                            wide.data(), len) <= 0) {
    return std::wstring();
  }
  return wide;
}

void FlutterWindow::RegisterDeviceChangeNotifications() {
  if (device_notify_handle_ != nullptr) {
    return;
  }
  HWND hwnd = GetHandle();
  if (!hwnd) {
    return;
  }
  DEV_BROADCAST_DEVICEINTERFACE_W filter{};
  filter.dbcc_size = sizeof(filter);
  filter.dbcc_devicetype = DBT_DEVTYP_DEVICEINTERFACE;
  filter.dbcc_classguid = kAgcGuidDevInterfaceComPort;
  device_notify_handle_ = RegisterDeviceNotificationW(
      hwnd, &filter, DEVICE_NOTIFY_WINDOW_HANDLE);
  if (device_notify_handle_ == nullptr) {
    // 注册失败不影响功能：WM_DEVICECHANGE 里 DBT_DEVTYP_PORT 的广播仍会被收到，
    // 只是覆盖不到部分虚拟串口驱动。
    std::wcout << L"[FlutterWindow] RegisterDeviceNotification(COM) failed: "
               << GetLastError() << std::endl;
  }

  // HID：摇杆/手柄插拔时通知 DirectInput 重扫（替代每 2 秒无条件重建）。
  DEV_BROADCAST_DEVICEINTERFACE_W hid_filter{};
  hid_filter.dbcc_size = sizeof(hid_filter);
  hid_filter.dbcc_devicetype = DBT_DEVTYP_DEVICEINTERFACE;
  hid_filter.dbcc_classguid = kAgcGuidDevInterfaceHid;
  device_notify_hid_ = RegisterDeviceNotificationW(
      hwnd, &hid_filter, DEVICE_NOTIFY_WINDOW_HANDLE);
}

void FlutterWindow::UnregisterDeviceChangeNotifications() {
  if (device_notify_handle_ != nullptr) {
    UnregisterDeviceNotification(device_notify_handle_);
    device_notify_handle_ = nullptr;
  }
  if (device_notify_hid_ != nullptr) {
    UnregisterDeviceNotification(device_notify_hid_);
    device_notify_hid_ = nullptr;
  }
}

void FlutterWindow::EmitPortsChanged() {
  std::lock_guard<std::mutex> lock(device_events_mutex_);
  if (!device_events_sink_) {
    return;
  }
  flutter::EncodableMap event;
  event[flutter::EncodableValue("type")] =
      flutter::EncodableValue("ports_changed");
  device_events_sink_->Success(flutter::EncodableValue(event));
}

void FlutterWindow::RegisterMethodChannels() {
  auto engine = flutter_controller_->engine();
  if (!engine) return;

  // DFU Channel
  dfuChannel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      engine->messenger(), "com.agc.groundcontrol/dfu",
      &flutter::StandardMethodCodec::GetInstance());

  dfuChannel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        HandleDfuMethodCall(call, std::move(result));
      });

  // Bluetooth Channel
  bluetoothChannel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      engine->messenger(), "com.agc.groundcontrol/windows_bluetooth",
      &flutter::StandardMethodCodec::GetInstance());

  bluetoothChannel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        HandleBluetoothMethodCall(call, std::move(result));
      });

  // Classic Bluetooth Channel (SPP)
  classicBtChannel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      engine->messenger(), "com.agc.groundcontrol/classic_bluetooth",
      &flutter::StandardMethodCodec::GetInstance());

#ifdef AGC_CLASSIC_BT_ENABLED
  classicBtChannel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        HandleClassicBluetoothMethodCall(call, std::move(result));
      });
#else
  classicBtChannel_->SetMethodCallHandler(
      [](const flutter::MethodCall<flutter::EncodableValue>&,
         std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        result->NotImplemented();
      });
#endif

  windows_host_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          engine->messenger(), "com.agc.groundcontrol/windows_host",
          &flutter::StandardMethodCodec::GetInstance());
  windows_host_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        HandleWindowsHostMethodCall(call, std::move(result));
      });

  // 串口热插拔事件（Windows）：替代 Dart 侧 1s 轮询 SetupAPI。
  device_events_channel_ =
      std::make_unique<flutter::EventChannel<flutter::EncodableValue>>(
          engine->messenger(), "com.agc.groundcontrol/usb_serial_events",
          &flutter::StandardMethodCodec::GetInstance());
  auto device_events_handler =
      std::make_unique<flutter::StreamHandlerFunctions<flutter::EncodableValue>>(
          [this](const flutter::EncodableValue* arguments,
                 std::unique_ptr<flutter::EventSink<flutter::EncodableValue>>&&
                     events)
              -> std::unique_ptr<
                  flutter::StreamHandlerError<flutter::EncodableValue>> {
            std::lock_guard<std::mutex> lock(device_events_mutex_);
            device_events_sink_ = std::move(events);
            return nullptr;
          },
          [this](const flutter::EncodableValue* arguments)
              -> std::unique_ptr<
                  flutter::StreamHandlerError<flutter::EncodableValue>> {
            std::lock_guard<std::mutex> lock(device_events_mutex_);
            device_events_sink_.reset();
            return nullptr;
          });
  device_events_channel_->SetStreamHandler(std::move(device_events_handler));

  FlutterDesktopPluginRegistrarRef agc_reg =
      engine->GetRegistrarForPlugin("agc_rtsp_gstreamer_internal");
  if (agc_reg) {
    FlutterDesktopTextureRegistrarRef tex_reg =
        FlutterDesktopRegistrarGetTextureRegistrar(agc_reg);
    rtsp_gstreamer_handler_ = std::make_unique<RtspGstreamerHandler>();
    rtsp_gstreamer_handler_->SetTextureRegistrar(tex_reg);
    rtsp_gstreamer_handler_->SetMainWindow(GetHandle());
    rtsp_gstreamer_thermal_handler_ = std::make_unique<RtspGstreamerHandler>();
    rtsp_gstreamer_thermal_handler_->SetTextureRegistrar(tex_reg);
    rtsp_gstreamer_thermal_handler_->SetMainWindow(GetHandle());
  }

  rtsp_gstreamer_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          engine->messenger(), "com.agc.groundcontrol/rtsp_gstreamer",
          &flutter::StandardMethodCodec::GetInstance());
  rtsp_gstreamer_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        HandleRtspGstreamerMethodCall(call, std::move(result));
      });

  rtsp_gstreamer_thermal_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          engine->messenger(), "com.agc.groundcontrol/rtsp_gstreamer_thermal",
          &flutter::StandardMethodCodec::GetInstance());
  rtsp_gstreamer_thermal_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        HandleRtspGstreamerThermalMethodCall(call, std::move(result));
      });

  uvc_input_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          engine->messenger(), "com.agc.groundcontrol/uvc_input",
          &flutter::StandardMethodCodec::GetInstance());
  uvc_input_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        HandleUvcInputMethodCall(call, std::move(result));
      });

  openipc_handler_ = std::make_unique<OpenIpcHandler>();
  openipc_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          engine->messenger(), "com.agc.groundcontrol/openipc",
          &flutter::StandardMethodCodec::GetInstance());
  openipc_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        HandleOpenIpcMethodCall(call, std::move(result));
      });

  physical_joystick_handler_ = std::make_unique<PhysicalJoystickHandler>();
  physical_joystick_handler_->SetWindowHandle(GetHandle());
  physical_joystick_handler_->Register(engine->messenger());

  physical_joystick_haptic_handler_ = std::make_unique<PhysicalJoystickHapticHandler>();
  physical_joystick_haptic_handler_->SetWindowHandle(GetHandle());
  physical_joystick_haptic_handler_->Register(engine->messenger());

  virtual_serial_bridge_handler_ = std::make_unique<VirtualSerialBridgeHandler>();
  virtual_serial_bridge_handler_->Register(engine->messenger());
  virtual_serial_bridge_handler_->SetMainWindow(GetHandle());

  // Windows 桌面 SAPI 播报：flutter_tts 走 WinRT/OneCore，精简系统上该组件
  // 常被裁掉，但 System32\Speech\Common\sapi.dll 仍在，用 SAPI 兜底。
  tts_sapi_handler_ = std::make_unique<TtsSapiHandler>();
  tts_sapi_handler_->Register(engine->messenger(), GetHandle());

  tts_player_handler_ = std::make_unique<TtsPlayerHandler>();
  tts_player_handler_->Register(engine->messenger(), GetHandle());
}

void FlutterWindow::HandleRtspGstreamerMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (!rtsp_gstreamer_handler_) {
    result->Error("NO_HANDLER", "RTSP GStreamer handler not initialized",
                    flutter::EncodableValue());
    return;
  }
  rtsp_gstreamer_handler_->HandleMethodCall(call, std::move(result));
}

void FlutterWindow::HandleRtspGstreamerThermalMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (!rtsp_gstreamer_thermal_handler_) {
    result->Error("NO_HANDLER", "RTSP GStreamer thermal handler not initialized",
                  flutter::EncodableValue());
    return;
  }
  rtsp_gstreamer_thermal_handler_->HandleMethodCall(call, std::move(result));
}

void FlutterWindow::HandleUvcInputMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (call.method_name() == "listDevices") {
    result->Success(
        flutter::EncodableValue(RtspGstreamerHandler::ListUvcCaptureDevices()));
    return;
  }
  if (call.method_name() == "selectDevice") {
    result->Success(flutter::EncodableValue(true));
    return;
  }
  if (call.method_name() == "requestPermission") {
    result->Success(flutter::EncodableValue(true));
    return;
  }
  result->NotImplemented();
}

void FlutterWindow::HandleOpenIpcMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (!openipc_handler_) {
    result->Error("NO_HANDLER", "OpenIPC handler not initialized",
                  flutter::EncodableValue());
    return;
  }
  openipc_handler_->HandleMethodCall(call, std::move(result));
}

void FlutterWindow::HandleWindowsHostMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (call.method_name() == "forceExit") {
    result->Success();
    ::ExitProcess(0);
    return;
  }
  if (call.method_name() == "setExitConfirmStrings") {
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    if (!args) {
      result->Error("INVALID_ARGUMENT", "Expected map");
      return;
    }
    auto tit = args->find(flutter::EncodableValue("title"));
    auto msg = args->find(flutter::EncodableValue("message"));
    if (tit == args->end() || msg == args->end()) {
      result->Error("INVALID_ARGUMENT", "title and message required");
      return;
    }
    const auto* ts = std::get_if<std::string>(&tit->second);
    const auto* ms = std::get_if<std::string>(&msg->second);
    if (!ts || !ms) {
      result->Error("INVALID_ARGUMENT", "title and message must be strings");
      return;
    }
    std::wstring wt = Utf8ToWideForExitConfirm(*ts);
    std::wstring wm = Utf8ToWideForExitConfirm(*ms);
    if (!wt.empty()) {
      exit_confirm_title_ = std::move(wt);
    }
    if (!wm.empty()) {
      exit_confirm_message_ = std::move(wm);
    }
    result->Success();
    return;
  }
  result->NotImplemented();
}

void FlutterWindow::HandleDfuMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  
  const std::string& method_name = call.method_name();
  
  if (method_name == "scanDfuDevices") {
    auto devices = dfuHandler_->ScanDfuDevices();
    flutter::EncodableList deviceList;
    for (const auto& device : devices) {
      flutter::EncodableMap deviceMap;
      deviceMap[flutter::EncodableValue("deviceId")] = flutter::EncodableValue(device.deviceId);
      deviceMap[flutter::EncodableValue("deviceName")] = flutter::EncodableValue(device.deviceName);
      deviceMap[flutter::EncodableValue("vendorId")] = flutter::EncodableValue(static_cast<int32_t>(device.vendorId));
      deviceMap[flutter::EncodableValue("productId")] = flutter::EncodableValue(static_cast<int32_t>(device.productId));
      deviceMap[flutter::EncodableValue("serialNumber")] = flutter::EncodableValue(device.serialNumber);
      deviceList.push_back(flutter::EncodableValue(deviceMap));
    }
    result->Success(flutter::EncodableValue(deviceList));
  }
  else if (method_name == "connectDfuDevice") {
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    if (args) {
      auto deviceIdIt = args->find(flutter::EncodableValue("deviceId"));
      if (deviceIdIt != args->end()) {
        const auto* deviceId = std::get_if<std::string>(&deviceIdIt->second);
        if (deviceId) {
          DfuConnectResult conn = dfuHandler_->ConnectDeviceDetailed(*deviceId);
          if (conn.success) {
            result->Success(flutter::EncodableValue(true));
          } else {
            flutter::EncodableMap details;
            if (conn.libusbError != 0) {
              details[flutter::EncodableValue("libusbError")] =
                  flutter::EncodableValue(static_cast<int32_t>(conn.libusbError));
            }
            result->Error(
                conn.errorCode.empty() ? "CONNECTION_FAILED" : conn.errorCode,
                conn.errorMessage.empty() ? "Failed to connect to DFU device" : conn.errorMessage,
                flutter::EncodableValue(details));
          }
        } else {
          result->Error("INVALID_ARGUMENT", "deviceId must be a string");
        }
      } else {
        result->Error("INVALID_ARGUMENT", "deviceId is required");
      }
    } else {
      result->Error("INVALID_ARGUMENT", "Invalid arguments");
    }
  }
  else if (method_name == "disconnectDfuDevice") {
    dfuHandler_->Disconnect();
    result->Success();
  }
  else if (method_name == "getDfuStatus") {
    DfuStatus status = dfuHandler_->GetStatus();
    flutter::EncodableMap statusMap;
    statusMap[flutter::EncodableValue("state")] = flutter::EncodableValue(status.stateString);
    statusMap[flutter::EncodableValue("status")] = flutter::EncodableValue(static_cast<int32_t>(status.status));
    statusMap[flutter::EncodableValue("pollTimeout")] = flutter::EncodableValue(status.pollTimeout);
    result->Success(flutter::EncodableValue(statusMap));
  }
  else if (method_name == "clearDfuStatus") {
    bool success = dfuHandler_->ClearStatusSync();
    result->Success(flutter::EncodableValue(success));
  }
  else if (method_name == "uploadFirmware") {
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    if (!args) {
      result->Error("INVALID_ARGUMENT", "Invalid arguments");
      return;
    }
    
    auto firmwarePathIt = args->find(flutter::EncodableValue("firmwarePath"));
    auto eraseAllIt = args->find(flutter::EncodableValue("eraseAll"));
    
    if (firmwarePathIt == args->end()) {
      result->Error("INVALID_ARGUMENT", "firmwarePath is required");
      return;
    }
    
    const auto* firmwarePath = std::get_if<std::string>(&firmwarePathIt->second);
    if (!firmwarePath) {
      result->Error("INVALID_ARGUMENT", "firmwarePath must be a string");
      return;
    }
    
    bool eraseAll = false;
    if (eraseAllIt != args->end()) {
      const auto* eraseAllValue = std::get_if<bool>(&eraseAllIt->second);
      if (eraseAllValue) {
        eraseAll = *eraseAllValue;
      }
    }
    
    // Save result for async operation (result will be called later)
    auto result_ptr = result.release();
    
    // Ensure engine is available (callbacks are marshaled via window messages)
    auto engine = flutter_controller_->engine();
    if (!engine) {
      result_ptr->Error("UNAVAILABLE", "Flutter engine not available");
      delete result_ptr;
      return;
    }
    
    HWND hwnd = GetHandle();
    
    // Run upload in a separate thread
    std::thread upload_thread([this, firmwarePath = *firmwarePath, eraseAll,
                               result_ptr, hwnd]() {
      std::atomic<bool> hadStatusError{false};
      std::mutex lastErrMutex;
      std::string lastErr;

      bool success = dfuHandler_->UploadFirmware(
          firmwarePath,
          eraseAll,
          [hwnd](double progress) {
            // Marshal progress update to platform thread.
            if (hwnd) {
              auto* p = new double(progress);
              PostMessage(hwnd, WM_USER + 20, reinterpret_cast<WPARAM>(p), 0);
            }
          },
          [hwnd, &hadStatusError, &lastErrMutex, &lastErr](const std::string& state, int status, const std::string& errorMessage) {
            // Marshal status update to platform thread.
            if (!errorMessage.empty() || status != 0 || state == "error") {
              hadStatusError.store(true);
              std::lock_guard<std::mutex> lock(lastErrMutex);
              lastErr = errorMessage;
            }

            if (hwnd) {
              struct DfuStatusMsg {
                std::string state;
                int status;
                std::string errorMessage;
              };
              auto* msg = new DfuStatusMsg{state, status, errorMessage};
              PostMessage(hwnd, WM_USER + 21, reinterpret_cast<WPARAM>(msg), 0);
            }
          });

      // Ensure DFU is disconnected even if Dart side doesn't call disconnect (best-effort).
      try {
        dfuHandler_->Disconnect();
      } catch (...) {
      }

      // Send final result on platform thread to avoid non-platform thread channel calls.
      if (hwnd && result_ptr) {
        struct DfuUploadResult {
          flutter::MethodResult<flutter::EncodableValue>* result;
          bool success;
          std::string errorMessage;
        };

        std::string errorMessage;
        if (!success) {
          if (hadStatusError.load()) {
            std::lock_guard<std::mutex> lock(lastErrMutex);
            errorMessage = lastErr.empty() ? "Firmware upload failed" : lastErr;
          } else {
            errorMessage = "Firmware upload failed";
          }
        }

        auto* info = new DfuUploadResult{result_ptr, success, errorMessage};
        PostMessage(hwnd, WM_USER + 22, reinterpret_cast<WPARAM>(info), 0);
      } else if (result_ptr) {
        // Fallback: call result directly (should not happen normally)
        try {
          if (success) {
            result_ptr->Success(flutter::EncodableValue(true));
          } else {
            result_ptr->Error("UPLOAD_FAILED", "Firmware upload failed");
          }
        } catch (...) {
        }
        delete result_ptr;
      }
    });
    
    upload_thread.detach();
  }
  else {
    result->NotImplemented();
  }
}

void FlutterWindow::ClearBleRx() {
  std::lock_guard<std::mutex> lock(ble_rx_mutex_);
  ble_rx_pending_.clear();
  ble_rx_posted_ = false;
}

void FlutterWindow::QueueBleRx(HWND hwnd,
                               flutter::BinaryMessenger* messenger,
                               const std::vector<uint8_t>& data) {
  if (!hwnd || data.empty()) {
    return;
  }
  bool shouldPost = false;
  {
    std::lock_guard<std::mutex> lock(ble_rx_mutex_);
    ble_rx_pending_.insert(ble_rx_pending_.end(), data.begin(), data.end());
    if (!ble_rx_posted_) {
      ble_rx_posted_ = true;
      shouldPost = true;
    }
  }
  if (shouldPost &&
      !PostMessage(hwnd, WM_USER + 3, 0, reinterpret_cast<LPARAM>(messenger))) {
    std::lock_guard<std::mutex> lock(ble_rx_mutex_);
    ble_rx_posted_ = false;
  }
}

void FlutterWindow::HandleBluetoothMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  
  const std::string& method_name = call.method_name();
  auto engine = flutter_controller_->engine();
  if (!engine) {
    result->Error("UNAVAILABLE", "Flutter engine not available");
    return;
  }
  auto messenger = engine->messenger();
  
  if (method_name == "startScan") {
    HWND hwnd = GetHandle();
    const DWORD current_tid = GetCurrentThreadId();

    if (hwnd && ui_thread_id_ != 0 && current_tid != ui_thread_id_) {
      struct BleStartScanRequest {
        flutter::MethodResult<flutter::EncodableValue>* result;
        flutter::BinaryMessenger* messenger;
      };
      auto* req = new BleStartScanRequest{result.release(), messenger};
      if (!PostMessage(hwnd, WM_USER + 23, reinterpret_cast<WPARAM>(req), 0)) {
        try {
          req->result->Error("MARSHAL_FAILED", "PostMessage to UI thread failed");
        } catch (...) {
        }
        delete req;
      }
      return;
    }

    bool success = bluetoothHandler_->StartScan(
        [hwnd, messenger](const BleDeviceInfo& device) {
          if (hwnd) {
            auto* deviceInfo = new BleDeviceInfo(device);
            PostMessage(hwnd, WM_USER + 1, reinterpret_cast<WPARAM>(deviceInfo),
                       reinterpret_cast<LPARAM>(messenger));
          }
        });

    result->Success(flutter::EncodableValue(success));
  }
  else if (method_name == "stopScan") {
    HWND hwnd = GetHandle();
    const DWORD current_tid = GetCurrentThreadId();

    if (hwnd && ui_thread_id_ != 0 && current_tid != ui_thread_id_) {
      SendMessage(hwnd, WM_USER + 10, 0, 0);
    } else if (bluetoothHandler_) {
      bluetoothHandler_->StopScanOnMainThread();
    }
    result->Success();
  }
  else if (method_name == "connectDevice") {
    // 连接设备
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    if (!args) {
      result->Error("INVALID_ARGUMENT", "Invalid arguments");
      return;
    }
    
    auto deviceIdIt = args->find(flutter::EncodableValue("deviceId"));
    if (deviceIdIt == args->end()) {
      result->Error("INVALID_ARGUMENT", "deviceId is required");
      return;
    }
    
    const auto* deviceId = std::get_if<std::string>(&deviceIdIt->second);
    if (!deviceId) {
      result->Error("INVALID_ARGUMENT", "deviceId must be a string");
      return;
    }
    
    // 保存 result 用于异步操作
    auto result_ptr = result.release();
    
    // 获取窗口句柄用于消息传递
    HWND hwnd = GetHandle();
    ClearBleRx();
    
    // 使用 Windows 消息在主线程上执行连接操作（确保 WinRT 对象在正确的线程上下文）
    struct ConnectRequest {
      std::string deviceId;
      flutter::MethodResult<flutter::EncodableValue>* result;
      flutter::BinaryMessenger* messenger;
    };
    
    auto* connectReq = new ConnectRequest{*deviceId, result_ptr, messenger};
    PostMessage(hwnd, WM_USER + 6, reinterpret_cast<WPARAM>(connectReq), 0);
  }
  else if (method_name == "disconnectDevice") {
    bluetoothHandler_->Disconnect();
    ClearBleRx();
    result->Success();
  }
  else if (method_name == "writeData") {
    // 发送数据
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    if (!args) {
      result->Error("INVALID_ARGUMENT", "Invalid arguments");
      return;
    }
    
    auto dataIt = args->find(flutter::EncodableValue("data"));
    if (dataIt == args->end()) {
      result->Error("INVALID_ARGUMENT", "data is required");
      return;
    }
    
    std::vector<uint8_t> data;
    if (const auto* asBytes = std::get_if<std::vector<uint8_t>>(&dataIt->second)) {
      data = *asBytes;
    } else if (const auto* dataList = std::get_if<flutter::EncodableList>(&dataIt->second)) {
      if (!EncodableListToByteVector(*dataList, data)) {
        result->Error("INVALID_ARGUMENT", "data list contains non-numeric elements");
        return;
      }
    } else {
      result->Error("INVALID_ARGUMENT", "data must be a byte list or Uint8List");
      return;
    }

    bool success = bluetoothHandler_->WriteData(data);
    result->Success(flutter::EncodableValue(success));
  }
  else if (method_name == "isConnected") {
    // 检查连接状态
    bool connected = bluetoothHandler_->IsConnected();
    result->Success(flutter::EncodableValue(connected));
  }
  else if (method_name == "getBondedDevices") {
    // 获取已配对设备
    auto devices = bluetoothHandler_->GetBondedDevices();
    flutter::EncodableList deviceList;
    for (const auto& device : devices) {
      flutter::EncodableMap deviceMap;
      deviceMap[flutter::EncodableValue("deviceId")] = flutter::EncodableValue(device.deviceId);
      deviceMap[flutter::EncodableValue("deviceName")] = flutter::EncodableValue(device.deviceName);
      deviceMap[flutter::EncodableValue("rssi")] = flutter::EncodableValue(device.rssi);
      deviceList.push_back(flutter::EncodableValue(deviceMap));
    }
    result->Success(flutter::EncodableValue(deviceList));
  }
  else {
    result->NotImplemented();
  }
}

#ifdef AGC_CLASSIC_BT_ENABLED
void FlutterWindow::ClearClassicBtRx() {
  std::lock_guard<std::mutex> lock(classic_bt_rx_mutex_);
  classic_bt_rx_pending_.clear();
  classic_bt_rx_posted_ = false;
}

void FlutterWindow::QueueClassicBtRx(HWND hwnd,
                                     flutter::BinaryMessenger* messenger,
                                     const std::vector<uint8_t>& data) {
  if (!hwnd || data.empty()) {
    return;
  }
  bool shouldPost = false;
  {
    std::lock_guard<std::mutex> lock(classic_bt_rx_mutex_);
    classic_bt_rx_pending_.insert(classic_bt_rx_pending_.end(), data.begin(), data.end());
    if (!classic_bt_rx_posted_) {
      classic_bt_rx_posted_ = true;
      shouldPost = true;
    }
  }
  if (shouldPost &&
      !PostMessage(hwnd, WM_USER + 14, 0, reinterpret_cast<LPARAM>(messenger))) {
    std::lock_guard<std::mutex> lock(classic_bt_rx_mutex_);
    classic_bt_rx_posted_ = false;
  }
}

void FlutterWindow::HandleClassicBluetoothMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {

  const std::string& method_name = call.method_name();
  auto engine = flutter_controller_->engine();
  if (!engine) {
    result->Error("UNAVAILABLE", "Flutter engine not available");
    return;
  }
  auto messenger = engine->messenger();
  
  if (method_name == "getPairedDevices") {
    // 获取已配对设备
    auto devices = classicBluetoothHandler_->GetPairedDevices();
    flutter::EncodableList deviceList;
    for (const auto& device : devices) {
      flutter::EncodableMap deviceMap;
      deviceMap[flutter::EncodableValue("name")] = flutter::EncodableValue(device.deviceName);
      deviceMap[flutter::EncodableValue("address")] = flutter::EncodableValue(device.deviceId);
      deviceList.push_back(flutter::EncodableValue(deviceMap));
    }
    result->Success(flutter::EncodableValue(deviceList));
  }
  else if (method_name == "startScan") {
    // 开始扫描
    HWND hwnd = GetHandle();
    classicBluetoothHandler_->SetMainThreadWindow(hwnd);
    bool success = classicBluetoothHandler_->StartScan(
        [this, messenger](const ClassicBtDeviceInfo& device) {
          // 使用 Windows 消息在主线程上发送设备发现事件（避免非平台线程调用平台通道）
          HWND hwnd = GetHandle();
          if (hwnd) {
            auto* deviceCopy = new ClassicBtDeviceInfo(device);
            PostMessage(hwnd, WM_USER + 12, reinterpret_cast<WPARAM>(deviceCopy),
                       reinterpret_cast<LPARAM>(messenger));
          }
        });
    
    result->Success(flutter::EncodableValue(success));
  }
  else if (method_name == "stopScan") {
    // 停止扫描
    classicBluetoothHandler_->StopScan();
    result->Success();
  }
  else if (method_name == "connect") {
    // 连接设备
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    if (!args) {
      result->Error("INVALID_ARGUMENT", "Invalid arguments");
      return;
    }
    
    auto addressIt = args->find(flutter::EncodableValue("address"));
    if (addressIt == args->end()) {
      result->Error("INVALID_ARGUMENT", "address is required");
      return;
    }
    
    const auto* address = std::get_if<std::string>(&addressIt->second);
    if (!address) {
      result->Error("INVALID_ARGUMENT", "address must be a string");
      return;
    }
    
    // 保存 result 用于异步操作
    auto result_ptr = result.release();
    
    // 确保窗口句柄已设置（用于配对对话框）
    HWND hwnd = GetHandle();
    if (hwnd) {
      classicBluetoothHandler_->SetMainThreadWindow(hwnd);
      std::wcout << L"[FlutterWindow] ✅ Set main thread window handle for pairing dialog: " << std::hex << hwnd << std::dec << std::endl;
    } else {
      std::wcout << L"[FlutterWindow] ⚠️ Window handle is null, pairing dialog may not appear" << std::endl;
    }
    
    // 注意：配对对话框需要在主线程显示
    // 但连接操作可以在工作线程执行
    // 我们将在ConnectDevice内部处理配对，配对会尝试在主线程执行
    ClearClassicBtRx();
    std::wcout << L"[FlutterWindow] 🔵 [SPP蓝牙] 准备连接设备: " << address->c_str() << std::endl;
    std::wcout << L"[FlutterWindow] 📋 当前线程ID: " << GetCurrentThreadId() << std::endl;
    
    // 在单独线程中执行连接（避免阻塞主线程）
    HWND hwndForPost = GetHandle();
    std::thread connect_thread([this, address = *address, result_ptr, messenger, hwndForPost]() {
      bool success = false;
      std::string errorMessage;
      try {
        std::wcout << L"[FlutterWindow] 🔵 [SPP蓝牙] 开始连接设备（工作线程）: " << address.c_str() << std::endl;
        std::wcout << L"[FlutterWindow] 📋 工作线程ID: " << GetCurrentThreadId() << std::endl;
        
        success = classicBluetoothHandler_->ConnectDevice(
            address,
            [hwndForPost, messenger](ClassicBtConnectionState state) {
              // 使用 Windows 消息在主线程上发送连接状态变化（避免非平台线程调用平台通道）
              try {
                if (hwndForPost) {
                  auto* connected = new bool(state == ClassicBtConnectionState::Connected);
                  PostMessage(hwndForPost, WM_USER + 13, reinterpret_cast<WPARAM>(connected),
                             reinterpret_cast<LPARAM>(messenger));
                }
              } catch (const std::exception& e) {
                std::wcout << L"[FlutterWindow] ❌ Exception in connection state callback: " << e.what() << std::endl;
              } catch (...) {
                std::wcout << L"[FlutterWindow] ❌ Unknown exception in connection state callback" << std::endl;
              }
            },
            [this, hwndForPost, messenger](const std::vector<uint8_t>& data) {
              try {
                QueueClassicBtRx(hwndForPost, messenger, data);
              } catch (const std::exception& e) {
                std::wcout << L"[FlutterWindow] ❌ Exception in data callback: " << e.what() << std::endl;
              } catch (...) {
                std::wcout << L"[FlutterWindow] ❌ Unknown exception in data callback" << std::endl;
              }
            });
        
        if (success) {
          std::wcout << L"[FlutterWindow] ✅ [SPP蓝牙] ConnectDevice返回true" << std::endl;
        } else {
          std::wcout << L"[FlutterWindow] ❌ [SPP蓝牙] ConnectDevice返回false" << std::endl;
          // 获取详细的错误信息
          std::string detailedError = classicBluetoothHandler_->GetLastConnectionError();
          if (!detailedError.empty()) {
            errorMessage = detailedError;
            std::wcout << L"[FlutterWindow] 📋 详细错误信息: " << detailedError.c_str() << std::endl;
          } else {
            errorMessage = "连接失败，请查看Windows控制台日志获取详细错误信息";
          }
        }
      } catch (const std::exception& e) {
        std::wcout << L"[FlutterWindow] ❌ Exception in ConnectDevice: " << e.what() << std::endl;
        success = false;
        errorMessage = std::string("异常: ") + e.what();
      } catch (...) {
        std::wcout << L"[FlutterWindow] ❌ Unknown exception in ConnectDevice" << std::endl;
        success = false;
        errorMessage = "未知异常";
      }
      
      // 返回结果：在主线程上回调 result（避免非平台线程回调导致不稳定/重复）
      if (hwndForPost && result_ptr) {
        struct ClassicBtConnectResult {
          flutter::MethodResult<flutter::EncodableValue>* result;
          bool success;
          std::string errorMessage;
        };
        auto* info = new ClassicBtConnectResult{result_ptr, success, errorMessage};
        PostMessage(hwndForPost, WM_USER + 15, reinterpret_cast<WPARAM>(info), 0);
      } else if (result_ptr) {
        // 兜底：如果没有窗口句柄，直接返回（不推荐，但避免泄漏）
        try {
          if (success) {
            result_ptr->Success(flutter::EncodableValue(true));
          } else {
            flutter::EncodableMap errorDetails;
            errorDetails[flutter::EncodableValue("message")] = flutter::EncodableValue(errorMessage);
            result_ptr->Error("CONNECTION_FAILED", errorMessage, flutter::EncodableValue(errorDetails));
          }
        } catch (...) {
        }
        delete result_ptr;
      }
    });
    
    connect_thread.detach();
  }
  else if (method_name == "disconnect") {
    classicBluetoothHandler_->Disconnect();
    ClearClassicBtRx();
    result->Success();
  }
  else if (method_name == "write") {
    // 发送数据
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    if (!args) {
      result->Error("INVALID_ARGUMENT", "Invalid arguments");
      return;
    }
    
    auto dataIt = args->find(flutter::EncodableValue("data"));
    if (dataIt == args->end()) {
      result->Error("INVALID_ARGUMENT", "data is required");
      return;
    }
    
    std::vector<uint8_t> data;
    if (const auto* asBytes = std::get_if<std::vector<uint8_t>>(&dataIt->second)) {
      data = *asBytes;
    } else if (const auto* dataList = std::get_if<flutter::EncodableList>(&dataIt->second)) {
      if (!EncodableListToByteVector(*dataList, data)) {
        result->Error("INVALID_ARGUMENT", "data list contains non-numeric elements");
        return;
      }
    } else {
      result->Error("INVALID_ARGUMENT", "data must be a byte list or Uint8List");
      return;
    }

    bool success = classicBluetoothHandler_->WriteData(data);
    result->Success(flutter::EncodableValue(success));
  }
  else {
    result->NotImplemented();
  }
}
#endif  // AGC_CLASSIC_BT_ENABLED
