package com.agc.groundcontrol

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbManager
import android.os.Build
import android.util.Log

/**
 * 独立 USB 视频（UVC）权限回调接收器。
 * 通过 Manifest 声明 + 显式 PendingIntent 组件，避免与 WiFi 网卡/串口共用
 * Activity 动态 Receiver（onPause 注销、小米/华为 ROM 不投递等问题）。
 */
class UvcUsbPermissionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ACTION_UVC_USB_PERMISSION) return
        val granted = intent.getBooleanExtra(UsbManager.EXTRA_PERMISSION_GRANTED, false)
        @Suppress("DEPRECATION")
        val device: UsbDevice? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(UsbManager.EXTRA_DEVICE, UsbDevice::class.java)
        } else {
            intent.getParcelableExtra(UsbManager.EXTRA_DEVICE)
        }
        Log.d(
            TAG,
            "📱 [UVC] USB 权限回调: granted=$granted device=${device?.deviceName} " +
                "product=${device?.productName}",
        )
        MainActivity.dispatchUvcUsbPermissionResult(device, granted)
    }

    companion object {
        const val ACTION_UVC_USB_PERMISSION = "com.agc.groundcontrol.USB_PERMISSION_UVC"
        private const val TAG = "UvcUsbPermissionReceiver"
    }
}
