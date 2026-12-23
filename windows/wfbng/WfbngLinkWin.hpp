#ifndef RUNNER_WFBNGLINK_WIN_H_
#define RUNNER_WFBNGLINK_WIN_H_

#include <atomic>
#include <chrono>
#include <cstdint>
#include <map>
#include <memory>
#include <mutex>
#include <string>

struct libusb_device_handle;

#include "wfb-ng/src/rx.hpp"

class WiFiDriver;
class Rtl8812aDevice;

class WfbngLinkWin {
 public:
  explicit WfbngLinkWin(const std::string& key_path);
  ~WfbngLinkWin();

  void RefreshKey();
  int Run(int wifi_channel, int bandwidth_mhz, libusb_device_handle* handle);
  void Stop(libusb_device_handle* handle);
  void Cleanup();

  bool IsDeviceRunning(libusb_device_handle* handle) const;
  uint64_t VideoPacketsOut() const;

  std::mutex agg_mutex;
  std::unique_ptr<Aggregator> video_aggregator;
  std::unique_ptr<Aggregator> mavlink_aggregator;

 private:
  void InitAgg();

  std::string key_path_;
  std::unique_ptr<WiFiDriver> wifi_driver_;
  uint32_t video_channel_id_be_ = 0;
  uint32_t mavlink_channel_id_be_ = 0;
  std::map<intptr_t, std::unique_ptr<Rtl8812aDevice>> rtl_devices_;

  std::atomic<uint64_t> total_packets_received_{0};
  std::atomic<uint64_t> valid_wfb_frames_{0};
  std::atomic<uint64_t> video_packets_{0};
  std::atomic<uint64_t> mavlink_packets_{0};
  std::atomic<uint64_t> invalid_packets_{0};
  std::chrono::steady_clock::time_point last_stats_log_time_;
};

#endif  // RUNNER_WFBNGLINK_WIN_H_
