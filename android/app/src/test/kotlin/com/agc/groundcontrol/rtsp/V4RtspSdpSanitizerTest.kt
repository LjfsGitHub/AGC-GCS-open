package com.agc.groundcontrol.rtsp

import java.io.ByteArrayInputStream
import java.nio.charset.StandardCharsets
import org.junit.Assert.assertEquals
import org.junit.Test

class V4RtspSdpSanitizerTest {
    @Test
    fun removesAudioSectionButKeepsVideoFmtp() {
        val input = """
            v=0
            o=- 1 1 IN IP4 192.168.x.x
            s=V4
            t=0 0
            m=video 0 RTP/AVP 96
            a=rtpmap:96 H264/90000
            a=fmtp:96 packetization-mode=1;sprop-parameter-sets=AAA,BBB
            a=control:trackID=0
            m=audio 0 RTP/AVP 96
            a=rtpmap:96 MPEG4-GENERIC/48000/2
            a=fmtp:96
            a=control:trackID=1
        """.trimIndent() + "\n"

        val expected = """
            v=0
            o=- 1 1 IN IP4 192.168.x.x
            s=V4
            t=0 0
            m=video 0 RTP/AVP 96
            a=rtpmap:96 H264/90000
            a=fmtp:96 packetization-mode=1;sprop-parameter-sets=AAA,BBB
            a=control:trackID=0
        """.trimIndent() + "\n"

        assertEquals(expected, V4RtspSdpSanitizer.removeAudioMediaSections(input))
    }

    @Test
    fun leavesVideoOnlySdpUnchanged() {
        val input = """
            v=0
            s=V4 thermal
            t=0 0
            m=video 0 RTP/AVP 96
            a=rtpmap:96 H265/90000
            a=fmtp:96 sprop-vps=AAA;sprop-sps=BBB;sprop-pps=CCC
        """.trimIndent()

        assertEquals(input, V4RtspSdpSanitizer.removeAudioMediaSections(input))
    }

    @Test
    fun preservesCrLfLineEndings() {
        val input =
            "v=0\r\nm=video 0 RTP/AVP 96\r\na=rtpmap:96 H264/90000\r\n" +
                "m=audio 0 RTP/AVP 0\r\na=fmtp:0\r\n"
        val expected = "v=0\r\nm=video 0 RTP/AVP 96\r\na=rtpmap:96 H264/90000\r\n"

        assertEquals(expected, V4RtspSdpSanitizer.removeAudioMediaSections(input))
    }

    @Test
    fun rewritesRtspContentLengthAfterRemovingAudio() {
        val body =
            "v=0\r\nm=video 0 RTP/AVP 96\r\na=rtpmap:96 H264/90000\r\n" +
                "m=audio 0 RTP/AVP 96\r\na=rtpmap:96 MPEG4-GENERIC/48000/2\r\n" +
                "a=fmtp:96\r\n"
        val message =
            "RTSP/1.0 200 OK\r\nCSeq: 2\r\nContent-Type: application/sdp\r\n" +
                "Content-Length: ${body.toByteArray(StandardCharsets.UTF_8).size}\r\n\r\n$body"
        var sanitizedCount = 0
        val output = V4RtspSdpInputStream(
            ByteArrayInputStream(message.toByteArray(StandardCharsets.ISO_8859_1)),
        ) {
            sanitizedCount++
        }.readBytes().toString(StandardCharsets.ISO_8859_1)
        val expectedBody =
            "v=0\r\nm=video 0 RTP/AVP 96\r\na=rtpmap:96 H264/90000\r\n"

        assertEquals(1, sanitizedCount)
        assertEquals(
            "RTSP/1.0 200 OK\r\nCSeq: 2\r\nContent-Type: application/sdp\r\n" +
                "Content-Length: ${expectedBody.toByteArray(StandardCharsets.UTF_8).size}\r\n\r\n" +
                expectedBody,
            output,
        )
    }
}
