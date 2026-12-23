package com.agc.groundcontrol.ipc.video;

import android.content.Context;

import java.util.Map;

import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.StandardMessageCodec;
import io.flutter.plugin.platform.PlatformView;
import io.flutter.plugin.platform.PlatformViewFactory;

/**
 * VideoSurfaceViewFactory for Flutter Platform View
 * 创建 VideoSurfaceView 实例
 */
public class VideoSurfaceViewFactory extends PlatformViewFactory {
    private final BinaryMessenger messenger;
    private final OnSurfaceReadyCallback onSurfaceReadyCallback;
    private final OnSurfaceDestroyedCallback onSurfaceDestroyedCallback;
    private final OnSurfaceSizeChangedCallback onSurfaceSizeChangedCallback;

    public interface OnSurfaceReadyCallback {
        void onSurfaceReady(int viewId, android.view.Surface surface);
    }

    public interface OnSurfaceDestroyedCallback {
        void onSurfaceDestroyed(int viewId);
    }
    
    public interface OnSurfaceSizeChangedCallback {
        void onSurfaceSizeChanged(int viewId, android.view.Surface surface, int width, int height);
    }

    public VideoSurfaceViewFactory(
            BinaryMessenger messenger,
            OnSurfaceReadyCallback onSurfaceReadyCallback,
            OnSurfaceDestroyedCallback onSurfaceDestroyedCallback,
            OnSurfaceSizeChangedCallback onSurfaceSizeChangedCallback) {
        super(StandardMessageCodec.INSTANCE);
        this.messenger = messenger;
        this.onSurfaceReadyCallback = onSurfaceReadyCallback;
        this.onSurfaceDestroyedCallback = onSurfaceDestroyedCallback;
        this.onSurfaceSizeChangedCallback = onSurfaceSizeChangedCallback;
    }

    @Override
    public PlatformView create(Context context, int viewId, Object args) {
        // 关键修复：在 Android 11 上，不应该创建 PlatformView
        // 因为 Android 11 使用直接 SurfaceView（通过 WindowManager），而不是 PlatformView
        int sdkInt = android.os.Build.VERSION.SDK_INT;
        if (sdkInt <= 30) { // Android 11 (API 30)
            android.util.Log.e("VideoSurfaceViewFactory", "❌ [Android 11] 不应该创建 PlatformView，viewId=" + viewId);
            android.util.Log.e("VideoSurfaceViewFactory", "❌ [Android 11] Android 11 使用直接 SurfaceView（通过 WindowManager），返回空 PlatformView");
            android.util.Log.e("VideoSurfaceViewFactory", "❌ [Android 11] SDK版本: " + sdkInt + ", 应该使用直接 SurfaceView");
            // 返回一个空的 PlatformView，避免创建真正的 VideoSurfaceView
            return new EmptyPlatformView(context);
        }
        
        android.util.Log.d("VideoSurfaceViewFactory", "📹 [创建] 开始创建 VideoSurfaceView: viewId=" + viewId);
        android.util.Log.d("VideoSurfaceViewFactory", "📹 [创建] Context: " + (context != null ? "非空" : "null"));
        android.util.Log.d("VideoSurfaceViewFactory", "📹 [创建] Callbacks: ready=" + (onSurfaceReadyCallback != null) + ", destroyed=" + (onSurfaceDestroyedCallback != null) + ", sizeChanged=" + (onSurfaceSizeChangedCallback != null));
        
        VideoSurfaceView view = new VideoSurfaceView(context);
        android.util.Log.d("VideoSurfaceViewFactory", "✅ [创建] VideoSurfaceView 实例已创建: viewId=" + viewId);
        
        view.setViewId(viewId);
        android.util.Log.d("VideoSurfaceViewFactory", "✅ [创建] viewId 已设置: viewId=" + viewId);
        
        // 设置 Surface 就绪回调
        view.setOnSurfaceReadyListener((id, surface) -> {
            android.util.Log.d("VideoSurfaceViewFactory", "✅ [回调] Surface 就绪: viewId=" + id + ", surface=" + (surface != null ? "非空" : "null"));
            if (onSurfaceReadyCallback != null) {
                android.util.Log.d("VideoSurfaceViewFactory", "✅ [回调] 调用 onSurfaceReadyCallback: viewId=" + id);
                onSurfaceReadyCallback.onSurfaceReady(id, surface);
            } else {
                android.util.Log.e("VideoSurfaceViewFactory", "❌ [回调] onSurfaceReadyCallback 为 null!");
            }
        });
        
        // 设置 Surface 销毁回调
        view.setOnSurfaceDestroyedListener((id) -> {
            android.util.Log.d("VideoSurfaceViewFactory", "🗑️ [回调] Surface 销毁: viewId=" + id);
            if (onSurfaceDestroyedCallback != null) {
                onSurfaceDestroyedCallback.onSurfaceDestroyed(id);
            }
        });
        
        // 设置 Surface 尺寸变化回调
        view.setOnSurfaceSizeChangedListener((id, surface, width, height) -> {
            android.util.Log.d("VideoSurfaceViewFactory", "📐 [回调] Surface 尺寸变化: viewId=" + id + ", " + width + "x" + height);
            if (onSurfaceSizeChangedCallback != null) {
                onSurfaceSizeChangedCallback.onSurfaceSizeChanged(id, surface, width, height);
            }
        });
        
        android.util.Log.d("VideoSurfaceViewFactory", "✅ [创建] VideoSurfaceView 创建完成，所有回调已设置: viewId=" + viewId);
        return view;
    }
}

