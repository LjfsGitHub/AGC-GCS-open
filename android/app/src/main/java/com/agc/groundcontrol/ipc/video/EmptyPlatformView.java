package com.agc.groundcontrol.ipc.video;

import android.content.Context;
import android.view.View;
import io.flutter.plugin.platform.PlatformView;

/**
 * EmptyPlatformView - 用于 Android 11 的占位 PlatformView
 * 在 Android 11 上，不应该创建真正的 VideoSurfaceView，而是使用直接 SurfaceView
 * 这个类提供一个空的 PlatformView，避免创建真正的 VideoSurfaceView
 */
public class EmptyPlatformView implements PlatformView {
    private final View view;
    
    public EmptyPlatformView(Context context) {
        // 创建一个完全透明且不可见的 View
        view = new View(context);
        // 关键修复：使用 INVISIBLE 而不是 GONE，因为 GONE 可能在某些布局中仍然占用空间
        // 同时设置所有可能的隐藏属性
        view.setVisibility(View.INVISIBLE);
        view.setAlpha(0.0f);
        // 设置最小尺寸为 0，确保不占用任何空间
        view.setMinimumWidth(0);
        view.setMinimumHeight(0);
        // 设置布局参数，确保不占用空间
        android.view.ViewGroup.LayoutParams params = new android.view.ViewGroup.LayoutParams(0, 0);
        view.setLayoutParams(params);
        // 关键修复：设置背景为透明，确保没有任何视觉效果
        view.setBackgroundColor(android.graphics.Color.TRANSPARENT);
        // 关键修复：禁用所有触摸事件
        view.setClickable(false);
        view.setFocusable(false);
        view.setFocusableInTouchMode(false);
        // 关键修复：设置 Z 轴顺序为最低，确保不会遮挡其他视图
        view.setZ(0.0f);
        android.util.Log.e("EmptyPlatformView", "✅ [创建] EmptyPlatformView 已创建（Android 11 占位），viewId=" + System.identityHashCode(view));
        android.util.Log.e("EmptyPlatformView", "✅ [创建] EmptyPlatformView 尺寸: 0x0, visibility=INVISIBLE, alpha=0.0, background=TRANSPARENT");
    }
    
    @Override
    public View getView() {
        // 确保返回的 View 是完全隐藏的
        if (view.getVisibility() != View.INVISIBLE) {
            view.setVisibility(View.INVISIBLE);
        }
        if (view.getAlpha() != 0.0f) {
            view.setAlpha(0.0f);
        }
        // 确保背景始终透明
        if (view.getBackground() == null || !(view.getBackground() instanceof android.graphics.drawable.ColorDrawable) || 
            ((android.graphics.drawable.ColorDrawable) view.getBackground()).getColor() != android.graphics.Color.TRANSPARENT) {
            view.setBackgroundColor(android.graphics.Color.TRANSPARENT);
        }
        return view;
    }
    
    @Override
    public void dispose() {
        // 空实现，不需要清理任何资源
        android.util.Log.d("EmptyPlatformView", "🗑️ [销毁] EmptyPlatformView 已销毁");
    }
}

