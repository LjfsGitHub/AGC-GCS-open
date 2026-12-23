#ifndef RUNNER_VIRTUAL_SERIAL_BRIDGE_HANDLER_H_
#define RUNNER_VIRTUAL_SERIAL_BRIDGE_HANDLER_H_

#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>

#include <flutter/event_channel.h>
#include <flutter/event_sink.h>
#include <flutter/event_stream_handler_functions.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <atomic>
#include <condition_variable>
#include <deque>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

/// Windows 虚拟/物理 COM 口读写，供 4G 数传字节透传桥接。
class VirtualSerialBridgeHandler {
 public:
  void Register(flutter::BinaryMessenger* messenger);
  void Shutdown();
  void SetMainWindow(HWND hwnd);
  /// 处理 PostMessage 回到 UI 线程的异步 open/close 结果。
  bool DispatchMainThreadMessage(UINT message, WPARAM wparam);

 private:
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  bool ProbePort(const std::string& port_name, int baud_rate);
  bool PortExists(const std::string& port_name);
  bool IsCom0comInstalled();
  std::vector<std::string> ListComPorts();
  bool GetCom0comPair(std::string* port_a, std::string* port_b);
  bool OpenPort(const std::string& port_name, int baud_rate,
                bool reset_on_connect, std::string* error,
                std::string* error_code);
  bool ReopenPort(const std::string& port_name, int baud_rate,
                  std::string* error, std::string* error_code);
  void ClosePort();
  void ClosePortUnlocked();
  bool WritePort(const std::vector<uint8_t>& data, std::string* error);

  void ReadLoop();
  void EmitBytes(const std::vector<uint8_t>& data);
  void WriteLoop();
  void StartWriteLoop();
  void StopWriteLoop();

  struct PendingWrite {
    std::vector<uint8_t> data;
    flutter::MethodResult<flutter::EncodableValue>* result = nullptr;
    HWND hwnd = nullptr;
  };

  static std::wstring NormalizePortPath(const std::string& port_name);

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  std::unique_ptr<flutter::EventChannel<flutter::EncodableValue>> event_channel_;
  std::shared_ptr<flutter::EventSink<flutter::EncodableValue>> event_sink_;

  HANDLE port_handle_ = INVALID_HANDLE_VALUE;
  HWND hwnd_ = nullptr;
  std::atomic<bool> read_running_{false};
  std::thread read_thread_;
  std::atomic<bool> write_running_{false};
  std::thread write_thread_;
  std::mutex port_mutex_;
  std::mutex sink_mutex_;
  std::mutex io_mutex_;
  std::mutex inbound_mutex_;
  std::vector<uint8_t> pending_inbound_;
  bool inbound_message_posted_ = false;
  std::mutex write_queue_mutex_;
  std::condition_variable write_queue_cv_;
  std::deque<PendingWrite> write_queue_;
};

#endif  // RUNNER_VIRTUAL_SERIAL_BRIDGE_HANDLER_H_
