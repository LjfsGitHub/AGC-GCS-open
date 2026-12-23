#include "virtual_serial_bridge_handler.h"

#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>

#include <algorithm>
#include <cstring>
#include <sstream>

namespace {

constexpr UINT kSerialBridgeOpenResultMsg = WM_USER + 16;
constexpr UINT kSerialBridgeCloseResultMsg = WM_USER + 17;
constexpr UINT kSerialBridgeWriteResultMsg = WM_USER + 18;
constexpr UINT kSerialBridgeDataMsg = WM_USER + 19;

struct SerialBridgeOpenResult {
  flutter::MethodResult<flutter::EncodableValue>* result;
  bool success;
  std::string error_code;
  std::string error;
};

struct SerialBridgeWriteResult {
  flutter::MethodResult<flutter::EncodableValue>* result;
  bool success;
  std::string error;
};

}  // namespace

void VirtualSerialBridgeHandler::SetMainWindow(HWND hwnd) {
  hwnd_ = hwnd;
}

bool VirtualSerialBridgeHandler::DispatchMainThreadMessage(UINT message,
                                                           WPARAM wparam) {
  if (message == kSerialBridgeDataMsg) {
    std::vector<uint8_t> data;
    {
      std::lock_guard<std::mutex> lock(inbound_mutex_);
      data.swap(pending_inbound_);
      inbound_message_posted_ = false;
    }
    if (!data.empty()) {
      std::shared_ptr<flutter::EventSink<flutter::EncodableValue>> sink;
      {
        std::lock_guard<std::mutex> lock(sink_mutex_);
        sink = event_sink_;
      }
      if (sink) {
        sink->Success(flutter::EncodableValue(data));
      }
    }
    return true;
  }
  if (message == kSerialBridgeOpenResultMsg) {
    auto* info = reinterpret_cast<SerialBridgeOpenResult*>(wparam);
    if (!info || !info->result) {
      delete info;
      return true;
    }
    auto* result = info->result;
    try {
      if (info->success) {
        result->Success(flutter::EncodableValue(true));
      } else {
        const std::string& code =
            info->error_code.empty() ? "OPEN_FAILED" : info->error_code;
        result->Error(code, info->error);
      }
    } catch (...) {
    }
    delete info;
    return true;
  }
  if (message == kSerialBridgeCloseResultMsg) {
    auto* result =
        reinterpret_cast<flutter::MethodResult<flutter::EncodableValue>*>(
            wparam);
    if (result) {
      try {
        result->Success(flutter::EncodableValue(true));
      } catch (...) {
      }
      delete result;
    }
    return true;
  }
  if (message == kSerialBridgeWriteResultMsg) {
    auto* info = reinterpret_cast<SerialBridgeWriteResult*>(wparam);
    if (!info || !info->result) {
      delete info;
      return true;
    }
    auto* result = info->result;
    try {
      if (info->success) {
        result->Success(flutter::EncodableValue(true));
      } else {
        result->Error("WRITE_FAILED", info->error);
      }
    } catch (...) {
    }
    delete info;
    return true;
  }
  return false;
}

namespace {

std::string Win32OpenErrorMessage(DWORD err, const std::string& port_name) {
  std::ostringstream oss;
  switch (err) {
    case ERROR_FILE_NOT_FOUND:
    case ERROR_PATH_NOT_FOUND:
      oss << "Port " << port_name << " not found (Win32 " << err << ")";
      break;
    case ERROR_ACCESS_DENIED:
      oss << "Port " << port_name << " access denied (Win32 " << err << ")";
      break;
    default:
      oss << "CreateFile failed: " << err;
      break;
  }
  return oss.str();
}

std::string Win32OpenErrorCode(DWORD err) {
  switch (err) {
    case ERROR_FILE_NOT_FOUND:
    case ERROR_PATH_NOT_FOUND:
      return "PORT_NOT_FOUND";
    case ERROR_ACCESS_DENIED:
      return "ACCESS_DENIED";
    default:
      return "OPEN_FAILED";
  }
}

}  // namespace

std::wstring VirtualSerialBridgeHandler::NormalizePortPath(
    const std::string& port_name) {
  std::string upper = port_name;
  std::transform(upper.begin(), upper.end(), upper.begin(),
                 [](unsigned char c) { return static_cast<char>(std::toupper(c)); });
  if (upper.rfind("\\\\.\\", 0) == 0) {
    return std::wstring(port_name.begin(), port_name.end());
  }
  if (upper.rfind("COM", 0) == 0) {
    return L"\\\\.\\" + std::wstring(port_name.begin(), port_name.end());
  }
  return std::wstring(port_name.begin(), port_name.end());
}

void VirtualSerialBridgeHandler::Register(flutter::BinaryMessenger* messenger) {
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "com.agc.groundcontrol/virtual_serial_bridge",
      &flutter::StandardMethodCodec::GetInstance());

  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    HandleMethodCall(call, std::move(result));
  });

  event_channel_ = std::make_unique<flutter::EventChannel<flutter::EncodableValue>>(
      messenger, "com.agc.groundcontrol/virtual_serial_bridge/data",
      &flutter::StandardMethodCodec::GetInstance());

  auto handler =
      std::make_unique<flutter::StreamHandlerFunctions<flutter::EncodableValue>>(
          [this](const flutter::EncodableValue*,
                 std::unique_ptr<flutter::EventSink<flutter::EncodableValue>>&& events)
              -> std::unique_ptr<
                  flutter::StreamHandlerError<flutter::EncodableValue>> {
            std::lock_guard<std::mutex> lock(sink_mutex_);
            event_sink_ = std::shared_ptr<flutter::EventSink<flutter::EncodableValue>>(
                events.release(),
                [](flutter::EventSink<flutter::EncodableValue>* p) { delete p; });
            return nullptr;
          },
          [this](const flutter::EncodableValue*)
              -> std::unique_ptr<
                  flutter::StreamHandlerError<flutter::EncodableValue>> {
            std::lock_guard<std::mutex> lock(sink_mutex_);
            event_sink_.reset();
            return nullptr;
          });

  event_channel_->SetStreamHandler(std::move(handler));
  StartWriteLoop();
}

void VirtualSerialBridgeHandler::Shutdown() {
  StopWriteLoop();
  ClosePort();
  {
    std::lock_guard<std::mutex> lock(inbound_mutex_);
    pending_inbound_.clear();
    inbound_message_posted_ = false;
  }
  std::lock_guard<std::mutex> lock(sink_mutex_);
  event_sink_.reset();
  event_channel_.reset();
  channel_.reset();
}

void VirtualSerialBridgeHandler::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();

  if (method == "probePort") {
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    if (!args) {
      result->Error("INVALID_ARGUMENT", "Expected map");
      return;
    }
    auto port_it = args->find(flutter::EncodableValue("portName"));
    auto baud_it = args->find(flutter::EncodableValue("baudRate"));
    if (port_it == args->end()) {
      result->Error("INVALID_ARGUMENT", "portName required");
      return;
    }
    const auto* port = std::get_if<std::string>(&port_it->second);
    if (!port || port->empty()) {
      result->Error("INVALID_ARGUMENT", "portName must be non-empty string");
      return;
    }
    int baud = 115200;
    if (baud_it != args->end()) {
      if (const auto* b = std::get_if<int32_t>(&baud_it->second)) {
        baud = static_cast<int>(*b);
      }
    }
    result->Success(flutter::EncodableValue(ProbePort(*port, baud)));
    return;
  }

  if (method == "openPort") {
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    if (!args) {
      result->Error("INVALID_ARGUMENT", "Expected map");
      return;
    }
    auto port_it = args->find(flutter::EncodableValue("portName"));
    auto baud_it = args->find(flutter::EncodableValue("baudRate"));
    if (port_it == args->end()) {
      result->Error("INVALID_ARGUMENT", "portName required");
      return;
    }
    const auto* port = std::get_if<std::string>(&port_it->second);
    if (!port || port->empty()) {
      result->Error("INVALID_ARGUMENT", "portName must be non-empty string");
      return;
    }
    int baud = 115200;
    if (baud_it != args->end()) {
      if (const auto* b = std::get_if<int32_t>(&baud_it->second)) {
        baud = static_cast<int>(*b);
      }
    }
    bool reset_on_connect = false;
    auto reset_it = args->find(flutter::EncodableValue("resetOnConnect"));
    if (reset_it != args->end()) {
      if (const auto* flag = std::get_if<bool>(&reset_it->second)) {
        reset_on_connect = *flag;
      }
    }
    const HWND hwnd = hwnd_;
    auto* result_ptr = result.release();
    std::thread([this, port_name = *port, baud, reset_on_connect, hwnd,
                 result_ptr]() {
      std::string error;
      std::string error_code;
      const bool ok =
          OpenPort(port_name, baud, reset_on_connect, &error, &error_code);
      if (hwnd) {
        auto* info = new SerialBridgeOpenResult{
            result_ptr, ok, error_code, error};
        PostMessage(hwnd, kSerialBridgeOpenResultMsg,
                    reinterpret_cast<WPARAM>(info), 0);
        return;
      }
      if (result_ptr) {
        try {
          if (ok) {
            result_ptr->Success(flutter::EncodableValue(true));
          } else {
            result_ptr->Error(
                error_code.empty() ? "OPEN_FAILED" : error_code, error);
          }
        } catch (...) {
        }
        delete result_ptr;
      }
    }).detach();
    return;
  }

  if (method == "reopenPort") {
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    if (!args) {
      result->Error("INVALID_ARGUMENT", "Expected map");
      return;
    }
    auto port_it = args->find(flutter::EncodableValue("portName"));
    auto baud_it = args->find(flutter::EncodableValue("baudRate"));
    if (port_it == args->end()) {
      result->Error("INVALID_ARGUMENT", "portName required");
      return;
    }
    const auto* port = std::get_if<std::string>(&port_it->second);
    if (!port || port->empty()) {
      result->Error("INVALID_ARGUMENT", "portName must be non-empty string");
      return;
    }
    int baud = 115200;
    if (baud_it != args->end()) {
      if (const auto* b = std::get_if<int32_t>(&baud_it->second)) {
        baud = static_cast<int>(*b);
      }
    }
    const HWND hwnd = hwnd_;
    auto* result_ptr = result.release();
    std::thread([this, port_name = *port, baud, hwnd, result_ptr]() {
      std::string error;
      std::string error_code;
      const bool ok = ReopenPort(port_name, baud, &error, &error_code);
      if (hwnd) {
        auto* info = new SerialBridgeOpenResult{
            result_ptr, ok, error_code, error};
        PostMessage(hwnd, kSerialBridgeOpenResultMsg,
                    reinterpret_cast<WPARAM>(info), 0);
        return;
      }
      if (result_ptr) {
        try {
          if (ok) {
            result_ptr->Success(flutter::EncodableValue(true));
          } else {
            result_ptr->Error(
                error_code.empty() ? "OPEN_FAILED" : error_code, error);
          }
        } catch (...) {
        }
        delete result_ptr;
      }
    }).detach();
    return;
  }

  if (method == "isCom0comInstalled") {
    result->Success(flutter::EncodableValue(IsCom0comInstalled()));
    return;
  }

  if (method == "portExists") {
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    if (!args) {
      result->Error("INVALID_ARGUMENT", "Expected map");
      return;
    }
    auto port_it = args->find(flutter::EncodableValue("portName"));
    if (port_it == args->end()) {
      result->Error("INVALID_ARGUMENT", "portName required");
      return;
    }
    const auto* port = std::get_if<std::string>(&port_it->second);
    if (!port || port->empty()) {
      result->Error("INVALID_ARGUMENT", "portName must be non-empty string");
      return;
    }
    result->Success(flutter::EncodableValue(PortExists(*port)));
    return;
  }

  if (method == "listComPorts") {
    const auto ports = ListComPorts();
    flutter::EncodableList list;
    list.reserve(ports.size());
    for (const auto& p : ports) {
      list.push_back(flutter::EncodableValue(p));
    }
    result->Success(flutter::EncodableValue(list));
    return;
  }

  if (method == "getCom0comPair") {
    std::string port_a;
    std::string port_b;
    if (GetCom0comPair(&port_a, &port_b)) {
      flutter::EncodableMap map;
      map[flutter::EncodableValue("portA")] = flutter::EncodableValue(port_a);
      map[flutter::EncodableValue("portB")] = flutter::EncodableValue(port_b);
      result->Success(flutter::EncodableValue(map));
    } else {
      result->Success(flutter::EncodableValue());
    }
    return;
  }

  if (method == "closePort") {
    const HWND hwnd = hwnd_;
    auto* result_ptr = result.release();
    std::thread([this, hwnd, result_ptr]() {
      ClosePort();
      if (hwnd) {
        PostMessage(hwnd, kSerialBridgeCloseResultMsg,
                    reinterpret_cast<WPARAM>(result_ptr), 0);
        return;
      }
      if (result_ptr) {
        try {
          result_ptr->Success(flutter::EncodableValue(true));
        } catch (...) {
        }
        delete result_ptr;
      }
    }).detach();
    return;
  }

  if (method == "write") {
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    if (!args) {
      result->Error("INVALID_ARGUMENT", "Expected map");
      return;
    }
    auto data_it = args->find(flutter::EncodableValue("data"));
    if (data_it == args->end()) {
      result->Error("INVALID_ARGUMENT", "data required");
      return;
    }
    const auto* bytes = std::get_if<std::vector<uint8_t>>(&data_it->second);
    if (!bytes) {
      result->Error("INVALID_ARGUMENT", "data must be Uint8List");
      return;
    }
    const HWND hwnd = hwnd_;
    auto* result_ptr = result.release();
    {
      std::lock_guard<std::mutex> lock(write_queue_mutex_);
      write_queue_.push_back(PendingWrite{*bytes, result_ptr, hwnd});
    }
    write_queue_cv_.notify_one();
    return;
  }

  if (method == "isOpen") {
    std::lock_guard<std::mutex> lock(port_mutex_);
    result->Success(flutter::EncodableValue(port_handle_ != INVALID_HANDLE_VALUE));
    return;
  }

  result->NotImplemented();
}

bool VirtualSerialBridgeHandler::ProbePort(const std::string& port_name,
                                           int baud_rate) {
  std::string error;
  std::string error_code;
  if (!OpenPort(port_name, baud_rate, false, &error, &error_code)) {
    return false;
  }
  ClosePort();
  return true;
}

bool VirtualSerialBridgeHandler::PortExists(const std::string& port_name) {
  const std::wstring path = NormalizePortPath(port_name);
  HANDLE handle = CreateFileW(path.c_str(), GENERIC_READ, 0, nullptr,
                              OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
  if (handle == INVALID_HANDLE_VALUE) {
    return false;
  }
  CloseHandle(handle);
  return true;
}

bool VirtualSerialBridgeHandler::IsCom0comInstalled() {
  auto file_exists = [](const std::wstring& path) {
    return GetFileAttributesW(path.c_str()) != INVALID_FILE_ATTRIBUTES;
  };

  wchar_t pf86[MAX_PATH];
  const DWORD len =
      GetEnvironmentVariableW(L"ProgramFiles(x86)", pf86, MAX_PATH);
  if (len > 0 && len < MAX_PATH) {
    std::wstring path = std::wstring(pf86) + L"\\com0com\\setupc.exe";
    if (file_exists(path)) {
      return true;
    }
  }

  if (file_exists(L"C:\\Program Files (x86)\\com0com\\setupc.exe")) {
    return true;
  }

  // 驱动已加载且配对存在时，setupc 路径可能因安装方式不同而找不到。
  std::string port_a;
  std::string port_b;
  return GetCom0comPair(&port_a, &port_b);
}

bool VirtualSerialBridgeHandler::GetCom0comPair(std::string* port_a,
                                              std::string* port_b) {
  if (!port_a || !port_b) {
    return false;
  }
  port_a->clear();
  port_b->clear();

  HKEY key = nullptr;
  if (RegOpenKeyExW(HKEY_LOCAL_MACHINE, L"HARDWARE\\DEVICEMAP\\SERIALCOMM", 0,
                    KEY_READ, &key) != ERROR_SUCCESS) {
    return false;
  }

  auto read_port = [&](const wchar_t* value_name, std::string* out) -> bool {
    wchar_t data[512];
    DWORD data_len = static_cast<DWORD>(sizeof(data));
    DWORD type = 0;
    const LONG rc =
        RegGetValueW(key, nullptr, value_name, RRF_RT_REG_SZ, &type,
                     data, &data_len);
    if (rc != ERROR_SUCCESS || type != REG_SZ) {
      return false;
    }
    const int len = WideCharToMultiByte(CP_UTF8, 0, data, -1, nullptr, 0,
                                        nullptr, nullptr);
    if (len <= 1) {
      return false;
    }
    out->assign(static_cast<size_t>(len - 1), '\0');
    WideCharToMultiByte(CP_UTF8, 0, data, -1, out->data(), len, nullptr,
                        nullptr);
    return !out->empty();
  };

  const bool ok_a = read_port(L"\\Device\\com0com10", port_a);
  const bool ok_b = read_port(L"\\Device\\com0com20", port_b);
  RegCloseKey(key);
  return ok_a && ok_b;
}

std::vector<std::string> VirtualSerialBridgeHandler::ListComPorts() {
  std::vector<std::string> ports;
  HKEY key = nullptr;
  if (RegOpenKeyExW(HKEY_LOCAL_MACHINE, L"HARDWARE\\DEVICEMAP\\SERIALCOMM", 0,
                    KEY_READ, &key) != ERROR_SUCCESS) {
    return ports;
  }
  DWORD index = 0;
  wchar_t value_name[256];
  BYTE data[512];
  while (true) {
    DWORD value_name_len = static_cast<DWORD>(std::size(value_name));
    DWORD data_len = static_cast<DWORD>(sizeof(data));
    DWORD type = 0;
    const LONG rc = RegEnumValueW(key, index++, value_name, &value_name_len,
                                  nullptr, &type, data, &data_len);
    if (rc == ERROR_NO_MORE_ITEMS) {
      break;
    }
    if (rc != ERROR_SUCCESS || type != REG_SZ) {
      continue;
    }
    const wchar_t* wstr = reinterpret_cast<const wchar_t*>(data);
    const int len = WideCharToMultiByte(CP_UTF8, 0, wstr, -1, nullptr, 0,
                                        nullptr, nullptr);
    if (len <= 1) {
      continue;
    }
    std::string port(static_cast<size_t>(len - 1), '\0');
    WideCharToMultiByte(CP_UTF8, 0, wstr, -1, port.data(), len, nullptr,
                        nullptr);
    ports.push_back(std::move(port));
  }
  RegCloseKey(key);
  std::sort(ports.begin(), ports.end(), [](const std::string& a,
                                           const std::string& b) {
    auto num = [](const std::string& s) -> int {
      if (s.size() > 3 && (s[0] == 'C' || s[0] == 'c') &&
          (s[1] == 'O' || s[1] == 'o') &&
          (s[2] == 'M' || s[2] == 'm')) {
        try {
          return std::stoi(s.substr(3));
        } catch (...) {
          return 99999;
        }
      }
      return 99999;
    };
    return num(a) < num(b);
  });
  return ports;
}

bool VirtualSerialBridgeHandler::OpenPort(const std::string& port_name,
                                          int baud_rate,
                                          bool reset_on_connect,
                                          std::string* error,
                                          std::string* error_code) {
  std::lock_guard<std::mutex> lock(io_mutex_);
  ClosePortUnlocked();

  const std::wstring path = NormalizePortPath(port_name);
  // 物理 USB-VCP 在部分驱动上对 Overlapped 写入不稳定，使用同步句柄 + 读超时轮询。
  HANDLE handle = CreateFileW(
      path.c_str(), GENERIC_READ | GENERIC_WRITE, 0, nullptr, OPEN_EXISTING,
      FILE_ATTRIBUTE_NORMAL, nullptr);
  if (handle == INVALID_HANDLE_VALUE) {
    const DWORD err = GetLastError();
    if (error) {
      *error = Win32OpenErrorMessage(err, port_name);
    }
    if (error_code) {
      *error_code = Win32OpenErrorCode(err);
    }
    return false;
  }

  DCB dcb{};
  dcb.DCBlength = sizeof(DCB);
  if (!GetCommState(handle, &dcb)) {
    if (error) {
      *error = "GetCommState failed: " + std::to_string(GetLastError());
    }
    CloseHandle(handle);
    return false;
  }

  dcb.BaudRate = static_cast<DWORD>(baud_rate > 0 ? baud_rate : 115200);
  dcb.ByteSize = 8;
  dcb.Parity = NOPARITY;
  dcb.StopBits = ONESTOPBIT;
  dcb.fBinary = TRUE;
  dcb.fParity = FALSE;
  dcb.fOutxCtsFlow = FALSE;
  dcb.fOutxDsrFlow = FALSE;
  dcb.fAbortOnError = FALSE;
  dcb.fDtrControl = DTR_CONTROL_ENABLE;
  dcb.fRtsControl = RTS_CONTROL_ENABLE;
  if (!SetCommState(handle, &dcb)) {
    if (error) {
      *error = "SetCommState failed: " + std::to_string(GetLastError());
    }
    CloseHandle(handle);
    return false;
  }

  SetupComm(handle, 8192, 8192);

  COMMTIMEOUTS timeouts{};
  // 读超时语义（MSDN）：ReadFile 在「读满请求长度」或「超时到期」时返回。
  // 旧值是 ReadTotalTimeoutConstant = 80，而 ReadFile 请求 4096 字节；一帧 MSP
  // 响应只有十几字节、永远读不满，于是每次读取都要等满 80ms 才返回 —— 等于给
  // 每条 MSP 请求叠加 80ms 固定延迟。实测 RTT 稳定在 93ms，姿态因此只能跑到
  // ~10Hz，切页时几十条请求要等好几秒。
  // 改为 1ms：有数据时最多晚 1ms 返回，无数据时阻塞 1ms（不忙等、不依赖
  // Sleep 的系统定时器精度）。80ms → 1ms，对应姿态 10Hz → 20Hz 且切页显著变快。
  timeouts.ReadIntervalTimeout = MAXDWORD;
  timeouts.ReadTotalTimeoutMultiplier = 0;
  timeouts.ReadTotalTimeoutConstant = 1;
  timeouts.WriteTotalTimeoutMultiplier = 0;
  timeouts.WriteTotalTimeoutConstant = 1000;
  SetCommTimeouts(handle, &timeouts);

  PurgeComm(handle, PURGE_RXCLEAR | PURGE_TXCLEAR);

  if (reset_on_connect) {
    EscapeCommFunction(handle, CLRDTR);
    EscapeCommFunction(handle, CLRRTS);
    Sleep(80);
    EscapeCommFunction(handle, SETDTR);
    EscapeCommFunction(handle, SETRTS);
    Sleep(80);
  } else {
    EscapeCommFunction(handle, SETDTR);
    EscapeCommFunction(handle, SETRTS);
  }

  {
    std::lock_guard<std::mutex> port_lock(port_mutex_);
    port_handle_ = handle;
    read_running_.store(true);
  }

  read_thread_ = std::thread([this]() { ReadLoop(); });
  return true;
}

bool VirtualSerialBridgeHandler::ReopenPort(const std::string& port_name,
                                            int baud_rate,
                                            std::string* error,
                                            std::string* error_code) {
  return OpenPort(port_name, baud_rate, false, error, error_code);
}

void VirtualSerialBridgeHandler::ClosePort() {
  std::lock_guard<std::mutex> lock(io_mutex_);
  ClosePortUnlocked();
}

void VirtualSerialBridgeHandler::ClosePortUnlocked() {
  read_running_.store(false);
  HANDLE to_close = INVALID_HANDLE_VALUE;
  {
    std::lock_guard<std::mutex> lock(port_mutex_);
    if (port_handle_ != INVALID_HANDLE_VALUE) {
      to_close = port_handle_;
      port_handle_ = INVALID_HANDLE_VALUE;
    }
  }
  if (to_close != INVALID_HANDLE_VALUE) {
    PurgeComm(to_close, PURGE_RXABORT | PURGE_TXABORT);
    CloseHandle(to_close);
  }
  if (read_thread_.joinable()) {
    read_thread_.join();
  }
}

bool VirtualSerialBridgeHandler::WritePort(const std::vector<uint8_t>& data,
                                           std::string* error) {
  if (data.empty()) {
    return true;
  }
  std::lock_guard<std::mutex> io_lock(io_mutex_);
  std::lock_guard<std::mutex> lock(port_mutex_);
  if (port_handle_ == INVALID_HANDLE_VALUE) {
    if (error) {
      *error = "port not open";
    }
    return false;
  }

  DWORD comm_errors = 0;
  COMSTAT stat{};
  ClearCommError(port_handle_, &comm_errors, &stat);

  DWORD written = 0;
  if (!WriteFile(port_handle_, data.data(), static_cast<DWORD>(data.size()),
                 &written, nullptr)) {
    if (error) {
      *error = "WriteFile failed: " + std::to_string(GetLastError());
    }
    return false;
  }
  if (written != data.size()) {
    if (error) {
      *error = "WriteFile short write: " + std::to_string(written) + "/" +
               std::to_string(data.size());
    }
    return false;
  }
  return true;
}

void VirtualSerialBridgeHandler::StartWriteLoop() {
  if (write_running_.exchange(true)) {
    return;
  }
  write_thread_ = std::thread([this]() { WriteLoop(); });
}

void VirtualSerialBridgeHandler::StopWriteLoop() {
  write_running_.store(false);
  write_queue_cv_.notify_all();
  if (write_thread_.joinable()) {
    write_thread_.join();
  }
}

void VirtualSerialBridgeHandler::WriteLoop() {
  while (true) {
    PendingWrite pending;
    {
      std::unique_lock<std::mutex> lock(write_queue_mutex_);
      write_queue_cv_.wait(lock, [this]() {
        return !write_running_.load() || !write_queue_.empty();
      });
      if (write_queue_.empty()) {
        if (!write_running_.load()) {
          break;
        }
        continue;
      }
      pending = std::move(write_queue_.front());
      write_queue_.pop_front();
    }

    std::string error;
    const bool ok = WritePort(pending.data, &error);
    auto* info =
        new SerialBridgeWriteResult{pending.result, ok, std::move(error)};
    if (pending.hwnd &&
        PostMessage(pending.hwnd, kSerialBridgeWriteResultMsg,
                    reinterpret_cast<WPARAM>(info), 0)) {
      continue;
    }
    delete pending.result;
    delete info;
  }
}

void VirtualSerialBridgeHandler::ReadLoop() {
  std::vector<uint8_t> buffer(4096);
  while (read_running_.load()) {
    HANDLE handle = INVALID_HANDLE_VALUE;
    {
      std::lock_guard<std::mutex> lock(port_mutex_);
      if (port_handle_ == INVALID_HANDLE_VALUE) {
        break;
      }
      handle = port_handle_;
    }

    DWORD read_count = 0;
    if (!ReadFile(handle, buffer.data(), static_cast<DWORD>(buffer.size()),
                  &read_count, nullptr)) {
      const DWORD err = GetLastError();
      if (!read_running_.load() || err == ERROR_OPERATION_ABORTED) {
        break;
      }
      Sleep(10);
      continue;
    }
    if (read_count > 0) {
      EmitBytes(std::vector<uint8_t>(buffer.begin(),
                                     buffer.begin() + read_count));
    } else {
      // 无数据：显式让出 1ms。
      //
      // ReadFile 的 1ms 总超时在多数 USB-VCP 驱动上会阻塞到超时，但部分驱动
      // （尤其蓝牙虚拟串口、部分 CH340 版本）会立刻返回 0 字节，此时本循环
      // 会退化成每秒数十万次的忙等 —— 弱机上表现为"一个线程常驻 Running、
      // 单核 40%+"。这里补 1ms 让出，最坏情况给 MSP 往返增加 1ms，
      // 换来空闲时 CPU 归零。
      Sleep(1);
    }
  }
}

void VirtualSerialBridgeHandler::EmitBytes(const std::vector<uint8_t>& data) {
  if (data.empty()) {
    return;
  }
  const HWND hwnd = hwnd_;
  if (!hwnd) {
    return;
  }
  bool should_post = false;
  {
    std::lock_guard<std::mutex> lock(inbound_mutex_);
    pending_inbound_.insert(pending_inbound_.end(), data.begin(), data.end());
    if (!inbound_message_posted_) {
      inbound_message_posted_ = true;
      should_post = true;
    }
  }
  if (should_post &&
      !PostMessage(hwnd, kSerialBridgeDataMsg, 0, 0)) {
    std::lock_guard<std::mutex> lock(inbound_mutex_);
    pending_inbound_.clear();
    inbound_message_posted_ = false;
  }
}
