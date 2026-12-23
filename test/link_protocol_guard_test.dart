import 'dart:typed_data';

import 'package:agc_flutter/protocol/msp/msp_frame.dart';
import 'package:agc_flutter/services/connection_service.dart'
    show ProtocolDetector, ProtocolType;
import 'package:agc_flutter/utils/link_protocol_guard.dart';
import 'package:agc_flutter/utils/msp_probe_validation.dart';
import 'package:flutter_test/flutter_test.dart';

/// 守住「ArduPilot(MAVLink) 与 INAV(MSP) 不互相认错」的判定规则。
///
/// 这里的每一条都对应一次真机踩坑：
/// - INAV 首次探测没赶上 → 曾被永久当成 ArduPilot；
/// - 反过来把 AP 标成 INAV → 设备详情页全是 MSP 空数据。
void main() {
  const apHeartbeat = LinkTelemetrySnapshot(
    hasMavlinkHeartbeat: true,
    autopilotType: 3, // MAV_AUTOPILOT_ARDUPILOTMEGA
    systemId: 1,
  );
  const tentativeMavlink = LinkTelemetrySnapshot();

  group('shouldRejectMspCommit：AP 不能被抓成 MSP', () {
    test('已收 HEARTBEAT 的 MAVLink 永久拒绝 MSP（即使探测通过）', () {
      expect(
        LinkProtocolGuard.shouldRejectMspCommit(
          currentProtocol: ProtocolType.mavlink2,
          telemetry: apHeartbeat,
          probePayloadValid: true,
          allowOverrideUnconfirmedMavlink: true,
        ),
        isTrue,
      );
    });

    test('unknown 但已收 AP 心跳 → 拒绝', () {
      expect(
        LinkProtocolGuard.shouldRejectMspCommit(
          currentProtocol: ProtocolType.unknown,
          telemetry: apHeartbeat,
          allowOverrideUnconfirmedMavlink: true,
        ),
        isTrue,
      );
    });

    test('暂定 MAVLink（无 HEARTBEAT）：被动检测不能改判，主动探测可以', () {
      expect(
        LinkProtocolGuard.shouldRejectMspCommit(
          currentProtocol: ProtocolType.mavlink2,
          telemetry: tentativeMavlink,
        ),
        isTrue,
      );
      expect(
        LinkProtocolGuard.shouldRejectMspCommit(
          currentProtocol: ProtocolType.mavlink2,
          telemetry: tentativeMavlink,
          allowOverrideUnconfirmedMavlink: true,
        ),
        isFalse,
      );
    });

    test('探测回包不合法时一律拒绝', () {
      expect(
        LinkProtocolGuard.shouldRejectMspCommit(
          currentProtocol: ProtocolType.unknown,
          telemetry: tentativeMavlink,
          probePayloadValid: false,
          allowOverrideUnconfirmedMavlink: true,
        ),
        isTrue,
      );
    });

    test('静默的 unknown 链路（INAV 典型状态）允许定案 MSP', () {
      expect(
        LinkProtocolGuard.shouldRejectMspCommit(
          currentProtocol: ProtocolType.unknown,
          telemetry: tentativeMavlink,
        ),
        isFalse,
      );
    });

    test('CRSF 快照不会触发 MSP 保护（无心跳）', () {
      expect(
        LinkProtocolGuard.shouldRejectMspCommit(
          currentProtocol: ProtocolType.unknown,
          telemetry: const LinkTelemetrySnapshot(systemId: 0),
        ),
        isFalse,
      );
    });
  });

  group('MSP_API_VERSION 回包校验', () {
    test('正常的 INAV 9.x 回包', () {
      expect(isPlausibleMspApiVersionPayload(Uint8List.fromList([0, 1, 47])),
          isTrue);
      expect(isPlausibleMspApiVersionPayload(Uint8List.fromList([2, 1, 46])),
          isTrue);
    });

    test('结构不合理（全 0 / 越界 / 太短）一律不认', () {
      expect(isPlausibleMspApiVersionPayload(Uint8List(0)), isFalse);
      expect(isPlausibleMspApiVersionPayload(Uint8List.fromList([0, 1])),
          isFalse);
      expect(isPlausibleMspApiVersionPayload(Uint8List.fromList([0, 0, 0])),
          isFalse);
      expect(isPlausibleMspApiVersionPayload(Uint8List.fromList([11, 1, 47])),
          isFalse);
      expect(isPlausibleMspApiVersionPayload(Uint8List.fromList([0, 21, 1])),
          isFalse);
      expect(isPlausibleMspApiVersionPayload(Uint8List.fromList([0, 1, 120])),
          isFalse);
    });
  });

  group('MSP 帧解析必须校验校验和', () {
    test('MAVLink 噪声里凑出的 \$M> + code=1，只要校验和不对就不认', () {
      final parser = MspFrameParser();
      // $M> len=3 code=1 payload=[0,1,47] + 故意写错的 XOR 校验
      final bogus = <int>[
        0x24, 0x4D, 0x3E, 0x03, 0x01, 0x00, 0x01, 0x2F, //
        0x00, // 正确校验应为其它值，这里故意给 0
      ];
      final frames = parser.feed(Uint8List.fromList(bogus));
      expect(frames.where((f) => f.code == 1), isEmpty);
    });

    test('校验和正确时才认，且能读到 API 版本', () {
      final parser = MspFrameParser();
      // 用编码器生成一帧合法的 fromFc 响应：直接构造 v1 回包
      const payload = <int>[0, 1, 47];
      final xor = <int>[3, 1, ...payload].fold<int>(0, (a, b) => a ^ b);
      final frame = <int>[
        0x24, 0x4D, 0x3E, 0x03, 0x01, ...payload, xor, //
      ];
      final frames = parser.feed(Uint8List.fromList(frame));
      final api = frames.where((f) => f.code == 1).toList();
      expect(api, hasLength(1));
      expect(api.first.direction, MspDirection.fromFc);
      expect(isPlausibleMspApiVersionPayload(api.first.payload), isTrue);
    });
  });

  group('被动 MSP 检测需要 3 帧，避免 AP 流里的零散 \$M> 误判', () {
    test('两帧不定案，第三帧才定案', () {
      final hits = <ProtocolType>[];
      final detector = ProtocolDetector(onProtocolDetected: hits.add);
      // 只统计飞控→地面站方向（$M>），$M< 是本机探测发包，不能计入。
      detector.feedData(<int>[0x24, 0x4D, 0x3C]);
      detector.feedData(<int>[0x24, 0x4D, 0x3E]);
      detector.feedData(<int>[0x24, 0x4D, 0x3E]);
      expect(hits, isEmpty);
      detector.feedData(<int>[0x24, 0x4D, 0x3E]);
      expect(hits, contains(ProtocolType.msp));
    });
  });
}
