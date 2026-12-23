import 'package:agc_flutter/services/video/wfb_link_stats_service.dart';
import 'package:flutter_test/flutter_test.dart';

WfbLinkStats _stats({
  int pAll = 100,
  int decErr = 0,
  int decOk = 95,
  int fecRecovered = 5,
  int lost = 0,
  int bad = 0,
  int overrideCount = 0,
  int outgoing = 0,
  int intervalMs = 500,
  bool running = true,
}) {
  return WfbLinkStats(
    packetsAll: pAll,
    decErr: decErr,
    decOk: decOk,
    fecRecovered: fecRecovered,
    lost: lost,
    bad: bad,
    overrideCount: overrideCount,
    outgoing: outgoing,
    intervalMs: intervalMs,
    running: running,
    sampledAt: DateTime(2026, 11, 11),
  );
}

void main() {
  group('WfbLinkStats.fromMap', () {
    test('解析全部字段并保留窗口长度', () {
      final stats = WfbLinkStats.fromMap(<String, dynamic>{
        'pAll': 240,
        'decErr': 3,
        'decOk': 220,
        'fecRecovered': 7,
        'lost': 10,
        'bad': 2,
        'override': 1,
        'outgoing': 0,
        'intervalMs': 500,
        'running': true,
      });

      expect(stats, isNotNull);
      expect(stats!.packetsAll, 240);
      expect(stats.decErr, 3);
      expect(stats.decOk, 220);
      expect(stats.fecRecovered, 7);
      expect(stats.lost, 10);
      expect(stats.bad, 2);
      expect(stats.overrideCount, 1);
      expect(stats.intervalMs, 500);
      expect(stats.running, isTrue);
    });

    test('缺失字段按 0、缺 intervalMs 回落 500ms、非 Map 返回 null', () {
      final stats = WfbLinkStats.fromMap(<String, dynamic>{'pAll': 12});
      expect(stats!.lost, 0);
      expect(stats.intervalMs, 500);
      expect(stats.running, isFalse);

      expect(WfbLinkStats.fromMap(null), isNull);
      expect(WfbLinkStats.fromMap('nope'), isNull);
    });

    test('num 类型（JSON double）也能取整', () {
      final stats = WfbLinkStats.fromMap(<String, dynamic>{
        'decOk': 10.0,
        'lost': 2.0,
      });
      expect(stats!.decOk, 10);
      expect(stats.lost, 2);
    });
  });

  group('派生指标', () {
    test('丢包率 = lost / (decOk + fecRecovered + lost)', () {
      final stats = _stats(decOk: 90, fecRecovered: 5, lost: 5);
      expect(stats.expected, 100);
      expect(stats.lossRate, closeTo(0.05, 1e-9));
    });

    test('FEC 修复率 = fecRecovered / (decOk + fecRecovered)', () {
      final stats = _stats(decOk: 90, fecRecovered: 10);
      expect(stats.delivered, 100);
      expect(stats.fecRecoveryRate, closeTo(0.10, 1e-9));
    });

    test('无样本窗口不除零', () {
      final empty = _stats(pAll: 0, decOk: 0, fecRecovered: 0, lost: 0);
      expect(empty.lossRate, 0);
      expect(empty.fecRecoveryRate, 0);
      expect(empty.decodeErrorRate, 0);
      expect(empty.hasTraffic, isFalse);
    });

    test('收包速率按窗口长度折算', () {
      expect(_stats(pAll: 240, intervalMs: 500).packetsPerSecond,
          closeTo(480, 1e-9));
      expect(_stats(pAll: 240, intervalMs: 1000).packetsPerSecond,
          closeTo(240, 1e-9));
    });

    test('解密失败占比', () {
      final stats = _stats(pAll: 200, decErr: 5);
      expect(stats.decodeErrorRate, closeTo(0.025, 1e-9));
    });
  });

  group('质量分级', () {
    test('未运行为 unavailable，运行但无包为 idle', () {
      expect(_stats(running: false).quality, WfbLinkQuality.unavailable);
      expect(
        _stats(pAll: 0, decOk: 0, fecRecovered: 0, lost: 0).quality,
        WfbLinkQuality.idle,
      );
    });

    test('阈值边界：丢包 2% / FEC 10% 仍为良好', () {
      // lost=2, decOk=98 -> 2%
      expect(_stats(decOk: 98, fecRecovered: 0, lost: 2).quality,
          WfbLinkQuality.good);
      // fec=10, decOk=90 -> 10%
      expect(_stats(decOk: 90, fecRecovered: 10, lost: 0).quality,
          WfbLinkQuality.good);
    });

    test('丢包 3% 降为一般，超过 8% 为较差', () {
      expect(_stats(decOk: 97, fecRecovered: 0, lost: 3).quality,
          WfbLinkQuality.fair);
      expect(_stats(decOk: 91, fecRecovered: 0, lost: 9).quality,
          WfbLinkQuality.poor);
    });

    test('FEC 修复占比过高也会降级（空口很脏）', () {
      expect(_stats(decOk: 60, fecRecovered: 40, lost: 0).quality,
          WfbLinkQuality.poor);
    });
  });

  group('WfbLinkStatsSmoother', () {
    test('首个样本直接采用，之后按 alpha 混合', () {
      final smoother = WfbLinkStatsSmoother(alpha: 0.3);
      smoother.add(_stats(decOk: 90, fecRecovered: 0, lost: 10));
      expect(smoother.lossRate, closeTo(0.10, 1e-9));

      smoother.add(_stats(decOk: 100, fecRecovered: 0, lost: 0));
      // 0.10 + (0 - 0.10) * 0.3 = 0.07
      expect(smoother.lossRate, closeTo(0.07, 1e-9));
    });

    test('空窗口不衰减，保留上一个有效值', () {
      final smoother = WfbLinkStatsSmoother(alpha: 0.5);
      smoother.add(_stats(decOk: 90, fecRecovered: 0, lost: 10));
      smoother.add(_stats(pAll: 0, decOk: 0, fecRecovered: 0, lost: 0));
      expect(smoother.lossRate, closeTo(0.10, 1e-9));
    });

    test('reset 清空平滑值', () {
      final smoother = WfbLinkStatsSmoother();
      smoother.add(_stats(decOk: 90, fecRecovered: 0, lost: 10));
      smoother.reset();
      expect(smoother.lossRate, isNull);
      expect(smoother.fecRecoveryRate, isNull);
    });
  });
}
