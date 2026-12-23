package com.agc.groundcontrol

import android.content.Context
import android.content.pm.PackageManager
import android.net.wifi.ScanResult
import android.net.wifi.WifiManager
import android.net.wifi.aware.AttachCallback
import android.net.wifi.aware.DiscoverySessionCallback
import android.net.wifi.aware.PeerHandle
import android.net.wifi.aware.SubscribeConfig
import android.net.wifi.aware.SubscribeDiscoverySession
import android.net.wifi.aware.WifiAwareManager
import android.net.wifi.aware.WifiAwareSession
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer

/**
 * Wi‑Fi Remote ID 接收：
 * - **API 33+**：从 [ScanResult.informationElements] 提取 Beacon Vendor IE（50:6F:9A）。
 * - **API 26+ 且硬件支持**：通过 **Wi‑Fi NaN（Aware）** 订阅 `org.opendroneid.remoteid`，与 Beacon 共用 EventChannel。
 */
object RidWifiScanPlugin {
    private const val METHOD = "com.agc.groundcontrol/rid_wifi_scan"
    private const val EVENT = "com.agc.groundcontrol/rid_wifi_scan_events"

    /// OpenDroneID 在 NaN 上的服务名（与 opendroneid-core / receiver-android 一致）。
    private const val ODID_NAN_SERVICE_NAME = "org.opendroneid.remoteid"

    private var methodChannel: MethodChannel? = null
    private var eventChannel: EventChannel? = null
    private var eventSink: EventChannel.EventSink? = null
    private var wifiManager: WifiManager? = null
    private var context: Context? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private val ridMainExecutor = java.util.concurrent.Executor { c -> mainHandler.post(c) }
    private var scanLoopPosted = false

    private var scanCallback: WifiManager.ScanResultsCallback? = null
    private var scanCallbackRegistered = false

    private var awareManager: WifiAwareManager? = null
    private var awareSession: WifiAwareSession? = null
    private var subscribeSession: SubscribeDiscoverySession? = null
    private var nanAttachPending = false

    /// 为 true 时表示用户希望接收 NaN；attach 回调到达时若为 false 则立即关闭会话，避免 stop 后仍建立订阅。
    @Volatile
    private var nanReceiverActive = false

    private fun scanCallbackOrNull(): WifiManager.ScanResultsCallback? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return null
        if (scanCallback == null) {
            scanCallback = object : WifiManager.ScanResultsCallback() {
                override fun onScanResultsAvailable() {
                    deliverLatestScanResults()
                }
            }
        }
        return scanCallback
    }

    fun register(flutterEngine: FlutterEngine, ctx: Context) {
        context = ctx.applicationContext
        wifiManager = ctx.applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager

        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD)
        methodChannel?.setMethodCallHandler { call: MethodCall, result: MethodChannel.Result ->
            when (call.method) {
                "start" -> {
                    startNanSubscribeIfSupported()
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        registerWifiCallbackIfNeeded()
                        postScanLoop()
                    }
                    result.success(true)
                }
                "stop" -> {
                    stopNanSubscribe()
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        scanLoopPosted = false
                        unregisterWifiCallback()
                    }
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        eventChannel = EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT)
        eventChannel?.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                eventSink = events
            }

            override fun onCancel(arguments: Any?) {
                eventSink = null
            }
        })
    }

    private fun startNanSubscribeIfSupported() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val ctx = context ?: return
        if (!ctx.packageManager.hasSystemFeature(PackageManager.FEATURE_WIFI_AWARE)) return
        if (nanAttachPending || awareSession != null) return

        awareManager = ctx.getSystemService(Context.WIFI_AWARE_SERVICE) as? WifiAwareManager
        val mgr = awareManager ?: return
        if (!mgr.isAvailable) return

        nanReceiverActive = true
        nanAttachPending = true
        val attachCb = object : AttachCallback() {
            override fun onAttached(session: WifiAwareSession) {
                nanAttachPending = false
                if (!nanReceiverActive) {
                    try {
                        session.close()
                    } catch (_: Exception) {
                    }
                    return
                }
                awareSession = session
                try {
                    val cfg = SubscribeConfig.Builder()
                        .setServiceName(ODID_NAN_SERVICE_NAME)
                        .build()
                    val discCb = object : DiscoverySessionCallback() {
                        override fun onSubscribeStarted(sessionSub: SubscribeDiscoverySession) {
                            if (!nanReceiverActive) {
                                try {
                                    sessionSub.close()
                                } catch (_: Exception) {
                                }
                                return
                            }
                            subscribeSession = sessionSub
                        }

                        override fun onServiceDiscovered(
                            peerHandle: PeerHandle,
                            serviceSpecificInfo: ByteArray?,
                            matchFilter: MutableList<ByteArray>?
                        ) {
                            emitNanChunks(peerHandle, serviceSpecificInfo, matchFilter)
                        }

                        override fun onMessageReceived(peerHandle: PeerHandle, message: ByteArray?) {
                            emitNanChunks(peerHandle, message, null)
                        }
                    }
                    @Suppress("DEPRECATION")
                    session.subscribe(cfg, discCb, mainHandler)
                } catch (_: Exception) {
                    closeAwareSessionQuietly()
                }
            }

            override fun onAttachFailed() {
                nanAttachPending = false
                awareSession = null
            }
        }
        try {
            @Suppress("DEPRECATION")
            mgr.attach(attachCb, mainHandler)
        } catch (_: Exception) {
            nanAttachPending = false
        }
    }

    private fun stopNanSubscribe() {
        nanReceiverActive = false
        nanAttachPending = false
        // 勿先对 SubscribeDiscoverySession 再对 WifiAwareSession 各 close 一次：父会话关闭会终止子会话，
        // 易触发「terminate: already terminated」。仅关闭 Aware 会话即可。
        subscribeSession = null
        closeAwareSessionQuietly()
        awareManager = null
    }

    private fun closeAwareSessionQuietly() {
        try {
            awareSession?.close()
        } catch (_: Exception) {
        }
        awareSession = null
    }

    private fun emitNanChunks(
        peer: PeerHandle,
        ssi: ByteArray?,
        matchFilter: MutableList<ByteArray>?
    ) {
        if (!nanReceiverActive) return
        val sink = eventSink ?: return
        val peerKey = "nan:${peer.hashCode()}"
        if (ssi != null && ssi.isNotEmpty()) {
            val map = hashMapOf<String, Any>(
                "bssid" to peerKey,
                "rssi" to 0,
                "bytes" to ssi.toList(),
                "transport" to "nan"
            )
            mainHandler.post { sink.success(map) }
        }
        if (matchFilter != null) {
            for (chunk in matchFilter) {
                if (chunk.isEmpty()) continue
                val map = hashMapOf<String, Any>(
                    "bssid" to peerKey,
                    "rssi" to 0,
                    "bytes" to chunk.toList(),
                    "transport" to "nan"
                )
                mainHandler.post { sink.success(map) }
            }
        }
    }

    private fun registerWifiCallbackIfNeeded() {
        val wm = wifiManager ?: return
        if (scanCallbackRegistered) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val cb = scanCallbackOrNull() ?: return
            try {
                wm.registerScanResultsCallback(ridMainExecutor, cb)
                scanCallbackRegistered = true
            } catch (_: Exception) {
            }
        }
    }

    private fun unregisterWifiCallback() {
        val wm = wifiManager ?: return
        if (scanCallbackRegistered && Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val cb = scanCallback
            if (cb != null) {
                try {
                    wm.unregisterScanResultsCallback(cb)
                } catch (_: Exception) {
                }
            }
        }
        scanCallbackRegistered = false
    }

    private fun postScanLoop() {
        if (scanLoopPosted) return
        scanLoopPosted = true
        mainHandler.post(object : Runnable {
            override fun run() {
                if (!scanLoopPosted) return
                try {
                    @Suppress("DEPRECATION")
                    wifiManager?.startScan()
                } catch (_: Exception) {
                }
                deliverLatestScanResults()
                mainHandler.postDelayed(this, 2000L)
            }
        })
    }

    private fun deliverLatestScanResults() {
        val sink = eventSink ?: return
        val wm = wifiManager ?: return
        val results: List<ScanResult> = try {
            @Suppress("DEPRECATION")
            wm.scanResults ?: emptyList()
        } catch (_: Exception) {
            emptyList()
        }

        for (r in results) {
            val payloads = extractOpenDroneIdPayloads(r)
            for (p in payloads) {
                val map = hashMapOf<String, Any>(
                    "bssid" to (r.BSSID ?: ""),
                    "rssi" to r.level,
                    "bytes" to p.toList(),
                    "transport" to "beacon"
                )
                mainHandler.post { sink.success(map) }
            }
        }
    }

    private fun extractOpenDroneIdPayloads(r: ScanResult): List<ByteArray> {
        val out = ArrayList<ByteArray>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            try {
                val elements = r.informationElements ?: return out
                for (ie in elements) {
                    if (ie.id != 0xDD) continue
                    val buf: ByteBuffer = ie.bytes
                    if (!buf.hasRemaining()) continue
                    val n = buf.remaining()
                    val payload = ByteArray(n)
                    buf.duplicate().get(payload)
                    if (payload.size < 4) continue
                    if ((payload[0].toInt() and 0xFF) == 0x50 &&
                        (payload[1].toInt() and 0xFF) == 0x6F &&
                        (payload[2].toInt() and 0xFF) == 0x9A
                    ) {
                        out.add(payload)
                    }
                }
            } catch (_: Exception) {
            }
        }
        return out
    }
}
