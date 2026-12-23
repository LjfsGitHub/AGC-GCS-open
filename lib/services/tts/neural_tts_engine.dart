import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

/// 离线神经 TTS：把 sherpa-onnx 的模型加载与合成都放到常驻 Isolate 里，
/// 主 isolate 只做「发文本 → 收 WAV 字节」，避免长句合成把 UI 卡住。
///
/// 模型不随包分发，见 [TtsModelManager]；未安装时本引擎不可用。
class NeuralTtsEngine {
  NeuralTtsEngine._();

  static final NeuralTtsEngine instance = NeuralTtsEngine._();

  Isolate? _isolate;
  SendPort? _sendPort;
  ReceivePort? _receivePort;
  StreamSubscription<dynamic>? _subscription;

  final Map<int, Completer<Uint8List?>> _pending =
      <int, Completer<Uint8List?>>{};
  Completer<void>? _readyCompleter;

  /// 短固定句 WAV 缓存（"已解锁"/"手动模式"/"注意电压"等）。
  /// VITS 每次推理数百毫秒起，飞行告警句高度重复，缓存后近乎零延迟。
  /// 只对短文本缓存：遥测长句含实时数字，命中率极低，放进来只会挤掉有用项。
  static const int _cacheMaxEntries = 48;
  static const int _cacheMaxTextLength = 12;
  final Map<String, Uint8List> _wavCache = <String, Uint8List>{};

  /// fanchen-C 是 187 说话人模型（sid 0..186）。越界 sid 会让 sherpa 抛异常，
  /// 在入队前夹住，避免一条坏请求毁掉整个 worker。
  static const int speakerCount = 187;

  /// 切换音色时清空缓存：key 虽已带 sid 天然隔离，但及时释放上一个音色的
  /// WAV，避免 187 个音色 × 48 条把内存吃满。
  void clearCache() => _wavCache.clear();

  String? _modelDir;
  String? _lastError;
  int _seq = 0;

  bool get isReady => _sendPort != null;
  String? get lastError => _lastError;

  /// 加载模型。重复调用同一目录直接返回；换模型会先卸载旧的。
  Future<bool> load(String modelDirPath) async {
    if (isReady && _modelDir == modelDirPath) return true;
    await unload();

    _lastError = null;
    _modelDir = modelDirPath;
    final ready = Completer<void>();
    _readyCompleter = ready;

    final receivePort = ReceivePort();
    _receivePort = receivePort;
    _subscription = receivePort.listen(_onMessage);

    try {
      _isolate = await Isolate.spawn(
        _ttsIsolateMain,
        <dynamic>[receivePort.sendPort, modelDirPath],
        debugName: 'agc-neural-tts',
        onError: receivePort.sendPort,
        onExit: receivePort.sendPort,
        errorsAreFatal: true,
      );
    } catch (e) {
      _lastError = '启动合成线程失败：$e';
      await unload();
      return false;
    }

    try {
      await ready.future.timeout(const Duration(seconds: 30));
      debugPrint('🔊 [离线TTS] 模型已加载: $modelDirPath');
      return true;
    } on TimeoutException {
      _lastError = '模型加载超时（30 秒）';
    } catch (e) {
      _lastError = '模型加载失败：$e';
    }
    debugPrint('❌ [离线TTS] $_lastError');
    await unload();
    return false;
  }

  /// 合成一句话，返回完整 WAV（16-bit PCM 单声道）字节。
  /// 失败或超时返回 null。
  Future<Uint8List?> synthesize(
    String text, {
    int sid = 0,
    double speed = 1.0,
    Duration timeout = const Duration(seconds: 20),
  }) {
    final port = _sendPort;
    final trimmed = text.trim();
    if (port == null || trimmed.isEmpty) return Future.value(null);

    // sid 决定音色，必须进缓存 key，否则切换音色后短告警句仍读到旧声音。
    final safeSid = sid.clamp(0, speakerCount - 1);
    final cacheKey = speed == 1.0 ? '$safeSid|$trimmed' : null;
    if (cacheKey != null) {
      final cached = _wavCache[cacheKey];
      if (cached != null) {
        debugPrint('🔊 [离线TTS] 命中缓存: sid=$safeSid $trimmed');
        return Future.value(cached);
      }
    }

    final id = ++_seq;
    final completer = Completer<Uint8List?>();
    _pending[id] = completer;
    port.send(<String, dynamic>{
      'type': 'synth',
      'id': id,
      'text': text,
      'sid': safeSid,
      'speed': speed,
    });

    final future = completer.future.timeout(timeout, onTimeout: () {
      _pending.remove(id);
      debugPrint('⚠️ [离线TTS] 合成超时: ${text.length} 字');
      return null;
    });

    if (cacheKey != null && cacheKey.length <= _cacheMaxTextLength) {
      return future.then((wav) {
        if (wav != null) _cacheWav(cacheKey, wav);
        return wav;
      });
    }
    return future;
  }

  /// 写入短句缓存；超过上限淘汰最早插入的条目（简单 FIFO）。
  void _cacheWav(String key, Uint8List wav) {
    if (_wavCache.containsKey(key)) return;
    if (_wavCache.length >= _cacheMaxEntries) {
      _wavCache.remove(_wavCache.keys.first);
    }
    _wavCache[key] = wav;
  }

  Future<void> unload() async {
    for (final completer in _pending.values) {
      if (!completer.isCompleted) completer.complete(null);
    }
    _pending.clear();

    _sendPort?.send(<String, dynamic>{'type': 'quit'});
    _sendPort = null;
    _readyCompleter = null;

    await _subscription?.cancel();
    _subscription = null;
    _receivePort?.close();
    _receivePort = null;

    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
    _modelDir = null;
    _wavCache.clear(); // 换模型后旧 WAV 音色不再匹配
  }

  void _onMessage(dynamic message) {
    if (message is SendPort) {
      _sendPort = message;
      return;
    }
    if (message is List && message.length >= 2 && message[1] is String) {
      // Isolate 未捕获异常（errorsAreFatal 时到达）。
      _lastError = '合成线程异常：${message[0]} ${message[1]}';
      debugPrint('❌ [离线TTS] $_lastError');
      final ready = _readyCompleter;
      if (ready != null && !ready.isCompleted) {
        ready.completeError(StateError(_lastError!));
      }
      return;
    }
    if (message is! Map) return;
    final type = message['type'];
    if (type == 'ready') {
      final ready = _readyCompleter;
      if (ready != null && !ready.isCompleted) ready.complete();
      return;
    }
    if (type == 'error') {
      _lastError = message['message']?.toString();
      final ready = _readyCompleter;
      if (ready != null && !ready.isCompleted) {
        ready.completeError(StateError(_lastError ?? '未知错误'));
      }
      return;
    }
    if (type == 'audio') {
      final id = message['id'];
      if (id is! int) return;
      final completer = _pending.remove(id);
      if (completer == null || completer.isCompleted) return;
      final transferable = message['wav'];
      Uint8List? wav;
      if (transferable is TransferableTypedData) {
        wav = transferable.materialize().asUint8List();
      } else if (transferable is Uint8List) {
        wav = transferable;
      }
      if (wav == null && message['error'] != null) {
        debugPrint('⚠️ [离线TTS] 合成失败: ${message['error']}');
      }
      completer.complete(wav);
    }
  }
}

/// Isolate 入口：加载模型 → 循环接收合成请求。
void _ttsIsolateMain(List<dynamic> args) {
  final SendPort toMain = args[0] as SendPort;
  final String modelDir = args[1] as String;
  final receivePort = ReceivePort();
  toMain.send(receivePort.sendPort);

  sherpa.OfflineTts? tts;
  try {
    sherpa.initBindings();
    final modelPath = _findOnnxModel(modelDir);
    if (modelPath == null) {
      toMain.send(<String, dynamic>{
        'type': 'error',
        'message': '语音包目录里没有 .onnx 模型：$modelDir',
      });
      receivePort.close();
      return;
    }
    final config = sherpa.OfflineTtsConfig(
      model: sherpa.OfflineTtsModelConfig(
        vits: sherpa.OfflineTtsVitsModelConfig(
          model: modelPath,
          lexicon: p.join(modelDir, 'lexicon.txt'),
          tokens: p.join(modelDir, 'tokens.txt'),
          dataDir: p.join(modelDir, 'espeak-ng-data'),
        ),
        numThreads: 2,
        debug: false,
        provider: 'cpu',
      ),
      // 数字 / 日期 / 电话读法：中文告警里 "电压 10.5 伏" 这类文本
      // 不加规则会逐字读成 "一 零 点 五"，加了才像人话。
      ruleFsts: _collectRuleFsts(modelDir),
      ruleFars: '',
      maxNumSentences: 1,
    );
    tts = sherpa.OfflineTts(config);
    toMain.send(<String, dynamic>{'type': 'ready'});
  } catch (e) {
    toMain.send(<String, dynamic>{'type': 'error', 'message': '$e'});
    receivePort.close();
    return;
  }

  receivePort.listen((dynamic message) {
    if (message is! Map) return;
    final type = message['type'];
    if (type == 'quit') {
      try {
        tts?.free();
      } catch (_) {}
      receivePort.close();
      return;
    }
    if (type != 'synth') return;

    final id = message['id'];
    final text = message['text']?.toString() ?? '';
    final speed = (message['speed'] as num?)?.toDouble() ?? 1.0;
    final sid = (message['sid'] as num?)?.toInt() ?? 0;
    try {
      final audio = tts!.generate(text: text, sid: sid, speed: speed);
      final wav = _encodeWav(audio.samples, audio.sampleRate);
      toMain.send(<String, dynamic>{
        'type': 'audio',
        'id': id,
        'wav': TransferableTypedData.fromList(<Uint8List>[wav]),
      });
    } catch (e) {
      toMain.send(<String, dynamic>{
        'type': 'audio',
        'id': id,
        'wav': null,
        'error': '$e',
      });
    }
  });
}

/// 模型目录里找 onnx（文件名各家不同，不能写死）。优先非 int8。
String? _findOnnxModel(String dirPath) {
  try {
    final files = Directory(dirPath)
        .listSync()
        .whereType<File>()
        .where((f) => f.path.toLowerCase().endsWith('.onnx'))
        .toList();
    if (files.isEmpty) return null;
    final fp32 =
        files.where((f) => !f.path.toLowerCase().contains('int8')).toList();
    return (fp32.isNotEmpty ? fp32.first : files.first).path;
  } catch (_) {
    return null;
  }
}

/// 文本正规化规则（数字/日期/电话读法），逗号分隔给 sherpa。
String _collectRuleFsts(String dirPath) {
  try {
    final files = Directory(dirPath)
        .listSync()
        .whereType<File>()
        .where((f) => f.path.toLowerCase().endsWith('.fst'))
        .map((f) => f.path)
        .toList()
      ..sort();
    return files.join(',');
  } catch (_) {
    return '';
  }
}

/// Float32(-1..1) → 16-bit PCM 单声道 WAV。
Uint8List _encodeWav(Float32List samples, int sampleRate) {
  final pcm = Int16List(samples.length);
  for (var i = 0; i < samples.length; i++) {
    var value = samples[i];
    if (value > 1.0) value = 1.0;
    if (value < -1.0) value = -1.0;
    pcm[i] = (value * 32767).round();
  }

  const channels = 1;
  const bitsPerSample = 16;
  final byteRate = sampleRate * channels * bitsPerSample ~/ 8;
  const blockAlign = channels * bitsPerSample ~/ 8;
  final dataSize = pcm.length * 2;

  final header = ByteData(44);
  void writeAscii(int offset, String text) {
    for (var i = 0; i < text.length; i++) {
      header.setUint8(offset + i, text.codeUnitAt(i));
    }
  }

  writeAscii(0, 'RIFF');
  header.setUint32(4, 36 + dataSize, Endian.little);
  writeAscii(8, 'WAVE');
  writeAscii(12, 'fmt ');
  header.setUint32(16, 16, Endian.little);
  header.setUint16(20, 1, Endian.little); // PCM
  header.setUint16(22, channels, Endian.little);
  header.setUint32(24, sampleRate, Endian.little);
  header.setUint32(28, byteRate, Endian.little);
  header.setUint16(32, blockAlign, Endian.little);
  header.setUint16(34, bitsPerSample, Endian.little);
  writeAscii(36, 'data');
  header.setUint32(40, dataSize, Endian.little);

  final output = Uint8List(44 + dataSize);
  output.setRange(0, 44, header.buffer.asUint8List());
  output.setRange(44, 44 + dataSize, pcm.buffer.asUint8List());
  return output;
}
