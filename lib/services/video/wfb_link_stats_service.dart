import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// WFB-NG 接收统计的事件通道（Android 端 WfbNgLink 每 500ms 回调一次）。
///
/// 数据来源：`libusb → rtl8812a → wfb-ng Aggregator` 的 8 个窗口计数器，
/// native 在每次回调后 `clear_stats()`，因此这里拿到的是「上一个窗口内」的增量，
/// 不是累计值。
const String kWfbStatsChannelName = 'com.agc.groundcontrol/wfb_stats';

/// 链路质量分级（用于 UI 取色与提示）。
enum WfbLinkQuality {
  /// 拿不到数据（通道不可用 / 图传未启动）。
  unavailable,

  /// 链路在跑，但窗口内没有包（待数据）。
  idle,

  good,
  fair,
  poor,
}

/// 一个采样窗口的接收统计。
@immutable
class WfbLinkStats {
  const WfbLinkStats({
    required this.packetsAll,
    required this.decErr,
    required this.decOk,
    required this.fecRecovered,
    required this.lost,
    required this.bad,
    required this.overrideCount,
    required this.outgoing,
    required this.intervalMs,
    required this.running,
    required this.sampledAt,
  });

  /// 窗口内收到的包总数。
  final int packetsAll;

  /// 解密失败（密钥不匹配/损坏）。
  final int decErr;

  /// 解密成功。
  final int decOk;

  /// 经 FEC 恢复出来的包。
  final int fecRecovered;

  /// 判定丢失的包（序列号空洞）。
  final int lost;

  /// 非法 / 坏包。
  final int bad;

  /// 覆盖 / 重复包。
  final int overrideCount;

  /// 发出的包（地面站通常为 0）。
  final int outgoing;

  /// 采样窗口长度（毫秒）。
  final int intervalMs;

  /// 采样时刻链路是否处于运行态。
  final bool running;

  final DateTime sampledAt;

  /// 成功还原的包数（解密成功 + FEC 恢复）。
  int get delivered => decOk + fecRecovered;

  /// 本窗口「应到包数」的估计：成功 + 丢失。
  int get expected => decOk + fecRecovered + lost;

  /// 丢包率，0..1。无有效样本时返回 0。
  double get lossRate {
    final int total = expected;
    if (total <= 0) return 0;
    return (lost / total).clamp(0.0, 1.0);
  }

  /// FEC 修复占比：恢复包 / 成功还原包，0..1。
  double get fecRecoveryRate {
    final int total = delivered;
    if (total <= 0) return 0;
    return (fecRecovered / total).clamp(0.0, 1.0);
  }

  /// 解密失败占比，0..1。
  double get decodeErrorRate {
    if (packetsAll <= 0) return 0;
    return (decErr / packetsAll).clamp(0.0, 1.0);
  }

  /// 折算成每秒收包数。
  double get packetsPerSecond {
    final int window = intervalMs > 0 ? intervalMs : 500;
    return packetsAll * 1000 / window;
  }

  bool get hasTraffic => packetsAll > 0;

  WfbLinkQuality get quality => classify(
        running: running,
        hasTraffic: hasTraffic,
        lossRate: lossRate,
        fecRecoveryRate: fecRecoveryRate,
      );

  /// 纯函数分级，便于单测与复用（不要改成读实例状态）。
  static WfbLinkQuality classify({
    required bool running,
    required bool hasTraffic,
    required double lossRate,
    required double fecRecoveryRate,
  }) {
    if (!running) return WfbLinkQuality.unavailable;
    if (!hasTraffic) return WfbLinkQuality.idle;
    if (lossRate <= 0.02 && fecRecoveryRate <= 0.10) {
      return WfbLinkQuality.good;
    }
    if (lossRate <= 0.08 && fecRecoveryRate <= 0.30) {
      return WfbLinkQuality.fair;
    }
    return WfbLinkQuality.poor;
  }

  /// 解析平台通道负载；字段缺失按 0 处理，整条不合法返回 null。
  static WfbLinkStats? fromMap(Object? raw) {
    if (raw is! Map) return null;
    int readInt(String key) {
      final Object? value = raw[key];
      if (value is int) return value;
      if (value is num) return value.toInt();
      if (value is bool) return value ? 1 : 0;
      return 0;
    }

    final int pAll = readInt('pAll');
    final int decOk = readInt('decOk');
    final int lost = readInt('lost');
    return WfbLinkStats(
      packetsAll: pAll,
      decErr: readInt('decErr'),
      decOk: decOk,
      fecRecovered: readInt('fecRecovered'),
      lost: lost,
      bad: readInt('bad'),
      overrideCount: readInt('override'),
      outgoing: readInt('outgoing'),
      intervalMs: readInt('intervalMs') > 0 ? readInt('intervalMs') : 500,
      running: raw['running'] == true,
      sampledAt: DateTime.now(),
    );
  }

  @override
  String toString() => 'WfbLinkStats(pAll=$packetsAll, decOk=$decOk, '
      'fec=$fecRecovered, lost=$lost, decErr=$decErr, bad=$bad, '
      'running=$running, loss=${(lossRate * 100).toStringAsFixed(1)}%)';
}

/// 订阅 WFB 统计的流（非 Android 平台返回空流，避免 MissingPluginException）。
Stream<WfbLinkStats> wfbLinkStatsStream() {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
    return const Stream<WfbLinkStats>.empty();
  }
  return const EventChannel(kWfbStatsChannelName)
      .receiveBroadcastStream()
      .map(WfbLinkStats.fromMap)
      .where((WfbLinkStats? stats) => stats != null)
      .cast<WfbLinkStats>()
      .handleError((Object error) {
    debugPrint('⚠️ [WFB统计] 通道异常: $error');
  });
}

/// 把抖动较大的瞬时值做指数平滑，避免界面数字每 500ms 跳变。
class WfbLinkStatsSmoother {
  WfbLinkStatsSmoother({this.alpha = 0.3});

  final double alpha;

  double? _lossRate;
  double? _fecRate;

  double? get lossRate => _lossRate;
  double? get fecRecoveryRate => _fecRate;

  void add(WfbLinkStats stats) {
    if (!stats.hasTraffic) {
      // 窗口内无包时不做衰减，保留上一个有效值，避免界面闪成 0%。
      return;
    }
    _lossRate = _blend(_lossRate, stats.lossRate);
    _fecRate = _blend(_fecRate, stats.fecRecoveryRate);
  }

  void reset() {
    _lossRate = null;
    _fecRate = null;
  }

  double _blend(double? previous, double next) {
    if (previous == null) return next;
    return previous + (next - previous) * alpha;
  }
}
