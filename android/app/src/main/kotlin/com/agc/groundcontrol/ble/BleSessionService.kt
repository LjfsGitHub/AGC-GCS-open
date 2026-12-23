package com.agc.groundcontrol.ble

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat
import com.agc.groundcontrol.MainActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * BLE 会话保活前台服务。
 *
 * 只解决一件事：App 退到后台后，进程不被系统冻结/回收，GATT 链路保持。
 * 没有它，用户切出去 30 秒再回来，Android 已经把我们挂起，BLE 早断，
 * 只能整条重连（用户感知就是"回来要等好几秒"）。
 *
 * 竞品 CoreWing 用的是同一套方案（KeepAliveService + connectedDevice 类型）。
 */
class BleSessionService : Service() {

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopForegroundCompat()
            stopSelf()
            return START_NOT_STICKY
        }

        val title = intent?.getStringExtra(EXTRA_TITLE)?.takeIf { it.isNotBlank() }
            ?: DEFAULT_TITLE
        val text = intent?.getStringExtra(EXTRA_TEXT)?.takeIf { it.isNotBlank() } ?: ""

        ensureChannel()
        val notification = buildNotification(title, text)
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE,
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        stopForegroundCompat()
        super.onDestroy()
    }

    private fun stopForegroundCompat() {
        if (Build.VERSION.SDK_INT >= 24) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT < 26) return
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            "蓝牙链路",
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = "保持蓝牙链路在后台不被回收"
            setShowBadge(false)
            enableVibration(false)
            setSound(null, null)
        }
        manager.createNotificationChannel(channel)
    }

    private fun buildNotification(title: String, text: String): Notification {
        val openIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pendingFlags = if (Build.VERSION.SDK_INT >= 23) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val contentIntent = PendingIntent.getActivity(this, 0, openIntent, pendingFlags)

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle(title)
            .setContentText(text)
            .setSmallIcon(android.R.drawable.stat_sys_data_bluetooth)
            .setOngoing(true)
            .setShowWhen(false)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setContentIntent(contentIntent)
            .build()
    }

    companion object {
        const val CHANNEL_ID = "agc.ble_session"
        const val NOTIFICATION_ID = 4711
        const val ACTION_STOP = "com.agc.groundcontrol.ble.STOP"
        const val EXTRA_TITLE = "title"
        const val EXTRA_TEXT = "text"
        private const val DEFAULT_TITLE = "AGC 地面站"
    }
}

/**
 * 通道：com.agc.groundcontrol/ble_session
 *  - start({title, text}) 启动保活
 *  - update({text})       更新正文
 *  - stop()               停止保活
 */
object BleSessionKeepAlive {

    private const val CHANNEL = "com.agc.groundcontrol/ble_session"

    fun register(engine: FlutterEngine, hostContext: Context) {
        val context = hostContext.applicationContext
        MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        val title = call.argument<String>("title")
                        val text = call.argument<String>("text")
                        start(context, title, text)
                        result.success(true)
                    }
                    "update" -> {
                        val title = call.argument<String>("title")
                        val text = call.argument<String>("text")
                        start(context, title, text)
                        result.success(true)
                    }
                    "stop" -> {
                        stop(context)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun start(context: Context, title: String?, text: String?) {
        val intent = Intent(context, BleSessionService::class.java).apply {
            putExtra(BleSessionService.EXTRA_TITLE, title)
            putExtra(BleSessionService.EXTRA_TEXT, text)
        }
        if (Build.VERSION.SDK_INT >= 26) {
            context.startForegroundService(intent)
        } else {
            context.startService(intent)
        }
    }

    private fun stop(context: Context) {
        val intent = Intent(context, BleSessionService::class.java).apply {
            action = BleSessionService.ACTION_STOP
        }
        try {
            context.startService(intent)
        } catch (_: Exception) {
            context.stopService(Intent(context, BleSessionService::class.java))
        }
    }
}
