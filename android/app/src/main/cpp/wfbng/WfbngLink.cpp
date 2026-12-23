#include <jni.h>
#include "WfbngLink.hpp"
#include <string>
#include <android/log.h>

#include <iostream>
#include <span>
#include <list>
#include <cstdint>
#include <initializer_list>

#include <android/asset_manager.h>
#include <android/asset_manager_jni.h>

#include "libusb.h"
#include "devourer/src/logger.h"
#include "devourer/src/WiFiDriver.h"
#include "devourer/src/SelectedChannel.h"
#include "devourer/src/ParsedRadioPacket.h"
#include "devourer/src/FrameParser.h"
#include "wfb-ng/src/wifibroadcast.hpp"
#include "RxFrame.h"
#include <spdlog/sinks/android_sink.h>
#include <spdlog/spdlog.h>

// IEEE 802.11 header size (24 bytes)
static constexpr size_t IEEE80211_HEADER_SIZE = 24;

#include <sstream>
#include <iostream>
#include <iomanip>
#include <thread>
#include <atomic>
#include <chrono>

#define TAG "com.geehe.fpvue"

std::string uint8_to_hex_string(const uint8_t *v, const size_t s) {
    std::stringstream ss;
    ss << std::hex << std::setfill('0');
    for (int i = 0; i < s; i++) {
        ss << std::hex << std::setw(2) << static_cast<int>(v[i]);
    }
    return ss.str();
}

WfbngLink::WfbngLink(JNIEnv* env, jobject context, const char* keyPath) 
    : keyPath(keyPath ? keyPath : ""), last_stats_log_time(std::chrono::steady_clock::now()) {
    initAgg();
    // Create Android logger for spdlog
    Logger_t log = spdlog::android_logger_mt("WfbngLink", TAG);
    wifi_driver = std::make_unique<WiFiDriver>(log);
}

void WfbngLink::initAgg() {
    // TODO(geehe) Get that from the android UI.
    int video_client_port = 5600;
    int mavlink_client_port = 14550;
    std::string client_addr = "127.0.0.1";
    uint32_t link_id = 7669206 ; // sha1 hash of link_domain="default"
    uint8_t video_radio_port = 0;
    uint8_t mavlink_radio_port = 0x10;
    uint64_t epoch = 0;

    uint32_t video_channel_id_f = (link_id << 8) + video_radio_port;
    video_channel_id_be = htobe32(video_channel_id_f);
    uint32_t mavlink_channel_id_f = (link_id << 8) + mavlink_radio_port;
    mavlink_channel_id_be = htobe32(mavlink_channel_id_f);

    __android_log_print(ANDROID_LOG_INFO, TAG, "🔧 [WfbngLink] 创建视频Aggregator: %s:%d, keyPath=%s", 
                        client_addr.c_str(), video_client_port, keyPath.c_str());
    try {
        video_aggregator = std::make_unique<Aggregator>(client_addr, video_client_port, keyPath.c_str(), epoch, video_channel_id_f);
        __android_log_print(ANDROID_LOG_INFO, TAG, "✅ [WfbngLink] 视频Aggregator创建成功");
    } catch (const std::exception& e) {
        __android_log_print(ANDROID_LOG_ERROR, TAG, "❌ [WfbngLink] 视频Aggregator创建失败: %s", e.what());
        throw;
    }
    
    try {
        mavlink_aggregator = std::make_unique<Aggregator>(client_addr, mavlink_client_port, keyPath.c_str(), epoch, mavlink_channel_id_f);
        __android_log_print(ANDROID_LOG_INFO, TAG, "✅ [WfbngLink] MavlinkAggregator创建成功");
    } catch (const std::exception& e) {
        __android_log_print(ANDROID_LOG_ERROR, TAG, "❌ [WfbngLink] MavlinkAggregator创建失败: %s", e.what());
        throw;
    }
}

int WfbngLink::run(JNIEnv* env, jobject context, jint wifiChannel, jint bandWidth, jint fd) {
    int r;
    libusb_context *ctx = NULL;

    r = libusb_set_option(NULL, LIBUSB_OPTION_NO_DEVICE_DISCOVERY);

    r = libusb_init(&ctx);
    if (r < 0) {
        __android_log_print(ANDROID_LOG_ERROR, TAG, "Failed to init libusb.");
        return r;
    }

    // Open adapters
    struct libusb_device_handle *dev_handle;
    r = libusb_wrap_sys_device(ctx, (intptr_t) fd, &dev_handle);
    if (r < 0) {
        libusb_exit(ctx);
        return r;
    }

    /*Check if kernel driver attached*/
    if (libusb_kernel_driver_active(dev_handle, 0)) {
        r = libusb_detach_kernel_driver(dev_handle, 0); // detach driver
        __android_log_print(ANDROID_LOG_DEBUG, TAG, "libusb_detach_kernel_driver: %d", r);
    }
    r = libusb_claim_interface(dev_handle, 0);
    __android_log_print(ANDROID_LOG_DEBUG, TAG, "Creating driver and device for fd=%d", fd);

    rtl_devices.emplace(fd, wifi_driver->CreateRtlDevice(dev_handle));
    if (!rtl_devices.at(fd)) {
        __android_log_print(ANDROID_LOG_ERROR, TAG, "CreateRtlDevice error");
        return -1;
    }

    uint8_t* video_channel_id_be8 = reinterpret_cast<uint8_t *>(&video_channel_id_be);
    uint8_t* mavlink_channel_id_be8 = reinterpret_cast<uint8_t *>(&mavlink_channel_id_be);

    __android_log_print(ANDROID_LOG_INFO, TAG, "🚀 [WfbngLink] 准备启动数据包处理循环...");
    try {
        // Create a packet processor that will be called when packets are parsed
        auto packetProcessor = [this, video_channel_id_be8, mavlink_channel_id_be8](const ParsedRadioPacket &parsedPacket) {
            // Increment total packets received counter
            total_packets_received++;
            
            static int raw_packet_log_count = 0;
            if (raw_packet_log_count < 5 || (raw_packet_log_count % 1000 == 0)) {
                __android_log_print(ANDROID_LOG_DEBUG, TAG, "📥 [WfbngLink] 收到原始数据包: size=%zu", parsedPacket.data.size());
            }
            raw_packet_log_count++;
            
            if (parsedPacket.data.empty()) {
                invalid_packets++;
                return;
            }
            
            // Convert to span for RxFrame
            if (parsedPacket.data.empty()) {
                invalid_packets++;
                return;
            }
            // Create span from vector data
            // Note: std::span can be constructed from vector's data() and size()
            // We need to use const_cast because parsedPacket is const but RxFrame needs non-const span
            // This is safe because RxFrame only reads the data
            std::span<uint8_t> packetSpan(
                const_cast<uint8_t*>(parsedPacket.data.data()),
                parsedPacket.data.size()
            );
            RxFrame frame(packetSpan);
            
            if (!frame.IsValidWfbFrame()) {
                invalid_packets++;
                return;
            }
            
            // Valid WFB frame received
            valid_wfb_frames++;
            
            // TODO(geehe) Get data from libusb?
            int8_t rssi[4] = {1,1,1,1};
            uint32_t freq = 0;
            int8_t noise[4] = {1,1,1,1};
            uint8_t antenna[4] = {1,1,1,1};

            std::lock_guard<std::mutex> lock(agg_mutex);
            if (frame.MatchesChannelID(video_channel_id_be8)) {
                video_packets++;
                static int video_packet_log_count = 0;
                if (video_packet_log_count < 5 || (video_packet_log_count % 100 == 0)) {
                    __android_log_print(ANDROID_LOG_DEBUG, TAG, "📹 [WfbngLink] 处理视频包: size=%zu", 
                                        parsedPacket.data.size() - IEEE80211_HEADER_SIZE - 4);
                }
                video_packet_log_count++;
                // 诊断：检查video_aggregator是否为空
                if (video_aggregator == nullptr) {
                    __android_log_print(ANDROID_LOG_ERROR, TAG, "❌ [WfbngLink] video_aggregator为空，无法处理视频包！");
                } else {
                    video_aggregator->process_packet(parsedPacket.data.data() + IEEE80211_HEADER_SIZE, 
                        parsedPacket.data.size() - IEEE80211_HEADER_SIZE - 4, 0, antenna, rssi, noise, freq, 0, 0, NULL);
                }
            } else if (frame.MatchesChannelID(mavlink_channel_id_be8)) {
                mavlink_packets++;
                mavlink_aggregator->process_packet(parsedPacket.data.data() + IEEE80211_HEADER_SIZE, 
                    parsedPacket.data.size() - IEEE80211_HEADER_SIZE - 4, 0, antenna, rssi, noise, freq, 0, 0, NULL);
            }
            
            // Log statistics every 5 seconds
            auto now = std::chrono::steady_clock::now();
            auto elapsed = std::chrono::duration_cast<std::chrono::seconds>(now - last_stats_log_time).count();
            if (elapsed >= 5) {
                __android_log_print(ANDROID_LOG_INFO, TAG, 
                    "📊 [数据接收统计] 总包数=%llu, 有效WFB帧=%llu, 视频包=%llu, Mavlink包=%llu, 无效包=%llu",
                    (unsigned long long)total_packets_received.load(),
                    (unsigned long long)valid_wfb_frames.load(),
                    (unsigned long long)video_packets.load(),
                    (unsigned long long)mavlink_packets.load(),
                    (unsigned long long)invalid_packets.load());
                last_stats_log_time = now;
            }
        };
        // Convert bandwidth (20 or 40) to ChannelWidth_t enum
        ChannelWidth_t channelWidth = (bandWidth == 40) ? CHANNEL_WIDTH_40 : CHANNEL_WIDTH_20;
        __android_log_print(ANDROID_LOG_INFO, TAG, "🎯 [WfbngLink] 调用 Rtl8812aDevice::Init()，信道=%d，带宽=%d MHz", wifiChannel, bandWidth);
        rtl_devices.at(fd)->Init(packetProcessor, SelectedChannel{
                .Channel = static_cast<uint8_t>(wifiChannel),
                .ChannelOffset = 0,
                .ChannelWidth = channelWidth,
        });
        __android_log_print(ANDROID_LOG_WARN, TAG, "⚠️ [WfbngLink] Rtl8812aDevice::Init() 已返回（这不应该发生，因为它是无限循环）");
    } catch (const std::runtime_error& error) {
        __android_log_print(ANDROID_LOG_ERROR, TAG,
                            "runtime_error: %s", error.what());
        return -1;
    }

    __android_log_print(ANDROID_LOG_DEBUG, TAG, "Init done, releasing...");

    r = libusb_release_interface(dev_handle, 0);
    __android_log_print(ANDROID_LOG_DEBUG, TAG, "libusb_release_interface: %d", r);

    libusb_exit(ctx);
    return 0;
}

void WfbngLink::cleanup() {
    // 显式清理 spdlog logger，避免 "logger already exists" 错误
    try {
        spdlog::drop("WfbngLink");
        __android_log_print(ANDROID_LOG_DEBUG, TAG, "✅ [WfbngLink] spdlog logger 已清理");
    } catch (const std::exception& e) {
        __android_log_print(ANDROID_LOG_WARN, TAG, "⚠️ [WfbngLink] 清理 spdlog logger 失败: %s", e.what());
    }
}

void WfbngLink::stop(JNIEnv* env, jobject context, jint fd) {
    // 查找要停止的设备
    auto it = rtl_devices.find(fd);
    if (it == rtl_devices.end()) {
        __android_log_print(ANDROID_LOG_DEBUG, TAG, "📡 [WfbngLink] 设备 fd=%d 不存在，无需停止", fd);
        return;
    }
    
    __android_log_print(ANDROID_LOG_INFO, TAG, "📡 [WfbngLink] 准备停止设备 fd=%d", fd);
    
    // 注意：Rtl8812aDevice::Init() 运行在无限循环中
    // 当设备从 map 中删除时，unique_ptr 会自动销毁 Rtl8812aDevice 对象
    // 但销毁过程需要时间，我们需要等待一段时间确保线程退出
    // 
    // 由于 Rtl8812aDevice 的循环会检查 _device 和 _logger 的有效性，
    // 当对象被销毁时，这些检查会失败，循环会自然退出
    
    // 先释放设备（这会触发 Rtl8812aDevice 的析构函数）
    // 注意：不要立即删除，而是先释放，让线程有时间退出
    std::unique_ptr<Rtl8812aDevice> device_to_destroy = std::move(it->second);
    
    // 从 map 中删除设备引用（这样其他代码就不会再访问它）
    rtl_devices.erase(it);
    
    // 等待一段时间，让线程有机会检测到对象被销毁并退出
    // 注意：这不能保证线程完全退出，但可以减少崩溃的可能性
    std::this_thread::sleep_for(std::chrono::milliseconds(200));
    
    // 现在显式释放设备（触发析构函数）
    // 由于已经从 map 中删除，其他代码不会再访问它
    device_to_destroy.reset();
    
    // 再等待一段时间，确保析构函数完成
    std::this_thread::sleep_for(std::chrono::milliseconds(100));
    
    __android_log_print(ANDROID_LOG_INFO, TAG, "✅ [WfbngLink] 设备 fd=%d 已停止", fd);
}


//----------------------------------------------------JAVA bindings---------------------------------------------------------------
inline jlong jptr(WfbngLink *wfbngLinkN) {
    return reinterpret_cast<intptr_t>(wfbngLinkN);
}
inline WfbngLink *native(jlong ptr) {
    return reinterpret_cast<WfbngLink *>(ptr);
}

inline std::list<int> toList(JNIEnv *env, jobject list) {
    // Get the class and method IDs for java.util.List and its methods
    jclass listClass = env->GetObjectClass(list);
    jmethodID sizeMethod = env->GetMethodID(listClass, "size", "()I");
    jmethodID getMethod = env->GetMethodID(listClass, "get", "(I)Ljava/lang/Object;");
    // Method ID to get int value from Integer object
    jclass integerClass = env->FindClass("java/lang/Integer");
    jmethodID intValueMethod = env->GetMethodID(integerClass, "intValue", "()I");

    // Get the size of the list
    jint size = env->CallIntMethod(list, sizeMethod);

    // Create a C++ list to store the elements
    std::list<int> res;

    // Iterate over the list and add elements to the C++ list
    for (int i = 0; i < size; ++i) {
        // Get the element at index i
        jobject element = env->CallObjectMethod(list, getMethod, i);
        // Convert the element to int
        jint value = env->CallIntMethod(element, intValueMethod);
        // Add the element to the C++ list
        res.push_back(value);
    }

    return res;
}


extern "C" JNIEXPORT jlong JNICALL
Java_com_agc_groundcontrol_ipc_wfb_WfbNgLink_nativeInitialize(JNIEnv *env, jclass clazz,
                                                        jobject context, jstring keyPathStr) {
    const char* keyPath = nullptr;
    if (keyPathStr != nullptr) {
        keyPath = env->GetStringUTFChars(keyPathStr, nullptr);
    }
    auto* p = new WfbngLink(env, context, keyPath);
    if (keyPath != nullptr) {
        env->ReleaseStringUTFChars(keyPathStr, keyPath);
    }
    return jptr(p);
}

extern "C" JNIEXPORT void JNICALL
Java_com_agc_groundcontrol_ipc_wfb_WfbNgLink_nativeRun(JNIEnv * env, jclass clazz,jlong wfbngLinkN,jobject androidContext, jint wifiChannel, jint bandWidth, jint fd){
    native(wfbngLinkN)->run(env,androidContext, wifiChannel, bandWidth, fd);
}

extern "C" JNIEXPORT void JNICALL
Java_com_agc_groundcontrol_ipc_wfb_WfbNgLink_nativeStop(JNIEnv * env, jclass clazz,jlong wfbngLinkN,jobject androidContext, jint fd){
    native(wfbngLinkN)->stop(env,androidContext, fd);
}

extern "C" JNIEXPORT void JNICALL
Java_com_agc_groundcontrol_ipc_wfb_WfbNgLink_nativeCallBack(JNIEnv *env, jclass clazz, jobject wfbStatChangedI, jlong wfbngLinkN) {
    if (native(wfbngLinkN)->video_aggregator == nullptr) {
        return;
    }
    auto aggregator = native(wfbngLinkN)->video_aggregator.get();

    jclass jClassExtendsIWfbStatChangedI= env->GetObjectClass(wfbStatChangedI);
    jclass jcStats = env->FindClass("com/agc/groundcontrol/ipc/wfb/WfbNGStats");
    if(jcStats==nullptr){
        return;
    }
    jmethodID jcStatsConstructor = env->GetMethodID(jcStats, "<init>", "(IIIIIIII)V");
    if(jcStatsConstructor==nullptr){
        return;
    }
    auto stats=env->NewObject(jcStats,jcStatsConstructor,
                              (jint)aggregator->count_p_all,
                              (jint)aggregator->count_p_dec_err,
                              (jint)aggregator->count_p_dec_ok,
                              (jint)aggregator->count_p_fec_recovered,
                              (jint)aggregator->count_p_lost,
                              (jint)aggregator->count_p_bad,
                              (jint)aggregator->count_p_override,
                              (jint)aggregator->count_p_outgoing);
    if(stats==nullptr){
        return;
    }
    jmethodID onStatsChanged = env->GetMethodID(jClassExtendsIWfbStatChangedI, "onWfbNgStatsChanged", "(Lcom/agc/groundcontrol/ipc/wfb/WfbNGStats;)V");
    if(onStatsChanged==nullptr){
        return;
    }
    env->CallVoidMethod(wfbStatChangedI,onStatsChanged,stats);
    aggregator->clear_stats();
}

extern "C"
JNIEXPORT void JNICALL
Java_com_agc_groundcontrol_ipc_wfb_WfbNgLink_nativeRefreshKey(JNIEnv * env, jclass clazz,jlong wfbngLinkN) {
    native(wfbngLinkN)->initAgg();
}

extern "C"
JNIEXPORT void JNICALL
Java_com_agc_groundcontrol_ipc_wfb_WfbNgLink_nativeCleanup(JNIEnv *env, jclass clazz, jlong wfbngLinkN) {
    native(wfbngLinkN)->cleanup();
}

// Adaptive link and FEC configuration methods (参考 PixelPilot)
extern "C"
JNIEXPORT void JNICALL
Java_com_agc_groundcontrol_ipc_wfb_WfbNgLink_nativeSetAdaptiveLinkEnabled(JNIEnv *env, jclass clazz, jlong wfbngLinkN, jboolean enabled) {
    // TODO: 实现自适应链路启用/禁用
    // 参考 PixelPilot: link->adaptive_link_enabled = enabled;
    __android_log_print(ANDROID_LOG_DEBUG, TAG, "nativeSetAdaptiveLinkEnabled: %s", enabled ? "true" : "false");
}

extern "C"
JNIEXPORT void JNICALL
Java_com_agc_groundcontrol_ipc_wfb_WfbNgLink_nativeSetTxPower(JNIEnv *env, jclass clazz, jlong wfbngLinkN, jint power) {
    // TODO: 实现TX功率设置
    // 参考 PixelPilot: link->rtl_devices.at(link->current_fd)->SetTxPower(power);
    __android_log_print(ANDROID_LOG_DEBUG, TAG, "nativeSetTxPower: %d", power);
}

extern "C"
JNIEXPORT void JNICALL
Java_com_agc_groundcontrol_ipc_wfb_WfbNgLink_nativeSetUseFec(JNIEnv *env, jclass clazz, jlong wfbngLinkN, jint use) {
    // TODO: 实现FEC启用/禁用
    // 参考 PixelPilot: link->fec.setEnabled(use);
    __android_log_print(ANDROID_LOG_DEBUG, TAG, "nativeSetUseFec: %d", use);
}

extern "C"
JNIEXPORT void JNICALL
Java_com_agc_groundcontrol_ipc_wfb_WfbNgLink_nativeSetUseLdpc(JNIEnv *env, jclass clazz, jlong wfbngLinkN, jint use) {
    // TODO: 实现LDPC启用/禁用
    // 参考 PixelPilot: link->ldpc_enabled = (use != 0);
    __android_log_print(ANDROID_LOG_DEBUG, TAG, "nativeSetUseLdpc: %d", use);
}

extern "C"
JNIEXPORT void JNICALL
Java_com_agc_groundcontrol_ipc_wfb_WfbNgLink_nativeSetUseStbc(JNIEnv *env, jclass clazz, jlong wfbngLinkN, jint use) {
    // TODO: 实现STBC启用/禁用
    // 参考 PixelPilot: link->stbc_enabled = (use != 0);
    __android_log_print(ANDROID_LOG_DEBUG, TAG, "nativeSetUseStbc: %d", use);
}

extern "C"
JNIEXPORT void JNICALL
Java_com_agc_groundcontrol_ipc_wfb_WfbNgLink_nativeSetFecThresholds(JNIEnv *env, jclass clazz, jlong wfbngLinkN, 
    jint lostTo5, jint recTo4, jint recTo3, jint recTo2, jint recTo1) {
    // TODO: 实现FEC阈值设置
    // 参考 PixelPilot: link->fec_lost_to_5 = lostTo5; etc.
    __android_log_print(ANDROID_LOG_DEBUG, TAG, "nativeSetFecThresholds: lostTo5=%d, recTo4=%d, recTo3=%d, recTo2=%d, recTo1=%d", 
        lostTo5, recTo4, recTo3, recTo2, recTo1);
}