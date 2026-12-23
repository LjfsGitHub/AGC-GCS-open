#include "openipc_handler.h"

#include <windows.h>

#include <shlobj.h>

#include <atomic>
#include <cstdio>
#include <filesystem>
#include <map>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

#ifdef AGC_HAVE_OPENIPC_WFB
#ifndef _WINSOCKAPI_
#define _WINSOCKAPI_
#endif
#include <winsock2.h>
#include <libusb-1.0/libusb.h>
#include "../wfbng/WfbngLinkWin.hpp"
#endif

namespace {

std::string WideToUtf8(const std::wstring& wide) {
  if (wide.empty()) {
    return {};
  }
  const int len =
      WideCharToMultiByte(CP_UTF8, 0, wide.c_str(), -1, nullptr, 0, nullptr, nullptr);
  if (len <= 0) {
    return {};
  }
  std::string out(static_cast<size_t>(len - 1), '\0');
  WideCharToMultiByte(CP_UTF8, 0, wide.c_str(), -1, out.data(), len, nullptr, nullptr);
  return out;
}

std::wstring Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) {
    return {};
  }
  const int len = MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), -1, nullptr, 0);
  if (len <= 0) {
    return {};
  }
  std::wstring out(static_cast<size_t>(len - 1), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), -1, out.data(), len);
  return out;
}

std::filesystem::path DefaultGsKeyPath() {
  PWSTR roaming = nullptr;
  std::filesystem::path base;
  if (SUCCEEDED(SHGetKnownFolderPath(FOLDERID_RoamingAppData, 0, nullptr, &roaming)) &&
      roaming) {
    base = std::filesystem::path(roaming) / L"AGC";
    CoTaskMemFree(roaming);
  } else {
    base = std::filesystem::path(L".") / L"AGC";
  }
  std::error_code ec;
  std::filesystem::create_directories(base, ec);
  return base / L"gs.key";
}

std::filesystem::path BundledGsKeyPath() {
  wchar_t exe_path[MAX_PATH] = {};
  const DWORD len = GetModuleFileNameW(nullptr, exe_path, MAX_PATH);
  if (len == 0 || len >= MAX_PATH) {
    return {};
  }
  return std::filesystem::path(exe_path).parent_path() / L"data" /
         L"flutter_assets" / L"assets" / L"gs.key";
}

bool EnsureGsKeyExists(const std::filesystem::path& target) {
  std::error_code ec;
  if (std::filesystem::is_regular_file(target, ec)) {
    return true;
  }

  const std::filesystem::path bundled = BundledGsKeyPath();
  ec.clear();
  if (bundled.empty() || !std::filesystem::is_regular_file(bundled, ec)) {
    return false;
  }

  ec.clear();
  std::filesystem::copy_file(
      bundled, target, std::filesystem::copy_options::none, ec);
  if (ec) {
    fprintf(stderr, "[OpenIpc] failed to copy bundled gs.key to %s: %s\n",
            target.string().c_str(), ec.message().c_str());
    return false;
  }

  fprintf(stderr, "[OpenIpc] copied bundled gs.key to %s\n",
          target.string().c_str());
  return true;
}

int ParseBandwidthMhz(const std::string& bandwidth) {
  if (bandwidth.find("40") != std::string::npos) {
    return 40;
  }
  return 20;
}

std::string CodecToUdpUri(const std::string& codec) {
  if (codec == "h264") {
    return "udp://127.0.0.1:5600";
  }
  return "udp265://127.0.0.1:5600";
}

}  // namespace

struct OpenIpcHandler::Impl {
#ifdef AGC_HAVE_OPENIPC_WFB
  std::unique_ptr<WfbngLinkWin> link;
  libusb_context* usb_ctx = nullptr;
  struct DeviceSession {
    libusb_device_handle* handle = nullptr;
    std::thread worker;
    bool running = false;
  };
  std::map<std::string, DeviceSession> sessions;
  std::mutex mutex;
  int wifi_channel = 36;
  int bandwidth_mhz = 20;
  std::string codec = "h265";
  std::filesystem::path gs_key_path = DefaultGsKeyPath();
#endif
};

bool OpenIpcHandler::IsNativeStackAvailable() {
#ifdef AGC_HAVE_OPENIPC_WFB
  return true;
#else
  return false;
#endif
}

OpenIpcHandler::OpenIpcHandler() : impl_(std::make_unique<Impl>()) {}

OpenIpcHandler::~OpenIpcHandler() {
#ifdef AGC_HAVE_OPENIPC_WFB
  std::lock_guard<std::mutex> lock(impl_->mutex);
  for (auto& entry : impl_->sessions) {
    entry.second.running = false;
    if (impl_->link && entry.second.handle) {
      impl_->link->Stop(entry.second.handle);
    }
    if (entry.second.worker.joinable()) {
      entry.second.worker.join();
    }
    if (entry.second.handle) {
      libusb_close(entry.second.handle);
      entry.second.handle = nullptr;
    }
  }
  impl_->sessions.clear();
  if (impl_->link) {
    impl_->link->Cleanup();
    impl_->link.reset();
  }
  if (impl_->usb_ctx) {
    libusb_exit(impl_->usb_ctx);
    impl_->usb_ctx = nullptr;
  }
#endif
}

void OpenIpcHandler::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
#ifndef AGC_HAVE_OPENIPC_WFB
  result->Error("OPENIPC_UNAVAILABLE",
                "Windows OpenIPC WFB-NG native stack was not built. Install "
                "libsodium (vcpkg) and rebuild.");
  return;
#else
  const std::string& method = call.method_name();

  if (method == "initOpenIpcResources") {
    std::lock_guard<std::mutex> lock(impl_->mutex);
    if (!impl_->usb_ctx) {
      if (libusb_init(&impl_->usb_ctx) != 0) {
        result->Success(flutter::EncodableValue(false));
        return;
      }
    }
    if (!EnsureGsKeyExists(impl_->gs_key_path)) {
      fprintf(stderr,
              "[OpenIpc] gs.key missing at %s and bundled default key is "
              "unavailable (see docs/OPENIPC_WINDOWS_GUIDE.md)\n",
              impl_->gs_key_path.string().c_str());
      result->Success(flutter::EncodableValue(false));
      return;
    }
    if (!impl_->link) {
      impl_->link = std::make_unique<WfbngLinkWin>(impl_->gs_key_path.string());
    }
    result->Success(flutter::EncodableValue(true));
    return;
  }

  if (method == "getWfbNgLinkStatus") {
    flutter::EncodableMap status;
    bool running = false;
    uint64_t outgoing = 0;
    {
      std::lock_guard<std::mutex> lock(impl_->mutex);
      for (const auto& entry : impl_->sessions) {
        if (entry.second.running) {
          running = true;
          break;
        }
      }
      if (impl_->link) {
        outgoing = impl_->link->VideoPacketsOut();
      }
    }
    status[flutter::EncodableValue("isStarted")] =
        flutter::EncodableValue(running);
    status[flutter::EncodableValue("packetsOutgoing")] =
        flutter::EncodableValue(static_cast<int64_t>(outgoing));
    result->Success(flutter::EncodableValue(status));
    return;
  }

  if (method == "restartWfbNgLink") {
    std::lock_guard<std::mutex> lock(impl_->mutex);
    for (auto& entry : impl_->sessions) {
      entry.second.running = false;
      if (impl_->link && entry.second.handle) {
        impl_->link->Stop(entry.second.handle);
      }
      if (entry.second.worker.joinable()) {
        entry.second.worker.join();
      }
      // 与 stopVideo / 析构保持一致：必须 libusb_close，否则每次重启
      // 都会漏掉一个 USB 设备句柄与已 claim 的接口（sessions.clear()
      // 只销毁结构体，不关底层句柄）。
      if (entry.second.handle) {
        libusb_close(entry.second.handle);
        entry.second.handle = nullptr;
      }
    }
    impl_->sessions.clear();
    if (impl_->link) {
      impl_->link->RefreshKey();
    }
    result->Success(flutter::EncodableValue(true));
    return;
  }

  if (method == "stopVideo") {
    std::lock_guard<std::mutex> lock(impl_->mutex);
    for (auto& entry : impl_->sessions) {
      entry.second.running = false;
      if (impl_->link && entry.second.handle) {
        impl_->link->Stop(entry.second.handle);
      }
      if (entry.second.worker.joinable()) {
        entry.second.worker.join();
      }
      if (entry.second.handle) {
        libusb_close(entry.second.handle);
        entry.second.handle = nullptr;
      }
    }
    impl_->sessions.clear();
    result->Success(flutter::EncodableValue(true));
    return;
  }

  if (method == "startVideo") {
    int channel = impl_->wifi_channel;
    int bandwidth_mhz = impl_->bandwidth_mhz;
    std::string codec = impl_->codec;
    if (call.arguments()) {
      const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
      if (args) {
        auto get_int = [&](const char* key, int fallback) {
          auto it = args->find(flutter::EncodableValue(key));
          if (it == args->end()) {
            return fallback;
          }
          if (const auto* v = std::get_if<int32_t>(&it->second)) {
            return static_cast<int>(*v);
          }
          if (const auto* v = std::get_if<int64_t>(&it->second)) {
            return static_cast<int>(*v);
          }
          return fallback;
        };
        auto get_str = [&](const char* key, const std::string& fallback) {
          auto it = args->find(flutter::EncodableValue(key));
          if (it == args->end()) {
            return fallback;
          }
          if (const auto* v = std::get_if<std::string>(&it->second)) {
            return *v;
          }
          return fallback;
        };
        channel = get_int("channel", channel);
        bandwidth_mhz =
            ParseBandwidthMhz(get_str("bandwidth", std::to_string(bandwidth_mhz)));
        codec = get_str("codec", codec);
      }
    }

    libusb_device** list = nullptr;
    const ssize_t count = libusb_get_device_list(impl_->usb_ctx, &list);
    if (count < 0) {
      result->Error("USB_ENUM_FAILED", "libusb_get_device_list failed");
      return;
    }

    libusb_device_handle* opened = nullptr;
    std::string opened_id;
    for (ssize_t i = 0; i < count; ++i) {
      libusb_device_descriptor desc{};
      if (libusb_get_device_descriptor(list[i], &desc) != 0) {
        continue;
      }
      if (desc.idVendor != 0x0bda) {
        continue;
      }
      if (desc.idProduct != 0x8812 && desc.idProduct != 0x881a &&
          desc.idProduct != 0x881b && desc.idProduct != 0x881c) {
        continue;
      }
      libusb_device_handle* handle = nullptr;
      if (libusb_open(list[i], &handle) != 0 || !handle) {
        continue;
      }
      opened = handle;
      opened_id = "usb-" + std::to_string(desc.idVendor) + ":" +
                  std::to_string(desc.idProduct);
      break;
    }
    libusb_free_device_list(list, 1);

    if (!opened) {
      result->Success(flutter::EncodableValue(flutter::EncodableMap{
          {flutter::EncodableValue("success"), flutter::EncodableValue(false)},
          {flutter::EncodableValue("error"),
           flutter::EncodableValue(
               "No RTL8812AU USB adapter found. Install Zadig WinUSB driver.")},
      }));
      return;
    }

    {
      std::lock_guard<std::mutex> lock(impl_->mutex);
      impl_->wifi_channel = channel;
      impl_->bandwidth_mhz = bandwidth_mhz;
      impl_->codec = codec;
      if (!impl_->link) {
        impl_->link =
            std::make_unique<WfbngLinkWin>(impl_->gs_key_path.string());
      }

      for (auto& entry : impl_->sessions) {
        entry.second.running = false;
        if (entry.second.handle) {
          impl_->link->Stop(entry.second.handle);
        }
        if (entry.second.worker.joinable()) {
          entry.second.worker.join();
        }
        if (entry.second.handle) {
          libusb_close(entry.second.handle);
        }
      }
      impl_->sessions.clear();

      auto emplaced = impl_->sessions.emplace(
          opened_id, Impl::DeviceSession{});
      Impl::DeviceSession& session = emplaced.first->second;
      session.handle = opened;
      session.running = true;
      WfbngLinkWin* link_ptr = impl_->link.get();
      const int ch = channel;
      const int bw = bandwidth_mhz;
      bool* running_flag = &session.running;
      session.worker = std::thread([link_ptr, opened, ch, bw, running_flag]() {
        link_ptr->Run(ch, bw, opened);
        *running_flag = false;
      });
    }

    const std::string relay_uri = CodecToUdpUri(codec);
    result->Success(flutter::EncodableValue(flutter::EncodableMap{
        {flutter::EncodableValue("success"), flutter::EncodableValue(true)},
        {flutter::EncodableValue("mode"), flutter::EncodableValue("relay")},
        {flutter::EncodableValue("rtspUrl"), flutter::EncodableValue(relay_uri)},
    }));
    return;
  }

  result->NotImplemented();
#endif
}
