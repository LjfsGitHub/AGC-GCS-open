package com.agc.groundcontrol

import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbDeviceConnection
import android.hardware.usb.UsbInterface
import android.hardware.usb.UsbEndpoint
import android.hardware.usb.UsbManager
import android.util.Log
import kotlinx.coroutines.*
import java.io.File
import java.io.FileInputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * DFU (Device Firmware Update) 处理器
 * 支持多种STM32芯片，包括：
 * - STM32F4系列：F405, F407, F411, F446等（使用扇区擦除）
 * - STM32F7系列：F722, F746, F767等（使用扇区擦除）
 * - STM32H7系列：H743, H750等（使用页擦除）
 * - STM32G4系列：G474等（使用页擦除）
 */
class DfuHandler(private val usbManager: UsbManager) {
    companion object {
        private const val TAG = "DfuHandler"
        
        // 芯片系列枚举
        enum class ChipSeries {
            UNKNOWN,
            STM32F4,  // F405, F407, F411, F446等
            STM32F7,  // F722, F746, F767等
            STM32H7,  // H743, H750等
            STM32G4,  // G474等
            STM32L4,  // L496等
            STM32F3   // F303等
        }
        
        // USB DFU 设备类
        private const val USB_CLASS_DFU = 0xFE
        
        // DFU 请求类型
        private const val USB_TYPE_CLASS = 0x20
        private const val USB_RECIP_INTERFACE = 0x01
        private const val USB_DIR_OUT = 0x00
        private const val USB_DIR_IN = 0x80
        
        // DFU 命令
        private const val DFU_DETACH = 0
        private const val DFU_DNLOAD = 1
        private const val DFU_UPLOAD = 2
        private const val DFU_GETSTATUS = 3
        private const val DFU_CLRSTATUS = 4
        private const val DFU_GETSTATE = 5
        private const val DFU_ABORT = 6
        
        // DFU 状态
        private const val DFU_STATUS_OK = 0x00
        private const val DFU_STATUS_ERR_TARGET = 0x01
        private const val DFU_STATUS_ERR_FILE = 0x02
        private const val DFU_STATUS_ERR_WRITE = 0x03
        private const val DFU_STATUS_ERR_ERASE = 0x04
        private const val DFU_STATUS_ERR_CHECK_ERASED = 0x05
        private const val DFU_STATUS_ERR_PROG = 0x06
        private const val DFU_STATUS_ERR_VERIFY = 0x07
        private const val DFU_STATUS_ERR_ADDRESS = 0x08
        private const val DFU_STATUS_ERR_NOTDONE = 0x09
        private const val DFU_STATUS_ERR_FIRMWARE = 0x0A
        private const val DFU_STATUS_ERR_VENDOR = 0x0B
        private const val DFU_STATUS_ERR_USBR = 0x0C
        private const val DFU_STATUS_ERR_POR = 0x0D
        private const val DFU_STATUS_ERR_UNKNOWN = 0x0E
        private const val DFU_STATUS_ERR_STALLEDPKT = 0x0F
        
        // DFU 状态机状态
        private const val DFU_STATE_APP_IDLE = 0
        private const val DFU_STATE_APP_DETACH = 1
        private const val DFU_STATE_DFU_IDLE = 2
        private const val DFU_STATE_DFU_DOWNLOAD_SYNC = 3
        private const val DFU_STATE_DFU_DOWNLOAD_BUSY = 4
        private const val DFU_STATE_DFU_DOWNLOAD_IDLE = 5
        private const val DFU_STATE_DFU_MANIFEST_SYNC = 6
        private const val DFU_STATE_DFU_MANIFEST = 7
        private const val DFU_STATE_DFU_MANIFEST_WAIT_RESET = 8
        private const val DFU_STATE_DFU_UPLOAD_IDLE = 9
        private const val DFU_STATE_DFU_ERROR = 10
        
        // DFU 块大小
        // USB控制传输的最大数据长度是64字节（USB 2.0规范）
        // 对于较大的数据传输，需要使用批量传输端点
        // 但STM32 DFU通常使用控制传输，块大小应该是64字节
        private const val DFU_BLOCK_SIZE = 64
    }
    
    private var currentConnection: UsbDeviceConnection? = null
    private var currentInterface: UsbInterface? = null
    private var currentEndpoint: UsbEndpoint? = null
    private var currentDevice: UsbDevice? = null
    
    // Flash布局信息（参考INAV实现）
    data class FlashSector(
        val numPages: Int,
        val startAddress: Long,
        val pageSize: Int,
        val totalSize: Int
    )
    
    data class FlashLayout(
        val type: String,
        val startAddress: Long,
        val sectors: List<FlashSector>,
        val totalSize: Long
    )
    
    // 选项字节结构（参考INAV实现）
    data class OptionBytes(
        val startAddress: Long,
        val totalSize: Int
    )
    
    private var flashLayout: FlashLayout? = null
    private var optionBytes: OptionBytes? = null // 选项字节信息
    private var transferSize: Int = 256 // DFU传输块大小，默认256字节（提高刷写速度）
    private var detectedChipSeries: ChipSeries = ChipSeries.UNKNOWN // 检测到的芯片系列
    private var transferSizeFallback: Boolean = false // 是否已回退到较小的块大小
    
    // HEX文件数据块结构（参考INAV实现）
    data class HexDataBlock(
        val address: Long,
        val bytes: Int,
        val data: ByteArray
    )
    
    data class HexFileData(
        val data: List<HexDataBlock>,
        val bytesTotal: Long,
        val startLinearAddress: Long
    )
    
    private var hexFileData: HexFileData? = null // 解析后的HEX文件数据
    private var verifyHexData: MutableList<MutableList<Byte>> = mutableListOf() // 验证时读取的数据
    
    /**
     * 扫描DFU设备
     */
    fun scanDfuDevices(): List<Map<String, Any>> {
        val devices = mutableListOf<Map<String, Any>>()
        
        try {
            val deviceList = usbManager.deviceList
            for ((_, device) in deviceList) {
                // 检查设备类是否为DFU (0xFE)
                if (isDfuDevice(device)) {
                    // 安全获取序列号：如果没有权限，使用空字符串
                    var serialNumber = ""
                    try {
                        // 检查是否有权限
                        if (usbManager.hasPermission(device)) {
                            serialNumber = device.serialNumber ?: ""
                        } else {
                            // 没有权限，尝试获取（可能会抛出异常）
                            serialNumber = device.serialNumber ?: ""
                        }
                    } catch (e: SecurityException) {
                        // 没有权限访问序列号，使用空字符串
                        Log.w(TAG, "无法获取设备序列号（无权限）: ${device.deviceName}, 继续扫描...")
                        serialNumber = ""
                    } catch (e: Exception) {
                        // 其他异常，也使用空字符串
                        Log.w(TAG, "获取设备序列号失败: ${device.deviceName}, ${e.message}")
                        serialNumber = ""
                    }
                    
                    val deviceInfo = mapOf(
                        "deviceId" to device.deviceName,
                        "deviceName" to (device.productName ?: "DFU Device"),
                        "vendorId" to device.vendorId,
                        "productId" to device.productId,
                        "serialNumber" to serialNumber
                    )
                    devices.add(deviceInfo)
                    Log.d(TAG, "发现DFU设备: ${device.productName} (VID: 0x${device.vendorId.toString(16)}, PID: 0x${device.productId.toString(16)})")
                }
            }
        } catch (e: Exception) {
            Log.e(TAG, "扫描DFU设备失败", e)
        }
        
        return devices
    }
    
    /**
     * 检查设备是否为DFU设备（公开方法，供外部调用）
     */
    fun isDfuDevice(device: UsbDevice): Boolean {
        try {
            Log.d(TAG, "检查设备是否为DFU: ${device.deviceName}, VID=0x${device.vendorId.toString(16)}, PID=0x${device.productId.toString(16)}, 接口数=${device.interfaceCount}")
            for (i in 0 until device.interfaceCount) {
                val usbInterface = device.getInterface(i)
                Log.d(TAG, "  接口$i: 类=0x${usbInterface.interfaceClass.toString(16)}, 子类=${usbInterface.interfaceSubclass}, 协议=${usbInterface.interfaceProtocol}")
                if (usbInterface.interfaceClass == USB_CLASS_DFU) {
                    Log.d(TAG, "✅ 检测到DFU接口（接口$i）")
                    return true
                }
            }
            Log.d(TAG, "❌ 未找到DFU接口（接口类0xFE）")
            return false
        } catch (e: Exception) {
            Log.e(TAG, "检查DFU设备时出错", e)
            return false
        }
    }
    
    /**
     * 连接DFU设备
     */
    fun connectDevice(deviceId: String): Boolean {
        try {
            val device = usbManager.deviceList[deviceId] ?: run {
                Log.e(TAG, "设备不存在: $deviceId")
                return false
            }
            
            // 检查USB权限
            if (!usbManager.hasPermission(device)) {
                Log.e(TAG, "没有USB权限访问设备: $deviceId")
                return false
            }
            
            // 查找DFU接口
            var dfuInterface: UsbInterface? = null
            for (i in 0 until device.interfaceCount) {
                val usbInterface = device.getInterface(i)
                if (usbInterface.interfaceClass == USB_CLASS_DFU) {
                    dfuInterface = usbInterface
                    break
                }
            }
            
            if (dfuInterface == null) {
                Log.e(TAG, "未找到DFU接口")
                return false
            }
            
            // 打开设备连接（需要权限）
            val connection = try {
                usbManager.openDevice(device)
            } catch (e: SecurityException) {
                Log.e(TAG, "打开设备时权限错误: $deviceId", e)
                return false
            } ?: run {
                Log.e(TAG, "无法打开设备: $deviceId")
                return false
            }
            
            // 声明接口
            if (!connection.claimInterface(dfuInterface, true)) {
                Log.e(TAG, "无法声明DFU接口")
                connection.close()
                return false
            }
            
            // 检查DFU接口的端点（用于调试）
            Log.d(TAG, "DFU接口端点数量: ${dfuInterface.endpointCount}")
            for (i in 0 until dfuInterface.endpointCount) {
                val endpoint = dfuInterface.getEndpoint(i)
                Log.d(TAG, "端点$i: 地址=0x${endpoint.address.toString(16)}, 类型=${endpoint.type}, 方向=${endpoint.direction}")
            }
            
            // DFU协议使用控制传输，不需要端点
            currentConnection = connection
            currentInterface = dfuInterface
            currentDevice = device
            
            Log.d(TAG, "DFU设备连接成功: ${device.productName}, 接口ID=${dfuInterface.id}")
            return true
            
        } catch (e: Exception) {
            Log.e(TAG, "连接DFU设备失败", e)
            return false
        }
    }
    
    /**
     * 断开连接
     */
    fun disconnect() {
        try {
            currentInterface?.let { usbInterface ->
                currentConnection?.releaseInterface(usbInterface)
            }
            currentConnection?.close()
            currentConnection = null
            currentInterface = null
            currentDevice = null
            
            // 清理芯片相关信息（关键修复：避免使用上次刷写的芯片信息）
            flashLayout = null
            optionBytes = null
            detectedChipSeries = ChipSeries.UNKNOWN
            hexFileData = null
            transferSize = 256 // 重置为默认值
            transferSizeFallback = false
            
            Log.d(TAG, "DFU设备已断开，已清理所有状态")
        } catch (e: Exception) {
            Log.e(TAG, "断开连接失败", e)
        }
    }
    
    /**
     * 获取DFU状态
     */
    fun getStatus(): Map<String, Any>? {
        val connection = currentConnection ?: return null
        
        try {
            val buffer = ByteArray(6)
            val result = connection.controlTransfer(
                USB_TYPE_CLASS or USB_RECIP_INTERFACE or USB_DIR_IN,
                DFU_GETSTATUS,
                0,
                currentInterface?.id ?: 0,
                buffer,
                6,
                1000
            )
            
            if (result == 6) {
                val status = buffer[0].toInt() and 0xFF
                val pollTimeout = ((buffer[1].toInt() and 0xFF) or 
                                  ((buffer[2].toInt() and 0xFF) shl 8) or
                                  ((buffer[3].toInt() and 0xFF) shl 16))
                val state = buffer[4].toInt() and 0xFF
                val stringIndex = buffer[5].toInt() and 0xFF
                
                return mapOf(
                    "status" to status,
                    "pollTimeout" to pollTimeout,
                    "state" to stateToString(state),
                    "stateCode" to state, // 添加状态码以便区分
                    "stringIndex" to stringIndex
                )
            }
        } catch (e: Exception) {
            Log.e(TAG, "获取DFU状态失败", e)
        }
        
        return null
    }
    
    /**
     * 清除错误状态（参考INAV实现：循环调用直到设备进入dfuIDLE状态）
     */
    suspend fun clearStatus(callback: (() -> Unit)? = null): Boolean = withContext(Dispatchers.IO) {
        val connection = currentConnection ?: return@withContext false
        val interfaceId = currentInterface?.id ?: 0
        
        try {
            suspend fun checkStatus() {
                val status = getStatus()
                if (status != null) {
                    val stateCode = status["stateCode"] as? Int
                    if (stateCode == DFU_STATE_DFU_IDLE) {
                        // 已进入IDLE状态，调用回调
                        callback?.invoke()
                        return
                    } else {
                        // 获取pollTimeout并延迟
                        val pollTimeout = status["pollTimeout"] as? Int ?: 0
                        delay(maxOf(pollTimeout, 50).toLong())
                        
                        // 发送CLRSTATUS命令
                        val result = connection.controlTransfer(
                            USB_TYPE_CLASS or USB_RECIP_INTERFACE or USB_DIR_OUT,
                            DFU_CLRSTATUS,
                            0,
                            interfaceId,
                            ByteArray(0),
                            0,
                            1000
                        )
                        
                        if (result >= 0) {
                            // 再次检查状态
                            checkStatus()
                        } else {
                            Log.e(TAG, "clearStatus命令发送失败: $result")
                        }
                    }
                } else {
                    Log.e(TAG, "获取状态失败")
                }
            }
            
            // 开始检查状态
            checkStatus()
            return@withContext true
        } catch (e: Exception) {
            Log.e(TAG, "清除状态失败", e)
            return@withContext false
        }
    }
    
    /**
     * 清除错误状态（同步版本，用于向后兼容）
     */
    /**
     * 清除DFU状态，循环调用直到设备进入dfuIDLE状态（参考INAV的clearStatus实现）
     * INAV注释：General rule to remember is that DFU doesn't like running specific operations 
     * while the device isn't in idle state. Clearing the state so device is in dfuIDLE is highly recommended.
     */
    fun clearStatusSync(): Boolean {
        val connection = currentConnection ?: return false
        val interfaceId = currentInterface?.id ?: 0
        
        try {
            var retries = 20 // 最多重试20次，避免无限循环
            while (retries > 0) {
                // 先检查当前状态
                val status = getStatus()
                if (status != null) {
                    val stateCode = status["stateCode"] as? Int
                    if (stateCode == DFU_STATE_DFU_IDLE) {
                        // 设备已经在IDLE状态，无需清除
                        return true
                    }
                    
                    // 如果不在IDLE状态，发送CLRSTATUS命令
                    val result = connection.controlTransfer(
                        USB_TYPE_CLASS or USB_RECIP_INTERFACE or USB_DIR_OUT,
                        DFU_CLRSTATUS,
                        0,
                        interfaceId,
                        ByteArray(0),
                        0,
                        1000
                    )
                    
                    if (result < 0) {
                        Log.e(TAG, "清除状态命令失败: result=$result")
                        return false
                    }
                    
                    // 获取delay时间（从status的pollTimeout字段）
                    val delay = status["pollTimeout"] as? Int ?: 100
                    
                    // 等待delay时间后再次检查状态
                    Thread.sleep(delay.toLong())
                    
                    retries--
                } else {
                    // 无法获取状态，尝试发送CLRSTATUS命令
                    val result = connection.controlTransfer(
                        USB_TYPE_CLASS or USB_RECIP_INTERFACE or USB_DIR_OUT,
                        DFU_CLRSTATUS,
                        0,
                        interfaceId,
                        ByteArray(0),
                        0,
                        1000
                    )
                    
                    if (result < 0) {
                        Log.e(TAG, "清除状态命令失败: result=$result")
                        return false
                    }
                    
                    Thread.sleep(100)
                    retries--
                }
            }
            
            // 检查最终状态
            val finalStatus = getStatus()
            if (finalStatus != null) {
                val stateCode = finalStatus["stateCode"] as? Int
                if (stateCode == DFU_STATE_DFU_IDLE) {
                    return true
                } else {
                    Log.w(TAG, "清除状态后设备未进入IDLE状态: stateCode=$stateCode")
                }
            }
            
            return false
        } catch (e: Exception) {
            Log.e(TAG, "清除状态失败", e)
            return false
        }
    }
    
    /**
     * 解析HEX文件为数据块数组（参考INAV的hex_parser.js实现）
     */
    private fun parseHexFile(hexFilePath: String): HexFileData? {
        try {
            val file = File(hexFilePath)
            if (!file.exists()) {
                Log.e(TAG, "HEX文件不存在: $hexFilePath")
                return null
            }
            
            val dataBlocks = mutableListOf<MutableList<Byte>>()
            val blockAddresses = mutableListOf<Long>()
            var bytesTotal = 0L
            var startLinearAddress = 0L
            var extendedLinearAddress = 0L
            var nextAddress = 0L
            var hexFileValid = true
            var endOfFile = false
            
            file.bufferedReader().use { reader ->
                reader.lineSequence().forEach { line ->
                    val trimmed = line.trim()
                    if (!trimmed.startsWith(":")) {
                        return@forEach
                    }
                    
                    if (trimmed.length < 11) {
                        return@forEach
                    }
                    
                    // 解析HEX记录
                    val byteCount = trimmed.substring(1, 3).toIntOrNull(16) ?: return@forEach
                    val address = trimmed.substring(3, 7).toLongOrNull(16) ?: return@forEach
                    val recordType = trimmed.substring(7, 9).toIntOrNull(16) ?: return@forEach
                    val contentStart = 9
                    val contentEnd = contentStart + byteCount * 2
                    if (trimmed.length < contentEnd + 2) {
                        return@forEach
                    }
                    val content = trimmed.substring(contentStart, contentEnd)
                    val checksum = trimmed.substring(contentEnd, contentEnd + 2).toIntOrNull(16) ?: return@forEach
                    
                    when (recordType) {
                        0x00 -> { // Data Record
                            val fullAddress = extendedLinearAddress + address
                            
                            // 如果地址不连续，创建新的数据块
                            if (fullAddress != nextAddress || nextAddress == 0L || dataBlocks.isEmpty()) {
                                dataBlocks.add(mutableListOf())
                                blockAddresses.add(fullAddress)
                            }
                            
                            // 存储下一个地址
                            nextAddress = fullAddress + byteCount
                            
                            // 处理数据
                            val currentBlockIndex = dataBlocks.size - 1
                            var crc = byteCount + ((address shr 8) and 0xFF).toInt() + (address and 0xFF).toInt() + recordType
                            
                            for (i in 0 until byteCount * 2 step 2) {
                                val byteValue = content.substring(i, i + 2).toIntOrNull(16) ?: 0
                                dataBlocks[currentBlockIndex].add(byteValue.toByte())
                                crc += byteValue
                                bytesTotal++
                            }
                            
                            // 计算CRC（2的补码）
                            crc = ((crc.inv()) + 1) and 0xFF
                            
                            // 验证CRC
                            if (crc != checksum) {
                                hexFileValid = false
                                Log.e(TAG, "HEX文件CRC校验失败: 行=${trimmed.take(20)}..., 期望CRC=0x${checksum.toString(16)}, 计算CRC=0x${crc.toString(16)}")
                            }
                        }
                        0x01 -> { // End of File Record
                            endOfFile = true
                        }
                        0x04 -> { // Extended Linear Address Record
                            if (content.length >= 4) {
                                val highByte = content.substring(0, 2).toIntOrNull(16) ?: 0
                                val lowByte = content.substring(2, 4).toIntOrNull(16) ?: 0
                                extendedLinearAddress = ((highByte shl 24) or (lowByte shl 16)).toLong()
                            }
                        }
                        0x05 -> { // Start Linear Address Record
                            if (content.length >= 8) {
                                startLinearAddress = content.toLongOrNull(16) ?: 0L
                            }
                        }
                    }
                }
            }
            
            if (!hexFileValid || !endOfFile || dataBlocks.isEmpty()) {
                Log.e(TAG, "HEX文件解析失败或无效: hexFileValid=$hexFileValid, endOfFile=$endOfFile, blocks=${dataBlocks.size}")
                return null
            }
            
            // 转换为HexDataBlock列表
            val hexBlocks = dataBlocks.mapIndexed { index, data ->
                HexDataBlock(
                    address = blockAddresses[index],
                    bytes = data.size,
                    data = data.toByteArray()
                )
            }
            
            Log.d(TAG, "HEX文件解析成功: ${hexBlocks.size}个数据块, 总字节数=$bytesTotal")
            return HexFileData(
                data = hexBlocks,
                bytesTotal = bytesTotal,
                startLinearAddress = startLinearAddress
            )
        } catch (e: Exception) {
            Log.e(TAG, "解析HEX文件失败", e)
            return null
        }
    }
    
    /**
     * 解析HEX文件获取地址范围（简化版，只获取最小和最大地址，用于向后兼容）
     */
    private fun parseHexAddressRange(hexFilePath: String): Pair<Long, Long>? {
        try {
            val file = File(hexFilePath)
            if (!file.exists()) {
                Log.e(TAG, "HEX文件不存在: $hexFilePath")
                return null
            }
            
            var minAddress = Long.MAX_VALUE
            var maxAddress = Long.MIN_VALUE
            var extendedAddress = 0L
            
            file.bufferedReader().use { reader ->
                reader.lineSequence().forEach { line ->
                    val trimmed = line.trim()
                    if (trimmed.startsWith(":")) {
                        val recordType = if (trimmed.length >= 8) {
                            trimmed.substring(7, 9).toIntOrNull(16)
                        } else null
                        
                        when (recordType) {
                            0x04 -> { // Extended Linear Address Record
                                if (trimmed.length >= 15) {
                                    extendedAddress = trimmed.substring(9, 13).toLongOrNull(16) ?: 0L
                                    extendedAddress = extendedAddress shl 16
                                }
                            }
                            0x00 -> { // Data Record
                                if (trimmed.length >= 15) {
                                    val address = trimmed.substring(3, 7).toLongOrNull(16) ?: 0L
                                    val dataLength = trimmed.substring(1, 3).toIntOrNull(16) ?: 0
                                    val fullAddress = extendedAddress or address
                                    
                                    if (fullAddress < minAddress) minAddress = fullAddress
                                    if (fullAddress + dataLength > maxAddress) {
                                        maxAddress = fullAddress + dataLength
                                    }
                                }
                            }
                        }
                    }
                }
            }
            
            if (minAddress != Long.MAX_VALUE && maxAddress != Long.MIN_VALUE) {
                Log.d(TAG, "HEX文件地址范围: 0x${minAddress.toString(16)} - 0x${maxAddress.toString(16)}")
                return Pair(minAddress, maxAddress)
            }
        } catch (e: Exception) {
            Log.e(TAG, "解析HEX文件地址范围失败", e)
        }
        
        return null
    }
    
    /**
     * 计算需要擦除的页面列表（参考INAV实现：基于hex.data数组精确计算）
     */
    private fun calculateErasePages(layout: FlashLayout, hexData: HexFileData): List<Pair<Int, Int>> {
        val erasePages = mutableListOf<Pair<Int, Int>>()
        // 参考INAV实现（行768-783）：按页面级别检查，不区分芯片类型
        // INAV对所有芯片都使用页面级别的擦除检查
        for (sectorIndex in layout.sectors.indices) {
            val sector = layout.sectors[sectorIndex]
            for (pageIndex in 0 until sector.numPages) {
                val pageStart = sector.startAddress + pageIndex * sector.pageSize
                val pageEnd = pageStart + sector.pageSize - 1
                
                // 遍历hex.data数组，检查每个数据块是否与页面重叠（参考INAV行770-774）
                for (dataBlock in hexData.data) {
                    val blockStart = dataBlock.address
                    val blockEnd = dataBlock.address + dataBlock.bytes - 1
                    
                    // 检查是否重叠：块起始在页面内、块结束在页面内、或块跨越页面
                    val startsInPage = blockStart >= pageStart && blockStart <= pageEnd
                    val endsInPage = blockEnd >= pageStart && blockEnd <= pageEnd
                    val spansPage = blockStart < pageStart && blockEnd > pageEnd
                    
                    if (startsInPage || endsInPage || spansPage) {
                        // 检查是否已添加（避免重复，参考INAV行776-780）
                        val pagePair = Pair(sectorIndex, pageIndex)
                        if (!erasePages.contains(pagePair)) {
                            erasePages.add(pagePair)
                        }
                        break // 找到重叠就可以跳过检查其他数据块
                    }
                }
            }
        }
        
        return erasePages
    }
    
    /**
     * 检测芯片系列（根据Flash布局特征）
     */
    private fun detectChipSeries(layout: FlashLayout): ChipSeries {
        // 根据扇区大小和数量特征判断芯片系列
        // F4系列典型布局：16KB, 16KB, 16KB, 16KB, 64KB, 128KB, 128KB...
        // H7系列典型布局：统一的128KB页
        // F7系列：类似F4，但可能有不同的扇区大小
        // G4系列：通常是统一的2KB或4KB页
        
        if (layout.sectors.isEmpty()) {
            return ChipSeries.UNKNOWN
        }
        
        // 检查是否是统一的页大小（H7、G4等）
        val firstPageSize = layout.sectors[0].pageSize
        val allSameSize = layout.sectors.all { it.pageSize == firstPageSize }
        
        if (allSameSize) {
            when {
                firstPageSize >= 131072 -> { // 128KB或更大，通常是H7系列
                    Log.d(TAG, "检测到芯片系列: STM32H7 (统一${firstPageSize / 1024}KB页)")
                    return ChipSeries.STM32H7
                }
                firstPageSize <= 4096 -> { // 4KB或更小，可能是G4或L4系列
                    Log.d(TAG, "检测到芯片系列: STM32G4/L4 (统一${firstPageSize}字节页)")
                    return ChipSeries.STM32G4 // 暂时归类为G4
                }
                else -> {
                    Log.d(TAG, "检测到芯片系列: 未知统一页大小芯片 (${firstPageSize}字节)")
                }
            }
        }
        
        // 检查F4系列特征（前几个扇区是16KB，中间有一个64KB）
        val sectorSizes = layout.sectors.map { it.pageSize }
        val has16KB = sectorSizes.contains(16384)
        val has64KB = sectorSizes.contains(65536)
        val has128KB = sectorSizes.contains(131072)
        
        when {
            has16KB && has64KB && has128KB -> {
                Log.d(TAG, "检测到芯片系列: STM32F4 (16KB+64KB+128KB扇区布局)")
                return ChipSeries.STM32F4
            }
            has128KB && !has16KB && !has64KB -> {
                // 只有128KB扇区，可能是F7系列
                Log.d(TAG, "检测到芯片系列: STM32F7 (128KB扇区布局)")
                return ChipSeries.STM32F7
            }
            else -> {
                Log.d(TAG, "检测到芯片系列: 未知 (扇区布局: ${sectorSizes.distinct().joinToString(", ") { "${it / 1024}KB" }})")
            }
        }
        
        return ChipSeries.UNKNOWN
    }
    
    /**
     * 判断是否使用扇区擦除（0x42）而不是页擦除（0x41）
     * F4和F7系列通常需要扇区擦除
     */
    private fun shouldUseSectorErase(chipSeries: ChipSeries): Boolean {
        return when (chipSeries) {
            ChipSeries.STM32F4, ChipSeries.STM32F7 -> true
            ChipSeries.STM32H7, ChipSeries.STM32G4, ChipSeries.STM32L4 -> false
            else -> false // 默认使用页擦除
        }
    }
    
    /**
     * 计算需要擦除的所有页面列表（用于清空所有资料）
     * 对于F4/F7系列，按扇区擦除；对于H7/G4系列，按页面擦除
     */
    private fun calculateAllErasePages(layout: FlashLayout): List<Pair<Int, Int>> {
        val erasePages = mutableListOf<Pair<Int, Int>>()
        
        // 参考INAV实现：全盘擦除时统一擦除所有页面，不区分芯片类型
        // INAV代码（行762-765）：擦除所有扇区的所有页面
        Log.d(TAG, "全盘擦除：擦除所有页面（参考INAV实现）")
        for (sectorIndex in layout.sectors.indices) {
            val sector = layout.sectors[sectorIndex]
            for (pageIndex in 0 until sector.numPages) {
                erasePages.add(Pair(sectorIndex, pageIndex))
            }
        }
        
        return erasePages
    }
    
    /**
     * 计算需要擦除的页面列表（简化版本：基于地址范围，用于向后兼容）
     */
    private fun calculateErasePagesByRange(layout: FlashLayout, minAddress: Long, maxAddress: Long): List<Pair<Int, Int>> {
        val erasePages = mutableListOf<Pair<Int, Int>>()
        
        for (sectorIndex in layout.sectors.indices) {
            val sector = layout.sectors[sectorIndex]
            for (pageIndex in 0 until sector.numPages) {
                val pageStart = sector.startAddress + pageIndex * sector.pageSize
                val pageEnd = pageStart + sector.pageSize - 1
                
                // 检查页面是否与固件地址范围重叠
                val overlaps = (minAddress >= pageStart && minAddress <= pageEnd) ||
                              (maxAddress >= pageStart && maxAddress <= pageEnd) ||
                              (minAddress < pageStart && maxAddress > pageEnd)
                
                if (overlaps) {
                    // 检查是否已添加（避免重复）
                    if (!erasePages.contains(Pair(sectorIndex, pageIndex))) {
                        erasePages.add(Pair(sectorIndex, pageIndex))
                    }
                }
            }
        }
        
        return erasePages
    }
    
    /**
     * 逐个页面显式擦除（参考INAV实现）
     */
    private suspend fun erasePages(
        erasePages: List<Pair<Int, Int>>,
        layout: FlashLayout,
        onProgress: suspend (Double) -> Unit,
        onStatus: suspend (Map<String, Any>) -> Unit
    ): Boolean = withContext(Dispatchers.IO) {
        val connection = currentConnection ?: return@withContext false
        val interfaceId = currentInterface?.id ?: 0
        
        try {
            var erasedBytes = 0L
            
            for ((pageIndex, pageInfo) in erasePages.withIndex()) {
                val (sectorIndex, pageInSector) = pageInfo
                val sector = layout.sectors[sectorIndex]
                val pageAddr = sector.startAddress + pageInSector * sector.pageSize
                
                // 构建擦除命令
                // 参考INAV实现（行815-816）：统一使用页面地址，不区分芯片类型
                // page_addr = page * page_size + start_address
                val eraseAddr = pageAddr
                
                val cmd = byteArrayOf(
                    0x41.toByte(), // 统一使用0x41命令
                    (eraseAddr and 0xFF).toInt().toByte(),
                    ((eraseAddr shr 8) and 0xFF).toInt().toByte(),
                    ((eraseAddr shr 16) and 0xFF).toInt().toByte(),
                    ((eraseAddr shr 24) and 0xFF).toInt().toByte()
                )
                
                // 参考INAV实现（行818）：统一使用页面大小计算已擦除字节数
                Log.d(TAG, "擦除页面: sector=$sectorIndex, page=$pageInSector @ 0x${eraseAddr.toString(16)}")
                
                // 更新已擦除的字节数（参考INAV：使用页面大小）
                val bytesToErase = sector.pageSize
                erasedBytes += bytesToErase
                
                // 更新擦除进度
                val eraseProgress = ((pageIndex + 1) * 100.0) / erasePages.size
                // 先发送状态，确保界面显示"擦除中"
                onStatus(mapOf(
                    "state" to "erasing",
                    "status" to 0,
                    "stateCode" to DFU_STATE_DFU_DOWNLOAD_BUSY,
                    "progress" to eraseProgress
                ))
                // 然后更新进度（状态已设置，界面会显示擦除进度）
                onProgress(eraseProgress)
                
                // 发送擦除命令（DNLOAD，块号=0）
                val result = connection.controlTransfer(
                    USB_TYPE_CLASS or USB_RECIP_INTERFACE or USB_DIR_OUT,
                    DFU_DNLOAD,
                    0,
                    interfaceId,
                    cmd,
                    cmd.size,
                    10000
                )
                
                if (result != cmd.size) {
                    Log.e(TAG, "发送擦除命令失败: pageAddr=0x${pageAddr.toString(16)}, result=$result")
                    onStatus(mapOf(
                        "state" to "error",
                        "status" to -1,
                        "errorMessage" to "发送擦除命令失败 (页面地址: 0x${pageAddr.toString(16)})"
                    ))
                    return@withContext false
                }
                
                // 获取状态，检查是否进入BUSY状态（允许重试）
                var status: Map<String, Any>? = null
                var statusRetries = 3
                while (status == null && statusRetries > 0) {
                    delay(50)
                    status = getStatus()
                    if (status == null) {
                        statusRetries--
                        if (statusRetries > 0) {
                            Log.w(TAG, "获取擦除状态失败，重试中... (剩余: $statusRetries)")
                        }
                    }
                }
                
                if (status == null || status["stateCode"] as? Int != DFU_STATE_DFU_DOWNLOAD_BUSY) {
                    Log.e(TAG, "擦除命令未进入BUSY状态: ${status?.get("state")}, 连接状态: ${currentConnection != null}")
                    // 检查USB连接
                    if (currentConnection == null) {
                        onStatus(mapOf(
                            "state" to "error",
                            "status" to -1,
                            "errorMessage" to "USB连接已断开，请检查设备连接后重试"
                        ))
                    } else {
                        onStatus(mapOf(
                            "state" to "error",
                            "status" to -1,
                            "errorMessage" to "擦除命令未进入BUSY状态 (${status?.get("state") ?: "无法获取状态"})"
                        ))
                    }
                    return@withContext false
                }
                
                // 等待擦除完成（参考INAV实现）
                var pollTimeout = status["pollTimeout"] as? Int ?: 0
                delay(maxOf(pollTimeout, 50).toLong())
                
                // 再次获取状态（允许重试）
                status = null
                statusRetries = 5
                while (status == null && statusRetries > 0) {
                    delay(100)
                    status = getStatus()
                    if (status == null) {
                        statusRetries--
                        if (statusRetries > 0) {
                            Log.w(TAG, "获取擦除完成状态失败，重试中... (剩余: $statusRetries)")
                        }
                    }
                }
                
                if (status == null) {
                    Log.e(TAG, "获取擦除状态失败（多次重试后）")
                    // 检查USB连接
                    if (currentConnection == null) {
                        onStatus(mapOf(
                            "state" to "error",
                            "status" to -1,
                            "errorMessage" to "USB连接已断开，请检查设备连接后重试"
                        ))
                    } else {
                        onStatus(mapOf(
                            "state" to "error",
                            "status" to -1,
                            "errorMessage" to "获取擦除状态失败（可能是USB通信问题），请重试"
                        ))
                    }
                    return@withContext false
                }
                
                var stateCode = status["stateCode"] as? Int
                var retries = 10
                
                // 如果仍然在BUSY状态，等待（参考INAV的H743处理）
                while (stateCode == DFU_STATE_DFU_DOWNLOAD_BUSY && retries > 0) {
                    delay(maxOf(pollTimeout, 50).toLong())
                    status = getStatus()
                    stateCode = status?.get("stateCode") as? Int
                    retries--
                }
                
                // 如果仍然在BUSY状态，尝试clearStatus（H743 Rev.V处理）
                if (stateCode == DFU_STATE_DFU_DOWNLOAD_BUSY) {
                    Log.d(TAG, "擦除页面: BUSY状态超时，尝试clearStatus (H743处理)")
                    clearStatusSync()
                    delay(300)
                    
                    val afterClearStatus = getStatus()
                    if (afterClearStatus != null) {
                        val afterClearStateCode = afterClearStatus["stateCode"] as? Int
                        if (afterClearStateCode == DFU_STATE_DFU_ERROR) {
                            // 再次clearStatus（INAV的H743处理方式）
                            Log.d(TAG, "clearStatus后进入ERROR，再次clearStatus")
                            clearStatusSync()
                            delay(300)
                            val secondClearStatus = getStatus()
                            if (secondClearStatus != null) {
                                val secondClearStateCode = secondClearStatus["stateCode"] as? Int
                                if (secondClearStateCode != DFU_STATE_DFU_IDLE &&
                                    secondClearStateCode != DFU_STATE_DFU_DOWNLOAD_IDLE) {
                                    Log.e(TAG, "第二次clearStatus后状态异常: $secondClearStateCode")
                                    return@withContext false
                                }
                            }
                        } else if (afterClearStateCode != DFU_STATE_DFU_IDLE &&
                                   afterClearStateCode != DFU_STATE_DFU_DOWNLOAD_IDLE) {
                            Log.e(TAG, "clearStatus后状态异常: $afterClearStateCode")
                            return@withContext false
                        }
                    }
                } else if (stateCode != DFU_STATE_DFU_DOWNLOAD_IDLE &&
                          stateCode != DFU_STATE_DFU_IDLE) {
                    Log.e(TAG, "擦除页面失败: stateCode=$stateCode")
                    // 检查USB连接
                    if (currentConnection == null) {
                        onStatus(mapOf(
                            "state" to "error",
                            "status" to -1,
                            "errorMessage" to "USB连接已断开，请检查设备连接后重试"
                        ))
                    } else {
                        onStatus(mapOf(
                            "state" to "error",
                            "status" to -1,
                            "errorMessage" to "擦除页面失败 (状态码: $stateCode)"
                        ))
                    }
                    return@withContext false
                }
                
                // 全盘擦除时，在页面之间添加小延迟，提高稳定性
                if (erasePages.size > 50 && pageIndex < erasePages.size - 1) {
                    delay(10) // 每10个页面后稍作休息
                }
            }
            
            Log.d(TAG, "擦除完成: 共擦除${erasePages.size}个页面，${erasedBytes / 1024}KB")
            return@withContext true
        } catch (e: Exception) {
            Log.e(TAG, "擦除页面失败", e)
            onStatus(mapOf(
                "state" to "error",
                "status" to -1,
                "errorMessage" to "擦除页面异常: ${e.message}"
            ))
            return@withContext false
        }
    }
    
    /**
     * 上传固件
     */
    suspend fun uploadFirmware(
        firmwarePath: String,
        eraseAll: Boolean = false,
        onProgress: suspend (Double) -> Unit,
        onStatus: suspend (Map<String, Any>) -> Unit
    ): Boolean = withContext(Dispatchers.IO) {
        val connection = currentConnection ?: run {
            Log.e(TAG, "设备未连接")
            onStatus(mapOf(
                "state" to "error",
                "status" to -1,
                "errorMessage" to "设备未连接"
            ))
            return@withContext false
        }
        val interfaceId = currentInterface?.id ?: run {
            Log.e(TAG, "DFU接口无效")
            onStatus(mapOf(
                "state" to "error",
                "status" to -1,
                "errorMessage" to "DFU接口无效"
            ))
            return@withContext false
        }
        
        var fileInputStream: FileInputStream? = null
        
        try {
            val firmwareFile = File(firmwarePath)
            if (!firmwareFile.exists()) {
                Log.e(TAG, "固件文件不存在: $firmwarePath")
                onStatus(mapOf(
                    "state" to "error",
                    "status" to -1,
                    "errorMessage" to "固件文件不存在: $firmwarePath"
                ))
                return@withContext false
            }
            
            val fileSize = firmwareFile.length()
            fileInputStream = FileInputStream(firmwareFile)
            
            Log.d(TAG, "开始上传固件: $firmwarePath (大小: $fileSize 字节)")
            
            // 在开始刷写前，强制清理之前的状态，重新获取芯片信息
            // 这样可以避免使用上次刷写的芯片信息（关键修复）
            flashLayout = null
            optionBytes = null
            detectedChipSeries = ChipSeries.UNKNOWN
            
            // 1. 获取flash布局信息（参考INAV实现，强制重新获取）
            Log.d(TAG, "获取flash布局信息...")
            var layout = getChipInfo()
            if (layout == null) {
                Log.w(TAG, "无法获取flash布局信息，将使用自动擦除方式")
            }
            
            // 2. 获取DFU功能描述符（获取transferSize）
            getFunctionalDescriptor()
            Log.d(TAG, "使用transferSize: $transferSize 字节")
            
            // 3. 清除状态
            if (!clearStatusSync()) {
                Log.e(TAG, "清除状态失败")
                onStatus(mapOf(
                    "state" to "error",
                    "status" to -1,
                    "errorMessage" to "清除状态失败"
                ))
                return@withContext false
            }
            
            // 4. 等待设备进入IDLE状态
            var status = getStatus()
            var retryCount = 0
            while (status == null && retryCount < 10) {
                delay(100)
                status = getStatus()
                retryCount++
            }
            
            if (status == null) {
                Log.e(TAG, "无法获取设备状态")
                onStatus(mapOf(
                    "state" to "error",
                    "status" to -1,
                    "errorMessage" to "无法获取设备状态，请检查设备连接"
                ))
                return@withContext false
            }
            
            // 检查设备是否在IDLE状态
            val stateStr = status["state"] as? String
            val stateCode = status["stateCode"] as? Int
            Log.d(TAG, "设备状态字符串: $stateStr, 状态码: $stateCode")
            
            // 如果设备在APP_IDLE状态（状态码0），说明设备还没有进入DFU模式
            // 但通常设备已经在DFU模式下，所以这里只记录警告
            if (stateCode != null && stateCode == DFU_STATE_APP_IDLE) {
                Log.w(TAG, "设备仍在APP_IDLE状态，可能需要发送DETACH命令")
            }
            
            // 5. 清除状态（确保设备处于干净状态）
            Log.d(TAG, "清除DFU状态")
            clearStatusSync()
            delay(100)
            
            // 再次检查设备状态，确保清除状态后设备处于IDLE状态
            status = getStatus()
            if (status != null) {
                var stateAfterClear = status["state"] as? String
                var stateCodeAfterClear = status["stateCode"] as? Int
                Log.d(TAG, "清除状态后设备状态: $stateAfterClear (状态码: $stateCodeAfterClear)")
                onStatus(status)
                
                // 如果设备进入错误状态，需要再次清除状态
                if (stateCodeAfterClear == DFU_STATE_DFU_ERROR) {
                    Log.w(TAG, "设备在清除状态后进入错误状态，再次清除状态")
                    clearStatusSync()
                    delay(200)
                    status = getStatus()
                    if (status != null) {
                        stateAfterClear = status["state"] as? String
                        stateCodeAfterClear = status["stateCode"] as? Int
                        Log.d(TAG, "再次清除状态后设备状态: $stateAfterClear (状态码: $stateCodeAfterClear)")
                        onStatus(status)
                    }
                }
                
                // 如果设备仍然不在IDLE状态，等待一段时间让其恢复
                if (stateCodeAfterClear != DFU_STATE_DFU_IDLE) {
                    Log.w(TAG, "设备状态不是IDLE，等待设备恢复...")
                    delay(500)
                    status = getStatus()
                    if (status != null) {
                        val finalState = status["state"] as? String
                        val finalStateCode = status["stateCode"] as? Int
                        Log.d(TAG, "等待后设备状态: $finalState (状态码: $finalStateCode)")
                        onStatus(status)
                    }
                }
            }
            
            // 6. 检查选项字节和读保护（仅内部Flash，参考INAV的case 1）
            if (layout != null && layout.type.contains("Internal Flash", ignoreCase = true)) {
                val ob = optionBytes
                if (ob != null) {
                    Log.d(TAG, "检测到内部Flash，检查选项字节和读保护...")
                    val readProtectionResult = checkReadProtection(ob, onProgress, onStatus)
                    if (!readProtectionResult) {
                        Log.e(TAG, "读保护检查失败")
                        return@withContext false
                    }
                } else {
                    Log.d(TAG, "未找到选项字节信息，跳过读保护检查")
                }
            }
            
            // 7. 解析HEX文件（如果使用HEX文件）
            val isHexFile = firmwarePath.endsWith(".hex", ignoreCase = true)
            if (isHexFile) {
                hexFileData = parseHexFile(firmwarePath)
                if (hexFileData == null) {
                    Log.e(TAG, "解析HEX文件失败")
                    onStatus(mapOf(
                        "state" to "error",
                        "status" to -1,
                        "errorMessage" to "解析HEX文件失败"
                    ))
                    return@withContext false
                }
            }
            
            // 8. 擦除flash页面（参考INAV实现：先擦除再写入）
            if (layout != null && isHexFile && hexFileData != null) {
                Log.d(TAG, "使用INAV方式：先擦除再写入")
                // 根据eraseAll参数决定擦除范围
                val erasePages = if (eraseAll) {
                    Log.d(TAG, "清空所有资料模式：将擦除整个Flash")
                    calculateAllErasePages(layout)
                } else {
                    // 使用完整的hex.data数组计算需要擦除的页面
                    calculateErasePages(layout, hexFileData!!)
                }
                    
                    if (erasePages.isNotEmpty()) {
                        Log.d(TAG, "需要擦除${erasePages.size}个页面${if (eraseAll) "（全盘擦除）" else ""}")
                        val eraseSuccess = erasePages(erasePages, layout, onProgress, onStatus)
                        if (!eraseSuccess) {
                            Log.e(TAG, "擦除页面失败")
                            return@withContext false
                        }
                        
                        // 擦除完成后，等待设备完全准备好（参考INAV实现）
                        // INAV的case 4注释说"we dont need to clear the state as we are already using DFU_DNLOAD"
                        // 擦除完成后，设备应该已经在DOWNLOAD_IDLE状态，不需要清除状态
                        // 但需要等待设备完全准备好（可能需要一些时间）
                        Log.d(TAG, "擦除完成，等待设备准备就绪...")
                        var readyRetries = 10
                        var deviceReady = false
                        while (readyRetries > 0 && !deviceReady) {
                            delay(100)
                            val status = getStatus()
                            if (status != null) {
                                val stateCode = status["stateCode"] as? Int
                                if (stateCode == DFU_STATE_DFU_DOWNLOAD_IDLE || 
                                    stateCode == DFU_STATE_DFU_IDLE ||
                                    stateCode == DFU_STATE_DFU_DOWNLOAD_SYNC) {
                                    Log.d(TAG, "设备已准备就绪，状态码: $stateCode")
                                    deviceReady = true
                                } else if (stateCode == DFU_STATE_DFU_ERROR) {
                                    // 如果设备进入错误状态，尝试清除
                                    Log.w(TAG, "擦除后设备进入错误状态，尝试清除...")
                                    clearStatusSync()
                                    delay(100)
                                }
                            }
                            readyRetries--
                        }
                        if (!deviceReady) {
                            Log.w(TAG, "设备未能在预期时间内准备就绪，继续尝试写入...")
                        }
                    } else {
                        Log.w(TAG, "未找到需要擦除的页面")
                    }
            } else {
                Log.d(TAG, "使用自动擦除方式（设备会在收到第一个数据块时自动擦除）")
            }
            
            // 8. 分块上传固件（参考INAV实现：case 4）
            // 如果使用HEX文件，基于hex.data数组写入（支持地址跳跃）
            // 如果使用BIN文件，连续写入
            // 对于BIN文件，如果启用全盘擦除，需要先手动擦除所有页面
            if (!isHexFile && eraseAll && layout != null) {
                Log.d(TAG, "BIN文件模式：清空所有资料，先擦除整个Flash")
                val erasePages = calculateAllErasePages(layout)
                if (erasePages.isNotEmpty()) {
                    Log.d(TAG, "需要擦除${erasePages.size}个页面（全盘擦除）")
                    val eraseSuccess = erasePages(erasePages, layout, onProgress, onStatus)
                    if (!eraseSuccess) {
                        Log.e(TAG, "擦除页面失败")
                        return@withContext false
                    }
                }
            }
            
            if (isHexFile && hexFileData != null) {
                // 使用HEX文件数据块数组写入（参考INAV的case 4）
                return@withContext writeHexFileData(hexFileData!!, layout, onProgress, onStatus)
            } else {
                // 使用BIN文件连续写入
                return@withContext writeBinFileData(firmwarePath, layout, fileSize, onProgress, onStatus)
            }
        } catch (e: Exception) {
            Log.e(TAG, "上传固件失败", e)
            try {
                onStatus(mapOf(
                    "state" to "error",
                    "status" to -1,
                    "errorMessage" to "上传失败: ${e.message ?: e.javaClass.simpleName}"
                ))
            } catch (e2: Exception) {
                Log.e(TAG, "发送错误状态失败", e2)
            }
            return@withContext false
        } finally {
            fileInputStream?.close()
        }
    }
    
    /**
     * 写入HEX文件数据（参考INAV的case 4实现：支持地址跳跃）
     */
    private suspend fun writeHexFileData(
        hexData: HexFileData,
        layout: FlashLayout?,
        onProgress: suspend (Double) -> Unit,
        onStatus: suspend (Map<String, Any>) -> Unit
    ): Boolean = withContext(Dispatchers.IO) {
        val connection = currentConnection ?: return@withContext false
        val interfaceId = currentInterface?.id ?: 0
        
        try {
            Log.d(TAG, "开始写入HEX文件数据: ${hexData.data.size}个数据块")
            
            // 在开始写入前，检查设备状态（参考INAV实现：case 4不需要clearStatus）
            // INAV的case 4注释说"we dont need to clear the state as we are already using DFU_DNLOAD"
            // 擦除完成后，设备应该已经在DOWNLOAD_IDLE状态，不需要清除状态
            var status = getStatus()
            if (status != null) {
                val stateCode = status["stateCode"] as? Int
                if (stateCode == DFU_STATE_DFU_ERROR) {
                    // 只有在错误状态时才清除
                    Log.w(TAG, "写入前设备处于错误状态，清除状态...")
                    clearStatusSync()
                    delay(100)
                    status = getStatus()
                } else if (stateCode != DFU_STATE_DFU_IDLE && 
                          stateCode != DFU_STATE_DFU_DOWNLOAD_IDLE &&
                          stateCode != DFU_STATE_DFU_DOWNLOAD_SYNC) {
                    // 如果状态不是预期的，等待一下让设备稳定
                    Log.d(TAG, "写入前设备状态: stateCode=$stateCode，等待设备稳定...")
                    delay(200)
                    status = getStatus()
                }
            }
            
            onStatus(mapOf<String, Any>(
                "state" to "flashing",
                "status" to 0,
                "stateCode" to DFU_STATE_DFU_DOWNLOAD_IDLE
            ))
            
            val blocks = hexData.data.size
            var flashingBlock = 0
            var bytesFlashedTotal = 0L
            // 使用设备报告的transferSize（参考INAV实现：直接使用transferSize，不限制为64字节）
            // 虽然USB 2.0规范限制控制传输为64字节，但USB 3.0支持更大的控制传输（最多1024字节）
            // 如果设备报告更大的transferSize，说明设备支持更大的传输
            val effectiveTransferSize = transferSize
            
            suspend fun writeBlock(): Boolean {
                if (flashingBlock >= blocks) {
                    // 所有块写入完成
                    Log.d(TAG, "写入完成: 所有${blocks}个数据块已写入")
                    return true
                }
                
                val dataBlock = hexData.data[flashingBlock]
                val address = dataBlock.address
                var bytesFlashed = 0
                var wBlockNum = 2 // 每个块从2开始
                // 使用局部变量来跟踪当前块使用的传输大小（可以动态调整）
                // 初始化为effectiveTransferSize，如果失败可以减小
                var currentBlockTransferSize = effectiveTransferSize
                
                // 设置地址（切换到新块时调用loadAddress）
                // 参考INAV实现：case 4注释说明"we dont need to clear the state as we are already using DFU_DNLOAD"
                // loadAddress已经确保设备处于DOWNLOAD_IDLE状态，不需要额外的clearStatus
                // INAV的实现：loadAddress必须返回dfuDNLOAD_IDLE状态，然后直接开始写入
                suspend fun setupAddressForBlock(): Boolean {
                    if (layout == null) return true
                    if (!loadAddress(address)) {
                        Log.e(TAG, "writeHexFileData: loadAddress失败: address=0x${address.toString(16)}")
                        onStatus(mapOf(
                            "state" to "error",
                            "status" to -1,
                            "errorMessage" to "设置地址失败: 0x${address.toString(16)}"
                        ))
                        return false
                    }
                    // loadAddress成功后，设备应该在DOWNLOAD_IDLE状态，直接开始写入（参考INAV）
                    // 不要清除状态，否则会破坏设备状态
                    return true
                }
                
                // 初始设置地址
                if (!setupAddressForBlock()) {
                    return false
                }
                
                // 写入当前块的数据
                while (bytesFlashed < dataBlock.bytes) {
                    // 计算本次写入的字节数（参考INAV实现：使用currentBlockTransferSize）
                    // INAV的注释："we dont need to clear the state as we are already using DFU_DNLOAD"
                    // loadAddress成功后，设备应该在DOWNLOAD_IDLE状态，直接开始写入
                    val bytesToWrite = if ((bytesFlashed + currentBlockTransferSize) <= dataBlock.bytes) {
                        currentBlockTransferSize
                    } else {
                        dataBlock.bytes - bytesFlashed
                    }
                    
                    // 获取要写入的数据
                    val dataToFlash = dataBlock.data.slice(bytesFlashed until bytesFlashed + bytesToWrite).toByteArray()
                    
                    // 注意：INAV在发送数据前先更新address和bytes_flashed（行893-895），但我们在这里不更新
                    // 因为我们需要在确认状态正常后才更新（避免部分写入失败导致状态不一致）
                    
                    // 发送数据块（参考INAV实现）
                    val result = connection.controlTransfer(
                        USB_TYPE_CLASS or USB_RECIP_INTERFACE or USB_DIR_OUT,
                        DFU_DNLOAD,
                        wBlockNum++,
                        interfaceId,
                        dataToFlash,
                        dataToFlash.size,
                        10000
                    )
                    
                    val expectedSize = dataToFlash.size
                    if (result != expectedSize) {
                        // USB传输失败（参考INAV：直接失败，不尝试恢复）
                        val errorStatus = getStatus()
                        val errorStateCode = errorStatus?.get("stateCode") as? Int
                        Log.e(TAG, "写入数据块USB传输失败: bytesToWrite=$bytesToWrite, address=0x${address.toString(16)}, 期望大小=$expectedSize, 实际结果=$result, stateCode=$errorStateCode")
                        onStatus(mapOf(
                            "state" to "error",
                            "status" to -1,
                            "errorMessage" to "写入数据块USB传输失败 (状态码: ${errorStateCode ?: -1}, 地址: 0x${address.toString(16)})"
                        ))
                        return false
                    }
                    
                    // USB传输成功，获取状态（参考INAV实现）
                    var status = getStatus()
                    if (status == null) {
                        Log.e(TAG, "写入数据块后无法获取设备状态")
                        onStatus(mapOf(
                            "state" to "error",
                            "status" to -1,
                            "errorMessage" to "无法获取设备状态"
                        ))
                        return false
                    }
                    
                    // 检查状态，应该是BUSY（参考INAV：如果不是BUSY就失败）
                    var stateCode = status["stateCode"] as? Int
                    if (stateCode == DFU_STATE_DFU_DOWNLOAD_BUSY) {
                        // 等待BUSY完成（参考INAV实现）
                        var pollTimeout = status["pollTimeout"] as? Int ?: 0
                        delay(maxOf(pollTimeout, 50).toLong())
                        
                        // 再次检查状态（参考INAV实现）
                        status = getStatus()
                        if (status == null) {
                            Log.e(TAG, "等待BUSY后无法获取设备状态")
                            onStatus(mapOf(
                                "state" to "error",
                                "status" to -1,
                                "errorMessage" to "无法获取设备状态"
                            ))
                            return false
                        }
                        
                        stateCode = status["stateCode"] as? Int
                        val statusCode = status["status"] as? Int
                        
                        // 参考INAV实现：只接受DOWNLOAD_IDLE状态，不接受其他状态
                        // INAV没有针对不同芯片系列的特殊处理，统一处理
                        if (stateCode == DFU_STATE_DFU_DOWNLOAD_IDLE) {
                            // 状态正常，更新写入进度（参考INAV：只在状态正常后更新）
                            bytesFlashed += bytesToWrite
                            bytesFlashedTotal += bytesToWrite
                            
                            // 更新进度（参考INAV：写入阶段占50%）
                            val progressPercent = (bytesFlashedTotal * 100.0) / (hexData.bytesTotal * 2)
                            onProgress(progressPercent)
                            
                            // 继续写入当前块
                            continue
                        } else {
                            // 状态异常，直接失败（参考INAV：不接受其他状态）
                            Log.e(TAG, "写入数据块后状态异常: bytesToWrite=$bytesToWrite, address=0x${address.toString(16)}, stateCode=$stateCode (期望: DOWNLOAD_IDLE=5), statusCode=$statusCode")
                            onStatus(mapOf(
                                "state" to "error",
                                "status" to (statusCode ?: -1),
                                "errorMessage" to "写入数据块失败 (状态码: $stateCode, 错误码: $statusCode, 块大小: $currentBlockTransferSize, 地址: 0x${address.toString(16)})"
                            ))
                            return false
                        }
                    } else {
                        // 未进入BUSY状态，失败（参考INAV）
                        Log.e(TAG, "写入数据块后未进入BUSY状态: bytesToWrite=$bytesToWrite, address=0x${address.toString(16)}, stateCode=$stateCode (期望: BUSY=4)")
                        onStatus(mapOf(
                            "state" to "error",
                            "status" to -1,
                            "errorMessage" to "写入数据块失败 (状态码: $stateCode, 地址: 0x${address.toString(16)})"
                        ))
                        return false
                    }
                    
                }
                
                // 当前块写入完成，切换到下一个块
                flashingBlock++
                return writeBlock()
            }
            
            // 开始写入第一个块
            if (!writeBlock()) {
                return@withContext false
            }
            
            // 所有块写入完成，进入验证阶段（参考INAV的case 5）
            // 在验证开始前，确保设备处于正确状态（清除可能的错误状态）
            Log.d(TAG, "写入完成，准备进入验证阶段...")
            var finalStatus = getStatus()
            if (finalStatus != null) {
                val stateCode = finalStatus["stateCode"] as? Int
                if (stateCode == DFU_STATE_DFU_ERROR) {
                    Log.w(TAG, "写入完成后设备进入错误状态，清除状态...")
                    clearStatusSync()
                    delay(100)
                } else if (stateCode == DFU_STATE_DFU_DOWNLOAD_BUSY) {
                    // 如果设备还在BUSY状态，等待完成
                    Log.d(TAG, "写入完成后设备仍在BUSY状态，等待完成...")
                    var busyRetries = 10
                    while (busyRetries > 0) {
                        delay(100)
                        finalStatus = getStatus()
                        if (finalStatus != null) {
                            val newStateCode = finalStatus["stateCode"] as? Int
                            if (newStateCode != DFU_STATE_DFU_DOWNLOAD_BUSY) {
                                break
                            }
                        }
                        busyRetries--
                    }
                }
            }
            
            Log.d(TAG, "开始验证固件...")
            val verifySuccess = verifyFirmware(onProgress, onStatus)
            if (!verifySuccess) {
                Log.e(TAG, "验证失败")
                return@withContext false
            }
            
            // 验证成功，发送结束命令并等待MANIFEST（参考INAV的leave函数）
            // INAV使用hex.data[0].address，如果没有hex数据则使用0x08000000
            val leaveAddress = if (hexData.data.isNotEmpty()) {
                hexData.data[0].address
            } else {
                0x08000000L // 默认内部Flash起始地址
            }
            return@withContext finishUploadAndWaitManifest(leaveAddress, onProgress, onStatus)
            
        } catch (e: Exception) {
            Log.e(TAG, "写入HEX文件数据失败", e)
            onStatus(mapOf(
                "state" to "error",
                "status" to -1,
                "errorMessage" to "写入失败: ${e.message ?: e.javaClass.simpleName}"
            ))
            return@withContext false
        }
    }
    
    /**
     * 完成上传并退出DFU模式（参考INAV的leave函数）
     * INAV的leave()函数：发送DNLOAD(0,0,0,0)后立即cleanup()，不等待MANIFEST状态
     */
    private suspend fun finishUploadAndWaitManifest(
        startAddress: Long,
        onProgress: suspend (Double) -> Unit,
        onStatus: suspend (Map<String, Any>) -> Unit
    ): Boolean = withContext(Dispatchers.IO) {
        val connection = currentConnection ?: return@withContext false
        val interfaceId = currentInterface?.id ?: 0
        
        try {
            // 参考INAV的leave()函数：先clearStatus，然后loadAddress，最后发送空DNLOAD命令
            // 'downloading' 0 bytes to the program start address followed by a GETSTATUS is used to trigger DFU exit on STM32
            // 如果地址为0，使用默认的内部Flash起始地址（参考INAV）
            val address = if (startAddress == 0L) {
                0x08000000L
            } else {
                startAddress
            }
            
            clearStatusSync()
            delay(100)
            
            if (!loadAddress(address)) {
                Log.e(TAG, "finishUploadAndWaitManifest: loadAddress失败: address=0x${address.toString(16)}")
                // 如果loadAddress失败，尝试清除状态后重试一次（参考INAV的错误处理）
                Log.w(TAG, "loadAddress失败，尝试清除状态后重试...")
                clearStatusSync()
                delay(100)
                if (!loadAddress(address)) {
                    Log.e(TAG, "finishUploadAndWaitManifest: loadAddress重试失败: address=0x${address.toString(16)}")
                    // 即使loadAddress失败，也尝试发送空DNLOAD命令（某些设备可能不需要loadAddress）
                    Log.w(TAG, "loadAddress失败，但继续尝试发送结束命令...")
                } else {
                    Log.d(TAG, "loadAddress重试成功")
                }
            }
            
            // 发送空DNLOAD命令（block=0）触发DFU退出（参考INAV的leave函数）
            Log.d(TAG, "发送结束命令（空DNLOAD，block=0，触发DFU退出）")
            val endResult = connection.controlTransfer(
                USB_TYPE_CLASS or USB_RECIP_INTERFACE or USB_DIR_OUT,
                DFU_DNLOAD,
                0, // block number = 0 表示结束，触发DFU退出
                interfaceId,
                ByteArray(0), // 空数据，0字节
                0,
                5000
            )
            
            if (endResult < 0) {
                Log.e(TAG, "发送结束命令失败: $endResult")
                onStatus(mapOf(
                    "state" to "error",
                    "status" to -1,
                    "errorMessage" to "发送结束命令失败 (错误码: $endResult)"
                ))
                return@withContext false
            }
            
            // 参考INAV的leave()函数：发送DNLOAD后立即获取一次状态，然后cleanup（不等待MANIFEST）
            // 获取一次状态以确保命令已发送
            val status = getStatus()
            if (status != null) {
                Log.d(TAG, "结束命令已发送，设备状态: ${status["state"]} (状态码: ${status["stateCode"]})")
                // 通知状态更新（可能是MANIFEST相关状态）
                onStatus(status)
            }
            
            Log.d(TAG, "固件上传完成（与INAV一致：不等待MANIFEST，直接完成）")
            return@withContext true
            
        } catch (e: Exception) {
            Log.e(TAG, "完成上传失败", e)
            onStatus(mapOf(
                "state" to "error",
                "status" to -1,
                "errorMessage" to "完成上传失败: ${e.message ?: e.javaClass.simpleName}"
            ))
            return@withContext false
        }
    }
    
    /**
     * 写入BIN文件数据（连续写入，用于向后兼容）
     */
    private suspend fun writeBinFileData(
        firmwarePath: String,
        layout: FlashLayout?,
        fileSize: Long,
        onProgress: suspend (Double) -> Unit,
        onStatus: suspend (Map<String, Any>) -> Unit
    ): Boolean = withContext(Dispatchers.IO) {
        val connection = currentConnection ?: return@withContext false
        val interfaceId = currentInterface?.id ?: 0
        
        try {
            val firmwareFile = File(firmwarePath)
            val actualFileSize = firmwareFile.length()
            
            Log.d(TAG, "开始写入BIN文件数据: 文件大小=${actualFileSize}字节")
            onStatus(mapOf<String, Any>(
                "state" to "flashing",
                "status" to 0,
                "stateCode" to DFU_STATE_DFU_DOWNLOAD_IDLE
            ))
            
            // 优化：先将整个文件加载到内存，避免频繁文件I/O（参考INAV的实现方式）
            Log.d(TAG, "正在加载BIN文件到内存...")
            val fileData = ByteArray(actualFileSize.toInt())
            FileInputStream(firmwareFile).use { fis ->
                var totalRead = 0
                while (totalRead < actualFileSize) {
                    val bytesRead = fis.read(fileData, totalRead, (actualFileSize - totalRead).toInt())
                    if (bytesRead <= 0) break
                    totalRead += bytesRead
                }
                if (totalRead < actualFileSize) {
                    Log.e(TAG, "文件读取不完整: 期望=$actualFileSize, 实际=$totalRead")
                    onStatus(mapOf(
                        "state" to "error",
                        "status" to -1,
                        "errorMessage" to "文件读取不完整"
                    ))
                    return@withContext false
                }
            }
            Log.d(TAG, "BIN文件已加载到内存: ${fileData.size}字节")
            
            // BIN文件使用自动擦除方式（设备在收到第一个数据块时自动擦除）
            val useInavErase = false
            
            var blockNumber = 0
            var totalBytesRead = 0L
            // 使用设备报告的transferSize（参考INAV实现：直接使用transferSize，不限制为64字节）
            // 虽然USB 2.0规范限制控制传输为64字节，但USB 3.0支持更大的控制传输（最多1024字节）
            // 如果设备报告更大的transferSize，说明设备支持更大的传输
            val effectiveTransferSize = transferSize
            val startAddress = if (layout != null) layout.startAddress else 0x08000000L
            var currentAddress = startAddress
            var status: Map<String, Any>? = null
            
            // 第一个块需要调用loadAddress
            if (layout != null) {
                if (!loadAddress(currentAddress)) {
                    Log.e(TAG, "loadAddress失败: address=0x${currentAddress.toString(16)}")
                    onStatus(mapOf(
                        "state" to "error",
                        "status" to -1,
                        "errorMessage" to "设置地址失败: 0x${currentAddress.toString(16)}"
                    ))
                    return@withContext false
                }
                clearStatusSync()
                delay(100)
            }
            
            // 重置回退标志，以便在新的刷写会话中重新尝试大块传输
            transferSizeFallback = false
            
            // 从内存中读取数据块（优化：不再使用FileInputStream，直接从内存数组读取）
            while (totalBytesRead < actualFileSize) {
                // 如果已回退，使用回退后的transferSize
                val currentTransferSize = if (transferSizeFallback) 64 else effectiveTransferSize
                // 计算本次读取的字节数
                val bytesToRead = minOf(currentTransferSize, (actualFileSize - totalBytesRead).toInt())
                
                // 从内存数组切片获取数据块（优化：直接切片，无需复制）
                val dataToSend = fileData.sliceArray(totalBytesRead.toInt() until (totalBytesRead + bytesToRead).toInt())
                val isLastBlock = bytesToRead < effectiveTransferSize
                
                // 发送数据块
                // DFU协议：第一个块编号应该是2（wBlockNum），STM32 DFU从块2开始
                val wBlockNum = blockNumber + 2
                // 减少日志输出，只在每100个块输出一次
                if (blockNumber % 100 == 0) {
                    Log.d(TAG, "发送数据块: blockNumber=$blockNumber, wBlockNum=$wBlockNum, size=${dataToSend.size}, isLast=$isLastBlock")
                }
                
                // 使用设备报告的transferSize（参考INAV实现：不限制为64字节）
                // USB 2.0规范限制控制传输为64字节，但USB 3.0支持更大的控制传输（最多1024字节）
                // 如果设备报告更大的transferSize，说明设备支持更大的传输
                val transferLength = dataToSend.size
                if (transferLength > transferSize) {
                    Log.e(TAG, "数据块大小超过设备报告的transferSize: $transferLength > $transferSize")
                    onStatus(mapOf(
                        "state" to "error",
                        "status" to -1,
                        "errorMessage" to "数据块大小超过设备限制 ($transferLength > $transferSize)"
                    ))
                    return@withContext false
                }
                
                // 更新当前地址和读取位置
                currentAddress += bytesToRead
                totalBytesRead += bytesToRead
                
                // 确保dataToSend数组的大小与transferLength完全一致
                // Android的controlTransfer要求数组大小必须等于length参数
                val dataBuffer = if (dataToSend.size == transferLength) {
                    dataToSend
                } else {
                    Log.w(TAG, "数据数组大小(${dataToSend.size})与传输长度($transferLength)不一致，创建新数组")
                    ByteArray(transferLength).also {
                        System.arraycopy(dataToSend, 0, it, 0, minOf(dataToSend.size, transferLength))
                    }
                }
                
                // 构建控制传输参数
                val requestType = USB_TYPE_CLASS or USB_RECIP_INTERFACE or USB_DIR_OUT
                // 减少日志输出，只在每100个块输出一次
                if (blockNumber % 100 == 0) {
                    Log.d(TAG, "controlTransfer参数: requestType=0x${requestType.toString(16)}, request=$DFU_DNLOAD, wValue=$wBlockNum, wIndex=$interfaceId, length=$transferLength")
                }
                
                val result = try {
                    connection.controlTransfer(
                        requestType,
                        DFU_DNLOAD,
                        wBlockNum,
                        interfaceId,
                        dataBuffer,
                        transferLength,
                        10000 // 增加超时时间到10秒
                    )
                } catch (e: Exception) {
                    Log.e(TAG, "controlTransfer异常", e)
                    -1
                }
                
                if (result != transferLength) {
                    // 如果传输失败且块大小大于64字节，尝试回退到64字节
                    if (!transferSizeFallback && transferSize > 64 && transferLength >= 64) {
                        Log.w(TAG, "传输失败，尝试回退到64字节块大小: 当前大小=$transferSize, 失败块大小=$transferLength, 实际结果=$result")
                        transferSize = 64
                        transferSizeFallback = true
                        // 重新计算本次读取的字节数，使用新的transferSize
                        val newBytesToRead = minOf(64, (actualFileSize - (totalBytesRead - bytesToRead)).toInt())
                        if (newBytesToRead > 0) {
                            val newStartPos = totalBytesRead - bytesToRead
                            val newDataToSend = fileData.sliceArray(newStartPos.toInt() until (newStartPos + newBytesToRead).toInt())
                            val retryResult = connection.controlTransfer(
                                requestType,
                                DFU_DNLOAD,
                                wBlockNum,
                                interfaceId,
                                newDataToSend,
                                newBytesToRead,
                                10000
                            )
                            if (retryResult == newBytesToRead) {
                                Log.d(TAG, "回退到64字节后传输成功")
                                currentAddress = startAddress + (newStartPos + newBytesToRead)
                                totalBytesRead = newStartPos + newBytesToRead
                                blockNumber++
                                // 需要重新计算effectiveTransferSize
                                val newEffectiveTransferSize = transferSize
                                val newBytesToReadNext = minOf(newEffectiveTransferSize, (actualFileSize - totalBytesRead).toInt())
                                if (newBytesToReadNext > 0) {
                                    // 继续下一次循环，使用新的transferSize
                                    continue
                                }
                            }
                        }
                    }
                    
                    // 如果回退后仍然失败，或者已经是64字节，报告错误
                    Log.e(TAG, "发送数据块失败: blockNumber=$blockNumber, wBlockNum=$wBlockNum, 期望长度=$transferLength, 实际结果=$result, transferSize=$transferSize")
                    onStatus(mapOf(
                        "state" to "error",
                        "status" to -1,
                        "errorMessage" to "发送数据块失败 (块号: $blockNumber, 期望: $transferLength, 实际: $result, 块大小: $transferSize)"
                    ))
                    return@withContext false
                }
                
                // 减少日志输出，只在每100个块输出一次
                if (blockNumber % 100 == 0) {
                    Log.d(TAG, "数据块发送成功: blockNumber=$blockNumber, wBlockNum=$wBlockNum, 长度=$result")
                }
                
                // 计算进度百分比（参考INAV：写入阶段占50%，验证阶段占另外50%）
                // 注意：BIN文件不支持验证，所以这里只计算写入阶段的50%
                val progressPercent = if (actualFileSize > 0) {
                    (totalBytesRead * 100.0) / (actualFileSize * 2)
                } else {
                    0.0
                }
                // 减少日志输出，只在每100个块输出一次
                if (blockNumber % 100 == 0) {
                    Log.d(TAG, "进度计算: totalBytesRead=$totalBytesRead, fileSize=$actualFileSize, progress=${String.format("%.2f", progressPercent)}%")
                }
                
                // 先获取状态，如果是擦除阶段，先发送erasing状态，然后再调用onProgress
                // 确保状态在进度之前更新，避免进度回调覆盖擦除状态消息
                status = getStatus()
                if (status != null) {
                    val state = status["state"] as? String
                    val stateCode = status["stateCode"] as? Int
                    val statusCode = status["status"] as? Int ?: 0
                    var pollTimeout = status["pollTimeout"] as? Int ?: 0
                    
                    // 减少日志输出，只在每100个块或状态变化时输出
                    if (blockNumber % 100 == 0 || stateCode == DFU_STATE_DFU_ERROR) {
                        Log.d(TAG, "数据块发送后设备状态: $state (状态码: $stateCode), pollTimeout=$pollTimeout, 块号=$blockNumber")
                    }
                    
                    // 如果使用INAV方式擦除，写入时不需要检测擦除阶段（已经完成擦除）
                    // 否则，如果是第一个数据块且设备进入BUSY状态，说明正在进行自动擦除
                    if (!useInavErase && blockNumber == 0 && stateCode == DFU_STATE_DFU_DOWNLOAD_BUSY) {
                        Log.d(TAG, "检测到自动擦除阶段（第一个块，BUSY状态），发送erasing状态")
                        onStatus(mapOf<String, Any>(
                            "state" to "erasing",
                            "status" to 0,
                            "stateCode" to DFU_STATE_DFU_DOWNLOAD_BUSY,
                            "pollTimeout" to pollTimeout
                        ))
                        // 在擦除阶段，不调用onProgress，避免覆盖"擦除中..."状态消息
                    } else {
                        // 确保状态显示为"刷写中"
                        val statusMap = status.toMutableMap()
                        statusMap["state"] = "flashing"
                        statusMap["progress"] = progressPercent
                        onStatus(statusMap)
                        // 正常更新进度
                        onProgress(progressPercent)
                    }
                    
                    // 如果设备在DOWNLOAD_BUSY状态，需要等待pollTimeout（单位：毫秒）
                    // pollTimeout是设备告诉我们需要等待的时间，应该严格遵守
                    // 但为了更可靠，我们等待稍长一点的时间（pollTimeout * 1.5，但至少50ms）
                    if (stateCode == DFU_STATE_DFU_DOWNLOAD_BUSY) {
                        // 如果使用INAV方式擦除，写入时不需要长时间等待（已经完成擦除）
                        // 否则，如果是第一个块（自动擦除阶段），可能需要更长时间
                        if (!useInavErase && blockNumber == 0) {
                            Log.d(TAG, "进入自动擦除阶段BUSY等待循环，pollTimeout=$pollTimeout ms")
                            // 如果是自动擦除阶段，额外等待一小段时间，确保UI能显示"擦除中..."状态
                            delay(200)
                        }
                        // 等待pollTimeout时间，但增加一些余量以确保设备有足够时间处理
                        val waitTime = maxOf((pollTimeout * 1.5).toInt(), 50) // 至少等待50ms，或pollTimeout的1.5倍
                        delay(waitTime.toLong())
                        
                        // 等待后检查状态，必须等待设备进入IDLE状态才能继续
                        // 如果使用INAV方式擦除，写入时不需要长时间等待（已经完成擦除）
                        // 否则，如果是第一个块（自动擦除阶段），可能需要更长时间（30秒以上）
                        var retries = if (!useInavErase && blockNumber == 0) 1000 else 50 // 自动擦除阶段最多重试1000次（约50秒），其他阶段50次
                        var busyWaitCompleted = false
                        var consecutiveBusyCount = 0 // 连续BUSY计数，用于检测H743等特殊情况的超时
                        while (retries > 0 && !busyWaitCompleted) {
                            status = getStatus()
                            if (status != null) {
                                val newStateCode = status["stateCode"] as? Int
                                val newPollTimeout = status["pollTimeout"] as? Int ?: pollTimeout
                                
                                // 如果仍然是BUSY状态，说明设备需要更多时间，再等待一次
                                if (newStateCode == DFU_STATE_DFU_DOWNLOAD_BUSY) {
                                    consecutiveBusyCount++
                                    
                                    // 如果是自动擦除阶段，持续发送erasing状态，保持UI显示"擦除中..."
                                    if (!useInavErase && blockNumber == 0) {
                                        // 每隔1秒（约20次循环，每次约50ms）发送一次状态更新，保持UI显示
                                        if (retries % 20 == 0) {
                                            onStatus(mapOf<String, Any>(
                                                "state" to "erasing",
                                                "status" to 0,
                                                "stateCode" to DFU_STATE_DFU_DOWNLOAD_BUSY,
                                                "pollTimeout" to newPollTimeout
                                            ))
                                        }
                                    }
                                    
                                    // 参考INAV实现：对于H743 Rev.V等特殊情况，如果连续多次检查都是BUSY且超过预期时间
                                    // 可能需要调用clearStatus()来清除状态（INAV在erase_page中的处理方式）
                                    // 这里我们设置一个阈值：如果连续50次检查（约2.5秒）都是BUSY，尝试clearStatus
                                    if (consecutiveBusyCount >= 50 && retries < 950) {
                                        Log.d(TAG, "检测到设备持续BUSY状态（连续${consecutiveBusyCount}次），可能是H743等特殊情况，尝试clearStatus()...")
                                        clearStatusSync()
                                        delay(300)
                                        consecutiveBusyCount = 0 // 重置计数
                                        // 检查clearStatus后的状态
                                        val afterClearStatus = getStatus()
                                        if (afterClearStatus != null) {
                                            val afterClearStateCode = afterClearStatus["stateCode"] as? Int
                                            if (afterClearStateCode == DFU_STATE_DFU_IDLE || 
                                                afterClearStateCode == DFU_STATE_DFU_DOWNLOAD_IDLE ||
                                                afterClearStateCode == DFU_STATE_DFU_DOWNLOAD_SYNC) {
                                                Log.d(TAG, "clearStatus()后设备恢复到IDLE状态，擦除可能完成")
                                                status = afterClearStatus
                                                // 继续检查，看看是否需要继续等待
                                                // 不continue，让下面的IDLE检查逻辑处理
                                            } else if (afterClearStateCode == DFU_STATE_DFU_ERROR) {
                                                // clearStatus后进入ERROR，按照INAV的做法，再次clearStatus
                                                Log.d(TAG, "clearStatus()后设备进入ERROR状态，再次clearStatus()...")
                                                clearStatusSync()
                                                delay(300)
                                                val secondClearStatus = getStatus()
                                                if (secondClearStatus != null) {
                                                    val secondClearStateCode = secondClearStatus["stateCode"] as? Int
                                                    if (secondClearStateCode == DFU_STATE_DFU_IDLE) {
                                                        Log.d(TAG, "第二次clearStatus()后设备恢复到IDLE状态（符合H743处理方式）")
                                                        status = secondClearStatus
                                                        // 对于自动擦除阶段，这可能是擦除完成，需要验证
                                                        if (!useInavErase && blockNumber == 0) {
                                                            // 等待一段时间确认设备状态稳定
                                                            delay(500)
                                                            val verifyStatus = getStatus()
                                                            if (verifyStatus != null) {
                                                                val verifyStateCode = verifyStatus["stateCode"] as? Int
                                                                if (verifyStateCode == DFU_STATE_DFU_DOWNLOAD_IDLE ||
                                                                    verifyStateCode == DFU_STATE_DFU_DOWNLOAD_SYNC) {
                                                                    Log.d(TAG, "验证通过，自动擦除完成")
                                                                    status = verifyStatus
                                                                    onStatus(verifyStatus)
                                                                    onProgress(progressPercent)
                                                                    busyWaitCompleted = true
                                                                    break
                                                                }
                                                            }
                                                        }
                                                        // 不continue，让下面的IDLE检查逻辑处理
                                                    }
                                                }
                                            }
                                        }
                                    }
                                    
                                    // 增加等待时间的余量，确保设备有足够时间处理
                                    val retryWaitTime = maxOf((newPollTimeout * 1.5).toInt(), 50)
                                    delay(retryWaitTime.toLong())
                                    retries--
                                    continue
                                } else {
                                    // 状态不再是BUSY，重置连续BUSY计数
                                    consecutiveBusyCount = 0
                                }
                                
                                // 如果进入IDLE或DOWNLOAD_IDLE状态
                                if (newStateCode == DFU_STATE_DFU_DOWNLOAD_IDLE || 
                                    newStateCode == DFU_STATE_DFU_DOWNLOAD_SYNC) {
                                    // 如果是自动擦除阶段（第一个块），设备可能在擦除多个扇区，需要多次BUSY-IDLE循环
                                    // STM32 DFU bootloader擦除Flash时，每次BUSY-IDLE循环只擦除一部分扇区
                                    // INAV的实现方式：等待设备持续保持IDLE状态足够长时间（比如1-2秒），才认为擦除完成
                                    // 如果设备再次进入BUSY，说明还在擦除其他扇区，需要继续等待
                                    if (!useInavErase && blockNumber == 0) {
                                        Log.d(TAG, "设备从BUSY恢复到IDLE状态，开始验证自动擦除是否完全完成（擦除可能需要30秒以上）...")
                                        // 参考INAV实现：擦除阶段需要等待设备持续保持IDLE状态足够长时间
                                        // STM32 DFU在擦除Flash时，会多次在BUSY和IDLE之间切换，每个循环擦除一部分扇区
                                        // 只有当设备持续保持IDLE状态足够长时间（比如30秒以上），才认为所有扇区都擦除完成
                                        // 如果设备再次进入BUSY，说明还在擦除其他扇区，需要继续等待
                                        var idleCheckCount = 0
                                        val requiredIdleChecks = 60 // 需要连续60次检查都是IDLE（约30秒，每次500ms）
                                        var isEraseComplete = false
                                        var lastBusyTime = System.currentTimeMillis() // 记录最后一次BUSY的时间
                                        var totalIdleTime = 0L // 累计IDLE时间（毫秒）
                                        
                                        while (idleCheckCount < requiredIdleChecks && retries > 0) {
                                            delay(500) // 每次检查间隔500ms
                                            val verifyStatus = getStatus()
                                            if (verifyStatus != null) {
                                                val verifyStateCode = verifyStatus["stateCode"] as? Int
                                                if (verifyStateCode == DFU_STATE_DFU_DOWNLOAD_BUSY) {
                                                    // 设备再次进入BUSY状态，说明还在擦除其他扇区
                                                    lastBusyTime = System.currentTimeMillis()
                                                    idleCheckCount = 0 // 重置IDLE计数
                                                    Log.d(TAG, "设备再次进入BUSY状态（第${idleCheckCount + 1}次检查），继续擦除其他扇区（擦除可能需要30秒以上）...")
                                                    // 发送erasing状态更新，保持UI显示"擦除中..."
                                                    onStatus(mapOf<String, Any>(
                                                        "state" to "erasing",
                                                        "status" to 0,
                                                        "stateCode" to DFU_STATE_DFU_DOWNLOAD_BUSY,
                                                        "pollTimeout" to (verifyStatus["pollTimeout"] as? Int ?: pollTimeout)
                                                    ))
                                                    status = verifyStatus
                                                    retries = 1000 // 重置重试次数，继续等待
                                                    break // 跳出IDLE检查循环，回到主BUSY等待循环
                                                } else if (verifyStateCode == DFU_STATE_DFU_DOWNLOAD_IDLE || 
                                                           verifyStateCode == DFU_STATE_DFU_DOWNLOAD_SYNC) {
                                                    // 设备仍然在IDLE状态，增加计数
                                                    idleCheckCount++
                                                    totalIdleTime += 500 // 累计IDLE时间
                                                    // 每10次检查（约5秒）输出一次日志，避免日志过多
                                                    if (idleCheckCount % 10 == 0 || idleCheckCount == 1) {
                                                        val timeSinceLastBusy = System.currentTimeMillis() - lastBusyTime
                                                        Log.d(TAG, "设备持续IDLE状态（第${idleCheckCount}/${requiredIdleChecks}次确认，距离上次BUSY已${timeSinceLastBusy}ms，累计IDLE时间${totalIdleTime}ms）...")
                                                    }
                                                    status = verifyStatus
                                                    if (idleCheckCount >= requiredIdleChecks) {
                                                        // 连续多次检查都是IDLE（持续30秒），确认擦除完成
                                                        // 参考INAV：当所有页面擦除完成后，设备会持续保持IDLE状态
                                                        Log.d(TAG, "擦除阶段完成（连续${requiredIdleChecks}次IDLE状态确认，持续约${totalIdleTime}ms），设备准备就绪")
                                                        isEraseComplete = true
                                                        break
                                                    }
                                                } else {
                                                    // 其他状态（如ERROR），记录警告但继续
                                                    Log.w(TAG, "设备状态异常: $verifyStateCode，重置IDLE计数并继续检查...")
                                                    idleCheckCount = 0 // 重置计数
                                                    status = verifyStatus
                                                }
                                            } else {
                                                Log.w(TAG, "获取设备状态失败，继续检查...")
                                                retries--
                                            }
                                        }
                                        
                                        if (isEraseComplete) {
                                            // 自动擦除完成，开始正常刷写
                                            if (status != null) {
                                                onStatus(status)
                                            }
                                            onProgress(progressPercent)
                                            Log.d(TAG, "自动擦除完成，开始正常刷写，当前进度: ${String.format("%.2f", progressPercent)}%")
                                            busyWaitCompleted = true
                                            break
                                        } else {
                                            // 如果IDLE检查被打断（设备再次进入BUSY），继续主循环
                                            if (idleCheckCount == 0) {
                                                // 设备又进入BUSY了，继续等待（已经在上面break到主循环了）
                                                continue
                                            } else {
                                                // 其他情况（如超时），继续循环
                                                retries--
                                                continue
                                            }
                                        }
                                    } else {
                                        // 非擦除阶段，正常处理
                                        onStatus(status)
                                        busyWaitCompleted = true
                                        break
                                    }
                                }
                                
                                // 如果进入错误状态，直接退出（参考INAV：避免状态不一致）
                                if (newStateCode == DFU_STATE_DFU_ERROR) {
                                    Log.e(TAG, "设备在BUSY状态后进入错误状态，上传失败: blockNumber=$blockNumber")
                                    onStatus(mapOf(
                                        "state" to "error",
                                        "status" to -1,
                                        "errorMessage" to "设备进入错误状态 (块: $blockNumber)"
                                    ))
                                    return@withContext false
                                }
                                
                                // 其他状态（如DFU_IDLE），更新状态并继续
                                onStatus(status)
                                busyWaitCompleted = true
                                break
                            }
                            retries--
                            delay(50) // 如果getStatus返回null，稍等再试
                        }
                        
                        // 如果重试次数用完且BUSY等待未完成，检查最终状态
                        if (retries <= 0 && !busyWaitCompleted) {
                            status = getStatus()
                            if (status != null) {
                                val finalStateCode = status["stateCode"] as? Int
                                if (finalStateCode == DFU_STATE_DFU_DOWNLOAD_BUSY) {
                                    Log.e(TAG, "设备在BUSY状态处理超时（重试次数用尽），块号: $blockNumber")
                                    // 设备仍在BUSY状态，不能继续发送下一个块，返回错误
                                    onStatus(mapOf<String, Any>(
                                        "state" to "error",
                                        "status" to -1,
                                        "stateCode" to DFU_STATE_DFU_DOWNLOAD_BUSY,
                                        "errorMessage" to "设备处理超时，无法从BUSY状态恢复"
                                    ))
                                    return@withContext false
                                } else if (finalStateCode == DFU_STATE_DFU_ERROR) {
                                    Log.e(TAG, "设备在BUSY状态处理超时后进入错误状态")
                                    clearStatusSync()
                                    delay(200)
                                    status = getStatus()
                                    if (status != null) {
                                        val afterClearStateCode = status["stateCode"] as? Int
                                        onStatus(status)
                                        if (afterClearStateCode == DFU_STATE_DFU_ERROR) {
                                            onStatus(mapOf(
                                                "state" to "error",
                                                "status" to -1,
                                                "stateCode" to DFU_STATE_DFU_ERROR,
                                                "errorMessage" to "设备错误状态无法恢复"
                                            ))
                                            return@withContext false
                                        }
                                        // 如果清除错误成功，可能可以继续
                                        busyWaitCompleted = true
                                    } else {
                                        onStatus(mapOf(
                                            "state" to "error",
                                            "status" to -1,
                                            "errorMessage" to "无法获取设备状态"
                                        ))
                                        return@withContext false
                                    }
                                } else {
                                    // 其他状态（如DOWNLOAD_IDLE），认为可以继续
                                    onStatus(status)
                                    busyWaitCompleted = true
                                }
                            } else {
                                Log.e(TAG, "无法获取设备状态，块号: $blockNumber")
                                onStatus(mapOf(
                                    "state" to "error",
                                    "status" to -1,
                                    "errorMessage" to "无法获取设备状态"
                                ))
                                return@withContext false
                            }
                        }
                        
                        // 如果BUSY等待未完成，不能继续发送下一个块
                        if (!busyWaitCompleted) {
                            Log.e(TAG, "BUSY状态等待未完成，块号: $blockNumber")
                            onStatus(mapOf(
                                "state" to "error",
                                "status" to -1,
                                "errorMessage" to "设备BUSY状态等待未完成"
                            ))
                            return@withContext false
                        }
                    } else if (stateCode == DFU_STATE_DFU_ERROR) {
                        // 参考INAV：状态异常时直接退出，不尝试恢复（避免状态不一致）
                        Log.e(TAG, "设备进入错误状态，上传失败: blockNumber=$blockNumber, address=0x${currentAddress.toString(16)}")
                        onStatus(mapOf(
                            "state" to "error",
                            "status" to -1,
                            "errorMessage" to "设备进入错误状态 (块: $blockNumber, 地址: 0x${currentAddress.toString(16)})"
                        ))
                        return@withContext false
                    } else {
                        // 对于其他状态（如DOWNLOAD_SYNC, DOWNLOAD_IDLE），不需要额外等待
                        // 设备已经准备好接收下一个数据块
                    }
                    
                    if (statusCode != DFU_STATUS_OK) {
                        val errorMsg = when (statusCode) {
                            DFU_STATUS_ERR_TARGET -> "目标设备错误"
                            DFU_STATUS_ERR_FILE -> "文件错误"
                            DFU_STATUS_ERR_WRITE -> "写入错误"
                            DFU_STATUS_ERR_ERASE -> "擦除错误"
                            DFU_STATUS_ERR_CHECK_ERASED -> "检查擦除状态错误"
                            DFU_STATUS_ERR_PROG -> "编程错误"
                            DFU_STATUS_ERR_VERIFY -> "验证错误"
                            DFU_STATUS_ERR_ADDRESS -> "地址错误"
                            DFU_STATUS_ERR_NOTDONE -> "操作未完成"
                            DFU_STATUS_ERR_FIRMWARE -> "固件错误"
                            DFU_STATUS_ERR_VENDOR -> "厂商错误"
                            DFU_STATUS_ERR_USBR -> "USB请求错误"
                            DFU_STATUS_ERR_POR -> "上电复位错误"
                            DFU_STATUS_ERR_UNKNOWN -> "未知错误"
                            DFU_STATUS_ERR_STALLEDPKT -> "数据包停滞错误"
                            else -> "状态错误: $statusCode"
                        }
                        Log.e(TAG, "DFU状态错误: status=$statusCode, state=$state, msg=$errorMsg")
                        onStatus(mapOf(
                            "state" to "error",
                            "status" to statusCode,
                            "errorMessage" to errorMsg
                        ))
                        return@withContext false
                    }
                    // 注意：pollTimeout的等待已经在BUSY状态处理中完成，这里不需要额外延迟
                }
                
                // 如果使用INAV方式擦除，不需要isFirstBlock逻辑（已经完成擦除）
                
                blockNumber++
                
                // 检查是否完成
                if (bytesToRead < effectiveTransferSize) {
                    // 如果是最后一块，需要等待设备处理完成
                    // 最后一个数据块发送后，需要等待设备进入DOWNLOAD_IDLE状态
                    if (status != null) {
                        val lastStateCode = status["stateCode"] as? Int
                        if (lastStateCode == DFU_STATE_DFU_DOWNLOAD_BUSY) {
                            Log.d(TAG, "等待最后一个数据块处理完成...")
                            var waitRetries = 10 // 最多等待10次（约5秒）
                            while (waitRetries > 0) {
                                delay(500)
                                val finalStatus = getStatus()
                                if (finalStatus != null) {
                                    val finalStateCode = finalStatus["stateCode"] as? Int
                                    if (finalStateCode == DFU_STATE_DFU_DOWNLOAD_IDLE || 
                                        finalStateCode == DFU_STATE_DFU_DOWNLOAD_SYNC) {
                                        Log.d(TAG, "最后一个数据块处理完成，状态: ${finalStatus["state"]}")
                                        onStatus(finalStatus)
                                        break
                                    } else if (finalStateCode == DFU_STATE_DFU_DOWNLOAD_BUSY) {
                                        // 仍在处理中，继续等待
                                        onStatus(finalStatus)
                                        waitRetries--
                                        continue
                                    } else if (finalStateCode == DFU_STATE_DFU_ERROR) {
                                        Log.e(TAG, "最后一个数据块处理时设备进入错误状态")
                                        onStatus(finalStatus)
                                        return@withContext false
                                    }
                                }
                                waitRetries--
                            }
                        }
                    }
                    break
                }
            }
            
            // 8. 所有数据块写入完成，发送结束命令（参考INAV的leave函数）
            // 使用第一个数据块的地址（参考INAV的leave函数）
            val startAddr = if (layout != null) layout.startAddress else 0x08000000L
            return@withContext finishUploadAndWaitManifest(startAddr, onProgress, onStatus)
            
        } catch (e: Exception) {
            Log.e(TAG, "写入BIN文件数据失败", e)
            onStatus(mapOf(
                "state" to "error",
                "status" to -1,
                "errorMessage" to "写入失败: ${e.message ?: e.javaClass.simpleName}"
            ))
            return@withContext false
        }
        // 注意：文件已通过 FileInputStream(...).use { } 自动关闭，无需在finally中手动关闭
    }
    
    /**
     * 验证flash数据（参考INAV的verify_flash函数）
     */
    private fun verifyFlash(firstArray: ByteArray, secondArray: ByteArray): Boolean {
        if (firstArray.size != secondArray.size) {
            Log.e(TAG, "验证失败: 数组大小不匹配 (${firstArray.size} vs ${secondArray.size})")
            return false
        }
        
        for (i in firstArray.indices) {
            if (firstArray[i] != secondArray[i]) {
                Log.e(TAG, "验证失败: 字节 $i 不匹配，期望: 0x${firstArray[i].toString(16)}, 实际: 0x${secondArray[i].toString(16)}")
                return false
            }
        }
        
        Log.d(TAG, "验证成功: ${firstArray.size} 字节匹配")
        return true
    }
    
    /**
     * 验证固件（参考INAV的case 5实现）
     */
    suspend fun verifyFirmware(
        onProgress: suspend (Double) -> Unit,
        onStatus: suspend (Map<String, Any>) -> Unit
    ): Boolean = withContext(Dispatchers.IO) {
        val connection = currentConnection ?: run {
            Log.e(TAG, "设备未连接")
            onStatus(mapOf(
                "state" to "error",
                "status" to -1,
                "errorMessage" to "设备未连接"
            ))
            return@withContext false
        }
        val interfaceId = currentInterface?.id ?: run {
            Log.e(TAG, "DFU接口无效")
            onStatus(mapOf(
                "state" to "error",
                "status" to -1,
                "errorMessage" to "DFU接口无效"
            ))
            return@withContext false
        }
        
        val hexData = hexFileData
        if (hexData == null) {
            Log.e(TAG, "HEX文件数据未解析")
            onStatus(mapOf(
                "state" to "error",
                "status" to -1,
                "errorMessage" to "HEX文件数据未解析"
            ))
            return@withContext false
        }
        
        try {
            Log.d(TAG, "开始验证固件数据...")
            onStatus(mapOf<String, Any>(
                "state" to "verifying",
                "status" to 0,
                "stateCode" to DFU_STATE_DFU_UPLOAD_IDLE
            ))
            
            val blocks = hexData.data.size
            var readingBlock = 0
            var address = hexData.data[readingBlock].address
            var bytesVerified = 0
            var bytesVerifiedTotal = 0L
            var wBlockNum = 2
            
            // 初始化verify_hex数组
            verifyHexData.clear()
            for (i in 0 until blocks) {
                verifyHexData.add(mutableListOf())
            }
            
            // 参考INAV的case 5：验证开始前先清除状态，然后loadAddress，再清除状态
            // INAV的流程：clearStatus -> loadAddress -> clearStatus -> read
            // clearStatus会循环调用直到设备进入dfuIDLE状态（已修改clearStatusSync实现）
            
            // 第一步：清除状态（确保设备在IDLE状态，clearStatusSync会循环调用直到IDLE）
            if (!clearStatusSync()) {
                Log.e(TAG, "验证: 清除状态失败")
                onStatus(mapOf(
                    "state" to "error",
                    "status" to -1,
                    "errorMessage" to "清除状态失败"
                ))
                return@withContext false
            }
            
            // 第二步：设置地址（loadAddress会进入dfuDNLOAD_IDLE状态）
            if (!loadAddress(address)) {
                Log.e(TAG, "验证: loadAddress失败: address=0x${address.toString(16)}")
                // 如果loadAddress失败，尝试再次清除状态并重试
                Log.w(TAG, "loadAddress失败，尝试清除状态后重试...")
                if (!clearStatusSync()) {
                    Log.e(TAG, "验证: 重试前清除状态失败")
                    onStatus(mapOf(
                        "state" to "error",
                        "status" to -1,
                        "errorMessage" to "清除状态失败"
                    ))
                    return@withContext false
                }
                if (!loadAddress(address)) {
                    Log.e(TAG, "验证: loadAddress重试失败: address=0x${address.toString(16)}")
                    onStatus(mapOf(
                        "state" to "error",
                        "status" to -1,
                        "errorMessage" to "设置地址失败: 0x${address.toString(16)}"
                    ))
                    return@withContext false
                }
            }
            
            // 第三步：再次清除状态（从DNLOAD切换到UPLOAD需要IDLE状态）
            // clearStatusSync会循环调用直到设备进入IDLE状态
            if (!clearStatusSync()) {
                Log.e(TAG, "验证: loadAddress后清除状态失败")
                onStatus(mapOf(
                    "state" to "error",
                    "status" to -1,
                    "errorMessage" to "清除状态失败"
                ))
                return@withContext false
            }
            
            suspend fun readBlock(): Boolean {
                if (bytesVerified < hexData.data[readingBlock].bytes) {
                    // 计算本次读取的字节数
                    val bytesToRead = if ((bytesVerified + transferSize) <= hexData.data[readingBlock].bytes) {
                        transferSize
                    } else {
                        hexData.data[readingBlock].bytes - bytesVerified
                    }
                    
                    // 使用UPLOAD命令读取flash数据（参考INAV的case 5）
                    val buffer = ByteArray(bytesToRead)
                    val result = connection.controlTransfer(
                        USB_TYPE_CLASS or USB_RECIP_INTERFACE or USB_DIR_IN,
                        DFU_UPLOAD,
                        wBlockNum++,
                        interfaceId,
                        buffer,
                        bytesToRead,
                        5000
                    )
                    
                    if (result != bytesToRead) {
                        Log.e(TAG, "验证: UPLOAD命令失败: 期望=$bytesToRead, 实际=$result")
                        // 获取设备状态以获取更多信息
                        val deviceStatus = getStatus()
                        val stateCode = deviceStatus?.get("stateCode") as? Int
                        Log.e(TAG, "UPLOAD失败时设备状态: stateCode=$stateCode")
                        onStatus(mapOf(
                            "state" to "error",
                            "status" to -1,
                            "errorMessage" to "读取flash数据失败 (期望: $bytesToRead, 实际: $result, 状态码: $stateCode)"
                        ))
                        return false
                    }
                    
                    // 存储读取的数据
                    for (byte in buffer) {
                        verifyHexData[readingBlock].add(byte)
                    }
                    
                    address += bytesToRead
                    bytesVerified += bytesToRead
                    bytesVerifiedTotal += bytesToRead
                    
                    // 更新进度
                    val progressPercent = ((hexData.bytesTotal + bytesVerifiedTotal) * 100.0) / (hexData.bytesTotal * 2)
                    onProgress(progressPercent)
                    
                    // 继续读取下一个块
                    return readBlock()
                } else {
                    // 当前块读取完成，切换到下一个块
                    if (readingBlock < blocks - 1) {
                        readingBlock++
                        address = hexData.data[readingBlock].address
                        bytesVerified = 0
                        wBlockNum = 2
                        
                        clearStatusSync()
                        delay(100)
                        if (!loadAddress(address)) {
                            Log.e(TAG, "验证: loadAddress失败: address=0x${address.toString(16)}")
                            onStatus(mapOf(
                                "state" to "error",
                                "status" to -1,
                                "errorMessage" to "设置地址失败: 0x${address.toString(16)}"
                            ))
                            return false
                        }
                        clearStatusSync()
                        delay(100)
                        
                        return readBlock()
                    } else {
                        // 所有块读取完成，开始验证
                        var verifyResult = true
                        for (i in 0 until blocks) {
                            val originalData = hexData.data[i].data
                            val readData = verifyHexData[i].toByteArray()
                            val blockVerify = verifyFlash(originalData, readData)
                            if (!blockVerify) {
                                verifyResult = false
                                Log.e(TAG, "验证失败: 数据块 $i (地址: 0x${hexData.data[i].address.toString(16)})")
                                break
                            }
                        }
                        
                        if (verifyResult) {
                            Log.d(TAG, "编程: 成功")
                            onStatus(mapOf<String, Any>(
                                "state" to "verify_success",
                                "status" to 0,
                                "stateCode" to DFU_STATE_DFU_IDLE
                            ))
                            return true
                        } else {
                            Log.e(TAG, "编程: 失败")
                            onStatus(mapOf(
                                "state" to "error",
                                "status" to DFU_STATUS_ERR_VERIFY,
                                "errorMessage" to "固件验证失败"
                            ))
                            return false
                        }
                    }
                }
            }
            
            // 开始读取
            return@withContext readBlock()
        } catch (e: Exception) {
            Log.e(TAG, "验证固件失败", e)
            onStatus(mapOf(
                "state" to "error",
                "status" to -1,
                "errorMessage" to "验证失败: ${e.message ?: e.javaClass.simpleName}"
            ))
            return@withContext false
        }
    }
    
    /**
     * 获取USB字符串描述符（参考INAV实现）
     */
    private fun getString(index: Int): String? {
        val connection = currentConnection ?: return null
        
        try {
            // USB标准请求：GET_DESCRIPTOR
            // requestType: 0x80 (IN, standard, device)
            // request: 6 (GET_DESCRIPTOR)
            // value: 0x300 | index (字符串描述符类型 | 索引)
            // index: 0 (语言ID)
            val buffer = ByteArray(255)
            val result = connection.controlTransfer(
                0x80, // USB_DIR_IN | USB_TYPE_STANDARD | USB_RECIP_DEVICE
                6,    // GET_DESCRIPTOR
                0x300 or index,
                0,
                buffer,
                255,
                1000
            )
            
            if (result > 0 && buffer[0].toInt() and 0xFF > 0) {
                val length = buffer[0].toInt() and 0xFF
                val descriptor = StringBuilder()
                // 字符串描述符格式：第0字节是长度，第1字节是类型(0x03)，第2字节开始是UTF-16LE编码的字符串
                for (i in 2 until length step 2) {
                    if (i + 1 < length) {
                        val charCode = (buffer[i].toInt() and 0xFF) or ((buffer[i + 1].toInt() and 0xFF) shl 8)
                        descriptor.append(charCode.toChar())
                    }
                }
                return descriptor.toString()
            }
        } catch (e: Exception) {
            Log.e(TAG, "获取字符串描述符失败: index=$index", e)
        }
        
        return null
    }
    
    /**
     * 获取接口描述符（参考INAV实现）
     */
    private fun getInterfaceDescriptor(interfaceIndex: Int): Map<String, Int>? {
        val connection = currentConnection ?: return null
        
        try {
            // USB标准请求：GET_DESCRIPTOR
            // requestType: 0x80 (IN, standard, device)
            // request: 6 (GET_DESCRIPTOR)
            // value: 0x200 (接口描述符类型)
            // index: 0
            val buffer = ByteArray(18 + interfaceIndex * 9)
            val result = connection.controlTransfer(
                0x80, // USB_DIR_IN | USB_TYPE_STANDARD | USB_RECIP_DEVICE
                6,    // GET_DESCRIPTOR
                0x200,
                0,
                buffer,
                buffer.size,
                1000
            )
            
            if (result >= 9 + interfaceIndex * 9) {
                val offset = 9 + interfaceIndex * 9
                return mapOf(
                    "bLength" to (buffer[offset].toInt() and 0xFF),
                    "bDescriptorType" to (buffer[offset + 1].toInt() and 0xFF),
                    "bInterfaceNumber" to (buffer[offset + 2].toInt() and 0xFF),
                    "bAlternateSetting" to (buffer[offset + 3].toInt() and 0xFF),
                    "bNumEndpoints" to (buffer[offset + 4].toInt() and 0xFF),
                    "bInterfaceClass" to (buffer[offset + 5].toInt() and 0xFF),
                    "bInterfaceSubclass" to (buffer[offset + 6].toInt() and 0xFF),
                    "bInterfaceProtocol" to (buffer[offset + 7].toInt() and 0xFF),
                    "iInterface" to (buffer[offset + 8].toInt() and 0xFF)
                )
            }
        } catch (e: Exception) {
            Log.e(TAG, "获取接口描述符失败: interfaceIndex=$interfaceIndex", e)
        }
        
        return null
    }
    
    /**
     * 获取接口描述符字符串列表（参考INAV实现）
     */
    private fun getInterfaceDescriptors(interfaceNum: Int): List<String> {
        val descriptorStrings = mutableListOf<String>()
        val connection = currentConnection ?: return descriptorStrings
        val device = currentDevice ?: return descriptorStrings
        
        try {
            // 获取接口数量
            val interfaceCount = device.interfaceCount
            
            for (i in 0 until interfaceCount) {
                val descriptor = getInterfaceDescriptor(i) ?: continue
                val interfaceNumber = descriptor["bInterfaceNumber"] ?: continue
                
                if (interfaceNumber == interfaceNum) {
                    val stringIndex = descriptor["iInterface"] ?: 0
                    if (stringIndex > 0) {
                        val descriptorString = getString(stringIndex)
                        if (descriptorString != null && descriptorString.isNotEmpty()) {
                            descriptorStrings.add(descriptorString)
                            Log.d(TAG, "获取到接口描述符字符串[$i]: $descriptorString")
                        }
                    }
                }
            }
        } catch (e: Exception) {
            Log.e(TAG, "获取接口描述符字符串列表失败", e)
        }
        
        return descriptorStrings
    }
    
    /**
     * 解析flash布局描述符（参考INAV实现）
     * 格式示例：
     * "@Internal Flash  /0x08000000/04*016Kg,01*064Kg,07*128Kg"
     * "@External Flash /0x90000000/998*128Kg,1*128Kg,4*128Kg,21*128Ka"
     */
    private fun parseFlashLayout(descriptorString: String): FlashLayout? {
        try {
            // 处理特殊情况（H750早期bootloader的bug）
            var str = descriptorString
            if (str == "@External Flash /0x90000000/1001*128Kg,3*128Kg,20*128Ka") {
                str = "@External Flash /0x90000000/998*128Kg,1*128Kg,4*128Kg,21*128Ka"
            }
            
            // 移除非ASCII字符
            val cleanStr = str.replace(Regex("[^\\x20-\\x7E]"), "")
            
            // 分割：[@类型, /起始地址, /扇区信息]
            val parts = cleanStr.split("/")
            if (parts.size < 3) {
                Log.w(TAG, "描述符格式错误: $descriptorString")
                return null
            }
            
            // 处理G474等设备可能有多个选项字节的情况，只取前3部分
            val type = parts[0].trim().replace("@", "")
            val addressStr = parts[1].trim().removePrefix("0x").removePrefix("0X")
            val startAddress = addressStr.toLong(16)
            
            // 解析扇区信息：格式为 "数量*大小单位"，多个扇区用逗号分隔
            val sectors = mutableListOf<FlashSector>()
            val sectorStrings = parts[2].split(",")
            var totalSize = 0L
            
            for (sectorStr in sectorStrings) {
                val sectorParts = sectorStr.split("*")
                if (sectorParts.size != 2) {
                    Log.w(TAG, "扇区格式错误: $sectorStr")
                    continue
                }
                
                val numPages = sectorParts[0].trim().toInt()
                val sizeStr = sectorParts[1].trim()
                
                // 解析大小单位：Kg, Ka, g等
                var pageSize = 0
                val unit = if (sizeStr.length >= 2) sizeStr[sizeStr.length - 2] else ' '
                
                when (unit) {
                    'M' -> {
                        pageSize = sizeStr.substring(0, sizeStr.length - 2).toInt() * 1024 * 1024
                    }
                    'K' -> {
                        pageSize = sizeStr.substring(0, sizeStr.length - 2).toInt() * 1024
                    }
                    else -> {
                        // 尝试直接解析数字（可能是字节）
                        pageSize = sizeStr.replace(Regex("[^0-9]"), "").toIntOrNull() ?: 0
                    }
                }
                
                if (pageSize > 0 && numPages > 0) {
                    val sectorTotalSize = numPages * pageSize
                    sectors.add(FlashSector(
                        numPages = numPages,
                        startAddress = startAddress + totalSize,
                        pageSize = pageSize,
                        totalSize = sectorTotalSize
                    ))
                    totalSize += sectorTotalSize
                }
            }
            
            if (sectors.isEmpty()) {
                Log.w(TAG, "未找到有效的扇区信息: $descriptorString")
                return null
            }
            
            return FlashLayout(
                type = type,
                startAddress = startAddress,
                sectors = sectors,
                totalSize = totalSize
            )
        } catch (e: Exception) {
            Log.e(TAG, "解析flash布局失败: $descriptorString", e)
        }
        
        return null
    }
    
    /**
     * 获取DFU功能描述符（参考INAV实现）
     * 尝试获取设备支持的最大传输块大小
     */
    private fun getFunctionalDescriptor(): Int {
        val connection = currentConnection ?: return 256
        val interfaceId = currentInterface?.id ?: 0
        
        try {
            // USB标准请求：GET_DESCRIPTOR
            // requestType: 0x81 (IN, standard, interface)
            // request: 6 (GET_DESCRIPTOR)
            // value: 0x2100 (DFU功能描述符类型)
            // index: interfaceId
            val buffer = ByteArray(255)
            val result = connection.controlTransfer(
                0x81, // USB_DIR_IN | USB_TYPE_STANDARD | USB_RECIP_INTERFACE
                6,    // GET_DESCRIPTOR
                0x2100,
                interfaceId,
                buffer,
                255,
                1000
            )
            
            if (result >= 8) {
                // wTransferSize在字节5-6（小端序）
                val wTransferSize = (buffer[5].toInt() and 0xFF) or ((buffer[6].toInt() and 0xFF) shl 8)
                if (wTransferSize > 0) {
                    // 参考INAV实现：直接使用设备报告的wTransferSize，不做任何限制
                    // INAV代码：self.transferSize = resultCode ? 2048 : descriptor.wTransferSize;
                    // 如果获取失败使用2048，否则直接使用设备报告的值
                    transferSize = wTransferSize
                    Log.d(TAG, "获取到DFU功能描述符: 设备报告wTransferSize=$wTransferSize, 直接使用（参考INAV实现）")
                    return wTransferSize
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "获取DFU功能描述符失败，尝试使用更大的默认值", e)
        }
        
        // 默认值：参考INAV实现，如果获取描述符失败，使用2048字节
        // INAV代码：self.transferSize = resultCode ? 2048 : descriptor.wTransferSize;
        transferSize = 2048
        Log.d(TAG, "使用默认transferSize: 2048字节（参考INAV实现：获取描述符失败时的默认值）")
        return 2048
    }
    
    /**
     * 设置地址（loadAddress，参考INAV实现）
     * 命令：0x21 + 地址（4字节，小端序）
     */
    private suspend fun loadAddress(address: Long): Boolean = withContext(Dispatchers.IO) {
        val connection = currentConnection ?: return@withContext false
        val interfaceId = currentInterface?.id ?: 0
        
        try {
            // 构建loadAddress命令：0x21 + 地址（4字节，小端序）
            val cmd = byteArrayOf(
                0x21.toByte(),
                (address and 0xFF).toInt().toByte(),
                ((address shr 8) and 0xFF).toInt().toByte(),
                ((address shr 16) and 0xFF).toInt().toByte(),
                ((address shr 24) and 0xFF).toInt().toByte()
            )
            
            // 发送DNLOAD命令，块号=0
            val result = connection.controlTransfer(
                USB_TYPE_CLASS or USB_RECIP_INTERFACE or USB_DIR_OUT,
                DFU_DNLOAD,
                0,
                interfaceId,
                cmd,
                cmd.size,
                10000
            )
            
            // 即使USB传输失败，也尝试获取状态（可能设备有状态响应）
            if (result != cmd.size) {
                Log.w(TAG, "loadAddress USB传输失败: address=0x${address.toString(16)}, result=$result，尝试获取状态...")
                // 继续获取状态，可能设备仍有状态响应
            }
            
            // 获取状态，检查是否进入BUSY状态（参考INAV的loadAddress实现）
            var status = getStatus()
            if (status == null) {
                Log.e(TAG, "loadAddress后获取状态失败")
                return@withContext false
            }
            
            var stateCode = status["stateCode"] as? Int
            val statusCode = status["status"] as? Int
            
            // 检查是否是读保护错误（参考INAV：dfuERROR且状态是errVENDOR）
            if (stateCode == DFU_STATE_DFU_ERROR && statusCode == DFU_STATUS_ERR_VENDOR) {
                Log.w(TAG, "loadAddress检测到读保护错误: address=0x${address.toString(16)}, stateCode=$stateCode, statusCode=$statusCode")
                return@withContext false // 返回false，让调用者知道可能是读保护
            }
            
            // 参考INAV实现：必须进入BUSY状态
            if (stateCode == DFU_STATE_DFU_DOWNLOAD_BUSY) {
                // 等待BUSY完成
                var pollTimeout = status["pollTimeout"] as? Int ?: 0
                delay(maxOf(pollTimeout, 50).toLong())
                
                // 再次获取状态，检查是否进入DOWNLOAD_IDLE（参考INAV）
                status = getStatus()
                if (status == null) {
                    Log.e(TAG, "loadAddress等待BUSY后获取状态失败")
                    return@withContext false
                }
                stateCode = status["stateCode"] as? Int
                
                // 必须进入DOWNLOAD_IDLE状态（参考INAV：如果不是DOWNLOAD_IDLE就失败）
                if (stateCode == DFU_STATE_DFU_DOWNLOAD_IDLE) {
                    Log.d(TAG, "loadAddress成功: address=0x${address.toString(16)}")
                    return@withContext true
                } else {
                    Log.e(TAG, "loadAddress等待BUSY后状态异常: stateCode=$stateCode (期望: DOWNLOAD_IDLE=5)")
                    return@withContext false
                }
            } else {
                Log.e(TAG, "loadAddress未进入BUSY状态: stateCode=$stateCode (期望: BUSY=4)")
                return@withContext false
            }
        } catch (e: Exception) {
            Log.e(TAG, "loadAddress异常: address=0x${address.toString(16)}", e)
            return@withContext false
        }
    }
    
    /**
     * 解析选项字节描述符（参考INAV实现）
     * 格式示例：@Option Bytes /0x5200201C/01*128 e
     */
    private fun parseOptionBytes(descriptorString: String): OptionBytes? {
        try {
            val cleanStr = descriptorString.replace(Regex("[^\\x20-\\x7E]"), "")
            val parts = cleanStr.split("/")
            if (parts.size < 3) {
                return null
            }
            
            val type = parts[0].trim().replace("@", "")
            if (!type.contains("Option", ignoreCase = true)) {
                return null
            }
            
            val addressStr = parts[1].trim().removePrefix("0x").removePrefix("0X")
            val startAddress = addressStr.toLong(16)
            
            // 解析大小：格式为 "数量*大小单位"
            val sizeParts = parts[2].split("*")
            if (sizeParts.size != 2) {
                return null
            }
            
            val numPages = sizeParts[0].trim().toInt()
            val sizeStr = sizeParts[1].trim()
            
            // 解析大小单位
            var pageSize = 0
            val unit = if (sizeStr.length >= 2) sizeStr[sizeStr.length - 2] else ' '
            
            when (unit) {
                'M' -> {
                    pageSize = sizeStr.substring(0, sizeStr.length - 2).toInt() * 1024 * 1024
                }
                'K' -> {
                    pageSize = sizeStr.substring(0, sizeStr.length - 2).toInt() * 1024
                }
                else -> {
                    pageSize = sizeStr.replace(Regex("[^0-9]"), "").toIntOrNull() ?: 0
                }
            }
            
            val totalSize = numPages * pageSize
            if (totalSize > 0) {
                return OptionBytes(startAddress = startAddress, totalSize = totalSize)
            }
        } catch (e: Exception) {
            Log.w(TAG, "解析选项字节失败: $descriptorString", e)
        }
        return null
    }
    
    /**
     * 获取芯片信息（flash布局和选项字节）（参考INAV实现）
     */
    suspend fun getChipInfo(): FlashLayout? = withContext(Dispatchers.IO) {
        try {
            val descriptors = getInterfaceDescriptors(0)
            if (descriptors.isEmpty()) {
                Log.w(TAG, "未找到接口描述符字符串")
                return@withContext null
            }
            
            // 查找Internal Flash或External Flash
            for (descriptor in descriptors) {
                val layout = parseFlashLayout(descriptor)
                if (layout != null) {
                    if (layout.type.contains("Internal Flash", ignoreCase = true) ||
                        layout.type.contains("External Flash", ignoreCase = true)) {
                        Log.d(TAG, "找到flash布局: type=${layout.type}, startAddress=0x${layout.startAddress.toString(16)}, totalSize=${layout.totalSize}字节, sectors=${layout.sectors.size}")
                        flashLayout = layout
                        
                        // 检测芯片系列
                        detectedChipSeries = detectChipSeries(layout)
                        Log.d(TAG, "检测到的芯片系列: $detectedChipSeries")
                        
                        // 同时查找选项字节（仅内部Flash需要）
                        if (layout.type.contains("Internal Flash", ignoreCase = true)) {
                            for (desc in descriptors) {
                                val ob = parseOptionBytes(desc)
                                if (ob != null) {
                                    Log.d(TAG, "找到选项字节: startAddress=0x${ob.startAddress.toString(16)}, totalSize=${ob.totalSize}字节")
                                    optionBytes = ob
                                    break
                                }
                            }
                        }
                        
                        return@withContext layout
                    }
                }
            }
            
            Log.w(TAG, "未找到有效的flash布局")
            return@withContext null
        } catch (e: Exception) {
            Log.e(TAG, "获取芯片信息失败", e)
            return@withContext null
        }
    }
    
    /**
     * 检查读保护（参考INAV的case 1实现）
     */
    private suspend fun checkReadProtection(
        optionBytes: OptionBytes,
        onProgress: suspend (Double) -> Unit,
        onStatus: suspend (Map<String, Any>) -> Unit
    ): Boolean = withContext(Dispatchers.IO) {
        val connection = currentConnection ?: return@withContext false
        val interfaceId = currentInterface?.id ?: 0
        
        try {
            // 尝试读取选项字节（如果读保护激活，这个操作会失败）
            Log.d(TAG, "尝试读取选项字节以检查读保护状态...")
            
            // 先清除状态
            clearStatusSync()
            delay(100)
            
            // 尝试loadAddress（如果读保护激活，可能会失败）
            // 先尝试loadAddress，如果失败则检查状态码
            val loadAddressSuccess = loadAddress(optionBytes.startAddress)
            if (!loadAddressSuccess) {
                // loadAddress失败，检查状态码判断是否是读保护
                val status = getStatus()
                if (status != null) {
                    val stateCode = status["stateCode"] as? Int
                    val statusCode = status["status"] as? Int
                    
                    // 只有当状态码是dfuERROR且状态是errVENDOR时，才认为是读保护（参考INAV）
                    if (stateCode == DFU_STATE_DFU_ERROR && statusCode == DFU_STATUS_ERR_VENDOR) {
                        Log.w(TAG, "检测到读保护（状态码: ERROR, 状态: errVENDOR），尝试解除保护...")
                        return@withContext unprotectMemory(onProgress, onStatus)
                    } else {
                        // 其他错误，可能是设备不支持选项字节读取，跳过读保护检查
                        Log.w(TAG, "loadAddress失败但不是读保护错误（stateCode=$stateCode, statusCode=$statusCode），跳过读保护检查，继续刷写")
                        clearStatusSync()
                        return@withContext true // 跳过读保护检查，继续刷写
                    }
                } else {
                    // 无法获取状态，可能是USB连接问题，跳过读保护检查
                    Log.w(TAG, "loadAddress失败且无法获取状态，跳过读保护检查，继续刷写")
                    return@withContext true // 跳过读保护检查，继续刷写
                }
            }
            
            // loadAddress成功，尝试读取选项字节
            clearStatusSync()
            delay(100)
            
            // 读取选项字节（UPLOAD, block=2）
            val buffer = ByteArray(optionBytes.totalSize)
            val result = connection.controlTransfer(
                USB_TYPE_CLASS or USB_RECIP_INTERFACE or USB_DIR_IN,
                DFU_UPLOAD,
                2,
                interfaceId,
                buffer,
                optionBytes.totalSize,
                5000
            )
            
            if (result == optionBytes.totalSize) {
                // 读取成功，检查状态
                val status = getStatus()
                if (status != null) {
                    val stateCode = status["stateCode"] as? Int
                    if (stateCode == DFU_STATE_DFU_UPLOAD_IDLE) {
                        Log.d(TAG, "选项字节读取成功，设备未读保护")
                        clearStatusSync()
                        return@withContext true
                    }
                }
            }
            
            // 读取失败，可能是读保护
            Log.w(TAG, "选项字节读取失败，可能设备有读保护，尝试解除保护...")
            return@withContext unprotectMemory(onProgress, onStatus)
            
        } catch (e: Exception) {
            Log.e(TAG, "检查读保护失败", e)
            onStatus(mapOf(
                "state" to "error",
                "status" to -1,
                "errorMessage" to "检查读保护失败: ${e.message}"
            ))
            return@withContext false
        }
    }
    
    /**
     * 解除读保护（参考INAV的unprotect函数）
     */
    private suspend fun unprotectMemory(
        onProgress: suspend (Double) -> Unit,
        onStatus: suspend (Map<String, Any>) -> Unit
    ): Boolean = withContext(Dispatchers.IO) {
        val connection = currentConnection ?: return@withContext false
        val interfaceId = currentInterface?.id ?: 0
        
        try {
            Log.d(TAG, "开始解除读保护...")
            onStatus(mapOf(
                "state" to "unprotecting",
                "status" to 0,
                "errorMessage" to "设备有读保护，正在解除保护（这可能需要20秒以上）..."
            ))
            
            // 先清除状态，确保设备处于正确状态
            clearStatusSync()
            delay(200)
            
            // 验证设备状态（应该在IDLE状态）
            var preStatus = getStatus()
            if (preStatus != null) {
                val preStateCode = preStatus["stateCode"] as? Int
                Log.d(TAG, "解除保护前设备状态: stateCode=$preStateCode")
                
                // 如果设备在ERROR状态，再次清除状态
                if (preStateCode == DFU_STATE_DFU_ERROR) {
                    Log.w(TAG, "设备在ERROR状态，再次清除状态...")
                    clearStatusSync()
                    delay(200)
                    preStatus = getStatus()
                    val afterClearStateCode = preStatus?.get("stateCode") as? Int
                    Log.d(TAG, "再次清除状态后设备状态: stateCode=$afterClearStateCode")
                }
            }
            
            // 发送解除保护命令（0x92）
            val cmd = byteArrayOf(0x92.toByte())
            val result = connection.controlTransfer(
                USB_TYPE_CLASS or USB_RECIP_INTERFACE or USB_DIR_OUT,
                DFU_DNLOAD,
                0,
                interfaceId,
                cmd,
                cmd.size,
                10000
            )
            
            if (result != cmd.size) {
                Log.w(TAG, "发送解除保护命令失败: result=$result")
                // 如果发送失败，可能是设备没有读保护，或者设备状态不对
                // 清除状态后继续刷写（不阻止刷写流程）
                Log.w(TAG, "解除保护命令发送失败，可能设备没有读保护，继续刷写...")
                clearStatusSync()
                delay(100)
                return@withContext true // 允许继续刷写
            }
            
            // 等待一小段时间让设备处理命令（参考擦除命令的处理方式）
            delay(200)
            
            // 检查状态，应该进入BUSY（允许重试更多次，因为解除保护可能需要更多时间）
            var status = getStatus()
            var retries = 10
            var lastStateCode: Int? = null
            while (retries > 0 && (status == null || status["stateCode"] as? Int != DFU_STATE_DFU_DOWNLOAD_BUSY)) {
                val stateCode = status?.get("stateCode") as? Int
                val statusCode = status?.get("status") as? Int
                lastStateCode = stateCode
                
                // 如果设备处于ERROR状态，尝试清除状态
                if (stateCode == DFU_STATE_DFU_ERROR) {
                    Log.w(TAG, "解除保护命令后设备进入ERROR状态，清除状态并重试... (剩余重试: $retries)")
                    clearStatusSync()
                    delay(300)
                } else if (stateCode == DFU_STATE_DFU_IDLE || stateCode == DFU_STATE_DFU_DOWNLOAD_IDLE) {
                    // 如果设备在IDLE状态，可能没有读保护或已经解除，允许继续
                    Log.w(TAG, "解除保护命令后设备在IDLE状态，可能没有读保护，继续...")
                    break
                } else {
                    Log.d(TAG, "解除保护命令后状态: stateCode=$stateCode, statusCode=$statusCode，等待设备进入BUSY状态... (剩余重试: $retries)")
                    delay(300) // 增加延迟时间
                }
                
                // 检查USB连接
                if (currentConnection == null) {
                    Log.e(TAG, "USB连接已断开")
                    break
                }
                
                status = getStatus()
                retries--
            }
            
            // 最终检查状态
            val finalStateCode = status?.get("stateCode") as? Int
            if (status == null || finalStateCode != DFU_STATE_DFU_DOWNLOAD_BUSY) {
                val stateStr = status?.get("state") as? String ?: "未知"
                val statusCode = status?.get("status") as? Int ?: -1
                
                // 检查USB连接
                if (currentConnection == null) {
                    Log.e(TAG, "USB连接已断开")
                    onStatus(mapOf(
                        "state" to "error",
                        "status" to -1,
                        "errorMessage" to "USB连接已断开，请检查设备连接后重试"
                    ))
                    return@withContext false
                }
                
                Log.w(TAG, "解除保护命令未进入BUSY状态: stateCode=$finalStateCode, state=$stateStr, statusCode=$statusCode")
                
                // 如果设备没有读保护，可能不会进入BUSY状态，允许继续刷写
                if (finalStateCode == DFU_STATE_DFU_IDLE || finalStateCode == DFU_STATE_DFU_DOWNLOAD_IDLE) {
                    Log.w(TAG, "设备可能没有读保护，跳过解除保护步骤，继续刷写...")
                    clearStatusSync()
                    return@withContext true
                }
                
                // 如果是ERROR状态但我们已经清除过，尝试再次清除并允许继续
                if (finalStateCode == DFU_STATE_DFU_ERROR) {
                    Log.w(TAG, "设备在ERROR状态，尝试清除状态后继续...")
                    clearStatusSync()
                    delay(200)
                    val afterClearStatus = getStatus()
                    if (afterClearStatus != null) {
                        val afterClearStateCode = afterClearStatus["stateCode"] as? Int
                        if (afterClearStateCode == DFU_STATE_DFU_IDLE || afterClearStateCode == DFU_STATE_DFU_DOWNLOAD_IDLE) {
                            Log.w(TAG, "清除状态后设备恢复正常，继续刷写...")
                            return@withContext true
                        }
                    }
                }
                
                onStatus(mapOf(
                    "state" to "error",
                    "status" to -1,
                    "errorMessage" to "解除保护命令失败: 设备状态异常 (状态码: $finalStateCode)"
                ))
                return@withContext false
            }
            
            // 等待解除保护完成（至少20秒）
            val pollTimeout = status["pollTimeout"] as? Int ?: 0
            val totalDelay = pollTimeout + 20000 // 至少20秒
            var timeSpent = 0L
            val increment = 1000L // 1秒
            
            while (timeSpent < totalDelay) {
                delay(increment)
                timeSpent += increment
                val progress = (timeSpent * 100.0 / totalDelay).coerceAtMost(99.0)
                onProgress(progress)
            }
            
            // 检查状态（应该会stall或断开）
            delay(2000) // 再等待2秒
            status = getStatus()
            
            // 如果getStatus失败（stall），说明解除保护成功
            if (status == null) {
                Log.d(TAG, "解除保护成功，设备已断开，请重新连接并进入DFU模式后重试刷写")
                onStatus(mapOf(
                    "state" to "unprotect_success",
                    "status" to 0,
                    "errorMessage" to "解除保护成功，请重新连接设备并进入DFU模式后重试刷写"
                ))
                return@withContext true
            } else {
                // 如果仍然连接，可能解除保护失败
                Log.e(TAG, "解除保护可能失败，设备未断开")
                onStatus(mapOf(
                    "state" to "error",
                    "status" to -1,
                    "errorMessage" to "解除保护失败，设备未断开"
                ))
                return@withContext false
            }
            
        } catch (e: Exception) {
            Log.e(TAG, "解除读保护失败", e)
            onStatus(mapOf(
                "state" to "error",
                "status" to -1,
                "errorMessage" to "解除读保护失败: ${e.message}"
            ))
            return@withContext false
        }
    }
    
    /**
     * 状态码转字符串
     */
    private fun stateToString(state: Int): String {
        return when (state) {
            DFU_STATE_APP_IDLE -> "appIdle"
            DFU_STATE_APP_DETACH -> "appDetach"
            DFU_STATE_DFU_IDLE -> "dfuIdle"
            DFU_STATE_DFU_DOWNLOAD_SYNC -> "dfuDownloadSync"
            DFU_STATE_DFU_DOWNLOAD_BUSY -> "dfuDownloadBusy"
            DFU_STATE_DFU_DOWNLOAD_IDLE -> "dfuDownloadIdle"
            DFU_STATE_DFU_MANIFEST_SYNC -> "dfuManifestSync"
            DFU_STATE_DFU_MANIFEST -> "dfuManifest"
            DFU_STATE_DFU_MANIFEST_WAIT_RESET -> "manifest_wait_reset"
            DFU_STATE_DFU_UPLOAD_IDLE -> "uploading"
            DFU_STATE_DFU_ERROR -> "error"
            else -> "unknown"
        }
    }
}

