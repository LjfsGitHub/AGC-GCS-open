package com.agc.groundcontrol.ipc.video;

import android.content.Context;
import android.os.Handler;
import android.os.Looper;
import android.util.AttributeSet;
import android.view.Surface;
import android.view.SurfaceHolder;
import android.view.SurfaceView;

import io.flutter.plugin.platform.PlatformView;

/**
 * VideoSurfaceView for Flutter Platform View
 * 用于 OpenIpc 视频流的 SurfaceView
 */
public class VideoSurfaceView extends SurfaceView implements SurfaceHolder.Callback, PlatformView {
    private SurfaceHolder surfaceHolder;
    private OnSurfaceReadyListener onSurfaceReadyListener;
    private OnSurfaceDestroyedListener onSurfaceDestroyedListener;
    private OnSurfaceSizeChangedListener onSurfaceSizeChangedListener;
    private int viewId;
    
    // 尺寸变化防抖机制：避免频繁触发导致解码器频繁重新配置
    private int lastWidth = 0;
    private int lastHeight = 0;
    private static final int SIZE_CHANGE_THRESHOLD = 50; // 尺寸变化阈值（像素），小于此值忽略
    private static final long DEBOUNCE_DELAY_MS = 300; // 防抖延迟（毫秒）
    private Handler debounceHandler = new Handler(Looper.getMainLooper());
    private Runnable pendingSizeChangeRunnable = null;
    
    // Android 11 兼容性：Surface 创建检查机制
    private boolean surfaceReadyTriggered = false; // 防止重复触发回调
    private Handler checkHandler = new Handler(Looper.getMainLooper());
    private Runnable surfaceCheckRunnable = null;
    private int checkCount = 0;
    private static final int MAX_CHECK_COUNT = 30; // 最多检查 30 次（15秒），给 Android 11 更多时间恢复 Presentation
    
    // Surface 尺寸无效时重新创建机制
    private Handler recreateHandler = new Handler(Looper.getMainLooper());
    private Runnable recreateRunnable = null;
    private int invalidSizeCount = 0; // 连续无效尺寸计数
    private static final int MAX_INVALID_SIZE_COUNT = 3; // 连续 3 次无效尺寸后重新创建

    public interface OnSurfaceReadyListener {
        void onSurfaceReady(int viewId, Surface surface);
    }

    public interface OnSurfaceDestroyedListener {
        void onSurfaceDestroyed(int viewId);
    }
    
    public interface OnSurfaceSizeChangedListener {
        void onSurfaceSizeChanged(int viewId, Surface surface, int width, int height);
    }

    public VideoSurfaceView(Context context) {
        super(context);
        init();
    }

    public VideoSurfaceView(Context context, AttributeSet attrs) {
        super(context, attrs);
        init();
    }

    public VideoSurfaceView(Context context, AttributeSet attrs, int defStyleAttr) {
        super(context, attrs, defStyleAttr);
        init();
    }

    private void init() {
        android.util.Log.d("VideoSurfaceView", "🔧 [init] 开始初始化 VideoSurfaceView: viewId=" + viewId);
        surfaceHolder = getHolder();
        if (surfaceHolder == null) {
            android.util.Log.e("VideoSurfaceView", "❌ [init] SurfaceHolder 为 null!");
            return;
        }
        surfaceHolder.addCallback(this);
        android.util.Log.d("VideoSurfaceView", "✅ [init] SurfaceHolder 回调已添加");
        
        // Android 11 兼容性修复：
        // 1. SURFACE_TYPE_PUSH_BUFFERS 在 Android 11+ 已废弃，仅在旧版本使用
        // 2. 不设置 Z-Order，让系统自动处理（避免 Surface 尺寸无效）
        try {
            // Android 11 (API 30) 及以下版本才需要设置 setType
            if (android.os.Build.VERSION.SDK_INT < android.os.Build.VERSION_CODES.R) {
                // Android 10 及以下版本
                surfaceHolder.setType(SurfaceHolder.SURFACE_TYPE_PUSH_BUFFERS);
                android.util.Log.d("VideoSurfaceView", "✅ [init] 已设置 Surface 类型: SURFACE_TYPE_PUSH_BUFFERS (Android < 11)");
            } else {
                // Android 11+ 不再需要 setType，SurfaceView 默认使用硬件加速
                android.util.Log.d("VideoSurfaceView", "💡 [init] Android 11+ (API " + android.os.Build.VERSION.SDK_INT + ")，跳过 setType（已废弃）");
            }
        } catch (Exception e) {
            android.util.Log.w("VideoSurfaceView", "⚠️ [init] 设置 Surface 类型失败: " + e.getMessage());
        }
        
        // Android 11 兼容性：不设置 Z-Order，让系统自动处理
        // 注意：setZOrderMediaOverlay 在某些 Android 11 设备上可能导致 Surface 尺寸无效
        // 移除 Z-Order 设置，使用默认行为
        android.util.Log.d("VideoSurfaceView", "💡 [init] 不设置 Z-Order，使用系统默认行为");
        
        // Android 11 兼容性：确保 View 可见，这对于 Surface 创建很重要
        setVisibility(VISIBLE);
        android.util.Log.d("VideoSurfaceView", "✅ [init] 已设置 View 可见");
        
        // Android 11 兼容性：如果 View 已经附加到窗口，立即请求布局以触发 Surface 创建
        post(new Runnable() {
            @Override
            public void run() {
                if (getWindowToken() != null) {
                    android.util.Log.d("VideoSurfaceView", "🔧 [init] View 已附加到窗口，立即请求布局以触发 Surface 创建: viewId=" + viewId);
                    requestLayout();
                    invalidate();
                } else {
                    android.util.Log.d("VideoSurfaceView", "💡 [init] View 尚未附加到窗口，等待 onAttachedToWindow: viewId=" + viewId);
                }
            }
        });
        
        // Android 11 兼容性：添加延迟检查，确保 Surface 创建回调被触发
        // 如果 Presentation 被关闭导致 Surface 创建失败，等待一段时间后重试
        android.util.Log.d("VideoSurfaceView", "🔧 [init] 启动 Surface 创建检查机制");
        startSurfaceCheck();
        
        // Android 11 兼容性：延迟后主动触发 Surface 创建（适用于窗口已显示但 Surface 未创建的情况）
        postDelayed(new Runnable() {
            @Override
            public void run() {
                // 检查 View 是否已附加到窗口
                if (getWindowToken() != null) {
                    android.util.Log.d("VideoSurfaceView", "🔧 [init] View 已附加到窗口，主动触发 Surface 创建: viewId=" + viewId);
                    // 确保 View 可见
                    setVisibility(VISIBLE);
                    // 请求布局，触发 Surface 创建
                    requestLayout();
                    invalidate();
                    // 强制 SurfaceHolder 创建 Surface
                    try {
                        // 通过设置格式来触发 Surface 创建
                        // 修复：使用 OPAQUE 格式，确保视频背景不透明，可以正常显示视频
                        // TRANSLUCENT 会导致视频背景透明，无法看到视频内容
                        surfaceHolder.setFormat(android.graphics.PixelFormat.OPAQUE);
                    } catch (Exception e) {
                        android.util.Log.w("VideoSurfaceView", "⚠️ [init] 设置 Surface 格式失败: " + e.getMessage());
                    }
                } else {
                    android.util.Log.d("VideoSurfaceView", "💡 [init] View 尚未附加到窗口，等待 onAttachedToWindow: viewId=" + viewId);
                }
            }
        }, 300); // 延迟 300ms 后检查，确保窗口已显示
        
        android.util.Log.d("VideoSurfaceView", "✅ [init] VideoSurfaceView 初始化完成: viewId=" + viewId);
    }
    
    private void startSurfaceCheck() {
        // 取消之前的检查
        if (surfaceCheckRunnable != null) {
            checkHandler.removeCallbacks(surfaceCheckRunnable);
        }
        
        checkCount = 0;
        surfaceCheckRunnable = new Runnable() {
            @Override
            public void run() {
                if (surfaceReadyTriggered) {
                    // 已经触发过，停止检查
                    android.util.Log.d("VideoSurfaceView", "💡 [Surface检查] Surface 已触发，停止检查: viewId=" + viewId);
                    return;
                }
                
                checkCount++;
                android.util.Log.d("VideoSurfaceView", "🔍 [Surface检查] 第 " + checkCount + " 次检查: viewId=" + viewId);
                
                // Android 11 兼容性：即使 View 还没有附加到窗口，也尝试获取 Surface
                // 在某些情况下，Surface 可能已经创建，但 View 还没有附加到窗口
                boolean isAttached = (getWindowToken() != null);
                
                if (!isAttached) {
                    android.util.Log.w("VideoSurfaceView", "⚠️ [Surface检查] View 尚未附加到窗口，但仍尝试检查 Surface: viewId=" + viewId + ", checkCount=" + checkCount);
                    // 即使 View 没有附加，也尝试获取 Surface（Android 11 兼容性）
                }
                
                // 检查 Surface 是否已创建但没有触发回调
                try {
                    Surface surface = surfaceHolder.getSurface();
                    if (surface != null) {
                        boolean isValid = surface.isValid();
                        android.util.Log.d("VideoSurfaceView", "🔍 [Surface检查] Surface 存在: isValid=" + isValid + ", isAttached=" + isAttached + ", viewId=" + viewId);
                        
                        if (isValid && onSurfaceReadyListener != null) {
                            // Surface 已创建但回调可能没有触发，手动触发
                            android.util.Log.w("VideoSurfaceView", "✅ [Surface检查] Surface 已创建但回调未触发，立即手动触发: viewId=" + viewId + ", checkCount=" + checkCount + ", isAttached=" + isAttached);
                            surfaceReadyTriggered = true;
                            // 取消后续检查
                            if (surfaceCheckRunnable != null) {
                                checkHandler.removeCallbacks(surfaceCheckRunnable);
                                surfaceCheckRunnable = null;
                            }
                            onSurfaceReadyListener.onSurfaceReady(viewId, surface);
                            return;
                        } else if (!isValid) {
                            android.util.Log.w("VideoSurfaceView", "⚠️ [Surface检查] Surface 存在但无效: viewId=" + viewId + ", checkCount=" + checkCount);
                            // Android 11 兼容性：如果 Surface 无效，尝试强制触发创建
                            if (checkCount % 3 == 0) {
                                android.util.Log.d("VideoSurfaceView", "🔧 [Surface检查] 尝试强制触发 Surface 创建: viewId=" + viewId);
                                post(new Runnable() {
                                    @Override
                                    public void run() {
                                        setVisibility(VISIBLE);
                                        requestLayout();
                                        invalidate();
                                    }
                                });
                            }
                        } else if (onSurfaceReadyListener == null) {
                            android.util.Log.w("VideoSurfaceView", "⚠️ [Surface检查] onSurfaceReadyListener 为 null: viewId=" + viewId);
                        }
                    } else {
                        android.util.Log.d("VideoSurfaceView", "💡 [Surface检查] Surface 为 null: viewId=" + viewId + ", checkCount=" + checkCount + ", isAttached=" + isAttached);
                        // Surface 为 null，尝试强制触发创建
                        if (checkCount % 3 == 0) {
                            android.util.Log.d("VideoSurfaceView", "🔧 [Surface检查] Surface 为 null，尝试强制触发创建: viewId=" + viewId);
                            post(new Runnable() {
                                @Override
                                public void run() {
                                    setVisibility(VISIBLE);
                                    requestLayout();
                                    invalidate();
                                }
                            });
                        }
                    }
                } catch (Exception e) {
                    android.util.Log.e("VideoSurfaceView", "❌ [Surface检查] 检查 Surface 时发生异常: " + e.getMessage(), e);
                }
                
                // 如果 View 还没有附加到窗口，继续等待
                if (!isAttached) {
                    if (checkCount < MAX_CHECK_COUNT) {
                        checkHandler.postDelayed(this, 500);
                    } else {
                        android.util.Log.e("VideoSurfaceView", "❌ [Surface检查] View 附加超时，已检查 " + checkCount + " 次: viewId=" + viewId);
                    }
                    return;
                }
                
                // 继续检查或超时
                if (checkCount < MAX_CHECK_COUNT) {
                    // Surface 未创建，可能是 Presentation 被关闭，等待一段时间后重试
                    if (checkCount == 1) {
                        android.util.Log.w("VideoSurfaceView", "⚠️ [Surface检查] Surface 未创建，开始定期检查: viewId=" + viewId);
                    }
                    // 延迟 500ms 后再次检查
                    checkHandler.postDelayed(this, 500);
                } else {
                    android.util.Log.e("VideoSurfaceView", "❌ [Surface检查] Surface 检查超时，已检查 " + checkCount + " 次: viewId=" + viewId);
                }
            }
        };
        // 延迟 500ms 后首次检查
        android.util.Log.d("VideoSurfaceView", "⏰ [Surface检查] 将在 500ms 后开始检查 Surface: viewId=" + viewId);
        checkHandler.postDelayed(surfaceCheckRunnable, 500);
    }

    public void setViewId(int viewId) {
        this.viewId = viewId;
    }

    public void setOnSurfaceReadyListener(OnSurfaceReadyListener listener) {
        this.onSurfaceReadyListener = listener;
    }

    public void setOnSurfaceDestroyedListener(OnSurfaceDestroyedListener listener) {
        this.onSurfaceDestroyedListener = listener;
    }
    
    public void setOnSurfaceSizeChangedListener(OnSurfaceSizeChangedListener listener) {
        this.onSurfaceSizeChangedListener = listener;
    }

    @Override
    public void surfaceCreated(SurfaceHolder holder) {
        android.util.Log.d("VideoSurfaceView", "✅ Surface 已创建: viewId=" + viewId);
        Surface surface = holder.getSurface();
        if (surface != null) {
            android.util.Log.d("VideoSurfaceView", "✅ [Surface创建] Surface 有效: isValid=" + surface.isValid() + ", viewId=" + viewId);
            if (onSurfaceReadyListener != null) {
                android.util.Log.d("VideoSurfaceView", "✅ [Surface创建] 触发 onSurfaceReady 回调: viewId=" + viewId);
                surfaceReadyTriggered = true; // 标记已触发，停止检查
                // 取消检查任务
                if (surfaceCheckRunnable != null) {
                    checkHandler.removeCallbacks(surfaceCheckRunnable);
                    surfaceCheckRunnable = null;
                }
                onSurfaceReadyListener.onSurfaceReady(viewId, surface);
                
                // Android 11 兼容性：Surface 创建后，立即检查 View 尺寸并触发尺寸变化回调
                // 这可以解决 Surface 重新创建后尺寸为 -19x-19 的问题
                postDelayed(new Runnable() {
                    @Override
                    public void run() {
                        int width = getWidth();
                        int height = getHeight();
                        if (width > 0 && height > 0) {
                            android.util.Log.d("VideoSurfaceView", "✅ [Surface创建] View 尺寸已就绪，触发尺寸变化回调: " + width + "x" + height);
                            if (onSurfaceSizeChangedListener != null) {
                                Surface currentSurface = holder.getSurface();
                                if (currentSurface != null && currentSurface.isValid()) {
                                    onSurfaceSizeChangedListener.onSurfaceSizeChanged(viewId, currentSurface, width, height);
                                    lastWidth = width;
                                    lastHeight = height;
                                }
                            }
                        } else {
                            android.util.Log.w("VideoSurfaceView", "⚠️ [Surface创建] View 尺寸仍无效: " + width + "x" + height);
                        }
                    }
                }, 100); // 延迟 100ms 后检查，确保布局完成
            } else {
                android.util.Log.w("VideoSurfaceView", "⚠️ [Surface创建] onSurfaceReadyListener 为 null: viewId=" + viewId);
            }
        } else {
            android.util.Log.e("VideoSurfaceView", "❌ [Surface创建] Surface 为 null: viewId=" + viewId);
        }
    }

    @Override
    public void surfaceChanged(SurfaceHolder holder, int format, int width, int height) {
        // Android 11 兼容性：如果回调中的尺寸无效，尝试使用 View 的测量尺寸
        int actualWidth = width;
        int actualHeight = height;
        
        // 如果 Surface 回调中的尺寸无效，尝试使用 View 的测量尺寸
        if (width <= 0 || height <= 0) {
            int measuredWidth = getMeasuredWidth();
            int measuredHeight = getMeasuredHeight();
            if (measuredWidth > 0 && measuredHeight > 0) {
                actualWidth = measuredWidth;
                actualHeight = measuredHeight;
                android.util.Log.d("VideoSurfaceView", "💡 [Surface尺寸] Surface 回调尺寸无效 (" + width + "x" + height + ")，使用 View 测量尺寸: " + actualWidth + "x" + actualHeight);
            } else {
                // 如果测量尺寸也无效，尝试使用布局尺寸
                int layoutWidth = getWidth();
                int layoutHeight = getHeight();
                if (layoutWidth > 0 && layoutHeight > 0) {
                    actualWidth = layoutWidth;
                    actualHeight = layoutHeight;
                    android.util.Log.d("VideoSurfaceView", "💡 [Surface尺寸] Surface 回调尺寸无效，使用 View 布局尺寸: " + actualWidth + "x" + actualHeight);
                }
            }
        }
        
        // Android 11 兼容性：立即处理尺寸变化，不延迟
        // 原因：延迟可能导致 Surface 尺寸在延迟期间变为无效（-19x-19）
        if (actualWidth > 0 && actualHeight > 0) {
            android.util.Log.d("VideoSurfaceView", "📐 Surface 尺寸变化: viewId=" + viewId + ", " + actualWidth + "x" + actualHeight + " (回调: " + width + "x" + height + ")");
            
            // 尺寸有效，重置无效计数
            invalidSizeCount = 0;
            
            // 取消重新创建任务（如果存在）
            if (recreateRunnable != null) {
                recreateHandler.removeCallbacks(recreateRunnable);
                recreateRunnable = null;
            }
            
            // 如果尺寸有效，立即通知 MainActivity（不延迟）
            // 这可以解决 Android 11 上 Surface 尺寸为 -19x-19 的问题
            if (onSurfaceSizeChangedListener != null) {
                Surface surface = holder.getSurface();
                if (surface != null && surface.isValid()) {
                    android.util.Log.d("VideoSurfaceView", "✅ [Surface尺寸] Surface 尺寸已就绪，立即通知 MainActivity: viewId=" + viewId + ", " + actualWidth + "x" + actualHeight);
                    onSurfaceSizeChangedListener.onSurfaceSizeChanged(viewId, surface, actualWidth, actualHeight);
                }
            }
            
            lastWidth = actualWidth;
            lastHeight = actualHeight;
        } else {
            // Surface 尺寸无效（如 -19x-19）
            invalidSizeCount++;
            android.util.Log.w("VideoSurfaceView", "⚠️ [Surface尺寸] Surface 尺寸无效: viewId=" + viewId + ", " + width + "x" + height + ", 连续无效次数=" + invalidSizeCount);
            
            // 如果连续多次尺寸无效，尝试重新创建 Surface
            if (invalidSizeCount >= MAX_INVALID_SIZE_COUNT) {
                android.util.Log.w("VideoSurfaceView", "⚠️ [Surface尺寸] 连续 " + invalidSizeCount + " 次尺寸无效，尝试重新创建 Surface: viewId=" + viewId);
                recreateSurface();
                invalidSizeCount = 0; // 重置计数
            } else {
                // 延迟检查，等待 Surface 尺寸恢复
                if (recreateRunnable != null) {
                    recreateHandler.removeCallbacks(recreateRunnable);
                }
                recreateRunnable = new Runnable() {
                    @Override
                    public void run() {
                        // 再次检查尺寸
                        Surface surface = holder.getSurface();
                        if (surface != null && surface.isValid()) {
                            int currentWidth = getWidth();
                            int currentHeight = getHeight();
                            if (currentWidth <= 0 || currentHeight <= 0) {
                                android.util.Log.w("VideoSurfaceView", "⚠️ [Surface尺寸] 延迟检查后尺寸仍无效: " + currentWidth + "x" + currentHeight);
                                invalidSizeCount++;
                                if (invalidSizeCount >= MAX_INVALID_SIZE_COUNT) {
                                    recreateSurface();
                                    invalidSizeCount = 0;
                                }
                            } else {
                                android.util.Log.d("VideoSurfaceView", "✅ [Surface尺寸] 延迟检查后尺寸已恢复: " + currentWidth + "x" + currentHeight);
                                invalidSizeCount = 0;
                                // 通知尺寸变化
                                if (onSurfaceSizeChangedListener != null) {
                                    onSurfaceSizeChangedListener.onSurfaceSizeChanged(viewId, surface, currentWidth, currentHeight);
                                }
                            }
                        }
                        recreateRunnable = null;
                    }
                };
                // 延迟 500ms 后检查
                recreateHandler.postDelayed(recreateRunnable, 500);
            }
        }
    }
    
    /**
     * 重新创建 Surface（Android 11 兼容性）
     * 当 Surface 尺寸持续无效时，尝试通过重新布局来触发 Surface 重新创建
     */
    private void recreateSurface() {
        android.util.Log.w("VideoSurfaceView", "🔄 [Surface重建] 开始重新创建 Surface: viewId=" + viewId);
        try {
            // 方法1：通过 requestLayout 和 invalidate 强制重新布局
            post(new Runnable() {
                @Override
                public void run() {
                    android.util.Log.d("VideoSurfaceView", "🔄 [Surface重建] 执行 requestLayout 和 invalidate");
                    requestLayout();
                    invalidate();
                }
            });
            
            // 方法2：延迟后重新检查 Surface
            recreateHandler.postDelayed(new Runnable() {
                @Override
                public void run() {
                    Surface surface = surfaceHolder.getSurface();
                    if (surface != null && surface.isValid()) {
                        int width = getWidth();
                        int height = getHeight();
                        if (width > 0 && height > 0) {
                            android.util.Log.d("VideoSurfaceView", "✅ [Surface重建] Surface 已恢复，尺寸: " + width + "x" + height);
                            // 重置标志，允许重新触发回调
                            surfaceReadyTriggered = false;
                            // 重新触发 Surface 就绪回调
                            if (onSurfaceReadyListener != null) {
                                android.util.Log.d("VideoSurfaceView", "✅ [Surface重建] 重新触发 onSurfaceReady 回调");
                                onSurfaceReadyListener.onSurfaceReady(viewId, surface);
                            }
                            // 触发尺寸变化回调
                            if (onSurfaceSizeChangedListener != null) {
                                android.util.Log.d("VideoSurfaceView", "✅ [Surface重建] 触发尺寸变化回调: " + width + "x" + height);
                                onSurfaceSizeChangedListener.onSurfaceSizeChanged(viewId, surface, width, height);
                            }
                        } else {
                            android.util.Log.w("VideoSurfaceView", "⚠️ [Surface重建] Surface 尺寸仍无效: " + width + "x" + height);
                        }
                    } else {
                        android.util.Log.w("VideoSurfaceView", "⚠️ [Surface重建] Surface 仍无效");
                    }
                }
            }, 300); // 延迟 300ms 后检查
        } catch (Exception e) {
            android.util.Log.e("VideoSurfaceView", "❌ [Surface重建] 重新创建 Surface 失败: " + e.getMessage(), e);
        }
    }

    @Override
    public void surfaceDestroyed(SurfaceHolder holder) {
        android.util.Log.d("VideoSurfaceView", "🗑️ Surface 已销毁: viewId=" + viewId);
        // 重置标志，允许 Surface 重新创建时再次触发
        surfaceReadyTriggered = false;
        checkCount = 0;
        // 重置尺寸记录，等待 Surface 重新创建后更新
        lastWidth = 0;
        lastHeight = 0;
        // 重新开始检查
        startSurfaceCheck();
        if (onSurfaceDestroyedListener != null) {
            onSurfaceDestroyedListener.onSurfaceDestroyed(viewId);
        }
    }

    @Override
    protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
        super.onMeasure(widthMeasureSpec, heightMeasureSpec);
        int width = getMeasuredWidth();
        int height = getMeasuredHeight();
        android.util.Log.d("VideoSurfaceView", "📏 [onMeasure] View 测量尺寸: " + width + "x" + height + ", viewId=" + viewId);
        
        // Android 11 兼容性：如果 View 有有效尺寸但 Surface 尺寸无效，尝试触发尺寸变化回调
        if (width > 0 && height > 0 && (lastWidth <= 0 || lastHeight <= 0)) {
            // View 已测量但 Surface 尺寸可能还未就绪，延迟检查
            postDelayed(new Runnable() {
                @Override
                public void run() {
                    Surface surface = surfaceHolder.getSurface();
                    if (surface != null && surface.isValid() && onSurfaceSizeChangedListener != null) {
                        int currentWidth = getWidth();
                        int currentHeight = getHeight();
                        if (currentWidth > 0 && currentHeight > 0 && (lastWidth <= 0 || lastHeight <= 0)) {
                            android.util.Log.d("VideoSurfaceView", "✅ [onMeasure] View 尺寸已就绪，触发尺寸变化回调: " + currentWidth + "x" + currentHeight);
                            onSurfaceSizeChangedListener.onSurfaceSizeChanged(viewId, surface, currentWidth, currentHeight);
                            lastWidth = currentWidth;
                            lastHeight = currentHeight;
                        }
                    }
                }
            }, 100); // 延迟 100ms 后检查，确保布局完成
        }
    }
    
    @Override
    protected void onLayout(boolean changed, int left, int top, int right, int bottom) {
        super.onLayout(changed, left, top, right, bottom);
        int width = right - left;
        int height = bottom - top;
        android.util.Log.d("VideoSurfaceView", "📐 [onLayout] View 布局尺寸: " + width + "x" + height + ", viewId=" + viewId + ", changed=" + changed);
        
        // Android 11 兼容性：如果 View 有有效尺寸但 Surface 尺寸无效，尝试触发尺寸变化回调
        if (width > 0 && height > 0 && changed) {
            // View 布局完成，延迟检查 Surface 尺寸
            postDelayed(new Runnable() {
                @Override
                public void run() {
                    Surface surface = surfaceHolder.getSurface();
                    if (surface != null && surface.isValid() && onSurfaceSizeChangedListener != null) {
                        int currentWidth = getWidth();
                        int currentHeight = getHeight();
                        if (currentWidth > 0 && currentHeight > 0) {
                            // 检查尺寸是否变化
                            if (currentWidth != lastWidth || currentHeight != lastHeight) {
                                android.util.Log.d("VideoSurfaceView", "✅ [onLayout] View 尺寸已就绪，触发尺寸变化回调: " + currentWidth + "x" + currentHeight);
                                onSurfaceSizeChangedListener.onSurfaceSizeChanged(viewId, surface, currentWidth, currentHeight);
                                lastWidth = currentWidth;
                                lastHeight = currentHeight;
                            }
                        }
                    }
                }
            }, 100); // 延迟 100ms 后检查，确保 Surface 已创建
        }
    }
    
    @Override
    protected void onAttachedToWindow() {
        super.onAttachedToWindow();
        android.util.Log.d("VideoSurfaceView", "🔗 [onAttachedToWindow] View 已附加到窗口: viewId=" + viewId);
        
        // Android 11 兼容性：View 附加到窗口后，强制触发 Surface 创建
        // 通过设置可见性和请求布局来确保 Surface 被创建
        post(new Runnable() {
            @Override
            public void run() {
                android.util.Log.d("VideoSurfaceView", "🔧 [onAttachedToWindow] 强制触发 Surface 创建: viewId=" + viewId);
                // 确保 View 可见
                setVisibility(VISIBLE);
                // 请求布局，触发 Surface 创建
                requestLayout();
                invalidate();
                
                // 关键修复：如果 Surface 已创建但回调未触发，立即手动触发
                // 这可以解决 Android 11 上 Presentation 被销毁后 Surface 回调丢失的问题
                try {
                    Surface surface = surfaceHolder.getSurface();
                    if (surface != null && surface.isValid() && onSurfaceReadyListener != null && !surfaceReadyTriggered) {
                        android.util.Log.w("VideoSurfaceView", "✅ [onAttachedToWindow] Surface 已创建但回调未触发，立即手动触发: viewId=" + viewId);
                        surfaceReadyTriggered = true;
                        // 取消后续检查
                        if (surfaceCheckRunnable != null) {
                            checkHandler.removeCallbacks(surfaceCheckRunnable);
                            surfaceCheckRunnable = null;
                        }
                        onSurfaceReadyListener.onSurfaceReady(viewId, surface);
                    }
                } catch (Exception e) {
                    android.util.Log.e("VideoSurfaceView", "❌ [onAttachedToWindow] 检查 Surface 时发生异常: " + e.getMessage(), e);
                }
            }
        });
        
        // Android 11 兼容性：View 附加到窗口后，延迟检查并触发尺寸变化回调
        postDelayed(new Runnable() {
            @Override
            public void run() {
                int width = getWidth();
                int height = getHeight();
                android.util.Log.d("VideoSurfaceView", "🔍 [onAttachedToWindow] 检查 View 尺寸: " + width + "x" + height + ", viewId=" + viewId);
                
                // 检查 Surface 状态
                Surface surface = surfaceHolder.getSurface();
                boolean surfaceValid = (surface != null && surface.isValid());
                android.util.Log.d("VideoSurfaceView", "🔍 [onAttachedToWindow] Surface 状态: isValid=" + surfaceValid + ", viewId=" + viewId);
                
                // 关键修复：如果 Surface 已创建但回调未触发，立即手动触发
                if (surfaceValid && onSurfaceReadyListener != null && !surfaceReadyTriggered) {
                    android.util.Log.w("VideoSurfaceView", "✅ [onAttachedToWindow] Surface 已创建但回调未触发，延迟后手动触发: viewId=" + viewId);
                    surfaceReadyTriggered = true;
                    // 取消后续检查
                    if (surfaceCheckRunnable != null) {
                        checkHandler.removeCallbacks(surfaceCheckRunnable);
                        surfaceCheckRunnable = null;
                    }
                    onSurfaceReadyListener.onSurfaceReady(viewId, surface);
                }
                
                if (width > 0 && height > 0) {
                    if (surfaceValid && onSurfaceSizeChangedListener != null) {
                        // 检查尺寸是否变化
                        if (width != lastWidth || height != lastHeight) {
                            android.util.Log.d("VideoSurfaceView", "✅ [onAttachedToWindow] View 尺寸已就绪，触发尺寸变化回调: " + width + "x" + height);
                            onSurfaceSizeChangedListener.onSurfaceSizeChanged(viewId, surface, width, height);
                            lastWidth = width;
                            lastHeight = height;
                        }
                    } else if (!surfaceValid) {
                        // Surface 无效，尝试重新创建
                        android.util.Log.w("VideoSurfaceView", "⚠️ [onAttachedToWindow] Surface 无效，尝试重新创建: viewId=" + viewId);
                        postDelayed(new Runnable() {
                            @Override
                            public void run() {
                                requestLayout();
                                invalidate();
                            }
                        }, 100);
                    }
                }
            }
        }, 200); // 延迟 200ms 后检查，确保 View 已完全布局
        
        // 关键修复：重新启动 Surface 检查机制（如果之前没有成功）
        // 这可以解决 Android 11 上 Presentation 被销毁后 Surface 检查停止的问题
        if (!surfaceReadyTriggered) {
            android.util.Log.d("VideoSurfaceView", "🔄 [onAttachedToWindow] 重新启动 Surface 检查机制: viewId=" + viewId);
            startSurfaceCheck();
        }
    }
    
    @Override
    protected void onDetachedFromWindow() {
        super.onDetachedFromWindow();
        android.util.Log.d("VideoSurfaceView", "🔌 [onDetachedFromWindow] View 已从窗口分离: viewId=" + viewId);
    }
    
    @Override
    protected void onWindowVisibilityChanged(int visibility) {
        super.onWindowVisibilityChanged(visibility);
        android.util.Log.d("VideoSurfaceView", "👁️ [onWindowVisibilityChanged] View 窗口可见性变化: visibility=" + visibility + ", viewId=" + viewId);
        
        // Android 11 兼容性：当窗口变为可见时，尝试检查 Surface
        // 这可以解决 Presentation 被销毁后 View 无法附加到窗口的问题
        if (visibility == VISIBLE) {
            post(new Runnable() {
                @Override
                public void run() {
                    android.util.Log.d("VideoSurfaceView", "🔍 [onWindowVisibilityChanged] 窗口可见，检查 Surface: viewId=" + viewId);
                    
                    // 检查 View 是否已附加到窗口
                    if (getWindowToken() != null) {
                        android.util.Log.d("VideoSurfaceView", "✅ [onWindowVisibilityChanged] View 已附加到窗口，检查 Surface: viewId=" + viewId);
                        
                        // 尝试获取 Surface
                        try {
                            Surface surface = surfaceHolder.getSurface();
                            if (surface != null && surface.isValid() && onSurfaceReadyListener != null && !surfaceReadyTriggered) {
                                android.util.Log.w("VideoSurfaceView", "✅ [onWindowVisibilityChanged] Surface 已创建但回调未触发，立即手动触发: viewId=" + viewId);
                                surfaceReadyTriggered = true;
                                // 取消后续检查
                                if (surfaceCheckRunnable != null) {
                                    checkHandler.removeCallbacks(surfaceCheckRunnable);
                                    surfaceCheckRunnable = null;
                                }
                                onSurfaceReadyListener.onSurfaceReady(viewId, surface);
                            } else if (surface == null || !surface.isValid()) {
                                android.util.Log.d("VideoSurfaceView", "💡 [onWindowVisibilityChanged] Surface 未创建或无效，请求布局: viewId=" + viewId);
                                // 请求布局，触发 Surface 创建
                                requestLayout();
                                invalidate();
                            }
                        } catch (Exception e) {
                            android.util.Log.e("VideoSurfaceView", "❌ [onWindowVisibilityChanged] 检查 Surface 时发生异常: " + e.getMessage(), e);
                        }
                    } else {
                        android.util.Log.d("VideoSurfaceView", "💡 [onWindowVisibilityChanged] View 尚未附加到窗口: viewId=" + viewId);
                    }
                }
            });
        }
    }

    @Override
    public android.view.View getView() {
        return this;
    }

    @Override
    public void dispose() {
        android.util.Log.d("VideoSurfaceView", "🗑️ VideoSurfaceView 已释放: viewId=" + viewId);
        // 取消待处理的尺寸变化回调
        if (pendingSizeChangeRunnable != null) {
            debounceHandler.removeCallbacks(pendingSizeChangeRunnable);
            pendingSizeChangeRunnable = null;
        }
        // 取消 Surface 检查任务
        if (surfaceCheckRunnable != null) {
            checkHandler.removeCallbacks(surfaceCheckRunnable);
            surfaceCheckRunnable = null;
        }
        // 取消 Surface 重新创建任务
        if (recreateRunnable != null) {
            recreateHandler.removeCallbacks(recreateRunnable);
            recreateRunnable = null;
        }
        surfaceHolder.removeCallback(this);
        onSurfaceReadyListener = null;
        onSurfaceDestroyedListener = null;
        onSurfaceSizeChangedListener = null;
    }
}

