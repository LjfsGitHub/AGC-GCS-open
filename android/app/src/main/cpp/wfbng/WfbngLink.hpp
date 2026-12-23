#ifndef FPV_VR_WFBNG_LINK_H
#define FPV_VR_WFBNG_LINK_H

#include <jni.h>
#include <list>
#include <map>
#include <atomic>
#include <chrono>
#include <mutex>
#include "wfb-ng/src/rx.hpp"
#include "devourer/src/WiFiDriver.h"

class WfbngLink{
public:
    WfbngLink(JNIEnv * env, jobject context, const char* keyPath);
    int run(JNIEnv *env,jobject androidContext, jint wifiChannel, jint bandWidth, jint fd);
    void initAgg();
    void stop(JNIEnv *env,jobject androidContext, jint fd);
    void cleanup();  // 显式清理 spdlog logger

    std::mutex agg_mutex;
    std::unique_ptr<Aggregator> video_aggregator;
    std::unique_ptr<Aggregator> mavlink_aggregator;

private:
    std::string keyPath;
    std::unique_ptr<WiFiDriver> wifi_driver;
    uint32_t video_channel_id_be;
    uint32_t mavlink_channel_id_be;
    std::map<int, std::unique_ptr<Rtl8812aDevice>> rtl_devices;
    
    // Statistics for data reception
    std::atomic<uint64_t> total_packets_received{0};
    std::atomic<uint64_t> valid_wfb_frames{0};
    std::atomic<uint64_t> video_packets{0};
    std::atomic<uint64_t> mavlink_packets{0};
    std::atomic<uint64_t> invalid_packets{0};
    std::chrono::steady_clock::time_point last_stats_log_time;

};

#endif //FPV_VR_WFBNG_LINK_H
