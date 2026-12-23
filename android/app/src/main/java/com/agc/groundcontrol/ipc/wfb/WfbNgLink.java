package com.agc.groundcontrol.ipc.wfb;


import android.content.Context;
import android.hardware.usb.UsbDevice;
import android.hardware.usb.UsbDeviceConnection;
import android.hardware.usb.UsbManager;
import android.util.Log;

import java.util.HashMap;
import java.util.Map;
import java.util.Timer;
import java.util.TimerTask;
import java.util.concurrent.atomic.AtomicBoolean;

public class WfbNgLink implements WfbNGStatsChanged {
    public static String TAG = "com.geehe.fpvue";
    private static boolean libraryLoaded = false;
    private static final Object libraryLoadLock = new Object();

    /**
     * 全局统计监听器（由 MainActivity 在引擎初始化时注册一次）。
     *
     * 这样无论 WfbNgLink 在哪个分支被创建/重建（openipc 按需创建、
     * startWfbNgLink 重试、restartWfbNgLink），都会自动把 0.5s 窗口统计
     * 转给 Flutter，不需要在每个创建点手工绑定。
     */
    private static volatile WfbNGStatsChanged globalStatsListener;

    private final long nativeWfbngLink;
    private final Timer timer;
    private WfbNGStatsChanged statsChanged;
    private final Context context;
    private final AtomicBoolean cleanedUp = new AtomicBoolean(false);
    Map<UsbDevice, Thread> linkThreads = new HashMap<UsbDevice, Thread>();
    Map<UsbDevice, UsbDeviceConnection> linkConns = new HashMap<UsbDevice, UsbDeviceConnection>();

    private static void ensureLibraryLoaded() {
        if (!libraryLoaded) {
            synchronized (libraryLoadLock) {
                if (!libraryLoaded) {
                    try {
                        System.loadLibrary("WfbngRtl8812");
                        libraryLoaded = true;
                        Log.d(TAG, "WfbngRtl8812 library loaded successfully");
                    } catch (UnsatisfiedLinkError e) {
                        Log.e(TAG, "Failed to load WfbngRtl8812 library: " + e.getMessage());
                        throw new RuntimeException("WfbngRtl8812 library not available", e);
                    }
                }
            }
        }
    }

    public WfbNgLink(final Context parent) {
        ensureLibraryLoaded();
        this.context=parent;
        // Get the correct file path for gs.key
        java.io.File keyFile = new java.io.File(parent.getFilesDir(), "gs.key");
        String keyPath = keyFile.getAbsolutePath();
        nativeWfbngLink = nativeInitialize(context, keyPath);
        timer=new Timer();
        // 继承全局监听器：统计面板不依赖创建点是否手工绑定
        statsChanged = globalStatsListener;
        timer.schedule(new TimerTask() {
            @Override
            public void run() {
                if (cleanedUp.get()) {
                    cancel();
                    return;
                }
                nativeCallBack(WfbNgLink.this, nativeWfbngLink);
            }
        },0,500);
    }

    public boolean isRunning() {
        return !linkThreads.isEmpty();
    }

    public void refreshKey(){
        nativeRefreshKey(nativeWfbngLink);
    }

    public void cleanup() {
        if (!cleanedUp.compareAndSet(false, true)) {
            return;
        }
        try {
            timer.cancel();
        } catch (Exception e) {
            Log.w(TAG, "Failed to cancel wfb-ng timer", e);
        }
        stopAll();
        if (nativeWfbngLink != 0) {
            nativeCleanup(nativeWfbngLink);
        }
    }

    public synchronized void start(int wifiChannel, int bandWidth, UsbDevice usbDevice) {
        if (cleanedUp.get()) {
            Log.w(TAG, "Ignoring start after cleanup");
            return;
        }
        if (usbDevice == null) {
            Log.w(TAG, "Ignoring start with null USB device");
            return;
        }
        Log.d(TAG, "wfb-ng monitoring on " + usbDevice.getDeviceName() + " using wifi channel " + wifiChannel + " bandwidth " + bandWidth + " MHz");
        UsbManager usbManager = (UsbManager) context.getSystemService(Context.USB_SERVICE);
        if (usbManager == null) {
            Log.e(TAG, "UsbManager unavailable, cannot start wfb-ng");
            return;
        }
        UsbDeviceConnection usbDeviceConnection = usbManager.openDevice(usbDevice);
        if (usbDeviceConnection == null) {
            Log.e(TAG, "openDevice returned null for " + usbDevice.getDeviceName());
            return;
        }
        int fd = usbDeviceConnection.getFileDescriptor();
        Thread t = new Thread(() -> nativeRun(nativeWfbngLink, context, wifiChannel, bandWidth, fd));
        String deviceName = usbDevice.getDeviceName();
        String suffix = deviceName;
        String marker = "/dev/bus/usb/";
        int markerIndex = deviceName.indexOf(marker);
        if (markerIndex >= 0 && markerIndex + marker.length() < deviceName.length()) {
            suffix = deviceName.substring(markerIndex + marker.length());
        }
        t.setName("wfb-" + suffix.replace('/', '-'));
        linkThreads.put(usbDevice, t);
        linkConns.put(usbDevice, usbDeviceConnection);
        linkThreads.get(usbDevice).start();
        Log.d(TAG, "wfb-ng thread on "+ usbDevice.getDeviceName()+ " started.");
    }

    public synchronized void stopAll() {
        for (Map.Entry<UsbDevice, UsbDeviceConnection> entry : linkConns.entrySet()) {
            UsbDeviceConnection conn = entry.getValue();
            if (conn != null) {
                nativeStop(nativeWfbngLink, context, conn.getFileDescriptor());
            }
        }
        for (Map.Entry<UsbDevice, UsbDeviceConnection> entry : linkConns.entrySet()) {
            Thread t = linkThreads.get(entry.getKey());
            if (t != null) {
                // Use timeout to avoid blocking UI thread indefinitely
                try {
                    t.join(2000); // Wait up to 2 seconds
                    if (t.isAlive()) {
                        Log.w(TAG, "wfb-ng thread on " + entry.getKey().getDeviceName() + " did not stop within timeout, continuing anyway");
                    } else {
                        Log.d(TAG, "wfb-ng thread on " + entry.getKey().getDeviceName() + " done.");
                    }
                } catch (InterruptedException e) {
                    Log.w(TAG, "Interrupted while waiting for wfb-ng thread to stop", e);
                    Thread.currentThread().interrupt();
                }
            }
            try {
                entry.getValue().close();
            } catch (Exception e) {
                Log.w(TAG, "Failed to close wfb-ng USB connection", e);
            }
        }
        linkThreads.clear();
        linkConns.clear();
    }

    public synchronized void stop(UsbDevice dev) {
        UsbDeviceConnection conn = linkConns.get(dev);
        if (conn == null) {
            return;
        }
        int fd = conn.getFileDescriptor();
        nativeStop(nativeWfbngLink, context, fd);
        Thread t = linkThreads.get(dev);
        if (t != null) {
            // Use timeout to avoid blocking UI thread indefinitely
            try {
                t.join(2000); // Wait up to 2 seconds
                if (t.isAlive()) {
                    Log.w(TAG, "wfb-ng thread on " + dev.getDeviceName() + " did not stop within timeout, continuing anyway");
                } else {
                    Log.d(TAG, "wfb-ng thread on " + dev.getDeviceName() + " done.");
                }
            } catch (InterruptedException e) {
                Log.w(TAG, "Interrupted while waiting for wfb-ng thread to stop", e);
                Thread.currentThread().interrupt();
            }
        }
        try {
            conn.close();
        } catch (Exception e) {
            Log.w(TAG, "Failed to close wfb-ng USB connection", e);
        }
        linkThreads.remove(dev);
        linkConns.remove(dev);
    }
    public void SetWfbNGStatsChanged(final WfbNGStatsChanged callback){
        statsChanged=callback;
    }

    /**
     * 注册全局统计监听器：在 MainActivity 初始化 FlutterEngine 时调用一次即可。
     * 已存在的实例不会回溯绑定（窗口统计本来就是实时量，重新绑定没有意义），
     * 但所有后续创建/重建的实例都会生效。
     */
    public static void SetGlobalStatsListener(final WfbNGStatsChanged callback) {
        globalStatsListener = callback;
    }

    // called by native code via NDK
    @Override
    public void onWfbNgStatsChanged (WfbNGStats stats) {
        if (cleanedUp.get()) {
            return;
        }
        if(statsChanged !=null){
            statsChanged.onWfbNgStatsChanged(stats);
        }
    }

    // Native cpp methods.
    public static native long nativeInitialize(Context context, String keyPath);
    public static native void nativeRun(long nativeInstance, Context context, int wifiChannel, int bandWidth, int fd);
    public static native void nativeStop(long nativeInstance, Context context, int fd);
    public static native void nativeRefreshKey(long nativeInstance);
    public static native void nativeCleanup(long nativeInstance);
    public static native <T extends WfbNGStatsChanged> void nativeCallBack(T t, long nativeInstance);
    
    // Adaptive link and FEC configuration methods (参考 PixelPilot)
    public static native void nativeSetAdaptiveLinkEnabled(long nativeInstance, boolean enabled);
    public static native void nativeSetTxPower(long nativeInstance, int power);
    public static native void nativeSetUseFec(long nativeInstance, int use);
    public static native void nativeSetUseLdpc(long nativeInstance, int use);
    public static native void nativeSetUseStbc(long nativeInstance, int use);
    public static native void nativeSetFecThresholds(long nativeInstance, int lostTo5, int recTo4, int recTo3, int recTo2, int recTo1);
    
    // Instance wrapper methods (参考 PixelPilot)
    public void nativeSetAdaptiveLinkEnabled(boolean state) {
        nativeSetAdaptiveLinkEnabled(nativeWfbngLink, state);
    }
    
    public void nativeSetTxPower(int power) {
        nativeSetTxPower(nativeWfbngLink, power);
    }
    
    public void nativeSetUseFec(int use) {
        nativeSetUseFec(nativeWfbngLink, use);
    }
    
    public void nativeSetUseLdpc(int use) {
        nativeSetUseLdpc(nativeWfbngLink, use);
    }
    
    public void nativeSetUseStbc(int use) {
        nativeSetUseStbc(nativeWfbngLink, use);
    }
    
    public void nativeSetFecThresholds(int lostTo5, int recTo4, int recTo3, int recTo2, int recTo1) {
        nativeSetFecThresholds(nativeWfbngLink, lostTo5, recTo4, recTo3, recTo2, recTo1);
    }
}
