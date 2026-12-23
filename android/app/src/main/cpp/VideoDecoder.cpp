//
// Created by gaeta on 2024-04-01.
//

#include "VideoDecoder.h"
#include "AndroidThreadPrioValues.hpp"
#include "helper/NDKThreadHelper.hpp"
#include <unistd.h>
#include <sstream>
#include <cstdlib>  // for abs()
#include <iomanip>  // for std::setprecision, std::fixed
#include "helper/AndroidMediaFormatHelper.h"

#include <vector>
#include <thread>

#include <android/native_window_jni.h>
#include <media/NdkMediaCodec.h>

using namespace std::chrono;

// 辅助函数：通过 JNI 调用 MainActivity.diagnoseGpuOnBlocking()
// 使用缓存的类引用，避免在非主线程中 FindClass 失败
static void callDiagnoseGpuOnBlocking(JavaVM* javaVm, jclass mainActivityClass) {
    if (javaVm == nullptr) {
        return;
    }
    
    if (mainActivityClass == nullptr) {
        MLOGE << "❌ [GPU诊断] MainActivity 类引用为 nullptr，无法调用 GPU 诊断";
        return;
    }
    
    JNIEnv* env = nullptr;
    int getEnvStat = javaVm->GetEnv((void**)&env, JNI_VERSION_1_6);
    if (getEnvStat == JNI_EDETACHED) {
        // 如果当前线程未附加到 JVM，需要先附加
        if (javaVm->AttachCurrentThread(&env, nullptr) != JNI_OK) {
            MLOGE << "❌ [GPU诊断] 无法附加线程到 JVM";
            return;
        }
    } else if (getEnvStat != JNI_OK) {
        MLOGE << "❌ [GPU诊断] 无法获取 JNIEnv，状态: " << getEnvStat;
        return;
    }
    
    if (env == nullptr) {
        MLOGE << "❌ [GPU诊断] JNIEnv 为 nullptr";
        return;
    }
    
    // 使用缓存的类引用，查找 diagnoseGpuOnBlocking 静态方法
    jmethodID diagnoseMethod = env->GetStaticMethodID(mainActivityClass, "diagnoseGpuOnBlocking", "()V");
    if (diagnoseMethod == nullptr) {
        MLOGE << "❌ [GPU诊断] 无法找到 diagnoseGpuOnBlocking 静态方法";
        if (getEnvStat == JNI_EDETACHED) {
            javaVm->DetachCurrentThread();
        }
        return;
    }
    
    // 调用静态方法
    env->CallStaticVoidMethod(mainActivityClass, diagnoseMethod);
    MLOGD << "✅ [GPU诊断] 已调用 MainActivity.diagnoseGpuOnBlocking()";
    
    // 清理（不需要删除全局引用，因为它是缓存的）
    if (getEnvStat == JNI_EDETACHED) {
        javaVm->DetachCurrentThread();
    }
}

VideoDecoder::VideoDecoder(JNIEnv* env){
    env->GetJavaVM(&javaVm);
    
    // 在主线程中缓存 MainActivity 类引用，避免在非主线程中 FindClass 失败
    jclass localClass = env->FindClass("com/agc/groundcontrol/MainActivity");
    if(localClass != nullptr){
        mainActivityClass = (jclass)env->NewGlobalRef(localClass);
        env->DeleteLocalRef(localClass);
        if(mainActivityClass != nullptr){
            MLOGD << "✅ [VideoDecoder] 已缓存 MainActivity 类引用，用于 GPU 诊断";
        } else {
            MLOGE << "❌ [VideoDecoder] 无法创建 MainActivity 类全局引用";
        }
    } else {
        MLOGE << "❌ [VideoDecoder] 无法找到 MainActivity 类（在主线程中）";
    }
    
    resetStatistics();
}

VideoDecoder::~VideoDecoder() {
    // 释放缓存的 MainActivity 类全局引用
    if (javaVm != nullptr && mainActivityClass != nullptr) {
        JNIEnv* env = nullptr;
        if (javaVm->GetEnv((void**)&env, JNI_VERSION_1_6) == JNI_OK) {
            env->DeleteGlobalRef(mainActivityClass);
            mainActivityClass = nullptr;
            MLOGD << "✅ [VideoDecoder] 已释放 MainActivity 类全局引用";
        }
    }
}

void VideoDecoder::setOutputSurface(JNIEnv* env,jobject surface){
    MLOGD << "🔍 [Surface设置] setOutputSurface() 被调用，surface=" << (surface != nullptr ? "非空" : "nullptr");
    if(surface==nullptr){
        MLOGD<<"Set output null surface";
        //assert(decoder.window!=nullptr);
        if(decoder.window== nullptr){
            //MLOGD<<"Decoder window is already null";
            return;
        }
        {
            std::lock_guard<std::mutex> lock(mMutexInputPipe);
            inputPipeClosed=true;
        }
        // 保存 window 指针，以便后续释放
        ANativeWindow* windowToRelease = decoder.window;
        
        if(decoder.configured){
            // 关键修复：先设置 window 为 nullptr，防止输出线程在停止过程中尝试渲染到已释放的 Surface
            decoder.window = nullptr;
            
            // 等待输出线程结束（输出线程会检查 decoder.window 和 decoder.codec，如果为 nullptr 会退出）
            if(mCheckOutputThread && mCheckOutputThread->joinable()){
                MLOGD << "⏳ [Surface释放] 等待输出线程结束...";
                mCheckOutputThread->join();
                mCheckOutputThread.reset();
                MLOGD << "✅ [Surface释放] 输出线程已结束";
            }
            
            // 关键修复：先设置标志，防止 feedDecoder() 在停止过程中访问已停止的 codec
            decoder.configured=false;
            AMediaCodec* codecToStop = decoder.codec;
            decoder.codec = nullptr;
            
            // 现在可以安全地停止和删除 codec
            if(codecToStop != nullptr){
                MLOGD << "⏳ [Surface释放] 停止 MediaCodec...";
                AMediaCodec_stop(codecToStop);
                // 添加短暂延迟，确保 MediaCodec 内部完全清理 Surface 引用
                std::this_thread::sleep_for(std::chrono::milliseconds(50));
                AMediaCodec_delete(codecToStop);
                MLOGD << "✅ [Surface释放] MediaCodec 已停止并删除";
            }
            mKeyFrameFinder.reset();
            // 重置视频实际分辨率（Surface 已移除）
            decoder.actualVideoWidth = 0;
            decoder.actualVideoHeight = 0;
        }
        // 现在可以安全地释放 ANativeWindow（所有引用都已清理）
        if(windowToRelease != nullptr){
            MLOGD << "⏳ [Surface释放] 释放 ANativeWindow...";
            ANativeWindow_release(windowToRelease);
            decoder.window=nullptr;
            MLOGD << "✅ [Surface释放] ANativeWindow 已释放";
        }
        resetStatistics();
    }else{
        MLOGD<<"Set output non-null surface";
        // 创建新的 window（先创建以获取尺寸信息）
        ANativeWindow* newWindow = ANativeWindow_fromSurface(env, surface);
        if(newWindow == nullptr){
            MLOGE<<"Failed to create ANativeWindow from surface";
            return;
        }
        
        // 获取新Surface的尺寸
        int newWidth = ANativeWindow_getWidth(newWindow);
        int newHeight = ANativeWindow_getHeight(newWindow);
        MLOGD << "🔍 [Surface设置] 新Surface尺寸: " << newWidth << "x" << newHeight;
        
        // Android 11 兼容性：即使 Surface 尺寸暂时无效（-19x-19），也先设置 Surface
        // 原因：Surface 尺寸可能在设置后才会恢复，如果立即返回会导致 Surface 永远无法设置
        // 解决方案：先设置 Surface，然后在配置解码器时检查尺寸，如果无效则等待恢复
        if (newWidth <= 0 || newHeight <= 0) {
            MLOGD << "⏳ [Surface设置] Surface 尺寸暂时无效 (" << newWidth << "x" << newHeight 
                  << ")，Android 11 上 Surface 可能尚未就绪，先设置 Surface 等待尺寸恢复...";
            // 注意：即使尺寸无效，也继续设置 Surface，尺寸会在后续的 surfaceChanged 回调中恢复
            // 解码器配置会在 interpretNALU 中检查尺寸，如果无效则等待恢复
        }
        
        // 检查 Surface 尺寸是否显著变化（用于诊断）
        if (decoder.window != nullptr && decoder.lastWidth > 0 && decoder.lastHeight > 0) {
            int widthDiff = abs(newWidth - decoder.lastWidth);
            int heightDiff = abs(newHeight - decoder.lastHeight);
            float widthRatio = (float)widthDiff / decoder.lastWidth;
            float heightRatio = (float)heightDiff / decoder.lastHeight;
            
            MLOGD << "🔍 [Surface设置] 尺寸变化: " << decoder.lastWidth << "x" << decoder.lastHeight 
                  << " → " << newWidth << "x" << newHeight 
                  << " (变化: " << widthDiff << "x" << heightDiff 
                  << ", 比例: " << std::fixed << std::setprecision(2) << widthRatio * 100 << "% x " << heightRatio * 100 << "%)";
            
            // 如果尺寸变化超过 50%，记录警告（可能是全屏切换）
            if (widthRatio > 0.5f || heightRatio > 0.5f) {
                MLOGE << "⚠️ [Surface设置] 检测到显著尺寸变化（>50%），可能是全屏切换导致 Surface 重建";
                
                // 检查 MediaCodec 是否需要重新配置
                if (decoder.configured && decoder.codec != nullptr) {
                    MLOGD << "💡 [Surface设置] MediaCodec 已配置，Surface 尺寸显著变化时可能需要重新配置";
                    MLOGD << "💡 [Surface设置] 注意：当前实现会在 Surface 变化时停止并重新配置 MediaCodec";
                    MLOGD << "💡 [Surface设置] 优化：将保留关键帧数据（SPS/PPS/VPS），以便快速重新配置";
                    // 注意：当前代码逻辑会在下面停止并重新配置 MediaCodec，所以这里只是记录信息
                }
            }
        }
        
        // 优化：如果已有旧的 window 且尺寸变化不大，不重新配置解码器（避免频繁重新配置导致卡顿）
        // 尺寸变化阈值：50像素（与VideoSurfaceView的阈值保持一致）
        const int SIZE_CHANGE_THRESHOLD = 50;
        if(decoder.window != nullptr){
            int widthDiff = abs(newWidth - decoder.lastWidth);
            int heightDiff = abs(newHeight - decoder.lastHeight);
            
            // 关键优化：如果尺寸完全相同（0x0），无论解码器是否配置，都跳过重新配置
            // 这可以避免 Surface 频繁重建时导致解码器被反复重置
            if(widthDiff == 0 && heightDiff == 0 && decoder.lastWidth > 0 && decoder.lastHeight > 0){
                MLOGD<<"✅ [Surface优化] Surface 尺寸完全相同（" << newWidth << "x" << newHeight << "），跳过重新配置，避免解码器被重置";
                // 释放新创建的window（因为不需要）
                ANativeWindow_release(newWindow);
                // 重要：确保 inputPipeClosed=false，允许数据进入解码器
                std::lock_guard<std::mutex> lock(mMutexInputPipe);
                if(inputPipeClosed){
                    inputPipeClosed = false;
                    MLOGD<<"✅ [修复] 检测到 inputPipeClosed=true，已重置为 false，允许数据进入解码器";
                }
                return;
            }
            
            // 如果解码器已配置，且尺寸变化小于阈值，不重新配置
            if(decoder.configured){
                // 如果尺寸变化小于阈值，且Surface对象相同（通过比较window指针），不重新配置
                // 注意：ANativeWindow_fromSurface可能会返回相同的window对象（如果surface相同）
                if(widthDiff < SIZE_CHANGE_THRESHOLD && heightDiff < SIZE_CHANGE_THRESHOLD && 
                   decoder.lastWidth > 0 && decoder.lastHeight > 0){
                    MLOGD<<"💡 [Surface优化] Surface尺寸变化很小（" << widthDiff << "x" << heightDiff << "），跳过重新配置，避免卡顿";
                    // 释放新创建的window（因为不需要）
                    ANativeWindow_release(newWindow);
                    // 更新尺寸记录
                    decoder.lastWidth = newWidth;
                    decoder.lastHeight = newHeight;
                    // 重要：确保 inputPipeClosed=false，允许数据进入解码器
                    // 即使跳过重新配置，也要确保输入管道是打开的
                    std::lock_guard<std::mutex> lock(mMutexInputPipe);
                    if(inputPipeClosed){
                        inputPipeClosed = false;
                        MLOGD<<"✅ [修复] 检测到 inputPipeClosed=true，已重置为 false，允许数据进入解码器";
                    }
                    return;
                }
            }
        }
        
        // 如果已有旧的 window，需要先停止解码器并清理
        if(decoder.window != nullptr){
            MLOGD<<"已有旧的 Surface，先停止解码器并清理";
            
            // 关键优化：如果检测到显著尺寸变化（全屏切换），记录关键信息以便快速恢复
            bool isSignificantSizeChange = false;
            if (decoder.lastWidth > 0 && decoder.lastHeight > 0) {
                int widthDiff = abs(newWidth - decoder.lastWidth);
                int heightDiff = abs(newHeight - decoder.lastHeight);
                float widthRatio = (float)widthDiff / decoder.lastWidth;
                float heightRatio = (float)heightDiff / decoder.lastHeight;
                isSignificantSizeChange = (widthRatio > 0.5f || heightRatio > 0.5f);
                
                if (isSignificantSizeChange) {
                    MLOGD << "🔄 [Surface重建] 检测到全屏切换，将快速重新配置解码器";
                    MLOGD << "🔄 [Surface重建] 旧尺寸: " << decoder.lastWidth << "x" << decoder.lastHeight;
                    MLOGD << "🔄 [Surface重建] 新尺寸: " << newWidth << "x" << newHeight;
                    MLOGD << "🔄 [Surface重建] 已保存的视频分辨率: " << decoder.actualVideoWidth << "x" << decoder.actualVideoHeight;
                }
            }
            
            // 先关闭输入管道，阻止新的 NALU 进入
            {
                std::lock_guard<std::mutex> lock(mMutexInputPipe);
                inputPipeClosed=true;
            }
            // 停止解码器
            if(decoder.configured){
                MLOGD<<"停止解码器...";
                
                // 关键修复：先设置 window 为 nullptr，防止输出线程在停止过程中尝试渲染到已释放的 Surface
                ANativeWindow* windowToRelease = decoder.window;
                decoder.window = nullptr;
                
                // 等待输出线程结束（输出线程会检查 decoder.window 和 decoder.codec，如果为 nullptr 会退出）
                mShouldStopThreads.store(true);
                // 通知所有等待的线程
                mInputQueueCondition.notify_all();
                mFrameBufferCondition.notify_all();
                if(mCheckOutputThread && mCheckOutputThread->joinable()){
                    MLOGD<<"⏳ [Surface重建] 等待输出线程结束...";
                    mCheckOutputThread->join();
                    mCheckOutputThread.reset();
                    MLOGD<<"✅ [Surface重建] 输出线程已结束";
                }
                if(mInputThread && mInputThread->joinable()){
                    MLOGD<<"⏳ [Surface重建] 等待输入线程结束...";
                    mInputThread->join();
                    mInputThread.reset();
                    MLOGD<<"✅ [Surface重建] 输入线程已结束";
                }
                
                // 关键修复：先设置标志，防止 feedDecoder() 在停止过程中访问已停止的 codec
                // 这样可以避免 "Invalid to call at Released state" 错误
                decoder.configured=false;
                AMediaCodec* codecToStop = decoder.codec;
                decoder.codec = nullptr;
                
                // 现在可以安全地停止和删除 codec，因为 feedDecoder() 会检查 configured 和 codec 标志
                if(codecToStop != nullptr){
                    MLOGD << "⏳ [Surface重建] 停止 MediaCodec...";
                    AMediaCodec_stop(codecToStop);
                    // 添加短暂延迟，确保 MediaCodec 内部完全清理 Surface 引用
                    std::this_thread::sleep_for(std::chrono::milliseconds(50));
                    AMediaCodec_delete(codecToStop);
                    MLOGD << "✅ [Surface重建] MediaCodec 已停止并删除";
                }
                // 注意：不重置 mKeyFrameFinder，保留已保存的 SPS/PPS/VPS 数据
                // 这样解码器可以立即重新配置，无需等待新的配置数据
                // mKeyFrameFinder.reset();
                MLOGD<<"解码器已停止，保留关键帧数据以便快速重新配置";
                
                if (isSignificantSizeChange) {
                    MLOGD << "✅ [Surface重建] 解码器已停止，关键帧数据已保留，等待 Surface 重新设置后立即重新配置";
                }
                
                // 现在可以安全地释放旧的 ANativeWindow（所有引用都已清理）
                if(windowToRelease != nullptr){
                    MLOGD << "⏳ [Surface重建] 释放旧的 ANativeWindow...";
                    ANativeWindow_release(windowToRelease);
                    MLOGD << "✅ [Surface重建] 旧的 ANativeWindow 已释放";
                }
            } else {
                // 解码器未配置，直接释放旧的 window
                if(decoder.window != nullptr){
                    MLOGD << "⏳ [Surface重建] 解码器未配置，直接释放旧的 ANativeWindow...";
                    ANativeWindow_release(decoder.window);
                    decoder.window = nullptr;
                    MLOGD << "✅ [Surface重建] 旧的 ANativeWindow 已释放";
                }
            }
            // 重置统计信息（但保留 actualVideoWidth/Height，用于快速重新配置）
            resetStatistics();
            // 注意：actualVideoWidth 和 actualVideoHeight 不会被 resetStatistics() 重置
            // 这样可以确保在 Surface 重建后使用正确的缓冲区尺寸
        }
        // 使用新创建的 window
        decoder.window = newWindow;
        decoder.lastWidth = newWidth;
        decoder.lastHeight = newHeight;
        
        // ========== Surface 缓冲区优化配置（方案1：缓解缓冲区阻塞）==========
        // 注意：ANativeWindow_setBufferCount 和 ANativeWindow_setUsage 在某些 NDK 版本中不可用
        // 这些优化需要通过 Java Surface API 来实现，或者由系统自动管理
        
        // 1. 获取当前格式（如果支持），否则使用默认格式
        int32_t currentFormat = ANativeWindow_getFormat(decoder.window);
        if (currentFormat <= 0) {
            // 如果获取失败或格式无效，使用默认格式（让系统自动选择，传0）
            currentFormat = 0; // 0表示使用系统默认格式
            MLOGD << "💡 [Surface优化] 无法获取当前格式，使用系统默认格式（0）";
        } else {
            MLOGD << "✅ [Surface优化] 当前格式: " << currentFormat;
        }
        
        // 2. 设置缓冲区格式和尺寸
        // 优先使用已保存的视频实际分辨率（即使解码器未配置，只要之前保存过实际分辨率就使用）
        // 这样可以避免Surface尺寸变化（如全屏切换）时使用错误的缓冲区尺寸
        int bufferWidth = newWidth;
        int bufferHeight = newHeight;
        
        // 检测缓冲区尺寸是否变化
        bool bufferSizeChanged = (decoder.lastBufferWidth != bufferWidth || decoder.lastBufferHeight != bufferHeight);
        
        if(decoder.actualVideoWidth > 0 && decoder.actualVideoHeight > 0) {
            // 优先使用已保存的实际分辨率（即使解码器当前未配置，只要之前保存过就使用）
            // 这样可以避免Surface尺寸变化时（如全屏切换）使用错误的缓冲区尺寸导致阻塞
            bufferWidth = decoder.actualVideoWidth;
            bufferHeight = decoder.actualVideoHeight;
            if(decoder.configured) {
                MLOGD << "✅ [Surface尺寸变化] 使用已保存的视频实际分辨率设置缓冲区: " 
                      << bufferWidth << "x" << bufferHeight 
                      << "（显示尺寸: " << newWidth << "x" << newHeight << "，GPU 自动缩放）";
            } else {
                MLOGD << "✅ [Surface尺寸变化] 解码器未配置，但使用已保存的视频实际分辨率设置缓冲区: " 
                      << bufferWidth << "x" << bufferHeight 
                      << "（显示尺寸: " << newWidth << "x" << newHeight << "，GPU 自动缩放，避免全屏时缓冲区过大）";
            }
        } else if (mKeyFrameFinder.allKeyFramesAvailable(IS_H265)) {
            // 如果没有保存的实际分辨率，但关键帧数据已就绪，尝试从 SPS 获取分辨率
            // 这样可以避免在 Surface 重建时使用错误的显示尺寸（如 539x303），导致初始缓冲区过小
            const auto& sps = mKeyFrameFinder.getCSD0();
            const auto videoWH = sps.getVideoWidthHeightSPS();
            int spsWidth = videoWH[0];
            int spsHeight = videoWH[1];
            
            if (spsWidth > 0 && spsHeight > 0) {
                bufferWidth = spsWidth;
                bufferHeight = spsHeight;
                MLOGD << "✅ [Surface尺寸变化] 从SPS获取视频分辨率设置缓冲区: " 
                      << bufferWidth << "x" << bufferHeight 
                      << "（显示尺寸: " << newWidth << "x" << newHeight << "，GPU 自动缩放）";
                MLOGD << "💡 [Surface尺寸变化] 注意：SPS 解析值可能不准确，将在 OUTPUT_FORMAT_CHANGED 中修正为实际分辨率";
            } else {
                // SPS 解析失败，使用显示尺寸作为初始缓冲区
                MLOGD << "💡 [Surface尺寸变化] SPS 解析失败，使用显示尺寸作为初始缓冲区: " 
                      << newWidth << "x" << newHeight;
            }
        } else {
            // 解码器未配置且无保存的实际分辨率，且关键帧数据未就绪，使用显示尺寸作为初始缓冲区
            // 真正的视频分辨率匹配将在 configureStartDecoder() 和 OUTPUT_FORMAT_CHANGED 中完成（方案4）
            MLOGD << "💡 [Surface尺寸变化] 解码器未配置且关键帧数据未就绪，使用显示尺寸作为初始缓冲区: " 
                  << newWidth << "x" << newHeight;
            MLOGD << "💡 [Surface尺寸变化] 注意：缓冲区尺寸将在收到关键帧并配置解码器后修正";
        }
        
        // 重新检测缓冲区尺寸变化（因为bufferWidth/bufferHeight可能已更新）
        bufferSizeChanged = (decoder.lastBufferWidth != bufferWidth || decoder.lastBufferHeight != bufferHeight);
        
        int result = ANativeWindow_setBuffersGeometry(decoder.window, 
                                                  bufferWidth, bufferHeight, 
                                                  currentFormat);
        if (result != 0) {
            MLOGD << "⚠️ [Surface优化] 设置缓冲区格式失败: " << result << "（可能不支持或已设置）";
        } else {
            // 计算缓冲区大小（估算：RGBA_8888格式，每个像素4字节）
            // 注意：实际格式可能是其他格式，这里只是估算
            long long bufferSizeBytes = (long long)bufferWidth * bufferHeight * 4;
            double bufferSizeMB = bufferSizeBytes / (1024.0 * 1024.0);
            
            if (bufferSizeChanged && decoder.lastBufferWidth > 0 && decoder.lastBufferHeight > 0) {
                long long lastBufferSizeBytes = (long long)decoder.lastBufferWidth * decoder.lastBufferHeight * 4;
                double lastBufferSizeMB = lastBufferSizeBytes / (1024.0 * 1024.0);
                MLOGD << "📊 [缓冲区尺寸变化] 从 " << decoder.lastBufferWidth << "x" << decoder.lastBufferHeight 
                      << " (" << std::fixed << std::setprecision(2) << lastBufferSizeMB << " MB)"
                      << " 变为 " << bufferWidth << "x" << bufferHeight 
                      << " (" << bufferSizeMB << " MB)";
            }
            
            MLOGD << "✅ [Surface优化] 已设置缓冲区格式: " << currentFormat 
                  << ", 尺寸: " << bufferWidth << "x" << bufferHeight 
                  << ", 估算大小: " << std::fixed << std::setprecision(2) << bufferSizeMB << " MB"
                  << " (格式: " << (currentFormat == 0 ? "系统默认" : std::to_string(currentFormat)) << ")";
            
            // 更新记录的缓冲区尺寸
            decoder.lastBufferWidth = bufferWidth;
            decoder.lastBufferHeight = bufferHeight;
        }
        // ========== Surface 缓冲区优化配置结束 ==========
        
        // open the input pipe - now the decoder will start as soon as enough data is available
        inputPipeClosed=false;
        MLOGD<<"新的 Surface 已设置（尺寸: " << newWidth << "x" << newHeight << "），等待配置数据以启动解码器";
    }
}

void VideoDecoder::registerOnDecoderRatioChangedCallback(DECODER_RATIO_CHANGED decoderRatioChangedC) {
    onDecoderRatioChangedCallback=std::move(decoderRatioChangedC);
}

void VideoDecoder::registerOnDecodingInfoChangedCallback(DECODING_INFO_CHANGED_CALLBACK decodingInfoChangedCallback){
    onDecodingInfoChangedCallback=std::move(decodingInfoChangedCallback);
}

void VideoDecoder::interpretNALU(const NALU& nalu){
    // TODO: RN switching between h264 / h265 requires re-setting the surface
    if(decoder.configured){
        assert(nalu.IS_H265_PACKET==IS_H265);
       //decoder.configured = nalu.IS_H265_PACKET==IS_H265;
    }
    IS_H265=nalu.IS_H265_PACKET;
    //we need this lock, since the receiving/parsing/feeding does not run on the same thread who sets the input surface
    std::lock_guard<std::mutex> lock(mMutexInputPipe);
    decodingInfo.nNALU++;
    
    // 调试：记录收到的 NALU（前10个）
    static int nalu_count = 0;
    if(nalu_count < 10){
        MLOGD << "📦 [解码器] 收到 NALU #" << nalu_count << ": type=" << nalu.get_nal_unit_type() 
              << ", size=" << nalu.getSize() << ", isSPS=" << nalu.isSPS() 
              << ", isPPS=" << nalu.isPPS() << ", isVPS=" << nalu.isVPS();
    }
    nalu_count++;
    
    if(nalu.getSize()<=4){
        //No data in NALU (e.g at the beginning of a stream)
        return;
    }
    nNALUBytesFed.add(nalu.getSize());
    if(inputPipeClosed){
        // 诊断：记录inputPipeClosed状态（减少日志频率，每100个NALU记录一次）
        static int inputPipeClosedLogCount = 0;
        if(inputPipeClosedLogCount % 100 == 0){
            MLOGE << "⚠️ [诊断] inputPipeClosed=true，数据无法进入解码器（已跳过 " << inputPipeClosedLogCount << " 个NALU）";
            MLOGE << "⚠️ [诊断] 解码器状态：configured=" << decoder.configured << ", window=" << (decoder.window != nullptr ? "非空" : "nullptr") << ", codec=" << (decoder.codec != nullptr ? "非空" : "nullptr");
        }
        inputPipeClosedLogCount++;
        //A feedD thread (e.g. file or udp) thread might be running even tough no output surface was set
        //But at least we can buffer the sps/pps data
        mKeyFrameFinder.saveIfKeyFrame(nalu);
        return;
    }
    if(decoder.configured){
        // 单线程模式：直接处理NALU（减少延迟）
        // 诊断：记录 interpretNALU 调用情况
        static int interpretNaluCount = 0;
        static auto lastInterpretLogTime = steady_clock::now();
        interpretNaluCount++;
        
        auto now = steady_clock::now();
        auto timeSinceLastLog = duration_cast<milliseconds>(now - lastInterpretLogTime).count();
        
        // 每1000个NALU或超过5秒记录一次，帮助诊断数据流问题
        if (interpretNaluCount <= 10 || (interpretNaluCount % 1000 == 0) || timeSinceLastLog > 5000) {
            MLOGD << "📥 [interpretNALU] 处理NALU #" << interpretNaluCount << ": type=" << nalu.get_nal_unit_type() << ", size=" << nalu.getSize() << ", configured=" << decoder.configured << ", window=" << (decoder.window != nullptr ? "非空" : "nullptr");
            lastInterpretLogTime = now;
        }
        
        feedDecoder(nalu);
        decodingInfo.nNALUSFeeded++;
        // manually feeding AUDs doesn't seem to change anything for high latency streams
        // Only for the x264 sw encoded example stream it might improve latency slightly
        //if(!nalu.IS_H265_PACKET && nalu.get_nal_unit_type()==NAL_UNIT_TYPE_CODED_SLICE_NON_IDR){
        //MLOGD<<"Feeding special AUD";
        //feedDecoder(NALU::createExampleH264_AUD());
        //}
    }else{
        // Store sps,pps, vps(H265 only)
        // As soon as enough data has been buffered to initialize the decoder,do so.
            mKeyFrameFinder.saveIfKeyFrame(nalu);
            
            // 诊断：记录关键帧接收情况（只在首次接收到时记录）
            static bool loggedSPS = false, loggedPPS = false, loggedVPS = false;
            if (nalu.isSPS() && !loggedSPS) {
                loggedSPS = true;
                MLOGD << "✅ [解码器] 收到 SPS (size=" << nalu.getSize() << ")";
            }
            if (nalu.isPPS() && !loggedPPS) {
                loggedPPS = true;
                MLOGD << "✅ [解码器] 收到 PPS (size=" << nalu.getSize() << ")";
            }
            if (IS_H265 && nalu.isVPS() && !loggedVPS) {
                loggedVPS = true;
                MLOGD << "✅ [解码器] 收到 VPS (size=" << nalu.getSize() << ")";
            }
            
        if(mKeyFrameFinder.allKeyFramesAvailable(IS_H265)){
            MLOGD << "✅ [解码器] 收到所有关键帧，开始配置解码器...";
            // 诊断：检查Surface状态
            if(decoder.window == nullptr){
                MLOGE << "❌ [诊断] 解码器配置失败：Surface window为nullptr";
                // Surface 未设置，等待 Surface 设置后再配置
            } else {
                int width = ANativeWindow_getWidth(decoder.window);
                int height = ANativeWindow_getHeight(decoder.window);
                MLOGD << "✅ [诊断] Surface状态：window存在，尺寸=" << width << "x" << height;
                
                // Android 11 兼容性：如果 Surface 尺寸无效（-19x-19），等待尺寸恢复后再配置
                // 这可以避免解码器不断被创建和销毁
                if (width <= 0 || height <= 0) {
                    static int invalidSizeLogCount = 0;
                    invalidSizeLogCount++;
                    // 每10个NALU或前10次记录一次，避免日志过多
                    if (invalidSizeLogCount <= 10 || invalidSizeLogCount % 10 == 0) {
                        MLOGD << "⏳ [诊断] Surface 尺寸无效 (" << width << "x" << height << ")，等待尺寸恢复后再配置解码器（已等待 " << invalidSizeLogCount << " 次）";
                    }
                    // 不调用 configureStartDecoder()，等待 Surface 尺寸恢复
                    // Surface 尺寸恢复后，会通过 setOutputSurface() 重新触发配置
                    return;
                }
                
                // Surface 尺寸有效，可以配置解码器
                configureStartDecoder();
                MLOGD << "✅ [解码器] 解码器配置完成";
            }
        } else {
            // 诊断：记录等待关键帧的状态（每100个NALU记录一次）
            static int waitingKeyFrameLogCount = 0;
            waitingKeyFrameLogCount++;
            if(waitingKeyFrameLogCount <= 10 || waitingKeyFrameLogCount % 100 == 0){
                MLOGD << "⏳ [诊断] 等待关键帧数据以配置解码器（已接收 " << waitingKeyFrameLogCount << " 个NALU）";
                MLOGD << "⏳ [诊断] 当前状态：已收到 SPS=" << loggedSPS << ", PPS=" << loggedPPS;
                if (IS_H265) {
                    MLOGD << "⏳ [诊断] VPS=" << (loggedVPS ? "是" : "否");
                }
            }
        }
    }
}

void VideoDecoder::configureStartDecoder(){
    const std::string MIME = IS_H265 ? "video/hevc" : "video/avc";
    decoder.codec = AMediaCodec_createDecoderByType(MIME.c_str());

    // ========== Surface 有效性验证（必须在配置前检查）==========
    if (decoder.window == nullptr) {
        MLOGE << "❌ [Surface验证] Surface 为 nullptr，无法配置解码器";
        if (decoder.codec != nullptr) {
            AMediaCodec_delete(decoder.codec);
            decoder.codec = nullptr;
        }
        return;
    }
    
    // 检查 Surface 尺寸是否有效（负数表示 Surface 已断开或尚未就绪）
    int surfaceWidth = ANativeWindow_getWidth(decoder.window);
    int surfaceHeight = ANativeWindow_getHeight(decoder.window);
    
    // Android 11 兼容性：如果 ANativeWindow 尺寸无效，但之前保存的尺寸有效，使用保存的尺寸
    // 这可以解决 Surface 重新创建后 ANativeWindow 尺寸暂时无效的问题
    if (surfaceWidth <= 0 || surfaceHeight <= 0) {
        if (decoder.lastWidth > 0 && decoder.lastHeight > 0) {
            // 使用之前保存的有效尺寸
            surfaceWidth = decoder.lastWidth;
            surfaceHeight = decoder.lastHeight;
            MLOGD << "💡 [Surface验证] ANativeWindow 尺寸无效，使用之前保存的有效尺寸: " << surfaceWidth << "x" << surfaceHeight;
        } else {
            // 没有保存的有效尺寸，等待 Surface 尺寸恢复
            static int invalidSizeRetryCount = 0;
            invalidSizeRetryCount++;
            if (invalidSizeRetryCount <= 5 || invalidSizeRetryCount % 10 == 0) {
                MLOGD << "⏳ [Surface验证] Surface 尺寸无效: " << surfaceWidth << "x" << surfaceHeight 
                      << "（Android 11 上 Surface 可能尚未就绪，等待尺寸恢复，已重试 " << invalidSizeRetryCount << " 次）";
            }
            // 删除已创建的解码器，等待 Surface 尺寸恢复后再重新配置
            if (decoder.codec != nullptr) {
                AMediaCodec_delete(decoder.codec);
                decoder.codec = nullptr;
            }
            // 不返回，继续等待 Surface 尺寸恢复
            // Surface 尺寸恢复后，会通过 setOutputSurface() 或下次收到关键帧时重新触发配置
            return;
        }
    }
    
    // Surface 尺寸有效，重置重试计数
    static int invalidSizeRetryCount = 0;
    if (invalidSizeRetryCount > 0) {
        MLOGD << "✅ [Surface验证] Surface 尺寸已恢复: " << surfaceWidth << "x" << surfaceHeight 
              << "（之前重试了 " << invalidSizeRetryCount << " 次）";
        invalidSizeRetryCount = 0;
    }
    
    MLOGD << "✅ [Surface验证] Surface 有效，显示尺寸=" << surfaceWidth << "x" << surfaceHeight;
    // ========== Surface 验证结束 ==========

    AMediaFormat* format=AMediaFormat_new();
    AMediaFormat_setString(format,AMEDIAFORMAT_KEY_MIME,MIME.c_str());
    // 启用低延迟配置，降低解码延迟
    AMediaFormat_setInt32(format, "low-latency", 1);
    // MediaCodec supports two priorities: 0 - realtime, 1 - best effort
    // 使用实时优先级，降低延迟
    AMediaFormat_setInt32(format, "priority", 0);
    // 厂商特定的低延迟配置（可选，部分设备可能不支持）
    // AMediaFormat_setInt32(format, "vendor.low-latency.enable", 1);
    // AMediaFormat_setInt32(format, "vendor.qti-ext-dec-low-latency.enable", 1);
    // AMediaFormat_setInt32(format, "vendor.hisi-ext-low-latency-video-dec.video-scene-for-low-latency-req", 1);
    // AMediaFormat_setInt32(format, "vendor.rtc-ext-dec-low-latency.enable", 1);
    if(IS_H265){
        h265_configureAMediaFormat(mKeyFrameFinder,format);
    }else{
        h264_configureAMediaFormat(mKeyFrameFinder,format);
    }

    MLOGD << "Configuring decoder:" << AMediaFormat_toString(format);

    auto status = AMediaCodec_configure(decoder.codec, format, decoder.window, nullptr, 0);
    AMediaFormat_delete(format);

    switch (status) {
        case AMEDIA_OK: {
            MLOGD<<"AMediaCodec_configure: OK";
            break;
        }
        case AMEDIA_ERROR_UNKNOWN: {
            MLOGE<<"❌ AMediaCodec_configure: AMEDIA_ERROR_UNKNOWN (错误码 -19 通常表示 Surface 已断开)";
            // 清理解码器，等待 Surface 重新创建
            if (decoder.codec != nullptr) {
                AMediaCodec_delete(decoder.codec);
                decoder.codec = nullptr;
            }
            return;
        }
        case AMEDIA_ERROR_MALFORMED: {
            MLOGE<<"❌ AMediaCodec_configure: AMEDIA_ERROR_MALFORMED";
            break;
        }
        case AMEDIA_ERROR_UNSUPPORTED: {
            MLOGE<<"❌ AMediaCodec_configure: AMEDIA_ERROR_UNSUPPORTED";
            break;
        }
        case AMEDIA_ERROR_INVALID_OBJECT: {
            MLOGE<<"❌ AMediaCodec_configure: AMEDIA_ERROR_INVALID_OBJECT";
            break;
        }
        case AMEDIA_ERROR_INVALID_PARAMETER: {
            MLOGE<<"❌ AMediaCodec_configure: AMEDIA_ERROR_INVALID_PARAMETER";
            break;
        }
        default: {
            MLOGE<<"❌ AMediaCodec_configure: 未知错误 " << status;
            break;
        }
    }

    if (decoder.codec== nullptr) {
        MLOGE<<"Cannot configure decoder - codec is null";
        return;
    }
    
    // 注意：这里不再需要检查 decoder.window，因为已经在前面验证过了
    
    // 初始化阻塞检测和帧率控制状态
    decoder.outputBlockingDetected = false;
    decoder.currentSkipRatio = 1;
    decoder.targetFPS = 60.0f; // 默认目标帧率60fps
    
    // ========== Surface 连接验证（配置后再次确认）==========
    // 这部分代码可以保留用于诊断，但主要验证已在配置前完成
    if (decoder.window != nullptr) {
        int postConfigWidth = ANativeWindow_getWidth(decoder.window);
        int postConfigHeight = ANativeWindow_getHeight(decoder.window);
        MLOGD << "✅ [Surface验证-配置后] Surface 已连接，显示尺寸=" << postConfigWidth << "x" << postConfigHeight;
        
        // 检查缓冲区是否已正确设置
        if (decoder.lastBufferWidth > 0 && decoder.lastBufferHeight > 0) {
            MLOGD << "✅ [Surface验证] 缓冲区尺寸=" << decoder.lastBufferWidth << "x" << decoder.lastBufferHeight;
        } else {
            MLOGE << "⚠️ [Surface验证] 缓冲区尺寸未设置（lastBufferWidth=" << decoder.lastBufferWidth 
                  << ", lastBufferHeight=" << decoder.lastBufferHeight << "）";
        }
    }
    // ========== Surface 连接验证结束 ==========
    
    // ========== 方案4：优化 Surface 尺寸匹配（使用视频原始分辨率）==========
    // 优先使用已保存的实际分辨率（如果存在），否则使用 SPS 解析值
    // 这样可以避免 MediaCodec 在解码时进行缩放，减少延迟和性能开销
    // 重要：无论显示尺寸多大（如全屏 3200x1800），都使用视频原始分辨率作为缓冲区尺寸
    // GPU 会自动将缓冲区内容缩放到显示尺寸，实现全屏显示
    MLOGD << "🔍 [Surface尺寸匹配] 开始检查：window=" << (decoder.window != nullptr ? "非空" : "nullptr")
          << ", allKeyFramesAvailable=" << mKeyFrameFinder.allKeyFramesAvailable(IS_H265)
          << ", actualVideoWidth=" << decoder.actualVideoWidth 
          << ", actualVideoHeight=" << decoder.actualVideoHeight;
    
    int videoWidth = 0;
    int videoHeight = 0;
    bool useActualResolution = false;
    
    // 优先检查是否已有保存的实际分辨率（更准确，避免 SPS 解析值不准确的问题）
    if (decoder.actualVideoWidth > 0 && decoder.actualVideoHeight > 0) {
        videoWidth = decoder.actualVideoWidth;
        videoHeight = decoder.actualVideoHeight;
        useActualResolution = true;
        MLOGD << "✅ [Surface尺寸匹配] 使用已保存的实际分辨率: " << videoWidth << "x" << videoHeight;
    } else if (decoder.window != nullptr && mKeyFrameFinder.allKeyFramesAvailable(IS_H265)) {
        // 如果没有保存的实际分辨率，使用 SPS 解析值（可能不准确，但会在 OUTPUT_FORMAT_CHANGED 中修正）
        const auto& sps = mKeyFrameFinder.getCSD0();
        const auto videoWH = sps.getVideoWidthHeightSPS();
        videoWidth = videoWH[0];
        videoHeight = videoWH[1];
        useActualResolution = false;
        MLOGD << "🔍 [Surface尺寸匹配] 从SPS获取视频分辨率: " << videoWidth << "x" << videoHeight 
              << "（将在 OUTPUT_FORMAT_CHANGED 中修正为实际分辨率）";
    }
    
    if (videoWidth > 0 && videoHeight > 0 && decoder.window != nullptr) {
        // 获取当前 Surface 格式
        int32_t currentFormat = ANativeWindow_getFormat(decoder.window);
        if (currentFormat <= 0) {
            currentFormat = 0; // 使用系统默认格式
        }
        
        // 获取当前 Surface 显示尺寸（窗口大小，可能很大，如全屏 3200x1800）
        int surfaceWidth = ANativeWindow_getWidth(decoder.window);
        int surfaceHeight = ANativeWindow_getHeight(decoder.window);
        
        MLOGD << "🔍 [Surface尺寸匹配] Surface显示尺寸: " << surfaceWidth << "x" << surfaceHeight;
        
        // 检测缓冲区尺寸是否变化
        bool bufferSizeChanged = (decoder.lastBufferWidth != videoWidth || decoder.lastBufferHeight != videoHeight);
        
        // 使用视频分辨率设置缓冲区尺寸（优先使用实际分辨率）
        int result = ANativeWindow_setBuffersGeometry(decoder.window, 
                                                      videoWidth, videoHeight, 
                                                      currentFormat);
        if (result != 0) {
            MLOGD << "⚠️ [Surface尺寸匹配] 设置缓冲区失败: " << result 
                  << "，视频分辨率: " << videoWidth << "x" << videoHeight 
                  << "，显示尺寸: " << surfaceWidth << "x" << surfaceHeight
                  << "（将使用显示尺寸作为缓冲区，可能导致性能问题）";
        } else {
            // 计算缓冲区大小（估算：RGBA_8888格式，每个像素4字节）
            long long bufferSizeBytes = (long long)videoWidth * videoHeight * 4;
            double bufferSizeMB = bufferSizeBytes / (1024.0 * 1024.0);
            
            if (bufferSizeChanged && decoder.lastBufferWidth > 0 && decoder.lastBufferHeight > 0) {
                long long lastBufferSizeBytes = (long long)decoder.lastBufferWidth * decoder.lastBufferHeight * 4;
                double lastBufferSizeMB = lastBufferSizeBytes / (1024.0 * 1024.0);
                MLOGD << "📊 [缓冲区尺寸变化] 从 " << decoder.lastBufferWidth << "x" << decoder.lastBufferHeight 
                      << " (" << std::fixed << std::setprecision(2) << lastBufferSizeMB << " MB)"
                      << " 变为 " << videoWidth << "x" << videoHeight 
                      << " (" << bufferSizeMB << " MB)";
            }
            
            if (useActualResolution) {
                MLOGD << "✅ [Surface尺寸匹配] 缓冲区已设置为实际分辨率: " << videoWidth << "x" << videoHeight 
                      << "，显示尺寸: " << surfaceWidth << "x" << surfaceHeight 
                      << "，估算大小: " << std::fixed << std::setprecision(2) << bufferSizeMB << " MB"
                      << "（GPU 自动缩放，支持全屏显示）";
            } else {
                MLOGD << "✅ [Surface尺寸匹配] 缓冲区已设置为SPS解析分辨率: " << videoWidth << "x" << videoHeight 
                      << "，显示尺寸: " << surfaceWidth << "x" << surfaceHeight 
                      << "，估算大小: " << std::fixed << std::setprecision(2) << bufferSizeMB << " MB"
                      << "（将在 OUTPUT_FORMAT_CHANGED 中修正为实际分辨率）";
            }
            
            // 更新记录的缓冲区尺寸
            decoder.lastBufferWidth = videoWidth;
            decoder.lastBufferHeight = videoHeight;
        }
    } else {
        if (decoder.window == nullptr) {
            MLOGD << "⚠️ [Surface尺寸匹配] decoder.window 为 nullptr，跳过设置";
        } else if (!mKeyFrameFinder.allKeyFramesAvailable(IS_H265)) {
            MLOGD << "⚠️ [Surface尺寸匹配] 关键帧数据未就绪（IS_H265=" << IS_H265 << "），跳过设置";
        } else {
            MLOGD << "⚠️ [Surface尺寸匹配] 无法获取视频分辨率（width=" << videoWidth 
                  << ", height=" << videoHeight << "），保持使用Surface显示尺寸";
        }
    }
    // ========== 方案4结束 ==========
    
    media_status_t startStatus = AMediaCodec_start(decoder.codec);
    if (startStatus != AMEDIA_OK) {
        MLOGE<<"AMediaCodec_start failed with status: "<<startStatus;
        AMediaCodec_delete(decoder.codec);
        decoder.codec = nullptr;
        return;
    }
    
    // ========== Surface 连接验证（解码器启动后）==========
    if (decoder.window != nullptr) {
        int surfaceWidth = ANativeWindow_getWidth(decoder.window);
        int surfaceHeight = ANativeWindow_getHeight(decoder.window);
        MLOGD << "✅ [Surface验证-启动后] Surface 已连接，显示尺寸=" << surfaceWidth << "x" << surfaceHeight;
        
        // 检查缓冲区是否已正确设置
        if (decoder.lastBufferWidth > 0 && decoder.lastBufferHeight > 0) {
            MLOGD << "✅ [Surface验证-启动后] 缓冲区尺寸=" << decoder.lastBufferWidth << "x" << decoder.lastBufferHeight;
            
            // 验证缓冲区尺寸是否与视频分辨率匹配
            if (decoder.actualVideoWidth > 0 && decoder.actualVideoHeight > 0) {
                if (decoder.lastBufferWidth == decoder.actualVideoWidth && 
                    decoder.lastBufferHeight == decoder.actualVideoHeight) {
                    MLOGD << "✅ [Surface验证-启动后] 缓冲区尺寸与视频分辨率匹配";
                } else {
                    MLOGE << "⚠️ [Surface验证-启动后] 缓冲区尺寸与视频分辨率不匹配："
                          << "缓冲区=" << decoder.lastBufferWidth << "x" << decoder.lastBufferHeight
                          << ", 视频=" << decoder.actualVideoWidth << "x" << decoder.actualVideoHeight;
                }
            }
        } else {
            MLOGE << "⚠️ [Surface验证-启动后] 缓冲区尺寸未设置";
        }
    } else {
        MLOGE << "❌ [Surface验证-启动后] Surface 为 nullptr，解码器可能无法正常工作";
    }
    // ========== Surface 连接验证结束 ==========
    
    // 单线程模式：只启动输出线程，输入直接处理（减少延迟）
    mShouldStopThreads.store(false);
    mCheckOutputThread=std::make_unique<std::thread>(&VideoDecoder::checkOutputLoop,this);
    NDKThreadHelper::setName(mCheckOutputThread->native_handle(),"LLDCheckOutput");
    // 禁用输入处理线程（单线程模式，减少延迟）
    // mInputThread=std::make_unique<std::thread>(&VideoDecoder::inputProcessingLoop,this);
    // NDKThreadHelper::setName(mInputThread->native_handle(),"LLDInputProcess");
    MLOGD << "✅ 单线程模式：输出线程已启动（输入直接处理，减少延迟）";
    decoder.configured=true;
}

void VideoDecoder::feedDecoder(const NALU& nalu){
    // 诊断：记录feedDecoder调用（减少日志频率，每1000个NALU记录一次）
    static int feedDecoderCallCount = 0;
    if(feedDecoderCallCount % 1000 == 0){
        MLOGD << "📥 [feedDecoder] 收到NALU调用（已处理 " << feedDecoderCallCount << " 个NALU）";
    }
    feedDecoderCallCount++;
    
    // 检查解码器是否已配置且 codec 有效，避免访问无效的 codec 导致崩溃
    if(!decoder.configured || decoder.codec == nullptr){
        // 诊断：记录解码器状态（减少日志频率，每100个NALU记录一次）
        static int decoderNotConfiguredLogCount = 0;
        if(decoderNotConfiguredLogCount % 100 == 0){
            MLOGE << "⚠️ [诊断] 解码器未配置或 codec 为空，跳过 NALU（已跳过 " << decoderNotConfiguredLogCount << " 个NALU）";
            MLOGE << "⚠️ [诊断] 解码器状态：configured=" << decoder.configured << ", codec=" << (decoder.codec != nullptr ? "非空" : "nullptr") << ", window=" << (decoder.window != nullptr ? "非空" : "nullptr");
        }
        decoderNotConfiguredLogCount++;
        return;
    }
    // 检查Surface是否已被销毁（全屏切换时Surface可能被销毁，但MediaCodec可能还未停止）
    if(decoder.window == nullptr){
        // Surface已被销毁，MediaCodec处于无效状态，跳过输入
        // 诊断：记录Surface状态（减少日志频率，每100个NALU记录一次）
        static int surfaceNullLogCount = 0;
        if(surfaceNullLogCount % 100 == 0){
            MLOGE << "⚠️ [诊断] Surface为nullptr，数据无法进入解码器（已跳过 " << surfaceNullLogCount << " 个NALU）";
            MLOGE << "⚠️ [诊断] 解码器状态：configured=" << decoder.configured << ", codec=" << (decoder.codec != nullptr ? "非空" : "nullptr");
        }
        surfaceNullLogCount++;
        return;
    }
    // 优化：智能丢帧策略，避免输入缓冲区满时卡住
    // 如果输入缓冲区满，快速跳过非关键帧，只保留关键帧（SPS/PPS/VPS/IDR）
    const auto now=std::chrono::steady_clock::now();
    const auto deltaParsing=now-nalu.creationTime;
    const auto startTime = now;
    const auto maxWaitTime = std::chrono::milliseconds(100); // 最多等待100ms，而不是1秒
    int retryCount = 0;
    const int maxRetries = 10; // 最多重试10次（每次10ms，总共100ms）
    
    while(true){
        // 关键修复：在每次循环中检查解码器状态，防止在停止过程中访问已停止的 codec
        if(!decoder.configured || decoder.codec == nullptr){
            // 解码器已被停止，退出循环
            static int stoppedDuringLoopCount = 0;
            if(stoppedDuringLoopCount % 100 == 0){
                MLOGD << "💡 [feedDecoder] 解码器在循环中被停止，退出（已发生 " << stoppedDuringLoopCount << " 次）";
            }
            stoppedDuringLoopCount++;
            return;
        }
        const auto index=AMediaCodec_dequeueInputBuffer(decoder.codec,BUFFER_TIMEOUT_US);
        if (index >=0) {
            size_t inputBufferSize;
            uint8_t* buf = AMediaCodec_getInputBuffer(decoder.codec,(size_t)index,&inputBufferSize);
            // 安全检查：检查buf是否为nullptr（可能在Surface销毁后MediaCodec处于无效状态）
            if(buf == nullptr){
                MLOGE<<"⚠️ [feedDecoder] 输入缓冲区为nullptr，可能MediaCodec已释放或处于无效状态，跳过NALU";
                return;
            }
            // I have not seen any case where the input buffer returned by MediaCodec is too small to hold the NALU
            // But better be safe than crashing with a memory exception
            if(nalu.getSize()>inputBufferSize){
                MLOGD<<"Nalu too big"<<nalu.getSize();
                return;
            }

            int flag = (IS_H265 && (nalu.isSPS()  || nalu.isPPS() || nalu.isVPS())) ? AMEDIACODEC_BUFFER_FLAG_CODEC_CONFIG : 0;
            std::memcpy(buf, nalu.getData(), (size_t)nalu.getSize());
            const uint64_t presentationTimeUS= (uint64_t)duration_cast<microseconds>(steady_clock::now().time_since_epoch()).count();
            media_status_t queueStatus = AMediaCodec_queueInputBuffer(decoder.codec, (size_t)index, 0, (size_t)nalu.getSize(), presentationTimeUS, flag);
            // 诊断：检查queueInputBuffer状态（每100个NALU记录一次）
            static int queueInputLogCount = 0;
            if(queueInputLogCount % 100 == 0 && queueStatus != AMEDIA_OK){
                MLOGE << "❌ [诊断] queueInputBuffer失败，状态码: " << queueStatus << "（已处理 " << queueInputLogCount << " 个NALU）";
            }
            queueInputLogCount++;
            waitForInputB.add(steady_clock::now() - now);
            parsingTime.add(deltaParsing);
            return;
        } else if(index==AMEDIACODEC_INFO_TRY_AGAIN_LATER){
            // 优化：快速丢帧策略，避免长时间等待
            const auto elapsedTime=std::chrono::steady_clock::now()-startTime;
            retryCount++;
            
            // 如果是关键帧（SPS/PPS/VPS/IDR），等待更长时间
            bool isKeyFrame = (IS_H265 && (nalu.isSPS() || nalu.isPPS() || nalu.isVPS())) || 
                             (!IS_H265 && (nalu.isSPS() || nalu.isPPS())) ||
                             nalu.get_nal_unit_type() == (IS_H265 ? 19 : 5); // IDR frame
            
            if(isKeyFrame){
                // 关键帧：最多等待100ms
                if(elapsedTime > maxWaitTime){
                    MLOGE<<"❌ [阻塞检测] 关键帧等待超时，已等待 "<<MyTimeHelper::R(elapsedTime)<<"，跳过此NALU";
                    MLOGE<<"❌ [阻塞检测] 解码器状态：configured=" << decoder.configured << ", codec=" << (decoder.codec != nullptr ? "非空" : "nullptr") << ", window=" << (decoder.window != nullptr ? "非空" : "nullptr");
                    return;
                }
            } else {
                // 非关键帧：快速丢帧，最多等待20ms
                if(elapsedTime > std::chrono::milliseconds(20) || retryCount >= 2){
                    // 静默跳过非关键帧，避免日志过多
                    static int droppedFrameCount = 0;
                    droppedFrameCount++;
                    if(droppedFrameCount % 100 == 0){
                        MLOGD<<"💡 [丢帧] 输入缓冲区满，已跳过 " << droppedFrameCount << " 个非关键帧（避免卡顿）";
                    }
                    return;
                }
            }
            
            // 短暂等待后重试
            std::this_thread::sleep_for(std::chrono::milliseconds(10));
        } else{
            //Something went wrong. But we will feed the next NALU soon anyways
            MLOGE<<"❌ [阻塞检测] dequeueInputBuffer返回错误码: "<<(int)index<<"，跳过此NALU";
            MLOGE<<"❌ [阻塞检测] 解码器状态：configured=" << decoder.configured << ", codec=" << (decoder.codec != nullptr ? "非空" : "nullptr") << ", window=" << (decoder.window != nullptr ? "非空" : "nullptr");
            return;
        }
    }
}

void VideoDecoder::checkOutputLoop() {
    NDKThreadHelper::setProcessThreadPriorityAttachDetach(javaVm,-16,"DecoderCheckOutput");
    AMediaCodecBufferInfo info;
    bool decoderSawEOS=false;
    bool decoderProducedUnknown=false;
    lastConsumptionSpeedCalc = steady_clock::now(); // 初始化消费速度计算时间
    MLOGD << "✅ [解码器] 输出循环已启动，等待解码数据...";
    MLOGD << "✅ [解码器] 解码器状态：configured=" << decoder.configured << ", IS_H265=" << IS_H265;
    MLOGD << "✅ [解码器] codec=" << (decoder.codec != nullptr ? "非空" : "nullptr") << ", window=" << (decoder.window != nullptr ? "非空" : "nullptr");
    if (decoder.window != nullptr) {
        int width = ANativeWindow_getWidth(decoder.window);
        int height = ANativeWindow_getHeight(decoder.window);
        MLOGD << "✅ [解码器] Surface尺寸: " << width << "x" << height;
    }
    while(!decoderSawEOS && !decoderProducedUnknown) {
        if (!decoder.codec) {
            MLOGD << "⚠️ [解码器] codec 为 nullptr，退出输出循环";
            break;
        }
        // 如果 window 已被释放（设置为 nullptr），立即退出，避免尝试渲染到无效的 Surface
        if (!decoder.window) {
            MLOGD << "⚠️ [解码器] window 为 nullptr，退出输出循环";
            break;
        }
        const ssize_t index=AMediaCodec_dequeueOutputBuffer(decoder.codec,&info,BUFFER_TIMEOUT_US);
        if (index >= 0) {
            // 诊断：记录第一帧输出（帮助确认解码器是否正常工作）
            static bool hasLoggedFirstFrame = false;
            if (!hasLoggedFirstFrame) {
                MLOGD << "✅ [解码器] 收到第一帧输出！index=" << index << ", size=" << info.size << ", flags=0x" << std::hex << info.flags << std::dec;
                hasLoggedFirstFrame = true;
            }
            
            const auto now=steady_clock::now();
            const int64_t nowUS=(int64_t)duration_cast<microseconds>(now.time_since_epoch()).count();
            // 简化：仅在帧过期时跳帧（超过100ms），参考 PixelPilot 的简单策略
            const int64_t frameAgeUS = nowUS - info.presentationTimeUs;
            const int64_t FRAME_EXPIRY_THRESHOLD_US = 100 * 1000; // 100ms
            bool shouldRender = (frameAgeUS <= FRAME_EXPIRY_THRESHOLD_US);
            
            if (!decoder.codec) {
                MLOGE << "❌ [解码器] 输出处理：codec 为 nullptr，退出";
                break;
            }
            if (decoder.window != nullptr) {
                // 诊断：记录渲染状态（前10帧）
                static int renderedFrameCount = 0;
                if (renderedFrameCount < 10) {
                    MLOGD << "📺 [解码器] 释放输出缓冲区 #" << renderedFrameCount << ": index=" << index << ", render=" << (shouldRender ? "是" : "否") << ", age=" << (frameAgeUS / 1000) << "ms";
                }
                renderedFrameCount++;
                
                // ========== Surface消费速度监控 ==========
                auto releaseStart = steady_clock::now();
                AMediaCodec_releaseOutputBuffer(decoder.codec, (size_t)index, shouldRender);
                auto releaseEnd = steady_clock::now();
                auto releaseDuration = duration_cast<microseconds>(releaseEnd - releaseStart);
                releaseOutputBufferTime.add(releaseDuration);
                nReleasedFrames.add(1); // 统计已释放的帧数
                // 注意：不在每次释放时更新 lastConsumptionSpeedCalc，而是使用固定时间窗口计算
                // ========== Surface消费速度监控结束 ==========
            } else {
                // Surface 为 nullptr，不渲染但仍需释放缓冲区
                static int surfaceNullCount = 0;
                surfaceNullCount++;
                if (surfaceNullCount % 100 == 0 || surfaceNullCount <= 5) {
                    MLOGE << "⚠️ [解码器] Surface 为 nullptr，已跳过 " << surfaceNullCount << " 帧的渲染（但仍释放缓冲区）";
                }
                AMediaCodec_releaseOutputBuffer(decoder.codec, (size_t)index, false);
            }
            //but the presentationTime is in US
            if (shouldRender) {
                decodingTime.add(std::chrono::microseconds(nowUS - info.presentationTimeUs));
                nDecodedFrames.add(1);
            } else {
                nSkippedFrames.add(1);
            }
            if (info.flags & AMEDIACODEC_BUFFER_FLAG_END_OF_STREAM) {
                MLOGD<<"Decoder saw EOS";
                decoderSawEOS=true;
                continue;
            }
        } else if (index == AMEDIACODEC_INFO_OUTPUT_FORMAT_CHANGED ) {
            auto format = AMediaCodec_getOutputFormat(decoder.codec);
            int width=0,height=0;
            AMediaFormat_getInt32(format,AMEDIAFORMAT_KEY_WIDTH,&width);
            AMediaFormat_getInt32(format,AMEDIAFORMAT_KEY_HEIGHT,&height);
            MLOGD<<"Actual Width and Height in output "<<width<<","<<height;
            
            // ========== 方案4修正：使用解码器实际输出分辨率设置 Surface 缓冲区 ==========
            // 注意：SPS 解析可能返回硬编码值（如 1280x720），但实际视频可能是 1920x1080
            // 在 OUTPUT_FORMAT_CHANGED 事件中，解码器已经确定了实际输出分辨率
            // 此时使用实际分辨率更新 Surface 缓冲区，确保尺寸匹配
            if (decoder.window != nullptr && width > 0 && height > 0) {
                // 保存视频实际分辨率，供后续 Surface 尺寸变化时使用
                decoder.actualVideoWidth = width;
                decoder.actualVideoHeight = height;
                
                int32_t currentFormat = ANativeWindow_getFormat(decoder.window);
                if (currentFormat <= 0) {
                    currentFormat = 0; // 使用系统默认格式
                }
                
                int surfaceWidth = ANativeWindow_getWidth(decoder.window);
                int surfaceHeight = ANativeWindow_getHeight(decoder.window);
                
                // 检测缓冲区尺寸是否变化
                bool bufferSizeChanged = (decoder.lastBufferWidth != width || decoder.lastBufferHeight != height);
                
                // 使用解码器实际输出分辨率设置缓冲区（而不是硬编码的 SPS 解析值）
                int result = ANativeWindow_setBuffersGeometry(decoder.window, 
                                                         width, height, 
                                                         currentFormat);
                if (result != 0) {
                    MLOGD << "⚠️ [Surface尺寸匹配-修正] 设置缓冲区失败: " << result 
                          << "，解码器输出分辨率: " << width << "x" << height 
                          << "，显示尺寸: " << surfaceWidth << "x" << surfaceHeight;
                } else {
                    // 计算缓冲区大小（估算：RGBA_8888格式，每个像素4字节）
                    long long bufferSizeBytes = (long long)width * height * 4;
                    double bufferSizeMB = bufferSizeBytes / (1024.0 * 1024.0);
                    
                    if (bufferSizeChanged && decoder.lastBufferWidth > 0 && decoder.lastBufferHeight > 0) {
                        long long lastBufferSizeBytes = (long long)decoder.lastBufferWidth * decoder.lastBufferHeight * 4;
                        double lastBufferSizeMB = lastBufferSizeBytes / (1024.0 * 1024.0);
                        MLOGD << "📊 [缓冲区尺寸变化-修正] 从 " << decoder.lastBufferWidth << "x" << decoder.lastBufferHeight 
                              << " (" << std::fixed << std::setprecision(2) << lastBufferSizeMB << " MB)"
                              << " 变为 " << width << "x" << height 
                              << " (" << bufferSizeMB << " MB)";
                    }
                    
                    MLOGD << "✅ [Surface尺寸匹配-修正] 缓冲区已更新为解码器实际分辨率: " << width << "x" << height 
                          << "，显示尺寸: " << surfaceWidth << "x" << surfaceHeight 
                          << "，估算大小: " << std::fixed << std::setprecision(2) << bufferSizeMB << " MB"
                          << "（GPU 自动缩放，支持全屏显示）";
                    
                    // 更新记录的缓冲区尺寸
                    decoder.lastBufferWidth = width;
                    decoder.lastBufferHeight = height;
                }
            }
            // ========== 方案4修正结束 ==========
            
            if(onDecoderRatioChangedCallback!= nullptr && width != 0 && height != 0){
                onDecoderRatioChangedCallback({width, height});
            }
            MLOGD << "AMEDIACODEC_INFO_OUTPUT_FORMAT_CHANGED " << width << " " << height << " " << AMediaFormat_toString(format);
        } else if(index==AMEDIACODEC_INFO_OUTPUT_BUFFERS_CHANGED){
            MLOGD<<"AMEDIACODEC_INFO_OUTPUT_BUFFERS_CHANGED";
        } else if(index==AMEDIACODEC_INFO_TRY_AGAIN_LATER) {
            // 输出缓冲区暂时没有数据，这是正常的（可能是解码延迟或数据尚未准备好）
            // 但如果持续出现，可能是输出缓冲区阻塞，导致输入也无法继续
            static int tryAgainLaterCount = 0;
            static auto lastTryAgainLogTime = steady_clock::now();
            static auto firstTryAgainTime = steady_clock::now();
            static bool hasLoggedFirstTryAgain = false;
            tryAgainLaterCount++;
            
            auto now = steady_clock::now();
            auto elapsedSinceFirst = duration_cast<milliseconds>(now - firstTryAgainTime).count();
            
            // 首次出现时记录（帮助诊断解码器是否启动）
            if (!hasLoggedFirstTryAgain) {
                MLOGD << "💡 [输出缓冲区] 首次 TRY_AGAIN_LATER（解码器可能刚启动，等待第一帧）";
                hasLoggedFirstTryAgain = true;
            }
            
            // 如果持续超过500ms没有输出，可能是输出缓冲区阻塞
            if (elapsedSinceFirst > 500 && tryAgainLaterCount > 50) {
                MLOGE << "⚠️ [输出缓冲区阻塞] 持续 " << elapsedSinceFirst << "ms 没有输出数据（TRY_AGAIN_LATER 出现 " << tryAgainLaterCount << " 次）";
                MLOGE << "⚠️ [输出缓冲区阻塞] 这可能导致输入缓冲区阻塞，建议检查 Surface 状态";
                MLOGE << "⚠️ [输出缓冲区阻塞] decoder.window=" << (decoder.window != nullptr ? "非空" : "nullptr") << ", codec=" << (decoder.codec != nullptr ? "非空" : "nullptr");
                MLOGE << "⚠️ [输出缓冲区阻塞] decoder.configured=" << decoder.configured << ", IS_H265=" << IS_H265;
                
                // 诊断：检查解码器状态
                if (decoder.codec != nullptr && decoder.window != nullptr) {
                    int width = ANativeWindow_getWidth(decoder.window);
                    int height = ANativeWindow_getHeight(decoder.window);
                    MLOGE << "⚠️ [输出缓冲区阻塞] Surface显示尺寸: " << width << "x" << height;
                }
                
                // 输出缓冲区尺寸信息
                if (decoder.lastBufferWidth > 0 && decoder.lastBufferHeight > 0) {
                    long long bufferSizeBytes = (long long)decoder.lastBufferWidth * decoder.lastBufferHeight * 4;
                    double bufferSizeMB = bufferSizeBytes / (1024.0 * 1024.0);
                    MLOGE << "⚠️ [输出缓冲区阻塞] 缓冲区尺寸: " << decoder.lastBufferWidth << "x" << decoder.lastBufferHeight 
                          << " (" << std::fixed << std::setprecision(2) << bufferSizeMB << " MB)";
                } else {
                    MLOGE << "⚠️ [输出缓冲区阻塞] 缓冲区尺寸: 未知（lastBufferWidth=" << decoder.lastBufferWidth 
                          << ", lastBufferHeight=" << decoder.lastBufferHeight << "）";
                }
                
                // 输出实际视频分辨率
                if (decoder.actualVideoWidth > 0 && decoder.actualVideoHeight > 0) {
                    MLOGE << "⚠️ [输出缓冲区阻塞] 视频实际分辨率: " << decoder.actualVideoWidth << "x" << decoder.actualVideoHeight;
                } else {
                    MLOGE << "⚠️ [输出缓冲区阻塞] 视频实际分辨率: 未知";
                }
                
                // 输出Surface消费速度信息
                // 注意：由于 lastConsumptionSpeedCalc 不在每次释放帧时更新，这里的时间窗口
                // 是从上次计算消费速度到现在的时间，应该是一个合理的时间窗口（>=100ms）
                float avgReleaseTime = releaseOutputBufferTime.getAvg_ms();
                int releasedFramesDelta = nReleasedFrames.getDeltaSinceLastCall();
                auto timeSinceLastCalc = duration_cast<milliseconds>(now - lastConsumptionSpeedCalc).count();
                
                float consumptionFPS = 0.0f;
                bool timeWindowValid = (timeSinceLastCalc >= 100); // 至少100ms才认为时间窗口有效
                
                if (timeSinceLastCalc > 0) {
                    consumptionFPS = (float)releasedFramesDelta * 1000.0f / (float)timeSinceLastCalc;
                }
                
                // 更新计算时间基准（用于下次计算）
                lastConsumptionSpeedCalc = now;
                
                MLOGE << "⚠️ [输出缓冲区阻塞] Surface消费速度: " << std::fixed << std::setprecision(2) << consumptionFPS << " FPS"
                      << " (时间窗口: " << timeSinceLastCalc << " ms"
                      << (timeWindowValid ? " ✅" : " ⚠️时间窗口过短，可能不准确")
                      << ", 释放帧数: " << releasedFramesDelta << ")"
                      << ", 平均释放耗时: " << avgReleaseTime << " ms";
                
                // 输出最近帧的释放时间（如果有）
                if (avgReleaseTime > 0) {
                    MLOGE << "⚠️ [输出缓冲区阻塞] 消费速度分析: "
                          << (consumptionFPS > 0 && consumptionFPS < 30.0f ? "消费速度过慢（<30 FPS）" : 
                              consumptionFPS >= 30.0f && consumptionFPS < 50.0f ? "消费速度较慢（30-50 FPS）" :
                              consumptionFPS >= 50.0f ? "消费速度正常（>=50 FPS）" : "无法计算消费速度");
                }
                
                // ========== Surface 消费停止检测和恢复 ==========
                // 检测 Surface 是否完全停止消费（释放帧数 = 0）
                if (releasedFramesDelta == 0 && timeSinceLastCalc >= 500) {
                    MLOGE << "❌ [Surface消费停止] 检测到 Surface 完全停止消费（" << timeSinceLastCalc << "ms 内未释放任何帧）";
                    MLOGE << "❌ [Surface消费停止] 可能原因：Surface 被重建、GPU 停止工作、或缓冲区队列已满";
                    
                    // 检查 Surface 状态
                    if (decoder.window != nullptr) {
                        int surfaceWidth = ANativeWindow_getWidth(decoder.window);
                        int surfaceHeight = ANativeWindow_getHeight(decoder.window);
                        MLOGE << "❌ [Surface消费停止] Surface 状态：存在，尺寸=" << surfaceWidth << "x" << surfaceHeight;
                        
                        // 检查 Surface 尺寸是否发生变化（可能是全屏切换导致的问题）
                        if (decoder.lastWidth > 0 && decoder.lastHeight > 0) {
                            int widthDiff = abs(surfaceWidth - decoder.lastWidth);
                            int heightDiff = abs(surfaceHeight - decoder.lastHeight);
                            if (widthDiff > 50 || heightDiff > 50) {
                                MLOGE << "❌ [Surface消费停止] ⚠️ Surface 尺寸发生显著变化（" 
                                      << decoder.lastWidth << "x" << decoder.lastHeight 
                                      << " → " << surfaceWidth << "x" << surfaceHeight 
                                      << "），可能是全屏切换导致 Surface 重建";
                            }
                        }
                    } else {
                        MLOGE << "❌ [Surface消费停止] Surface 为 nullptr，需要重新设置 Surface";
                    }
                    
                    // 触发最激进的恢复措施
                    decoder.outputBlockingDetected = true;
                    decoder.currentSkipRatio = 10; // 90%跳帧率，大幅降低输入负载
                    decoder.targetFPS = 30.0f; // 降低目标帧率到 30 FPS
                    
                    MLOGE << "❌ [Surface消费停止] 已启用最激进的恢复措施：跳帧率=90%，目标帧率=30 FPS";
                    MLOGE << "❌ [Surface消费停止] 建议：检查 GPU 使用情况，或等待 Surface 恢复";
                    
                    // 触发 GPU 诊断（使用缓存的类引用）
                    callDiagnoseGpuOnBlocking(javaVm, mainActivityClass);
                } else if (consumptionFPS > 0 && consumptionFPS < 30.0f) {
                    // 消费速度过慢（但未完全停止）
                    decoder.outputBlockingDetected = true;
                    decoder.currentSkipRatio = 4; // 75%跳帧率
                    decoder.targetFPS = 45.0f; // 降低目标帧率到 45 FPS
                    MLOGE << "⚠️ [Surface消费过慢] 消费速度=" << consumptionFPS << " FPS，已启用恢复措施：跳帧率=75%，目标帧率=45 FPS";
                } else {
                    // 消费速度正常或无法计算，使用标准跳帧策略
                    decoder.outputBlockingDetected = true;
                    decoder.currentSkipRatio = 4; // 75%跳帧率
                }
                // ========== Surface 消费停止检测和恢复结束 ==========
                
                // 重置计数器，避免日志过多
                tryAgainLaterCount = 0;
                firstTryAgainTime = now;
            }
            
            // 每5秒记录一次统计
            if (duration_cast<seconds>(now - lastTryAgainLogTime).count() >= 5) {
                // 如果5秒内持续 TRY_AGAIN_LATER，说明确实有问题
                if (tryAgainLaterCount > 100) {
                    MLOGE << "❌ [输出缓冲区阻塞] 过去5秒内持续 TRY_AGAIN_LATER（出现 " << tryAgainLaterCount << " 次），解码器可能未正常工作";
                    // 严重阻塞，使用最激进的跳帧策略
                    decoder.outputBlockingDetected = true;
                    decoder.currentSkipRatio = 10; // 90%跳帧率
                } else if (tryAgainLaterCount > 50) {
                    // 中等阻塞
                    decoder.outputBlockingDetected = true;
                    decoder.currentSkipRatio = 4; // 75%跳帧率
                    MLOGD << "💡 [输出缓冲区] 检测到中等阻塞，已启用跳帧策略（跳帧率: 75%）";
                } else if (tryAgainLaterCount < 20) {
                    // 阻塞缓解，恢复正常
                    decoder.outputBlockingDetected = false;
                    decoder.currentSkipRatio = 1; // 不跳帧
                    // 恢复目标帧率（如果之前被降低）
                    if (decoder.targetFPS < 60.0f) {
                        decoder.targetFPS = 60.0f;
                        MLOGD << "✅ [输出缓冲区] 阻塞已缓解，恢复目标帧率到 60 FPS";
                    }
                } else {
                    MLOGD << "💡 [输出缓冲区] 统计：TRY_AGAIN_LATER 频率正常（过去5秒内出现 " << tryAgainLaterCount << " 次）";
                }
                tryAgainLaterCount = 0;
                lastTryAgainLogTime = now;
                firstTryAgainTime = now; // 重置首次时间
            }
        } else {
            // Most like AMediaCodec_stop() was called
            MLOGE << "❌ [解码器] dequeueOutputBuffer 返回错误码: " << (int)index << "，退出输出循环";
            MLOGE << "❌ [解码器] 解码器状态：configured=" << decoder.configured << ", codec=" << (decoder.codec != nullptr ? "非空" : "nullptr") << ", window=" << (decoder.window != nullptr ? "非空" : "nullptr");
            decoderProducedUnknown=true;
            continue;
        }
        //every 2 seconds recalculate the current fps and bitrate
        const auto now=steady_clock::now();
        const auto delta=now-decodingInfo.lastCalculation;
        if(delta>DECODING_INFO_RECALCULATION_INTERVAL){
            decodingInfo.lastCalculation=steady_clock::now();
            decodingInfo.currentFPS=(float)nDecodedFrames.getDeltaSinceLastCall()/(float)duration_cast<seconds>(delta).count();
            decodingInfo.currentKiloBitsPerSecond=((float)nNALUBytesFed.getDeltaSinceLastCall()/duration_cast<seconds>(delta).count())/1024.0f*8.0f;
            //and recalculate the avg latencies. If needed,also print the log.
            decodingInfo.avgDecodingTime_ms=decodingTime.getAvg_ms();
            decodingInfo.avgParsingTime_ms=parsingTime.getAvg_ms();
            decodingInfo.avgWaitForInputBTime_ms=waitForInputB.getAvg_ms();
            decodingInfo.nDecodedFrames=nDecodedFrames.getAbsolute();
            printAvgLog();
            if(onDecodingInfoChangedCallback!= nullptr){
                onDecodingInfoChangedCallback(decodingInfo);
            }
        }
    }
    MLOGD<<"Exit CheckOutputLoop";
}

void VideoDecoder::printAvgLog() {
    if(PRINT_DEBUG_INFO){
        auto now=steady_clock::now();
        if((now-lastLog)>TIME_BETWEEN_LOGS){
            lastLog=now;
            std::ostringstream frameLog;
            frameLog<<std::fixed;
            float avgDecodingLatencySum=decodingInfo.avgParsingTime_ms+decodingInfo.avgWaitForInputBTime_ms+
                                        decodingInfo.avgDecodingTime_ms;
            frameLog<<"......................Decoding Latency Averages......................"<<
                    "\nParsing:"<<decodingInfo.avgParsingTime_ms
                    <<" | WaitInputBuffer:"<<decodingInfo.avgWaitForInputBTime_ms
                    <<" | Decoding:"<<decodingInfo.avgDecodingTime_ms
                    <<" | Decoding Latency Sum:"<<avgDecodingLatencySum<<
                    "\nN NALUS:"<<decodingInfo.nNALU
                    <<" | N NALUES feeded:" <<decodingInfo.nNALUSFeeded<<" | N Decoded Frames:"<<nDecodedFrames.getAbsolute()
                    <<" | N Skipped Frames:"<<nSkippedFrames.getAbsolute()<<
                    "\nReleaseOutputBuffer Avg:"<<releaseOutputBufferTime.getAvg_ms()<<" ms"<<
                    "\nFPS:"<<decodingInfo.currentFPS;
                // 输出消费速度统计（使用固定时间窗口）
                int releasedFramesDelta = nReleasedFrames.getDeltaSinceLastCall();
                auto timeSinceLastCalc = duration_cast<milliseconds>(now - lastConsumptionSpeedCalc).count();
                if (timeSinceLastCalc > 0 && releasedFramesDelta > 0) {
                    float consumptionFPS = (float)releasedFramesDelta * 1000.0f / (float)timeSinceLastCalc;
                    frameLog << "\nSurface消费速度: " << std::fixed << std::setprecision(2) << consumptionFPS << " FPS"
                             << " (释放 " << releasedFramesDelta << " 帧，耗时 " << timeSinceLastCalc << " ms)";
                    // 更新计算时间基准
                    lastConsumptionSpeedCalc = now;
                } else {
                    frameLog << "\nSurface消费速度: 无法计算（时间窗口过短或未释放帧）";
                }
            MLOGD<<frameLog.str();
        }
    }
}

void VideoDecoder::resetStatistics() {
    nDecodedFrames.reset();
    nNALUBytesFed.reset();
    nSkippedFrames.reset();
    parsingTime.reset();
    waitForInputB.reset();
    decodingTime.reset();
    releaseOutputBufferTime.reset();
    nReleasedFrames.reset();
    lastConsumptionSpeedCalc = steady_clock::now();
    decodingInfo={};
    // 清空帧缓冲池
    std::lock_guard<std::mutex> lock(mFrameBufferMutex);
    while(!mFrameBufferPool.empty()){
        mFrameBufferPool.pop();
    }
    // 清空输入队列
    std::lock_guard<std::mutex> inputLock(mInputQueueMutex);
    while(!mInputQueue.empty()){
        mInputQueue.pop();
    }
}

// 输入处理线程循环（双线程架构）
void VideoDecoder::inputProcessingLoop() {
    NDKThreadHelper::setProcessThreadPriorityAttachDetach(javaVm, -15, "LLDInputProcess");
    MLOGD << "输入处理线程启动";
    
    while(!mShouldStopThreads.load()){
        std::shared_ptr<NALU> naluPtr = nullptr;
        
        // 从输入队列获取NALU
        {
            std::unique_lock<std::mutex> lock(mInputQueueMutex);
            mInputQueueCondition.wait_for(lock, std::chrono::milliseconds(100), [this]{
                return !mInputQueue.empty() || mShouldStopThreads.load();
            });
            
            if(mShouldStopThreads.load()){
                break;
            }
            
            if(!mInputQueue.empty()){
                naluPtr = mInputQueue.front();
                mInputQueue.pop();
            }
        }
        
        if(naluPtr){
            // 处理NALU
            feedDecoder(*naluPtr);
        }
    }
    
    MLOGD << "输入处理线程退出";
}

// 输出处理线程循环（双线程架构，使用帧缓冲池）
void VideoDecoder::outputProcessingLoop() {
    NDKThreadHelper::setProcessThreadPriorityAttachDetach(javaVm, -16, "LLDOutputProcess");
    MLOGD << "输出处理线程启动";
    
    while(!mShouldStopThreads.load()){
        // 从帧缓冲池获取帧
        std::shared_ptr<FrameBuffer> frame = nullptr;
        {
            std::unique_lock<std::mutex> lock(mFrameBufferMutex);
            mFrameBufferCondition.wait_for(lock, std::chrono::milliseconds(10), [this]{
                return !mFrameBufferPool.empty() || mShouldStopThreads.load();
            });
            
            if(mShouldStopThreads.load()){
                break;
            }
            
            if(!mFrameBufferPool.empty()){
                frame = mFrameBufferPool.front();
                mFrameBufferPool.pop();
            }
        }
        
        if(frame && !frame->rendered && decoder.window != nullptr){
            // 使用动态跳帧策略决定是否渲染
            const auto now = steady_clock::now();
            const int64_t nowUS = (int64_t)duration_cast<microseconds>(now.time_since_epoch()).count();
            const int64_t frameAgeUS = nowUS - frame->presentationTimeUs;
            
            // 使用动态跳帧策略，考虑阻塞状态
            int skipRatio = decoder.outputBlockingDetected ? decoder.currentSkipRatio : calculateDynamicSkipRatio(0, frameAgeUS);
            bool shouldRender = (skipRatio == 1) || ((frame->bufferIndex % skipRatio) == 0);
            
            if(shouldRender){
                const auto beforeRelease = steady_clock::now();
                AMediaCodec_releaseOutputBuffer(decoder.codec, (size_t)frame->bufferIndex, true);
                const auto afterRelease = steady_clock::now();
                const auto releaseTime = duration_cast<microseconds>(afterRelease - beforeRelease).count();
                releaseOutputBufferTime.add(std::chrono::microseconds(releaseTime));
                
                frame->rendered = true;
                nDecodedFrames.add(1);
            } else {
                // 跳过渲染，直接释放缓冲区
                AMediaCodec_releaseOutputBuffer(decoder.codec, (size_t)frame->bufferIndex, false);
                nSkippedFrames.add(1);
            }
        }
    }
    
    MLOGD << "输出处理线程退出";
}

// 动态跳帧策略：根据当前状态计算跳帧率
int VideoDecoder::calculateDynamicSkipRatio(int consecutiveFrames, int64_t frameAgeUs) const {
    // 如果检测到输出阻塞，使用更激进的跳帧策略
    if (decoder.outputBlockingDetected) {
        // 使用当前设置的跳帧率
        return decoder.currentSkipRatio;
    }
    
    // 根据帧年龄调整（帧过期时跳帧）
    if (frameAgeUs > 100000) { // 超过100ms
        return 4; // 75%跳帧率
    }
    if (frameAgeUs > 50000) { // 超过50ms
        return 3; // 66%跳帧率
    }
    
    // 根据当前帧率和目标帧率调整
    if (decodingInfo.currentFPS > 0 && decodingInfo.currentFPS > decoder.targetFPS * 1.2f) {
        // 帧率超过目标20%，轻微跳帧
        return 2; // 50%跳帧率
    }
    
    // 正常情况：不跳帧
    return 1;
}