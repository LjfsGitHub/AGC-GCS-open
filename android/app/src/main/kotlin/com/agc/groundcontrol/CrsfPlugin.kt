package com.agc.groundcontrol

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import com.xinyurc.crsf.communication.DevType
import com.xinyurc.crsf.communication.FrameListener
import com.xinyurc.crsf.communication.UsbDeviceAdapter
import com.xinyurc.crsf.frame.BaseFrame
import com.xinyurc.crsf.frame.PingFrame
import com.xinyurc.crsf.frame.RCChannel
import com.xinyurc.crsf.frame.RCChannelFrame
import com.xinyurc.crsf.frame.msg.LinkStatisticsFrame
import com.xinyurc.crsf.frame.paramset.DevInfoFrame
import com.xinyurc.crsf.frame.paramset.ParameterEntryFrame
import com.xinyurc.crsf.frame.paramset.ParameterReadFrame
import com.xinyurc.crsf.frame.paramset.ParameterWriteFrame
import com.xinyurc.crsf.frame.entry.CommandEntry
import com.xinyurc.crsf.frame.entry.FloatEntry
import com.xinyurc.crsf.frame.entry.FolderEntry
import com.xinyurc.crsf.frame.entry.InfoEntry
import com.xinyurc.crsf.frame.entry.Int16Entry
import com.xinyurc.crsf.frame.entry.Int32Entry
import com.xinyurc.crsf.frame.entry.Int8Entry
import com.xinyurc.crsf.frame.entry.OutOfRangeEntry
import com.xinyurc.crsf.frame.entry.StringEntry
import com.xinyurc.crsf.frame.entry.TextSelectionEntry
import com.xinyurc.crsf.frame.entry.UInt16Entry
import com.xinyurc.crsf.frame.entry.UInt32Entry
import com.xinyurc.crsf.frame.entry.UInt8Entry
import com.xinyurc.crsf.frame.types.DevAddress
import com.xinyurc.crsf.frame.types.FrameType
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicReference
import com.agc.groundcontrol.BuildConfig
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.Locale
import org.json.JSONArray
import org.json.JSONObject

/**
 * Flutter 与 XinyuRC CRSF SDK（USB 高频头）之间的 MethodChannel + EventChannel。
 * Dart 侧：`crsf_service.dart`。
 */
class CrsfPlugin(
    private val context: Context,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    /**
     * 与 [ElrsConfigActivity] 一致：模块参数字段扩展帧 **源 → 目的** 为
     * [DevAddress.RC_Transmitter_Module_Crossfire_Tx]（0xEE）→ [DevAddress.Remote_Control]（0xEA），
     * 而非 USB→TX。扩展头约索引 3、4 由 SDK [ParameterReadFrame.gen] 等写入。
     */
    private val paramFrameSrc: DevAddress = DevAddress.RC_Transmitter_Module_Crossfire_Tx

    private val paramFrameDst: DevAddress = DevAddress.Remote_Control

    /**
     * Xinyu SDK 在 [ParameterReadFrame] / [PingFrame] / [ParameterWriteFrame] 的原始字节首地址常硬编码为
     * [DevAddress.Flight_controller]（0xC8）。若需兼容旧「USB 手台」行为，可开启 [BuildConfig.CRSF_PARAM_PATCH_FC_TO_TX]
     * 将首字节改为 [DevAddress.RC_Transmitter_Module_Crossfire_Tx]（0xEE）。
     * CRC：`com.xinyurc.crsf.internal.b.a(raw.size - 3, raw)` 写入末字节。
     */
    /** CRSF 扩展帧：Parameter Device Information（与 Xinyu [FrameType.Parameter_Device_Information] 数值一致）。 */
    private val crsfExtTypeParameterDeviceInformation: Int =
        FrameType.Parameter_Device_Information.`val`().toInt() and 0xff

    private fun devInfoFrameToJson(di: DevInfoFrame): JSONObject =
        JSONObject().apply {
            put("deviceName", di.getDeviceName())
            put("serialNumber", di.getSerialNumber())
            put("hardwareVersion", di.getHardwareVersion())
            put("softwareVersion", di.getSoftwareVersion())
            put("fieldCount", di.getFieldCount().toInt() and 0xff)
            put("parameterVersion", di.getParameterVersion().toInt() and 0xff)
        }

    private fun patchUsbParamExtFlightCtrlDestToTxLikeRcChannels(frame: BaseFrame): BaseFrame {
        val raw = frame.getRawData()?.copyOf() ?: return frame
        if (raw.size < 6) return frame
        val fc = DevAddress.Flight_controller.`val`().toInt() and 0xff
        if ((raw[0].toInt() and 0xff) != fc) return frame
        raw[0] = DevAddress.RC_Transmitter_Module_Crossfire_Tx.`val`()
        val crc = com.xinyurc.crsf.internal.b.a(raw.size - 3, raw)
        raw[raw.size - 1] = crc.toByte()
        return when (frame) {
            is ParameterReadFrame -> ParameterReadFrame(raw)
            is PingFrame -> PingFrame(raw)
            is ParameterWriteFrame -> ParameterWriteFrame(raw)
            else -> frame
        }
    }

    /**
     * 强制改写扩展帧地址对（raw[3], raw[4]），规避部分 SDK/固件组合下 gen() 地址参数未按预期生效。
     * 仅处理参数相关扩展帧，其他帧原样返回。
     */
    private fun forceParamExtRoute(frame: BaseFrame, src: DevAddress, dst: DevAddress): BaseFrame {
        if (frame !is ParameterReadFrame && frame !is PingFrame && frame !is ParameterWriteFrame) return frame
        val raw = frame.getRawData()?.copyOf() ?: return frame
        if (raw.size < 6) return frame
        raw[3] = src.`val`()
        raw[4] = dst.`val`()
        val crc = com.xinyurc.crsf.internal.b.a(raw.size - 3, raw)
        raw[raw.size - 1] = crc.toByte()
        return when (frame) {
            is ParameterReadFrame -> ParameterReadFrame(raw)
            is PingFrame -> PingFrame(raw)
            is ParameterWriteFrame -> ParameterWriteFrame(raw)
            else -> frame
        }
    }

    /** 仅当 [BuildConfig.CRSF_PARAM_PATCH_FC_TO_TX] 为 true 时应用首字节 FC→TX 补丁（兼容旧路径）。 */
    private fun maybePatchParamExtFlightCtrlToTx(frame: BaseFrame): BaseFrame =
        if (BuildConfig.CRSF_PARAM_PATCH_FC_TO_TX) {
            patchUsbParamExtFlightCtrlDestToTxLikeRcChannels(frame)
        } else {
            frame
        }

    /** 参数扩展帧统一走：强制地址对 + 可选首字节补丁。 */
    private fun buildParamFrame(frame: BaseFrame): BaseFrame =
        buildParamFrame(frame, paramFrameSrc, paramFrameDst)

    private fun buildParamFrame(frame: BaseFrame, src: DevAddress, dst: DevAddress): BaseFrame =
        maybePatchParamExtFlightCtrlToTx(forceParamExtRoute(frame, src, dst))

    private val mainHandler = Handler(Looper.getMainLooper())
    private val adapter: UsbDeviceAdapter = UsbDeviceAdapter.getInstance()
    private var eventSink: EventChannel.EventSink? = null
    private var streamListener: FrameListener? = null
    private var currentDevice: UsbDevice? = null
    private val probeInFlight = AtomicBoolean(false)
    @Volatile private var lastProbeAtMs: Long = 0L

    private val rcChannel = RCChannel()
    private val channelFrame = RCChannelFrame(ByteArray(26))

    /** 与 [completeCrsfOpen] / [close] 一致：仅当当前仍持有已打开的 [UsbDevice] 时才允许写 USB。 */
    private fun isCrsfUsbSessionActive(): Boolean = currentDevice != null

    /**
     * 拔线、CH347 掉线或 [UartLibException] 后 SDK 侧已不可写；清理会话并向 Dart 发 [usbLinkLost]，避免
     * Flutter 仍认为已连接而持续 [sendChannels] / [paramProbe] 刷屏报错。
     */
    private fun tearDownCrsfAfterUsbBroken(where: String, cause: Throwable?) {
        Log.w(TAG, "tearDownCrsfAfterUsbBroken where=$where msg=${cause?.message}")
        val d = currentDevice
        currentDevice = null
        try {
            adapter.stopHeartbeat()
        } catch (_: Exception) {
        }
        try {
            removeStreamListener()
        } catch (_: Exception) {
        }
        if (d != null) {
            try {
                adapter.closeDevice(context, usbManager, d)
            } catch (_: Exception) {
            }
        }
        val jo = JSONObject()
            .put("type", "usbLinkLost")
            .put("reason", ((cause?.message ?: where).take(220)))
        mainHandler.post {
            try {
                emit(jo)
            } catch (_: Exception) {
            }
        }
    }

    /** @return false 表示未发送或发送失败并已 [tearDownCrsfAfterUsbBroken] */
    private fun sendFrameOrTearDownIfUsbGone(frame: BaseFrame, where: String): Boolean {
        if (!isCrsfUsbSessionActive()) {
            Log.w(TAG, "$where: skip send (no active USB session)")
            return false
        }
        return try {
            adapter.sendFrame(frame, false, null)
            true
        } catch (e: Exception) {
            tearDownCrsfAfterUsbBroken(where, e)
            false
        }
    }

    /** 与 MainActivity 的 USB 网卡权限广播区分，避免抢收 PendingIntent。 */
    private var crsfUsbPermissionReceiver: BroadcastReceiver? = null

    private val usbManager: UsbManager
        get() = context.getSystemService(Context.USB_SERVICE) as UsbManager

    fun register(messenger: io.flutter.plugin.common.BinaryMessenger) {
        MethodChannel(messenger, METHOD_CHANNEL).setMethodCallHandler(this)
        EventChannel(messenger, EVENT_CHANNEL).setStreamHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getDeviceList" -> {
                try {
                    val list = ArrayList<Map<String, Any?>>()
                    for (d in usbManager.deviceList.values) {
                        list.add(
                            mapOf(
                                "vendorId" to d.vendorId,
                                "productId" to d.productId,
                                "deviceName" to (d.deviceName ?: ""),
                                "productName" to (d.productName ?: ""),
                            ),
                        )
                    }
                    result.success(list)
                } catch (e: Exception) {
                    result.error("crsf_list", e.message, null)
                }
            }
            "open" -> {
                val vendorId = call.argument<Int>("vendorId") ?: return result.error("bad_arg", "vendorId", null)
                val productId = call.argument<Int>("productId") ?: return result.error("bad_arg", "productId", null)
                val baud = (call.argument<Number>("baudRate"))?.toInt() ?: 420_000
                val devTypeStr = call.argument<String>("devType") ?: "serial"
                val device = findDevice(vendorId, productId)
                    ?: return result.error("not_found", "USB device not found", null)
                try {
                    removeStreamListener()
                    if (currentDevice != null && currentDevice !== device) {
                        try {
                            adapter.closeDevice(context, usbManager, currentDevice)
                        } catch (_: Exception) { }
                    }
                    if (!usbManager.hasPermission(device)) {
                        requestUsbPermissionThenOpen(device, baud, devTypeStr, result)
                    } else {
                        completeCrsfOpen(device, baud, devTypeStr, result)
                    }
                } catch (e: Exception) {
                    result.error("open_error", e.message, null)
                }
            }
            "close" -> {
                try {
                    unregisterCrsfUsbPermissionReceiver()
                    removeStreamListener()
                    val d = currentDevice
                    currentDevice = null
                    if (d != null) {
                        try {
                            adapter.stopHeartbeat()
                        } catch (_: Exception) { }
                        adapter.closeDevice(context, usbManager, d)
                    }
                    emit(JSONObject().put("type", "closed"))
                    result.success(true)
                } catch (e: Exception) {
                    result.error("close_error", e.message, null)
                }
            }
            "startHeartbeat" -> {
                try {
                    adapter.startHeartbeat()
                    result.success(true)
                } catch (e: Exception) {
                    result.error("heartbeat", e.message, null)
                }
            }
            "stopHeartbeat" -> {
                try {
                    adapter.stopHeartbeat()
                    result.success(true)
                } catch (e: Exception) {
                    result.error("heartbeat", e.message, null)
                }
            }
            "getAuthorized" -> {
                result.success(adapter.isAuthorized)
            }
            "paramProbe" -> {
                if (!isCrsfUsbSessionActive()) {
                    Log.w(TAG, "paramProbe ignored: USB session not active")
                    return result.error("not_connected", "CRSF USB not connected or disconnected", null)
                }
                try {
                    Log.i(TAG, "paramProbe() from Flutter")
                    sendParameterReadProbe()
                    result.success(true)
                } catch (e: Exception) {
                    Log.e(TAG, "paramProbe failed", e)
                    result.error("param_probe", e.message, null)
                }
            }
            "sendChannels" -> {
                @Suppress("UNCHECKED_CAST")
                val ch = call.argument<List<Int>>("channels")
                if (ch == null || ch.size < 16) {
                    return result.error("bad_arg", "Need 16 channel ints", null)
                }
                if (!isCrsfUsbSessionActive()) {
                    return result.error("not_connected", "CRSF USB not connected or disconnected", null)
                }
                try {
                    for (i in 0 until 16) {
                        val v = ch[i].coerceIn(172, 1811)
                        rcChannel.setChannel(i, v)
                    }
                    channelFrame.fillData(DevAddress.RC_Transmitter_Module_Crossfire_Tx, rcChannel.getChannels())
                    if (!sendFrameOrTearDownIfUsbGone(channelFrame, "sendChannels")) {
                        return result.error("not_connected", "CRSF USB write failed (device may be unplugged)", null)
                    }
                    result.success(true)
                } catch (e: Exception) {
                    result.error("send", e.message, null)
                }
            }
            "paramRead" -> {
                val fieldIndex = call.argument<Int>("fieldIndex") ?: return result.error("bad_arg", "fieldIndex", null)
                val chunk = call.argument<Int>("chunk") ?: 0
                Thread {
                    Log.i(TAG, "paramRead thread start fieldIndex=$fieldIndex chunk=$chunk")
                    val json = tryParamRead(fieldIndex, chunk)
                    mainHandler.post {
                        if (json != null) {
                            Log.i(TAG, "paramRead ok fieldIndex=$fieldIndex kind=${json.optString("kind", "?")} valid=${json.opt("valid")}")
                            result.success(json.toString())
                        } else {
                            Log.w(TAG, "paramRead TIMEOUT fieldIndex=$fieldIndex chunk=$chunk (no entry frame)")
                            result.error("param_timeout", "No Parameter_Settings_Entry within ${PARAM_READ_WAIT_MS}ms", null)
                        }
                    }
                }.start()
            }
            "paramWrite" -> {
                val fieldIndex = call.argument<Int>("fieldIndex") ?: return result.error("bad_arg", "fieldIndex", null)
                val value = call.argument<Int>("value") ?: return result.error("bad_arg", "value", null)
                if (!isCrsfUsbSessionActive()) {
                    return result.error("not_connected", "CRSF USB not connected or disconnected", null)
                }
                try {
                    val frame = ParameterWriteFrame.gen(
                        paramFrameSrc,
                        paramFrameDst,
                        fieldIndex.toByte(),
                        value.toByte(),
                    )
                    if (!sendFrameOrTearDownIfUsbGone(
                            buildParamFrame(frame),
                            "paramWrite",
                        )
                    ) {
                        return result.error("not_connected", "CRSF USB write failed (device may be unplugged)", null)
                    }
                    result.success(true)
                } catch (e: Exception) {
                    result.error("param_write", e.message, null)
                }
            }
            else -> result.notImplemented()
        }
    }

    /**
     * 阻塞等待一条 [Parameter_Settings_Entry] 的原始帧字节（含同步/类型等，与 [ParameterEntryFrame] 构造函数一致）。
     */
    private fun waitParameterEntryRawOnce(
        fieldIndex: Int,
        chunk: Int,
        src: DevAddress,
        dst: DevAddress,
        timeoutMs: Long,
    ): ByteArray? {
        val latch = CountDownLatch(1)
        val holder = AtomicReference<ByteArray?>(null)
        val consumed = AtomicBoolean(false)
        val readFrame = buildParamFrame(
            ParameterReadFrame.gen(
                src,
                dst,
                fieldIndex,
                chunk,
            ),
        ) as ParameterReadFrame
        val outHex = hexPrefix(readFrame.getRawData())
        // DevAddress 上 Java 方法名为 val()，Kotlin 中须用 `val` 转义关键字。
        val originByte = src.`val`().toInt() and 0xff
        val destByte = dst.`val`().toInt() and 0xff
        Log.i(
            TAG,
            String.format(
                Locale.US,
                "waitEntry START field=%d chunk=%d origin=0x%02x dest=0x%02x sendFrame=%s",
                fieldIndex,
                chunk,
                originByte,
                destByte,
                outHex,
            ),
        )
        if (!isCrsfUsbSessionActive()) {
            Log.w(TAG, "waitEntry ABORT no USB session field=$fieldIndex chunk=$chunk")
            return null
        }
        val oneShot = object : FrameListener() {
            override fun onReceive(f: BaseFrame) {
                val t = f.getType()
                val rawFull = f.getRawData()
                val rawPayload = f.getPayload()
                val entryField = try {
                    val frameRaw = rawFull ?: rawPayload
                    if (frameRaw != null) ParameterEntryFrame(frameRaw).getParameterNumber() else null
                } catch (_: Exception) {
                    null
                }
                val typeMatches = t == FrameType.Parameter_Settings_Entry
                // 少数固件/链路上类型字节与 SDK 枚举不一致，但负载已是合法 Entry 且字段号一致。
                val fallbackEntry = !typeMatches && (entryField == fieldIndex)
                if (!typeMatches && !fallbackEntry) {
                    if (t != FrameType.Link_Statistics && t != FrameType.RC_Channels_Packed_Payload) {
                        Log.d(
                            TAG,
                            "waitEntry skip field=$fieldIndex chunk=$chunk type=$t hex=${hexPrefix(rawFull ?: rawPayload)}",
                        )
                    }
                    return
                }
                if (typeMatches && entryField != null && entryField != fieldIndex) {
                    Log.d(
                        TAG,
                        "waitEntry skip MISMATCH expectedField=$fieldIndex gotField=$entryField chunk=$chunk type=$t",
                    )
                    return
                }
                if (fallbackEntry) {
                    Log.i(TAG, "waitEntry ACCEPT_FALLBACK_PARSE field=$fieldIndex chunk=$chunk reportedType=$t")
                }
                if (!consumed.compareAndSet(false, true)) return
                // 必须在收到帧的线程上 countDown：若 post 到主线程，后台 await 可能在主线程尚未执行 runnable 时已超时，
                // 表现为 paramRead 恒超时、列表永远拉不全（竞品/同步读无此问题）。
                try {
                    val accepted = rawFull ?: rawPayload
                    if (accepted == null) return
                    holder.set(accepted)
                } finally {
                    try {
                        adapter.removeListener(this)
                    } catch (_: Exception) {
                    }
                    latch.countDown()
                }
            }
        }
        return try {
            adapter.addListener(oneShot)
            // false：读分片保持直发，避免 true 时 SDK 500ms 重试队列与批量读参互相干扰。
            if (!sendFrameOrTearDownIfUsbGone(readFrame, "waitEntry send")) {
                try {
                    adapter.removeListener(oneShot)
                } catch (_: Exception) {
                }
                return null
            }
            val ok = latch.await(timeoutMs, TimeUnit.MILLISECONDS)
            if (ok) {
                val got = holder.get()
                Log.i(TAG, "waitEntry OK field=$fieldIndex chunk=$chunk bytes=${got?.size ?: 0} hex=${hexPrefix(got)}")
                got
            } else {
                try {
                    adapter.removeListener(oneShot)
                } catch (_: Exception) {
                }
                Log.w(TAG, "waitEntry TIMEOUT field=$fieldIndex chunk=$chunk after ${timeoutMs}ms")
                null
            }
        } catch (e: Exception) {
            Log.e(TAG, "waitEntry EX field=$fieldIndex chunk=$chunk", e)
            try {
                adapter.removeListener(oneShot)
            } catch (_: Exception) {
            }
            null
        }
    }

    private fun waitParameterEntryRaw(fieldIndex: Int, chunk: Int): ByteArray? {
        val primary = waitParameterEntryRawOnce(
            fieldIndex = fieldIndex,
            chunk = chunk,
            src = paramFrameSrc,
            dst = paramFrameDst,
            timeoutMs = (PARAM_READ_WAIT_MS * 2L) / 3L,
        )
        if (primary != null) return primary
        // 兼容回退：部分 USB+CH347 组合仍只响应 USB->TX 路由。
        Log.w(TAG, "waitEntry RETRY legacy route field=$fieldIndex chunk=$chunk")
        return waitParameterEntryRawOnce(
            fieldIndex = fieldIndex,
            chunk = chunk,
            src = DevAddress.USB_Device,
            dst = DevAddress.RC_Transmitter_Module_Crossfire_Tx,
            timeoutMs = PARAM_READ_WAIT_MS / 2L,
        )
    }

    /**
     * 阻塞读取单条 CRSF 参数字段（用于 Flutter 模块设置页）。
     * 按 CRSF 规范：若首包 [chunks_remaining] > 0，则递增 chunk 继续请求并
     * [ParameterEntryFrame.appendFrame]（与 ElrsConfigActivity：本段 [getChunksRemaining] + [getExtPayload]）合并。
     * [chunk] 参数保留兼容，实际始终从 0 起合并完整字段。
     */
    private fun tryParamRead(fieldIndex: Int, @Suppress("UNUSED_PARAMETER") chunk: Int): JSONObject? {
        val raw0 = waitParameterEntryRaw(fieldIndex, 0) ?: return null
        val pef = try {
            ParameterEntryFrame(raw0)
        } catch (e: Exception) {
            Log.w(TAG, "tryParamRead ParameterEntryFrame(0) failed field=$fieldIndex: ${e.message} hex=${hexPrefix(raw0)}")
            return null
        }
        var rem = try {
            pef.getChunksRemaining()
        } catch (_: Exception) {
            0
        }
        var requestChunk = 1
        var guard = 0
        var mergeBroken = false
        // 与 ElrsConfigActivity 一致：appendFrame(本段 chunksRemaining, 本段 extPayload)；首参为「当前分片」的 remaining，非 getChunksCount()。
        while (rem > 0 && guard++ < 32) {
            val rawN = waitParameterEntryRaw(fieldIndex, requestChunk)
            if (rawN == null) {
                mergeBroken = true
                break
            }
            try {
                val tmpN = ParameterEntryFrame(rawN)
                val chunkRem = tmpN.getChunksRemaining()
                pef.appendFrame(chunkRem, tmpN.getExtPayload())
                rem = pef.getChunksRemaining()
            } catch (e: Exception) {
                Log.w(TAG, "tryParamRead append chunk=$requestChunk field=$fieldIndex: ${e.message}")
                mergeBroken = true
                break
            }
            requestChunk++
        }
        return try {
            val o = serializeParameterEntry(pef)
            o.put("chunksIncomplete", mergeBroken || rem > 0)
            o
        } catch (e: Exception) {
            Log.w(TAG, "tryParamRead serialize failed field=$fieldIndex: ${e.message}")
            null
        }
    }

    private fun serializeParameterEntry(pef: ParameterEntryFrame): JSONObject {
        val o = JSONObject()
        o.put("valid", pef.isValidFrame())
        val fieldIndex = pef.getParameterNumber()
        o.put("fieldIndex", fieldIndex)
        o.put("parameterNumber", fieldIndex)
        val cr = pef.getChunksRemaining()
        o.put("chunksRemaining", cr)
        o.put("chunksIncomplete", cr > 0)
        o.put("chunksCount", pef.getChunksCount())
        o.put("childCount", pef.getChildCount())
        o.put("parentFolder", pef.getParentFolder().toInt())
        val dt = pef.getDataType()
        o.put("dataType", dt.name)
        o.put("hidden", dt.isHidden())
        val entry = pef.getEntry()
        o.put("entryClass", entry?.javaClass?.simpleName)
        o.put("entry", entry?.toString())
        if (entry == null) {
            o.put("kind", "none")
            return o
        }
        when (entry) {
            is FolderEntry -> {
                o.put("kind", "folder")
                o.put("name", entry.getName())
                val ja = JSONArray()
                for (ch in entry.getListOfChildren()) {
                    ja.put(ch.toInt())
                }
                o.put("childFieldIndices", ja)
            }
            is InfoEntry -> {
                o.put("kind", "info")
                o.put("name", entry.getName())
                o.put("info", entry.getInfo())
            }
            is CommandEntry -> {
                o.put("kind", "command")
                o.put("name", entry.getName())
                o.put("status", entry.getStatus().name)
                o.put("info", entry.getInfo())
                o.put("timeout", entry.getTimeout().toInt())
            }
            is StringEntry -> {
                o.put("kind", "string")
                o.put("name", entry.getName())
                o.put("value", entry.getValue())
                o.put("maxLength", entry.getStringMaxLength().toInt())
            }
            is TextSelectionEntry -> {
                o.put("kind", "text_selection")
                o.put("name", entry.getName())
                o.put("options", entry.getOptions())
                o.put("value", entry.getValue().toInt())
                o.put("min", entry.getMin().toInt())
                o.put("max", entry.getMax().toInt())
                o.put("default", entry.getDefaults().toInt())
                o.put("unit", entry.getUnit())
                o.put("currentOption", entry.getCurOptionName())
            }
            is FloatEntry -> {
                o.put("kind", "float")
                o.put("name", entry.getName())
                o.put("value", entry.getValue())
                o.put("min", entry.getMin())
                o.put("max", entry.getMax())
                o.put("default", entry.getDefaults())
                o.put("decimals", entry.getDecimalPoint())
                o.put("step", entry.getStepSize())
                o.put("unit", entry.getUnit())
            }
            is UInt8Entry -> {
                o.put("kind", "uint8")
                o.put("name", entry.e)
                o.put("value", entry.b.toInt() and 0xff)
                o.put("min", entry.c.toInt() and 0xff)
                o.put("max", entry.d.toInt() and 0xff)
            }
            is Int8Entry -> {
                o.put("kind", "int8")
                o.put("name", entry.e)
                o.put("value", entry.b.toInt())
                o.put("min", entry.c.toInt())
                o.put("max", entry.d.toInt())
            }
            is UInt16Entry -> {
                o.put("kind", "uint16")
                o.put("name", entry.e)
                o.put("value", entry.b.toInt() and 0xffff)
                o.put("min", entry.c.toInt() and 0xffff)
                o.put("max", entry.d.toInt() and 0xffff)
            }
            is Int16Entry -> {
                o.put("kind", "int16")
                o.put("name", entry.e)
                o.put("value", entry.b.toInt())
                o.put("min", entry.c.toInt())
                o.put("max", entry.d.toInt())
            }
            is UInt32Entry -> {
                o.put("kind", "uint32")
                o.put("name", entry.e)
                o.put("value", entry.b.toLong() and 0xffffffffL)
                o.put("min", entry.c.toLong() and 0xffffffffL)
                o.put("max", entry.d.toLong() and 0xffffffffL)
            }
            is Int32Entry -> {
                o.put("kind", "int32")
                o.put("name", entry.e)
                o.put("value", entry.b)
                o.put("min", entry.c)
                o.put("max", entry.d)
            }
            is OutOfRangeEntry -> {
                o.put("kind", "out_of_range")
            }
            else -> {
                o.put("kind", "unknown")
            }
        }
        return o
    }

    /**
     * 发送「读参数字段 0」请求，促使 ELRS/CRSF 高频头推送 [Parameter_Device_Information]（含 fieldCount）
     * 并进入参数字典；仅靠被动监听时部分模块 USB 连上后不会主动发设备信息帧。
     */
    /**
     * 与 [ElrsConfigActivity.doPingDevice] 一致：TX→Remote_Control 的 Ping + ParameterRead(0,0)；
     * 使用 [adapter.sendFrame(..., true, null)] 打开 SDK 重试（仅限探测，[waitParameterEntryRaw] 仍为 false 以免与分片读竞态）。
     */
    private fun sendParamProbeFrameWithRetry(frame: BaseFrame, logTag: String): Boolean {
        if (!isCrsfUsbSessionActive()) {
            Log.w(TAG, "$logTag: skip (no active USB session)")
            return false
        }
        val toSend = buildParamFrame(frame)
        return try {
            adapter.sendFrame(toSend, true, null)
            true
        } catch (e: Exception) {
            tearDownCrsfAfterUsbBroken(logTag, e)
            false
        }
    }

    private fun sendParameterReadProbe() {
        if (!isCrsfUsbSessionActive()) {
            Log.w(TAG, "probe: skip (no USB session)")
            return
        }
        val now = SystemClock.elapsedRealtime()
        val elapsed = now - lastProbeAtMs
        if (elapsed in 0..120) {
            Log.d(TAG, "probe: skip (too frequent, ${elapsed}ms)")
            return
        }
        if (!probeInFlight.compareAndSet(false, true)) {
            Log.d(TAG, "probe: skip (in flight)")
            return
        }
        try {
            lastProbeAtMs = now
            val ping = buildParamFrame(
                PingFrame.gen(paramFrameSrc, paramFrameDst),
            ) as PingFrame
            if (!sendParamProbeFrameWithRetry(ping, "probe ping")) return
            val pingRaw = ping.getRawData()
            val pingHop0 = pingRaw?.getOrNull(3)?.toInt()?.and(0xff) ?: -1
            val pingHop1 = pingRaw?.getOrNull(4)?.toInt()?.and(0xff) ?: -1
            Log.i(TAG, "probe: sent Parameter_Ping route=0x${String.format(Locale.US, "%02x", pingHop0.coerceAtLeast(0))}->0x${String.format(Locale.US, "%02x", pingHop1.coerceAtLeast(0))} hex=${hexPrefix(pingRaw)}")
            if (!isCrsfUsbSessionActive()) return
            val read0 = buildParamFrame(
                ParameterReadFrame.gen(paramFrameSrc, paramFrameDst, 0, 0),
            ) as ParameterReadFrame
            if (!sendParamProbeFrameWithRetry(read0, "probe ParameterRead[0]")) return
            val readRaw = read0.getRawData()
            val readHop0 = readRaw?.getOrNull(3)?.toInt()?.and(0xff) ?: -1
            val readHop1 = readRaw?.getOrNull(4)?.toInt()?.and(0xff) ?: -1
            Log.i(TAG, "probe: sent ParameterRead[0] route=0x${String.format(Locale.US, "%02x", readHop0.coerceAtLeast(0))}->0x${String.format(Locale.US, "%02x", readHop1.coerceAtLeast(0))} hex=${hexPrefix(readRaw)}")
        } catch (e: Exception) {
            Log.w(TAG, "probe: failed ${e.message}")
        } finally {
            probeInFlight.set(false)
        }
    }

    /** USB 打开后延迟多次探测，覆盖上电较慢或需先收到心跳的模块。 */
    private fun scheduleParameterReadProbes() {
        val delaysMs = longArrayOf(120L, 450L, 1200L)
        for (delayMs in delaysMs) {
            mainHandler.postDelayed({
                if (currentDevice == null) return@postDelayed
                try {
                    sendParameterReadProbe()
                } catch (_: Exception) {
                }
            }, delayMs)
        }
    }

    private fun findDevice(vendorId: Int, productId: Int): UsbDevice? {
        for (d in usbManager.deviceList.values) {
            if (d.vendorId == vendorId && d.productId == productId) return d
        }
        return null
    }

    /**
     * CH347 在系统里常显示为「UART+SPI+I2C+JTAG」；走 SERIAL 时 SDK 会 open 失败（status=-1）。
     */
    private fun inferDevType(device: UsbDevice, devTypeStr: String): DevType {
        if (devTypeStr == "ch347") return DevType.CH347CHIP
        val pn = device.productName ?: ""
        if (pn.contains("CH347", ignoreCase = true) || pn.contains("UART+SPI+I2C+JTAG")) {
            return DevType.CH347CHIP
        }
        val vid = device.vendorId
        val pid = device.productId
        if (vid == WCH_USB_VID_DECIMAL && pid in CH347_PRODUCT_IDS_DECIMAL) {
            return DevType.CH347CHIP
        }
        return DevType.SERIAL
    }

    private fun pendingIntentFlags(): Int {
        return if (Build.VERSION.SDK_INT >= 34) {
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
    }

    private fun unregisterCrsfUsbPermissionReceiver() {
        val r = crsfUsbPermissionReceiver
        crsfUsbPermissionReceiver = null
        if (r != null) {
            try {
                context.applicationContext.unregisterReceiver(r)
            } catch (_: Exception) { }
        }
    }

    private fun requestUsbPermissionThenOpen(
        device: UsbDevice,
        baud: Int,
        devTypeStr: String,
        result: MethodChannel.Result,
    ) {
        unregisterCrsfUsbPermissionReceiver()
        val appCtx = context.applicationContext
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(ctx: Context, intent: Intent) {
                if (intent.action != ACTION_CRSF_USB_PERMISSION) return
                unregisterCrsfUsbPermissionReceiver()
                val granted = intent.getBooleanExtra(UsbManager.EXTRA_PERMISSION_GRANTED, false)
                @Suppress("DEPRECATION")
                val dev: UsbDevice? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableExtra(UsbManager.EXTRA_DEVICE, UsbDevice::class.java)
                } else {
                    intent.getParcelableExtra(UsbManager.EXTRA_DEVICE)
                }
                mainHandler.post {
                    when {
                        !granted || dev == null ->
                            result.error(
                                "permission_denied",
                                "未授予 USB 权限：请在弹窗中选择「确定」后再点连接",
                                null,
                            )
                        dev.vendorId != device.vendorId || dev.productId != device.productId ->
                            result.error("permission_mismatch", "USB device does not match authorization result", null)
                        else ->
                            completeCrsfOpen(dev, baud, devTypeStr, result)
                    }
                }
            }
        }
        crsfUsbPermissionReceiver = receiver
        val filter = IntentFilter(ACTION_CRSF_USB_PERMISSION)
        if (Build.VERSION.SDK_INT >= 33) {
            appCtx.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            appCtx.registerReceiver(receiver, filter)
        }
        val permissionIntent = PendingIntent.getBroadcast(
            context,
            CRSF_USB_PERMISSION_PI_REQUEST_CODE,
            Intent(ACTION_CRSF_USB_PERMISSION).setPackage(context.packageName),
            pendingIntentFlags(),
        )
        usbManager.requestPermission(device, permissionIntent)
    }

    private fun completeCrsfOpen(
        device: UsbDevice,
        baud: Int,
        devTypeStr: String,
        result: MethodChannel.Result,
    ) {
        try {
            val openListener = object : UsbDeviceAdapter.RCChannelListener {
                override fun getSoftChannel(): RCChannel = rcChannel
            }
            val devType = inferDevType(device, devTypeStr)
            val status = adapter.open(context, usbManager, device, devType, baud, openListener)
            if (status == 1) {
                currentDevice = device
                addStreamListener()
                scheduleParameterReadProbes()
                emit(JSONObject().put("type", "opened").put("authorized", adapter.isAuthorized))
                result.success(
                    mapOf(
                        "ok" to true,
                        "authorized" to adapter.isAuthorized,
                    ),
                )
            } else {
                result.error(
                    "open_failed",
                    "status=$status; devType=${if (devType == DevType.CH347CHIP) "ch347" else "serial"}",
                    null,
                )
            }
        } catch (e: Exception) {
            result.error("open_error", e.message, null)
        }
    }

    private fun addStreamListener() {
        if (streamListener != null) return
        val l = object : FrameListener() {
            override fun onReceive(frame: BaseFrame) {
                if (!shouldDispatchToFlutter(frame)) return
                mainHandler.post { handleFrame(frame) }
            }
        }
        streamListener = l
        adapter.addListener(l)
    }

    private fun removeStreamListener() {
        val l = streamListener
        streamListener = null
        if (l != null) {
            try {
                adapter.removeListener(l)
            } catch (_: Exception) { }
        }
    }

    private fun handleFrame(frame: BaseFrame) {
        val type = frame.getType()
        val jo = JSONObject()
        jo.put("frameType", type.name)
        when (type) {
            FrameType.Link_Statistics -> {
                try {
                    val ls = LinkStatisticsFrame(frame)
                    val link = JSONObject()
                    link.put("upLq", ls.getUp_link_quality())
                    link.put("downLq", ls.getDown_link_quality())
                    link.put("upRssi1", ls.getUp_rssi_ant1())
                    link.put("upRssi2", ls.getUp_rssi_ant2())
                    link.put("upRfPower", ls.getUp_rf_power())
                    link.put("downRssi", ls.getDown_rssi())
                    link.put("upSnr", ls.getUp_snr().toInt())
                    link.put("downSnr", ls.getDown_snr().toInt())
                    jo.put("type", "linkStatistics")
                    jo.put("link", link)
                } catch (e: Exception) {
                    jo.put("type", "frame")
                    jo.put("parseError", e.message)
                }
            }
            FrameType.Parameter_Device_Information -> {
                try {
                    val raw = frame.getRawData() ?: frame.getPayload()
                    val di = DevInfoFrame(raw)
                    jo.put("type", "deviceInfo")
                    jo.put("device", devInfoFrameToJson(di))
                    Log.i(TAG, "stream deviceInfo fieldCount=${di.getFieldCount()} name=${di.getDeviceName()}")
                } catch (e: Exception) {
                    jo.put("type", "frame")
                    jo.put("parseError", (e.message ?: "") + " Parameter_Device_Information")
                    Log.w(TAG, "stream deviceInfo PARSE_FAIL ${e.message} hex=${hexPrefix(frame.getRawData() ?: frame.getPayload())}")
                }
            }
            FrameType.Parameter_Settings_Entry -> {
                try {
                    val raw = frame.getRawData() ?: frame.getPayload()
                    val pef = ParameterEntryFrame(raw)
                    jo.put("type", "paramEntry")
                    jo.put("param", serializeParameterEntry(pef))
                } catch (e: Exception) {
                    jo.put("type", "frame")
                    jo.put("parseError", (e.message ?: "") + " Parameter_Settings_Entry")
                    Log.w(TAG, "stream paramEntry PARSE_FAIL ${e.message} hex=${hexPrefix(frame.getRawData() ?: frame.getPayload())}")
                }
            }
            else -> {
                val raw = frame.getRawData() ?: frame.getPayload()
                val extType = raw?.getOrNull(2)?.toInt()?.and(0xff) ?: -1
                if (raw != null && extType == crsfExtTypeParameterDeviceInformation) {
                    try {
                        val di = DevInfoFrame(raw)
                        jo.put("type", "deviceInfo")
                        jo.put("device", devInfoFrameToJson(di))
                        Log.i(
                            TAG,
                            "stream deviceInfo (extType=0x29 fallback, reportedType=${type.name}) fieldCount=${di.getFieldCount()} name=${di.getDeviceName()}",
                        )
                    } catch (e: Exception) {
                        jo.put("type", "raw")
                        Log.d(
                            TAG,
                            "rx ext 0x29 parse fail reportedType=${type.name} err=${e.message} hex=${hexPrefix(raw)}",
                        )
                    }
                } else {
                    if (type != FrameType.Link_Statistics && type != FrameType.RC_Channels_Packed_Payload) {
                        Log.d(TAG, "rx other type=${type.name} extType=0x${String.format(Locale.US, "%02x", extType.coerceAtLeast(0))} hex=${hexPrefix(raw)}")
                    }
                    jo.put("type", "raw")
                }
            }
        }
        emit(jo)
    }

    /**
     * 高频链路（如 RC 通道帧）无需进入 Flutter；否则会造成主线程与 Dart isolate 被海量事件压满。
     * 仅保留 UI 真正关心的帧：链路统计、设备信息、参数条目，以及 extType=DeviceInfo 的兼容帧。
     */
    private fun shouldDispatchToFlutter(frame: BaseFrame): Boolean {
        return when (frame.getType()) {
            FrameType.Link_Statistics,
            FrameType.Parameter_Device_Information,
            FrameType.Parameter_Settings_Entry,
            -> true
            else -> {
                val raw = frame.getRawData() ?: frame.getPayload() ?: return false
                val extType = raw.getOrNull(2)?.toInt()?.and(0xff) ?: return false
                extType == crsfExtTypeParameterDeviceInformation
            }
        }
    }

    private fun emit(jo: JSONObject) {
        val s = eventSink ?: return
        s.success(jo.toString())
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    companion object {
        const val METHOD_CHANNEL = "com.agc.groundcontrol/crsf"
        const val EVENT_CHANNEL = "com.agc.groundcontrol/crsf_events"

        /** Logcat：`adb logcat -s AgcCrsfParam:*` */
        private const val TAG = "AgcCrsfParam"

        /** 单字段 [waitParameterEntryRaw] 最长等待（毫秒）。 */
        private const val PARAM_READ_WAIT_MS = 3500

        private fun hexPrefix(bytes: ByteArray?, max: Int = 28): String {
            if (bytes == null || bytes.isEmpty()) return "—"
            val n = minOf(max, bytes.size)
            val sb = StringBuilder(n * 3)
            for (i in 0 until n) {
                if (i > 0) sb.append(' ')
                sb.append(String.format(Locale.US, "%02x", bytes[i].toInt() and 0xff))
            }
            if (bytes.size > n) sb.append(" …")
            return sb.toString()
        }

        private const val ACTION_CRSF_USB_PERMISSION = "com.agc.groundcontrol.USB_PERMISSION_CRSF"
        private const val CRSF_USB_PERMISSION_PI_REQUEST_CODE = 7102

        /** 0x1A86 沁恒 / WCH */
        private const val WCH_USB_VID_DECIMAL = 6790

        /** 常见 CH347 系列 PID（十进制），与 productName 推断互为补充 */
        private val CH347_PRODUCT_IDS_DECIMAL = setOf(
            21978, 21979, 21981, 21982, 21983, 21985, 21987, 21988, 21989, 21991,
            21994, 21995, 21996, 21998, 21999, 22000, 22001, 22002, 22003, 22006,
            22010, 22011, 22012, 22013, 22014, 22015,
        )
    }
}
