import 'package:flutter/foundation.dart';

import 'agc_log.dart';
import 'ble_param_diag.dart';
import 'resource_monitor.dart';
import '../utils/app_text.dart';

/// 飞控参数加载性能监控（仅 Debug）。
class ParamLoadMonitor {
  ParamLoadMonitor._();

  static final ParamLoadMonitor instance = ParamLoadMonitor._();

  static const String _tag = '[PARAM_LOAD_MON]';

  DateTime? _startAt;
  DateTime? _firstParamAt;
  String _connectionLabel = 'unknown';
  int _slowWindowCount = 0;
  int _lastStored = 0;
  double _minWindowRate = double.infinity;
  double _peakWindowRate = 0;

  bool get isActive => _startAt != null;

  void onLoadStart({required String connectionLabel}) {
    if (kReleaseMode) return;
    _startAt = DateTime.now();
    _firstParamAt = null;
    _connectionLabel = connectionLabel;
    _slowWindowCount = 0;
    _lastStored = 0;
    _minWindowRate = double.infinity;
    _peakWindowRate = 0;

    _diag('${AppText.ui('开始 connection=')}${connectionLabel}');
    AgcLog.d('${'⏱️ '}${_tag}${AppText.ui(' 开始拉参 connection=')}${connectionLabel}');
    ResourceMonitor.instance.start(
      context: 'param_load:$connectionLabel',
      interval: const Duration(seconds: 4),
    );
  }

  void onFirstParam() {
    if (kReleaseMode || _startAt == null || _firstParamAt != null) return;
    _firstParamAt = DateTime.now();
    final firstMs = _firstParamAt!.difference(_startAt!).inMilliseconds;
    _diag('${AppText.ui('首个参数 first=')}${firstMs}${'ms'}');
    AgcLog.d('${'⏱️ '}${_tag}${AppText.ui(' 首个 PARAM_VALUE 到达: ')}${firstMs}${'ms'}');
  }

  void onProgress({
    required int stored,
    required double windowRate,
    required double totalRate,
  }) {
    if (kReleaseMode || _startAt == null) return;
    _lastStored = stored;
    if (windowRate < _minWindowRate) _minWindowRate = windowRate;
    if (windowRate > _peakWindowRate) _peakWindowRate = windowRate;

    _diag(
      'progress stored=$stored window=${windowRate.toStringAsFixed(1)}/s '
      'total=${totalRate.toStringAsFixed(1)}/s',
    );
  }

  void onSlowWindow({
    required double windowRate,
    required int stored,
    required String hint,
  }) {
    if (kReleaseMode || _startAt == null) return;
    _slowWindowCount++;
    final rss = ResourceMonitor.instance.snapshot();
    _diag(
      'SLOW#$_slowWindowCount stored=$stored window=${windowRate.toStringAsFixed(1)}/s '
      'rss=${rss['rssMb']}MB peak=${rss['peakRssMb']}MB hint=$hint',
    );
    AgcLog.d(
      '${'⚠️ '}${_tag}${AppText.ui(' 窗口吞吐偏低 stored=')}${stored}${' '}' +
      '${windowRate.toStringAsFixed(1)}${AppText.ui('个/秒 rss=')}${rss['rssMb']}${'MB — '}${hint}',
    );
  }

  void onLoadComplete({
    required int loaded,
    required int totalMs,
    required int? firstParamMs,
    required double avgRate,
  }) {
    if (kReleaseMode) return;
    if (_startAt == null) return;

    final minWin = _minWindowRate.isFinite
        ? _minWindowRate.toStringAsFixed(1)
        : 'n/a';
    final peakWin = _peakWindowRate.toStringAsFixed(1);
    final rss = ResourceMonitor.instance.snapshot();

    _diag(
      '${AppText.ui('完成 loaded=')}${loaded}${' total='}${totalMs}${'ms first='}${firstParamMs ?? -1}${'ms '}' +
      'avg=${avgRate.toStringAsFixed(1)}/s minWin=$minWin peakWin=$peakWin '
      'slowWindows=$_slowWindowCount peakRss=${rss['peakRssMb']}MB',
    );

    AgcLog.d(
      '${'⏱️ '}${_tag}${AppText.ui(' 完成 connection=')}${_connectionLabel}${' loaded='}${loaded}${' '}' +
      'total=${totalMs}ms first=${firstParamMs ?? -1}ms '
      'avg=${avgRate.toStringAsFixed(1)}/s minWin=$minWin/s peakWin=$peakWin/s '
      'slowWindows=$_slowWindowCount peakRss=${rss['peakRssMb']}MB',
    );

    if (totalMs > 60000 || avgRate < 5.0) {
      AgcLog.d(
        '${'⚠️ '}${_tag}${AppText.ui(' 加载偏慢：total=')}${totalMs}${'ms avg='}${avgRate.toStringAsFixed(1)}${'/s '}' +
        'connection=$_connectionLabel（可用 grep $_tag 或 ${BleParamDiag.tag} 排查）',
      );
    }

    ResourceMonitor.instance.stop(reason: 'param_load_done');
    _reset();
  }

  void onLoadAborted({required String reason}) {
    if (kReleaseMode) return;
    if (_startAt == null) return;
    _diag('abort reason=$reason stored=$_lastStored');
    AgcLog.d('${'⚠️ '}${_tag}${AppText.ui(' 中止 reason=')}${reason}${' stored='}${_lastStored}');
    ResourceMonitor.instance.stop(reason: reason);
    _reset();
  }

  void _diag(String message) {
    BleParamDiag.line('$_tag $message');
  }

  void _reset() {
    _startAt = null;
    _firstParamAt = null;
    _connectionLabel = 'unknown';
    _slowWindowCount = 0;
    _lastStored = 0;
    _minWindowRate = double.infinity;
    _peakWindowRate = 0;
  }
}
