package com.agc.groundcontrol.rtsp

import android.util.Log
import java.io.ByteArrayOutputStream
import java.io.FilterInputStream
import java.io.IOException
import java.io.InputStream
import java.net.InetAddress
import java.net.Socket
import java.nio.charset.StandardCharsets
import javax.net.SocketFactory

/**
 * 仅用于聚合 V4 预设地址的 RTSP 控制连接。
 *
 * V4 的 SDP 会声明 AGC 不使用的音频轨，其中不完整的 `a=fmtp:96` 会让
 * Media3 1.5.1 在应用音频禁用设置前直接解析失败。此兼容层只从 SDP 中移除
 * 音频 media section，不改视频参数，也不作用于其他 RTSP 地址。
 */
internal class V4RtspCompatSocketFactory private constructor(
    private val delegate: SocketFactory,
) : SocketFactory() {
    companion object {
        private const val TAG = "V4RtspCompat"
        private val supportedHosts = setOf("192.168.x.x", "192.168.x.x")
        private val supportedPorts = setOf(8554, 8555)

        fun forUrlOrNull(url: String): SocketFactory? {
            val uri = runCatching { java.net.URI(url) }.getOrNull() ?: return null
            val port = if (uri.port > 0) uri.port else 554
            if (!uri.scheme.equals("rtsp", ignoreCase = true) ||
                uri.host !in supportedHosts ||
                port !in supportedPorts ||
                uri.path != "/1"
            ) {
                return null
            }
            return V4RtspCompatSocketFactory(getDefault())
        }
    }

    override fun createSocket(host: String, port: Int): Socket =
        wrap(delegate.createSocket(host, port))

    override fun createSocket(
        host: String,
        port: Int,
        localHost: InetAddress,
        localPort: Int,
    ): Socket = wrap(delegate.createSocket(host, port, localHost, localPort))

    override fun createSocket(host: InetAddress, port: Int): Socket =
        wrap(delegate.createSocket(host, port))

    override fun createSocket(
        address: InetAddress,
        port: Int,
        localAddress: InetAddress,
        localPort: Int,
    ): Socket = wrap(delegate.createSocket(address, port, localAddress, localPort))

    private fun wrap(socket: Socket): Socket = FilteringSocket(socket)

    private class FilteringSocket(
        private val delegate: Socket,
    ) : Socket() {
        private val filteredInput by lazy {
            V4RtspSdpInputStream(delegate.getInputStream()) {
                Log.i(TAG, "Removed unused audio media section from V4 SDP")
            }
        }

        override fun getInputStream(): InputStream = filteredInput
        override fun getOutputStream() = delegate.getOutputStream()
        override fun close() = delegate.close()
        override fun isClosed(): Boolean = delegate.isClosed
        override fun isConnected(): Boolean = delegate.isConnected
        override fun getInetAddress(): InetAddress = delegate.inetAddress
        override fun getPort(): Int = delegate.port
        override fun setSoTimeout(timeout: Int) {
            delegate.soTimeout = timeout
        }

        override fun getSoTimeout(): Int = delegate.soTimeout
    }
}

internal object V4RtspSdpSanitizer {
    fun removeAudioMediaSections(sdp: String): String {
        val usesCrLf = sdp.contains("\r\n")
        val hadTrailingNewline = sdp.endsWith("\n")
        val lines = sdp.split(Regex("\\r?\\n")).toMutableList()
        if (hadTrailingNewline && lines.lastOrNull()?.isEmpty() == true) {
            lines.removeAt(lines.lastIndex)
        }

        val output = mutableListOf<String>()
        var droppingAudio = false
        for (line in lines) {
            if (line.startsWith("m=", ignoreCase = true)) {
                droppingAudio = line.startsWith("m=audio ", ignoreCase = true)
            }
            if (!droppingAudio) {
                output += line
            }
        }

        val separator = if (usesCrLf) "\r\n" else "\n"
        return output.joinToString(separator) +
            if (hadTrailingNewline) separator else ""
    }
}

internal class V4RtspSdpInputStream(
    source: InputStream,
    private val onSanitized: () -> Unit,
) : FilterInputStream(source) {
    companion object {
        private const val INTERLEAVED_MARKER = 0x24
        private const val MAX_RTSP_HEADER_BYTES = 64 * 1024
        private val contentLengthPattern =
            Regex("(?i)Content-Length\\s*:\\s*(\\d+)")
        private val contentTypeSdpPattern =
            Regex("(?i)Content-Type\\s*:\\s*application/sdp")
    }

    private var pending = ByteArray(0)
    private var pendingOffset = 0

    override fun read(): Int {
        if (!ensurePending()) return -1
        return pending[pendingOffset++].toInt() and 0xff
    }

    override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
        if (length == 0) return 0
        if (!ensurePending()) return -1
        val count = minOf(length, pending.size - pendingOffset)
        pending.copyInto(buffer, offset, pendingOffset, pendingOffset + count)
        pendingOffset += count
        return count
    }

    private fun ensurePending(): Boolean {
        if (pendingOffset < pending.size) return true
        val first = super.read()
        if (first < 0) return false
        pending = if (first == INTERLEAVED_MARKER) {
            readInterleavedFrame(first)
        } else {
            readRtspMessage(first)
        }
        pendingOffset = 0
        return pending.isNotEmpty()
    }

    private fun readInterleavedFrame(first: Int): ByteArray {
        val prefix = ByteArray(4)
        prefix[0] = first.toByte()
        readFully(prefix, 1, 3)
        val payloadLength =
            ((prefix[2].toInt() and 0xff) shl 8) or (prefix[3].toInt() and 0xff)
        val payload = ByteArray(payloadLength)
        readFully(payload, 0, payloadLength)
        return prefix + payload
    }

    private fun readRtspMessage(first: Int): ByteArray {
        val header = ByteArrayOutputStream()
        header.write(first)
        var matched = 0
        val terminator = byteArrayOf(13, 10, 13, 10)
        while (matched < terminator.size) {
            val next = super.read()
            if (next < 0) throw IOException("Unexpected EOF in RTSP header")
            header.write(next)
            matched = if (next.toByte() == terminator[matched]) {
                matched + 1
            } else if (next.toByte() == terminator[0]) {
                1
            } else {
                0
            }
            if (header.size() > MAX_RTSP_HEADER_BYTES) {
                throw IOException("RTSP header exceeds $MAX_RTSP_HEADER_BYTES bytes")
            }
        }

        val headerBytes = header.toByteArray()
        val headerText = String(headerBytes, StandardCharsets.ISO_8859_1)
        val bodyLength = contentLengthPattern.find(headerText)
            ?.groupValues
            ?.get(1)
            ?.toIntOrNull()
            ?: 0
        if (bodyLength <= 0) return headerBytes

        val body = ByteArray(bodyLength)
        readFully(body, 0, bodyLength)
        if (!contentTypeSdpPattern.containsMatchIn(headerText)) {
            return headerBytes + body
        }

        val originalSdp = String(body, StandardCharsets.UTF_8)
        val sanitizedSdp = V4RtspSdpSanitizer.removeAudioMediaSections(originalSdp)
        if (sanitizedSdp == originalSdp) {
            return headerBytes + body
        }

        val sanitizedBody = sanitizedSdp.toByteArray(StandardCharsets.UTF_8)
        val sanitizedHeader = contentLengthPattern.replaceFirst(
            headerText,
            "Content-Length: ${sanitizedBody.size}",
        )
        onSanitized()
        return sanitizedHeader.toByteArray(StandardCharsets.ISO_8859_1) + sanitizedBody
    }

    private fun readFully(buffer: ByteArray, offset: Int, length: Int) {
        var total = 0
        while (total < length) {
            val count = super.read(buffer, offset + total, length - total)
            if (count < 0) throw IOException("Unexpected EOF in RTSP message")
            total += count
        }
    }
}
