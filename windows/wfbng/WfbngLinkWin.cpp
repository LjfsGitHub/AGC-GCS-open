#include <spdlog/sinks/stdout_color_sinks.h>
#include <spdlog/spdlog.h>

#include "WfbngLinkWin.hpp"

#include <libusb-1.0/libusb.h>

#include <cstdio>
#include <thread>

#include "RxFrame.h"
#include "devourer/src/ParsedRadioPacket.h"
#include "devourer/src/SelectedChannel.h"
#include "devourer/src/Rtl8812aDevice.h"
#include "devourer/src/WiFiDriver.h"

static constexpr size_t kIeee80211HeaderSize = 24;
static const char* kTag = "WfbngLinkWin";

WfbngLinkWin::WfbngLinkWin(const std::string& key_path)
    : key_path_(key_path),
      last_stats_log_time_(std::chrono::steady_clock::now()) {
  InitAgg();
  Logger_t log = spdlog::stdout_color_mt("WfbngLinkWin");
  wifi_driver_ = std::make_unique<WiFiDriver>(log);
}

WfbngLinkWin::~WfbngLinkWin() {
  Cleanup();
}

void WfbngLinkWin::InitAgg() {
  const int video_client_port = 5600;
  const int mavlink_client_port = 14550;
  const std::string client_addr = "127.0.0.1";
  const uint32_t link_id = 7669206;
  const uint8_t video_radio_port = 0;
  const uint8_t mavlink_radio_port = 0x10;
  const uint64_t epoch = 0;

  const uint32_t video_channel_id_f = (link_id << 8) + video_radio_port;
  video_channel_id_be_ = htobe32(video_channel_id_f);
  const uint32_t mavlink_channel_id_f = (link_id << 8) + mavlink_radio_port;
  mavlink_channel_id_be_ = htobe32(mavlink_channel_id_f);

  video_aggregator = std::make_unique<Aggregator>(
      client_addr, video_client_port, key_path_.c_str(), epoch, video_channel_id_f);
  mavlink_aggregator = std::make_unique<Aggregator>(
      client_addr, mavlink_client_port, key_path_.c_str(), epoch,
      mavlink_channel_id_f);
}

void WfbngLinkWin::RefreshKey() {
  video_aggregator.reset();
  mavlink_aggregator.reset();
  InitAgg();
}

int WfbngLinkWin::Run(int wifi_channel, int bandwidth_mhz,
                      libusb_device_handle* dev_handle) {
  if (!dev_handle) {
    return -1;
  }

  const intptr_t device_key = reinterpret_cast<intptr_t>(dev_handle);

  if (libusb_kernel_driver_active(dev_handle, 0) == 1) {
    libusb_detach_kernel_driver(dev_handle, 0);
  }
  const int claim = libusb_claim_interface(dev_handle, 0);
  if (claim != 0) {
    fprintf(stderr, "[%s] libusb_claim_interface failed: %d\n", kTag, claim);
    return claim;
  }

  rtl_devices_.emplace(device_key, wifi_driver_->CreateRtlDevice(dev_handle));
  if (!rtl_devices_.at(device_key)) {
    fprintf(stderr, "[%s] CreateRtlDevice failed\n", kTag);
    return -1;
  }

  auto* video_channel_id_be8 = reinterpret_cast<uint8_t*>(&video_channel_id_be_);
  auto* mavlink_channel_id_be8 =
      reinterpret_cast<uint8_t*>(&mavlink_channel_id_be_);

  auto packet_processor =
      [this, video_channel_id_be8,
       mavlink_channel_id_be8](const ParsedRadioPacket& parsed_packet) {
        total_packets_received_++;
        if (parsed_packet.data.empty()) {
          invalid_packets_++;
          return;
        }

        std::span<uint8_t> packet_span(
            const_cast<uint8_t*>(parsed_packet.data.data()),
            parsed_packet.data.size());
        RxFrame frame(packet_span);
        if (!frame.IsValidWfbFrame()) {
          invalid_packets_++;
          return;
        }
        valid_wfb_frames_++;

        int8_t rssi[4] = {1, 1, 1, 1};
        uint32_t freq = 0;
        int8_t noise[4] = {1, 1, 1, 1};
        uint8_t antenna[4] = {1, 1, 1, 1};

        std::lock_guard<std::mutex> lock(agg_mutex);
        if (frame.MatchesChannelID(video_channel_id_be8)) {
          video_packets_++;
          if (video_aggregator) {
            video_aggregator->process_packet(
                parsed_packet.data.data() + kIeee80211HeaderSize,
                parsed_packet.data.size() - kIeee80211HeaderSize - 4, 0,
                antenna, rssi, noise, freq, 0, 0, NULL);
          }
        } else if (frame.MatchesChannelID(mavlink_channel_id_be8)) {
          mavlink_packets_++;
          if (mavlink_aggregator) {
            mavlink_aggregator->process_packet(
                parsed_packet.data.data() + kIeee80211HeaderSize,
                parsed_packet.data.size() - kIeee80211HeaderSize - 4, 0,
                antenna, rssi, noise, freq, 0, 0, NULL);
          }
        }

        const auto now = std::chrono::steady_clock::now();
        const auto elapsed = std::chrono::duration_cast<std::chrono::seconds>(
                                 now - last_stats_log_time_)
                                 .count();
        if (elapsed >= 5) {
          fprintf(stderr,
                  "[%s] stats total=%llu valid=%llu video=%llu mavlink=%llu "
                  "invalid=%llu\n",
                  kTag, (unsigned long long)total_packets_received_.load(),
                  (unsigned long long)valid_wfb_frames_.load(),
                  (unsigned long long)video_packets_.load(),
                  (unsigned long long)mavlink_packets_.load(),
                  (unsigned long long)invalid_packets_.load());
          last_stats_log_time_ = now;
        }
      };

  const ChannelWidth_t channel_width =
      (bandwidth_mhz == 40) ? CHANNEL_WIDTH_40 : CHANNEL_WIDTH_20;
  rtl_devices_.at(device_key)
      ->Init(packet_processor,
             SelectedChannel{.Channel = static_cast<uint8_t>(wifi_channel),
                             .ChannelOffset = 0,
                             .ChannelWidth = channel_width});
  return 0;
}

void WfbngLinkWin::Stop(libusb_device_handle* handle) {
  if (!handle) {
    return;
  }
  const intptr_t device_key = reinterpret_cast<intptr_t>(handle);
  auto it = rtl_devices_.find(device_key);
  if (it == rtl_devices_.end()) {
    return;
  }
  std::unique_ptr<Rtl8812aDevice> device_to_destroy = std::move(it->second);
  rtl_devices_.erase(it);
  std::this_thread::sleep_for(std::chrono::milliseconds(200));
  device_to_destroy.reset();
  std::this_thread::sleep_for(std::chrono::milliseconds(100));
  libusb_release_interface(handle, 0);
}

void WfbngLinkWin::Cleanup() {
  rtl_devices_.clear();
  video_aggregator.reset();
  mavlink_aggregator.reset();
  try {
    spdlog::drop("WfbngLinkWin");
  } catch (...) {
  }
}

bool WfbngLinkWin::IsDeviceRunning(libusb_device_handle* handle) const {
  if (!handle) {
    return false;
  }
  const intptr_t device_key = reinterpret_cast<intptr_t>(handle);
  return rtl_devices_.find(device_key) != rtl_devices_.end();
}

uint64_t WfbngLinkWin::VideoPacketsOut() const {
  if (!video_aggregator) {
    return 0;
  }
  return video_aggregator->count_p_outgoing;
}
