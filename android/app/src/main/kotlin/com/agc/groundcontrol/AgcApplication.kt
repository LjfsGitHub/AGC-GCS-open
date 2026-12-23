package com.agc.groundcontrol

import android.app.Application
import android.util.Log
import cn.wch.ch347lib.CH347Manager
import cn.wch.uartlib.WCHUARTManager

/**
 * CRSF SDK 走 CH347 时会用到两套沁恒库，均要求在 [Application.onCreate] 中先 [init]，否则打开设备时报：
 * - [cn.wch.ch347lib.exception.CH347LibException]：`invoke method init() firstly in Application`（[CH347Manager]）
 * - [cn.wch.uartlib.exception.UartLibException]：同上（[WCHUARTManager]）
 *
 * Flutter 由 [MainActivity] 加载，此处不引用 embedding。
 */
class AgcApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        try {
            CH347Manager.getInstance().init(this)
            Log.d(TAG, "CH347Manager initialized (CRSF CH347 path)")
        } catch (e: Exception) {
            Log.e(TAG, "CH347Manager.init failed: ${e.message}", e)
        }
        try {
            WCHUARTManager.getInstance().init(this)
            Log.d(TAG, "WCHUARTManager initialized (CRSF)")
        } catch (e: Exception) {
            Log.e(TAG, "WCHUARTManager.init failed: ${e.message}", e)
        }
    }

    private companion object {
        private const val TAG = "AgcApplication"
    }
}
