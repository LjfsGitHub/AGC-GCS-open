import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 单条桌面 SAPI 语音（来自 `ISpVoice::GetVoices`）。
class SapiVoice {
  const SapiVoice({
    required this.name,
    required this.language,
    required this.gender,
    required this.chinese,
  });

  final String name;

  /// LCID 十六进制字符串，例如 `804`（zh-CN）、`409`（en-US）。
  final String language;
  final String gender;
  final bool chinese;

  factory SapiVoice.fromMap(Map<dynamic, dynamic> map) {
    return SapiVoice(
      name: (map['name'] ?? '').toString(),
      language: (map['language'] ?? '').toString(),
      gender: (map['gender'] ?? '').toString(),
      chinese: map['chinese'] == true,
    );
  }
}

/// [SapiTts.probe] 的结果。
class SapiTtsProbe {
  const SapiTtsProbe({
    required this.available,
    required this.voices,
    required this.hasChinese,
    this.selected,
  });

  /// 原生 voice 是否创建成功（sapi.dll 可用且至少有一个 voice）。
  final bool available;
  final List<SapiVoice> voices;

  /// 是否存在中文 voice。只有英文 voice 时中文文本会读不出或读成乱码。
  final bool hasChinese;

  /// 原生侧自动选中的语音名（优先中文）。
  final String? selected;

  static const SapiTtsProbe unavailable = SapiTtsProbe(
    available: false,
    voices: <SapiVoice>[],
    hasChinese: false,
  );
}

/// Windows 桌面 SAPI 语音桥。
///
/// 与 flutter_tts 的区别：flutter_tts 在 Windows 上走 WinRT
/// `Windows.Media.SpeechSynthesis`（OneCore 语音包），精简版/OEM 系统经常
/// 没有该组件；这里直接调 `System32\Speech\Common\sapi.dll` 的 `ISpVoice`，
/// 两套语音彼此独立，互相兜底。
///
/// 原生实现见 `windows/runner/tts_sapi_handler.cpp`。
class SapiTts {
  SapiTts._();

  static const MethodChannel _channel =
      MethodChannel('com.agc.groundcontrol/tts_sapi');

  static Future<SapiTtsProbe>? _probeFuture;
  static void Function(bool speaking)? _stateHandler;
  static bool _handlerInstalled = false;

  /// 播报状态变化回调（false = 播完或被 stop）。原生按 100ms 轮询
  /// `ISpVoice::GetStatus`，连续播报之间的 PURGE 不会误报。
  static void setSpeechStateHandler(void Function(bool speaking)? handler) {
    _stateHandler = handler;
    _installHandler();
  }

  /// 探测一次并缓存结果（原生侧首次调用会启动 STA 工作线程）。
  static Future<SapiTtsProbe> probe() {
    return _probeFuture ??= _runProbe();
  }

  static Future<SapiTtsProbe> _runProbe() async {
    if (defaultTargetPlatform != TargetPlatform.windows) {
      return SapiTtsProbe.unavailable;
    }
    _installHandler();
    try {
      final raw = await _channel
          .invokeMethod<Map<dynamic, dynamic>>('probe')
          .timeout(const Duration(seconds: 6), onTimeout: () => null);
      if (raw == null) return SapiTtsProbe.unavailable;

      final rawVoices = raw['voices'];
      final voices = <SapiVoice>[];
      if (rawVoices is List) {
        for (final item in rawVoices) {
          if (item is Map) voices.add(SapiVoice.fromMap(item));
        }
      }
      final selectedRaw = raw['selected'];
      final selected = selectedRaw is String && selectedRaw.trim().isNotEmpty
          ? selectedRaw.trim()
          : null;
      final probe = SapiTtsProbe(
        available: raw['available'] == true && voices.isNotEmpty,
        voices: voices,
        hasChinese: raw['hasChinese'] == true,
        selected: selected,
      );
      debugPrint('🔧 [SAPI] 探测结果: available=${probe.available}, '
          '中文=${probe.hasChinese}, 选中=${probe.selected}, '
          '共 ${probe.voices.length} 个语音');
      return probe;
    } on MissingPluginException {
      // 非 Windows 构建 / 原生未注册：不重复尝试。
      debugPrint('⚠️ [SAPI] 原生通道未注册');
      return SapiTtsProbe.unavailable;
    } catch (e) {
      debugPrint('⚠️ [SAPI] 探测失败: $e');
      return SapiTtsProbe.unavailable;
    }
  }

  /// 立即播报（会打断上一条）。[rate] 取 SAPI 原生 -10..10，0 为正常语速。
  static Future<bool> speak(String text,
      {int rate = 0, int volume = 100}) async {
    if (text.trim().isEmpty) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('speak', <String, dynamic>{
        'text': text,
        'rate': rate,
        'volume': volume,
      });
      return ok == true;
    } catch (e) {
      debugPrint('⚠️ [SAPI] 播报失败: $e');
      return false;
    }
  }

  static Future<void> stop() async {
    try {
      await _channel.invokeMethod<bool>('stop');
    } catch (e) {
      debugPrint('⚠️ [SAPI] 停止失败: $e');
    }
  }

  static void _installHandler() {
    if (_handlerInstalled) return;
    _handlerInstalled = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onSpeechState') {
        final args = call.arguments;
        final speaking =
            args is Map ? args['speaking'] == true : false;
        _stateHandler?.call(speaking);
      }
      return null;
    });
  }
}
