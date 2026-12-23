package com.agc.groundcontrol

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * 离线 TTS 的音频播放。
 *
 * 合成在 Dart 的常驻 Isolate 里用 sherpa-onnx 完成，这里只负责出声。
 *
 * 用 AudioTrack 直出 PCM 而不是 MediaPlayer + WAV 文件：实测 MediaPlayer
 * 对 16kHz 单声道 WAV 在部分设备上 start() 成功却没有任何声音（logcat 无错），
 * AudioTrack 直接按采样率灌 PCM 最可靠，也便于精确控制播放完成时机。
 */
class TtsPlayerPlugin(private val context: Context) : MethodChannel.MethodCallHandler {

    companion object {
        private const val CHANNEL = "com.agc.groundcontrol/tts_player"
        private const val TAG = "TtsPlayer"
    }

    private var channel: MethodChannel? = null
    private var track: AudioTrack? = null
    private var playingPath: String? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    fun register(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, CHANNEL).also {
            it.setMethodCallHandler(this)
        }
    }

    fun dispose() {
        stopInternal()
        channel?.setMethodCallHandler(null)
        channel = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "playPcm" -> {
                val pcm = call.argument<ByteArray>("pcm")
                val sampleRate = call.argument<Int>("sampleRate") ?: 16000
                if (pcm == null || pcm.isEmpty()) {
                    result.success(false)
                    return
                }
                result.success(playPcm(pcm, sampleRate))
            }
            "play" -> {
                // 兜底：WAV 文件路径（Windows 侧走 MCI，不用这条）
                val path = call.argument<String>("path")
                if (path.isNullOrEmpty()) {
                    result.success(false)
                    return
                }
                result.success(playWavFile(path))
            }
            "stop" -> {
                stopInternal()
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    private fun playPcm(pcm: ByteArray, sampleRate: Int): Boolean {
        stopInternal()
        return try {
            val channelMask = AudioFormat.CHANNEL_OUT_MONO
            val encoding = AudioFormat.ENCODING_PCM_16BIT
            val minBuffer = AudioTrack.getMinBufferSize(sampleRate, channelMask, encoding)
            val bufferSize = maxOf(minBuffer, pcm.size)

            val attributes = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_MEDIA)
                .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                .build()
            val format = AudioFormat.Builder()
                .setEncoding(encoding)
                .setSampleRate(sampleRate)
                .setChannelMask(channelMask)
                .build()

            val audioTrack = AudioTrack(
                attributes,
                format,
                bufferSize,
                AudioTrack.MODE_STATIC,
                AudioManager.AUDIO_SESSION_ID_GENERATE
            )
            val written = audioTrack.write(pcm, 0, pcm.size)
            val volume = audioTrack.setVolume(1.0f)
            val manager = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
            val mediaVolume = manager?.getStreamVolume(AudioManager.STREAM_MUSIC) ?: -1
            android.util.Log.d(
                TAG,
                "AudioTrack write=$written/${pcm.size} sr=$sampleRate " +
                    "state=${audioTrack.state} volRet=$volume streamVol=$mediaVolume"
            )
            if (written <= 0) {
                audioTrack.release()
                android.util.Log.w(TAG, "AudioTrack 写入失败，无法播放")
                return false
            }

            // MODE_STATIC 下用 marker 精确判定播完（16bit 单声道，2 字节一帧）
            val frames = written / 2
            audioTrack.setNotificationMarkerPosition(frames)
            audioTrack.setPlaybackPositionUpdateListener(
                object : AudioTrack.OnPlaybackPositionUpdateListener {
                    override fun onMarkerReached(track: AudioTrack) {
                        android.util.Log.d(TAG, "播放完成")
                        handleFinished(track)
                    }

                    override fun onPeriodicNotification(track: AudioTrack) {}
                },
                mainHandler
            )
            audioTrack.play()
            android.util.Log.d(
                TAG,
                "AudioTrack play state=${audioTrack.playState} " +
                    "durationMs=${written / 2 * 1000 / sampleRate}"
            )
            track = audioTrack
            true
        } catch (e: Exception) {
            android.util.Log.w(TAG, "AudioTrack 播放失败", e)
            false
        }
    }

    /** MediaPlayer 兜底路径（保留给 WAV 文件场景）。 */
    private fun playWavFile(path: String): Boolean {
        stopInternal()
        return try {
            val player = android.media.MediaPlayer()
            player.setDataSource(path)
            player.setOnCompletionListener { handleLegacyFinished(it) }
            player.setOnErrorListener { failed, what, extra ->
                android.util.Log.w(TAG, "MediaPlayer 错误 what=$what extra=$extra")
                handleLegacyFinished(failed)
                true
            }
            player.prepare()
            player.start()
            playingPath = path
            true
        } catch (e: Exception) {
            android.util.Log.w(TAG, "MediaPlayer 播放失败", e)
            deleteQuietly(path)
            false
        }
    }

    private fun handleLegacyFinished(mp: android.media.MediaPlayer) {
        try {
            mp.release()
        } catch (_: Exception) {
        }
        val path = playingPath
        playingPath = null
        path?.let { deleteQuietly(it) }
        notifyComplete()
    }

    private fun handleFinished(finished: AudioTrack) {
        val wasCurrent = track === finished
        if (wasCurrent) track = null
        try {
            finished.stop()
        } catch (_: Exception) {
        }
        try {
            finished.release()
        } catch (_: Exception) {
        }
        if (wasCurrent) {
            notifyComplete()
        }
    }

    private fun notifyComplete() {
        mainHandler.post {
            channel?.invokeMethod("onComplete", mapOf("completed" to true))
        }
    }

    private fun stopInternal() {
        val current = track
        track = null
        try {
            current?.pause()
        } catch (_: Exception) {
        }
        try {
            current?.flush()
        } catch (_: Exception) {
        }
        try {
            current?.release()
        } catch (_: Exception) {
        }
        val path = playingPath
        playingPath = null
        path?.let { deleteQuietly(it) }
    }

    private fun deleteQuietly(path: String) {
        try {
            val file = File(path)
            if (file.exists()) file.delete()
        } catch (_: Exception) {
        }
    }
}
