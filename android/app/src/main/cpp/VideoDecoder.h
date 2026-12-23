//
// Created by gaeta on 2024-04-01.
//

#ifndef FPVUE_VIDEODECODER_H
#define FPVUE_VIDEODECODER_H

#include <android/native_window.h>
#include <media/NdkMediaCodec.h>
#include <android/log.h>
#include <jni.h>
#include <iostream>
#include <thread>
#include <atomic>
#include <queue>
#include <mutex>
#include <condition_variable>
#include <memory>
#include "helper/TimeHelper.hpp"
#include "NALU/NALU.hpp"
#include "NALU/KeyFrameFinder.hpp"

struct DecodingInfo{
    std::chrono::steady_clock::time_point lastCalculation=std::chrono::steady_clock::now();
    long nNALU=0;
    long nNALUSFeeded=0;
    long nDecodedFrames=0;
    float currentFPS=0;
    float currentKiloBitsPerSecond=0;
    float avgParsingTime_ms=0;
    float avgWaitForInputBTime_ms=0;
    float avgDecodingTime_ms=0;
    bool operator==(const DecodingInfo& d2)const{
        return nNALU==d2.nNALU && nNALUSFeeded==d2.nNALUSFeeded && currentFPS==d2.currentFPS &&
               currentKiloBitsPerSecond==d2.currentKiloBitsPerSecond && avgParsingTime_ms==d2.avgParsingTime_ms &&
               avgWaitForInputBTime_ms==d2.avgWaitForInputBTime_ms && avgDecodingTime_ms==d2.avgDecodingTime_ms;
    }
    bool operator !=(const DecodingInfo& d2)const{
        return !(*this==d2);
    }
};
struct VideoRatio{
    int width=0;
    int height=0;
    bool operator==(const VideoRatio& b)const{
        return width==b.width && height==b.height;
    }
    bool operator !=(const VideoRatio& b)const{
        return !(*this==b);
    }
};

// 帧缓冲池：管理解码后的帧
struct FrameBuffer {
    ssize_t bufferIndex; // MediaCodec缓冲区索引
    AMediaCodecBufferInfo bufferInfo; // 缓冲区信息
    int64_t presentationTimeUs; // 显示时间戳
    std::chrono::steady_clock::time_point decodeTime; // 解码时间
    bool isKeyFrame; // 是否为关键帧
    bool rendered = false; // 是否已渲染
    
    FrameBuffer(ssize_t idx, const AMediaCodecBufferInfo& info, int64_t pts, bool keyFrame)
        : bufferIndex(idx), bufferInfo(info), presentationTimeUs(pts), 
          decodeTime(std::chrono::steady_clock::now()), isKeyFrame(keyFrame) {}
};

// 动态跳帧策略
struct DynamicSkipStrategy {
    int baseSkipRatio = 1; // 基础跳帧率（1=不跳帧，2=跳50%，3=跳66%，4=跳75%，10=跳90%）
    int consecutiveFramesProcessed = 0; // 连续处理的帧数
    float currentFPS = 0.0f; // 当前帧率
    float targetFPS = 60.0f; // 目标帧率
    int64_t avgFrameAgeUs = 0; // 平均帧年龄（微秒）
    bool outputQueueCongested = false; // 输出队列是否拥堵
    
    // 根据当前状态动态计算跳帧率
    int calculateSkipRatio() const {
        if (outputQueueCongested) {
            // 严重拥堵：90%跳帧率
            if (consecutiveFramesProcessed > 30) {
                return 10;
            }
            // 中等拥堵：75%跳帧率
            if (consecutiveFramesProcessed > 15) {
                return 4;
            }
            // 轻度拥堵：66%跳帧率
            if (consecutiveFramesProcessed > 5) {
                return 3;
            }
            // 初始拥堵：50%跳帧率
            return 2;
        }
        
        // 根据帧率调整
        if (currentFPS > 0 && currentFPS < targetFPS * 0.8f) {
            // 帧率低于目标80%，增加跳帧
            if (consecutiveFramesProcessed > 10) {
                return 3;
            }
            return 2;
        }
        
        // 根据帧年龄调整
        if (avgFrameAgeUs > 100000) { // 超过100ms
            return 4; // 75%跳帧率
        }
        if (avgFrameAgeUs > 50000) { // 超过50ms
            return 3; // 66%跳帧率
        }
        
        // 正常情况：不跳帧或轻微跳帧
        if (consecutiveFramesProcessed > 3) {
            return 2; // 50%跳帧率
        }
        
        return 1; // 不跳帧
    }
};

// Handles decoding of .h264 and .h265 video
// with low latency. Uses the AMediaCodec api
class VideoDecoder {
private:
    struct Decoder{
        bool configured= false;
        AMediaCodec *codec= nullptr;
        ANativeWindow* window= nullptr;
        int lastWidth = 0; // 上次Surface宽度，用于检测尺寸变化
        int lastHeight = 0; // 上次Surface高度，用于检测尺寸变化
        int actualVideoWidth = 0; // 视频实际分辨率宽度（从解码器输出格式获取）
        int actualVideoHeight = 0; // 视频实际分辨率高度（从解码器输出格式获取）
        int lastBufferWidth = 0; // 上次缓冲区宽度，用于检测缓冲区尺寸变化
        int lastBufferHeight = 0; // 上次缓冲区高度，用于检测缓冲区尺寸变化
        float targetFPS = 60.0f; // 目标帧率（可动态调整）
        int currentSkipRatio = 1; // 当前跳帧率（1=不跳帧，2=跳50%，3=跳66%，4=跳75%，10=跳90%）
        bool outputBlockingDetected = false; // 是否检测到输出阻塞
    };
public:
    //Make sure to do no heavy lifting on this callback, since it is called from the low-latency mCheckOutputThread thread (best to copy values and leave processing to another thread)
    //The decoding info callback is called every DECODING_INFO_RECALCULATION_INTERVAL_MS
    typedef std::function<void(const DecodingInfo)> DECODING_INFO_CHANGED_CALLBACK;
    //The decoder ratio callback is called every time the output format changes
    typedef std::function<void(const VideoRatio)> DECODER_RATIO_CHANGED;
public:
    //We cannot initialize the Decoder until we have SPS and PPS data -
    //when streaming this data will be available at some point in future
    //Therefore we don't allocate the MediaCodec resources here
    VideoDecoder(JNIEnv* env);
    ~VideoDecoder(); // 析构函数，用于释放缓存的类引用
    // This call acquires or releases the output surface
    // After acquiring the surface, the decoder will be started as soon as enough configuration data was passed to it
    // When releasing the surface, the decoder will be stopped if running and any resources will be freed
    // After releasing the surface it is safe for the android os to delete it
    void setOutputSurface(JNIEnv* env,jobject surface);
    //register the specified callbacks. Only one can be registered at a time
    void registerOnDecoderRatioChangedCallback(DECODER_RATIO_CHANGED decoderRatioChangedC);
    void registerOnDecodingInfoChangedCallback(DECODING_INFO_CHANGED_CALLBACK decodingInfoChangedCallback);
    //If the decoder has been configured, feed NALU. Else search for configuration data and
    //configure as soon as possible
    // If the input pipe was closed (surface has been removed or is not set yet), only buffer key frames
    void interpretNALU(const NALU& nalu);
private:
    //Initialize decoder with SPS / PPS data from KeyFrameFinder
    //Set Decoder.configured to true on success
    void configureStartDecoder();
    //Wait for input buffer to become available before feeding NALU
    void feedDecoder(const NALU& nalu);
    //Runs until EOS arrives at output buffer or decoder is stopped
    void checkOutputLoop();
    // 输入处理线程循环（双线程架构）
    void inputProcessingLoop();
    // 输出处理线程循环（双线程架构）
    void outputProcessingLoop();
    // 动态跳帧策略：根据当前状态计算跳帧率
    int calculateDynamicSkipRatio(int consecutiveFrames, int64_t frameAgeUs) const;
    //Debug log
    void printAvgLog();
    void resetStatistics();
    std::unique_ptr<std::thread> mCheckOutputThread= nullptr;
    std::unique_ptr<std::thread> mInputThread= nullptr; // 输入处理线程
    std::atomic<bool> mShouldStopThreads{false}; // 线程停止标志
    bool USE_SW_DECODER_INSTEAD=false;
    //Holds the AMediaCodec instance, as well as the state (configured or not configured)
    Decoder decoder{};
    DecodingInfo decodingInfo;
    // The input pipe is closed until we set a valid surface
    bool inputPipeClosed=true;
    std::mutex mMutexInputPipe;
    DECODER_RATIO_CHANGED onDecoderRatioChangedCallback= nullptr;
    DECODING_INFO_CHANGED_CALLBACK onDecodingInfoChangedCallback= nullptr;
    // So we can temporarily attach the output thread to the vm and make ndk calls
    JavaVM* javaVm=nullptr;
    // 缓存的 MainActivity 类引用（用于 JNI 调用，避免在非主线程中 FindClass 失败）
    jclass mainActivityClass=nullptr;
    std::chrono::steady_clock::time_point lastLog=std::chrono::steady_clock::now();
    RelativeCalculator nDecodedFrames;
    RelativeCalculator nNALUBytesFed;
    RelativeCalculator nSkippedFrames; // 跳帧统计
    AvgCalculator parsingTime;
    AvgCalculator waitForInputB;
    AvgCalculator decodingTime;
    AvgCalculator releaseOutputBufferTime; // releaseOutputBuffer耗时统计
    RelativeCalculator nReleasedFrames; // 已释放的帧数（用于计算消费速度）
    std::chrono::steady_clock::time_point lastConsumptionSpeedCalc; // 上次消费速度计算时间
    //Every n ms re-calculate the Decoding info
    static const constexpr auto DECODING_INFO_RECALCULATION_INTERVAL=std::chrono::milliseconds(1000);
#ifdef AGC_VIDEO_VERBOSE_LOGS
    static constexpr const bool PRINT_DEBUG_INFO=true;
#else
    static constexpr const bool PRINT_DEBUG_INFO=false;
#endif
    static constexpr auto TIME_BETWEEN_LOGS=std::chrono::seconds(5);
    static constexpr int64_t BUFFER_TIMEOUT_US=17*1000; //17ms (参考 PixelPilot，略大于 60fps 的帧间隔)
    
    // 帧缓冲池：管理解码后的帧
    std::queue<std::shared_ptr<FrameBuffer>> mFrameBufferPool; // 帧缓冲池
    std::mutex mFrameBufferMutex; // 帧缓冲池互斥锁
    std::condition_variable mFrameBufferCondition; // 帧缓冲池条件变量
    static constexpr size_t MAX_FRAME_BUFFER_SIZE = 30; // 最大帧缓冲池大小
    
    // 动态跳帧策略（不需要mutex，因为使用临时变量计算）
    
    // 输入队列：NALU队列（用于双线程架构）
    std::queue<std::shared_ptr<NALU>> mInputQueue; // 输入NALU队列（使用shared_ptr避免复制）
    std::mutex mInputQueueMutex; // 输入队列互斥锁
    std::condition_variable mInputQueueCondition; // 输入队列条件变量
    static constexpr size_t MAX_INPUT_QUEUE_SIZE = 50; // 最大输入队列大小
    
private:
    KeyFrameFinder mKeyFrameFinder;
    bool IS_H265= false;
};


#endif //FPVUE_VIDEODECODER_H
