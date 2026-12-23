import 'dart:async';
import 'dart:io' show Platform, ProcessInfo;

import 'package:flutter/foundation.dart';

import 'agc_log.dart';
import '../utils/app_text.dart';

/// Debug 下监控进程 RSS，用于排查参数加载/UI 卡顿时的内存占用。
class ResourceMonitor {
  ResourceMonitor._();

  static final ResourceMonitor instance = ResourceMonitor._();

  Timer? _timer;
  String? _context;
  int _sampleCount = 0;
  int _peakRssMb = 0;
  int _baselineRssMb = 0;
  bool _backgroundMode = false;

  /// 参数加载等短时高负载场景：固定间隔采样。
  void start({String context = 'general', Duration interval = const Duration(seconds: 5)}) {
    if (kReleaseMode) return;
    _stopTimer();
    _context = context;
    _backgroundMode = false;
    _sampleCount = 0;
    _peakRssMb = 0;
    _baselineRssMb = _currentRssMb();
    _timer = Timer.periodic(interval, (_) => _sample(force: true));
    _sample(force: true);
    AgcLog.d('${AppText.ui('📊 [资源] 开始监控 context=')}${context}${' baseline='}${_baselineRssMb}${'MB'}');
  }

  /// 应用运行期后台采样：仅在内存变化明显时输出，避免刷屏。
  void startBackgroundWatch({Duration interval = const Duration(seconds: 30)}) {
    if (kReleaseMode) return;
    _stopTimer();
    _context = 'background';
    _backgroundMode = true;
    _sampleCount = 0;
    _peakRssMb = 0;
    _baselineRssMb = _currentRssMb();
    _timer = Timer.periodic(interval, (_) => _sample(force: false));
  }

  void stop({String? reason}) {
    if (kReleaseMode) return;
    _stopTimer();
    if (_sampleCount > 0 && _context != null) {
      final delta = _peakRssMb - _baselineRssMb;
      AgcLog.d(
        '${AppText.ui('📊 [资源] 结束监控 context=')}${_context}${' samples='}${_sampleCount}${' '}' +
        'baseline=${_baselineRssMb}MB peak=${_peakRssMb}MB delta=${delta >= 0 ? '+' : ''}$delta MB'
        '${reason != null ? ' reason=$reason' : ''}',
      );
    }
    _context = null;
  }

  Map<String, dynamic> snapshot() {
    final rssMb = _currentRssMb();
    if (rssMb > _peakRssMb) _peakRssMb = rssMb;
    return {
      'rssMb': rssMb,
      'peakRssMb': _peakRssMb,
      'baselineRssMb': _baselineRssMb,
      'context': _context,
    };
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void _sample({required bool force}) {
    if (!kDebugMode) return;
    final rssMb = _currentRssMb();
    if (rssMb < 0) return;
    _sampleCount++;
    if (rssMb > _peakRssMb) _peakRssMb = rssMb;

    if (_backgroundMode) {
      final delta = (rssMb - _baselineRssMb).abs();
      if (delta >= 20) {
        AgcLog.d(
          '${AppText.ui('📊 [资源] background rss=')}${rssMb}${'MB peak='}${_peakRssMb}${'MB '}' +
          '(Δ${rssMb - _baselineRssMb}MB from baseline)',
        );
        _baselineRssMb = rssMb;
      }
      return;
    }

    if (force) {
      AgcLog.d(
        '${AppText.ui('📊 [资源] context=')}${_context}${' rss='}${rssMb}${'MB peak='}${_peakRssMb}${'MB'}',
      );
    }
  }

  int _currentRssMb() {
    try {
      if (Platform.isAndroid ||
          Platform.isIOS ||
          Platform.isMacOS ||
          Platform.isLinux ||
          Platform.isWindows) {
        return (ProcessInfo.currentRss / (1024 * 1024)).round();
      }
    } catch (_) {}
    return -1;
  }
}
