import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 离线 TTS 的音频播放。
///
/// - Android：解析 WAV 头，把 PCM 直接交给 AudioTrack（MediaPlayer 对 16kHz
///   单声道 WAV 在部分设备上 start() 成功但无声，logcat 还没有错误）。
/// - Windows：写临时 WAV，交给原生 MCI 播放。
class NeuralTtsPlayer {
  NeuralTtsPlayer._();

  static final NeuralTtsPlayer instance = NeuralTtsPlayer._();

  static const MethodChannel _channel =
      MethodChannel('com.agc.groundcontrol/tts_player');

  static const int _wavHeaderSize = 44;

  Completer<void>? _playing;
  File? _currentFile;
  bool _handlerInstalled = false;

  bool get isPlaying => _playing != null && !(_playing?.isCompleted ?? true);

  void _installHandler() {
    if (_handlerInstalled) return;
    _handlerInstalled = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onComplete') {
        _finish();
      }
      return null;
    });
  }

  void _finish() {
    final playing = _playing;
    _playing = null;
    _cleanupFile();
    if (playing != null && !playing.isCompleted) playing.complete();
  }

  void _cleanupFile() {
    final file = _currentFile;
    _currentFile = null;
    if (file == null) return;
    try {
      if (file.existsSync()) file.deleteSync();
    } catch (_) {}
  }

  /// 播放一段 WAV，返回的 Future 在播完（或被 stop）后完成。
  Future<void> playWav(Uint8List wav) async {
    _installHandler();
    await stop();
    if (wav.length <= _wavHeaderSize) return;

    final completer = Completer<void>();
    _playing = completer;
    try {
      final ok = defaultTargetPlatform == TargetPlatform.android
          ? await _playPcmOnAndroid(wav)
          : await _playWavFile(wav);
      if (ok != true) {
        debugPrint('⚠️ [离线TTS] 原生播放未启动');
        _finish();
      }
    } catch (e) {
      debugPrint('⚠️ [离线TTS] 播放失败: $e');
      _finish();
    }
    return completer.future;
  }

  /// 取 WAV 头里的采样率与 PCM 数据，直接灌给 AudioTrack。
  Future<bool?> _playPcmOnAndroid(Uint8List wav) {
    final header = ByteData.sublistView(wav, 0, _wavHeaderSize);
    final sampleRate = header.getUint32(24, Endian.little);
    final pcm = Uint8List.sublistView(wav, _wavHeaderSize);
    debugPrint('🔊 [离线TTS] Android 播放 PCM: ${pcm.length} 字节 @ ${sampleRate}Hz');
    return _channel.invokeMethod<bool>('playPcm', <String, dynamic>{
      'pcm': pcm,
      'sampleRate': sampleRate,
    });
  }

  Future<bool?> _playWavFile(Uint8List wav) async {
    final tempDir = await getTemporaryDirectory();
    final file = File(p.join(
        tempDir.path, 'agc_tts_${DateTime.now().millisecondsSinceEpoch}.wav'));
    await file.writeAsBytes(wav, flush: true);
    _currentFile = file;
    return _channel.invokeMethod<bool>('play', <String, dynamic>{
      'path': file.path,
    });
  }

  Future<void> stop() async {
    final playing = _playing;
    _playing = null;
    try {
      await _channel.invokeMethod<bool>('stop');
    } catch (_) {}
    _cleanupFile();
    if (playing != null && !playing.isCompleted) playing.complete();
  }
}
