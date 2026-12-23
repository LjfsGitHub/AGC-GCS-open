import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/protocol/mavlink_official_parser.dart';

/// 真机回放测试：使用 2026-11-30 从 COM9 ArduPilot 405 飞控采集的原始
/// MAVLink 字节流（20Hz ATTITUDE, autopilot=3 固定翼），验证 G3-1/G3-2：
///   - 方言切换（common→ardupilotmega）后仍能持续解帧
///   - 帧级背压白名单只丢高频遥测帧，关键帧（HEARTBEAT）全保留
void main() {
  final fixture = File('test/fixtures/ardupilot_405_raw.mavlink');
  late List<int> bytes;

  setUpAll(() {
    if (!fixture.existsSync()) {
      fail('缺少真机采集样本: ${fixture.path}');
    }
    bytes = fixture.readAsBytesSync();
  });

  group('真机字节流回放（ArduPilot 405, 20Hz ATTITUDE）', () {
    test('G3-2: 方言切换后解帧数与 pymavlink 基准一致（241 帧 ATTITUDE）', () async {
      final parser = MavlinkOfficialParser();
      var attFrames = 0;
      parser.adapterListener.onAttitudeMessageReceived = () => attFrames++;
      parser.setOnDataUpdatedCallback((_) {});

      // 分块喂入模拟真机 USB 的 chunk 边界（每块 256B），
      // HEARTBEAT 触发方言切换时若 cancel 订阅会丢尾部字节。
      const chunk = 256;
      for (var i = 0; i < bytes.length; i += chunk) {
        final end = (i + chunk < bytes.length) ? i + chunk : bytes.length;
        parser.parseData(bytes.sublist(i, end));
        await Future<void>.delayed(Duration.zero);
      }

      // pymavlink 2.4.50 对同一份字节流解出 241 帧 ATTITUDE。
      // App parser 解帧数与之相等 → 方言切换零丢失。
      expect(attFrames, 241,
          reason: '方言切换不应丢帧，应与 pymavlink 基准一致');
    });

    test('G3-1: 积压时丢高频遥测帧但 HEARTBEAT 关键帧全保留', () async {
      Future<(int, int, int)> run({required int dropLevel}) async {
        final p = MavlinkOfficialParser();
        var att = 0;
        var hb = 0;
        p.adapterListener.onAttitudeMessageReceived = () => att++;
        p.adapterListener.onHeartbeatSeen = (_, __) => hb++;
        p.setOnDataUpdatedCallback((_) {});
        p.frameDropLevel = dropLevel;
        for (var i = 0; i < bytes.length; i += 256) {
          final e = (i + 256 < bytes.length) ? i + 256 : bytes.length;
          p.parseData(bytes.sublist(i, e));
          await Future<void>.delayed(Duration.zero);
        }
        return (att, hb, p.latencyDroppedFrameCount);
      }

      final normal = await run(dropLevel: 0);
      final backlog = await run(dropLevel: 4);

      expect(normal.$1, 241, reason: '正常态 ATTITUDE 应与 pymavlink 基准一致');
      expect(backlog.$1, lessThan(normal.$1),
          reason: '积压时应丢弃高频 ATTITUDE 帧');
      expect(backlog.$2, normal.$2,
          reason: 'HEARTBEAT 是关键帧，任何积压下都必须全保留');
      expect(normal.$3, 0, reason: '正常态不应有帧丢弃');
      expect(backlog.$3, greaterThan(0), reason: '应记录帧级丢弃数');
    });
  });
}
