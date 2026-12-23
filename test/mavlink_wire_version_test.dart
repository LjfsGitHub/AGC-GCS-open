import 'package:dart_mavlink/dialects/common.dart' as common;
import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/protocol/mavlink_command_builder.dart';
import 'package:agc_flutter/protocol/mavlink_wire_version.dart';
import 'package:agc_flutter/protocol/protocol_byte_scorer.dart';
import 'package:agc_flutter/services/connection_service.dart';

void main() {
  group('MAVLink wire version tracking', () {
    test('defaults to v1 until a valid frame is observed, then follows it', () {
      final tracker = MavlinkWireVersionTracker();

      expect(tracker.current, MavlinkWireVersion.unknown);
      expect(tracker.effective, MavlinkWireVersion.v1);

      tracker.observe(MavlinkWireVersion.v2);
      expect(tracker.current, MavlinkWireVersion.v2);
      expect(tracker.effective, MavlinkWireVersion.v2);

      tracker.observe(MavlinkWireVersion.v1);
      expect(tracker.current, MavlinkWireVersion.v1);
      expect(tracker.effective, MavlinkWireVersion.v1);
    });

    test('CRC scorer exposes the version of each valid MAVLink frame', () {
      final scorer = ProtocolByteScorer();
      final message = common.CommandLong(
        targetSystem: 1,
        targetComponent: 1,
        command: 241,
        confirmation: 0,
        param1: 0,
        param2: 0,
        param3: 0,
        param4: 0,
        param5: 1,
        param6: 0,
        param7: 0,
      );

      final v1 = MavlinkCommandBuilder.serializeMavlinkMessage(
        message,
        wireVersion: MavlinkWireVersion.v1,
      );
      final v2 = MavlinkCommandBuilder.serializeMavlinkMessage(
        message,
        wireVersion: MavlinkWireVersion.v2,
      );

      for (final byte in v1) {
        scorer.feed(byte);
      }
      expect(scorer.takeLastMavlinkVersion(), MavlinkWireVersion.v1);

      for (final byte in v2) {
        scorer.feed(byte);
      }
      expect(scorer.takeLastMavlinkVersion(), MavlinkWireVersion.v2);
    });

    test('COMMAND_LONG serialization preserves payload across v1 and v2', () {
      final message = common.CommandLong(
        targetSystem: 1,
        targetComponent: 1,
        command: 42429,
        confirmation: 0,
        param1: 4,
        param2: 0,
        param3: 0,
        param4: 0,
        param5: 0,
        param6: 0,
        param7: 0,
      );

      final v1 = MavlinkCommandBuilder.serializeMavlinkMessage(
        message,
        wireVersion: MavlinkWireVersion.v1,
      );
      final v2 = MavlinkCommandBuilder.serializeMavlinkMessage(
        message,
        wireVersion: MavlinkWireVersion.v2,
      );

      expect(v1.first, 0xFE);
      expect(v2.first, 0xFD);
      expect(v1.length, 41);
      expect(v2.length, 45);
      expect(v1.sublist(6, 39), v2.sublist(10, 43));
    });

    test('ProtocolDetector forwards the observed wire version', () {
      final observed = <MavlinkWireVersion>[];
      final detector = ProtocolDetector(
        onMavlinkWireVersionDetected: observed.add,
      );
      final message = common.CommandLong(
        targetSystem: 1,
        targetComponent: 1,
        command: 241,
        confirmation: 0,
        param1: 0,
        param2: 0,
        param3: 0,
        param4: 0,
        param5: 1,
        param6: 0,
        param7: 0,
      );

      detector.feedData(
        MavlinkCommandBuilder.serializeMavlinkMessage(
          message,
          wireVersion: MavlinkWireVersion.v1,
        ),
      );
      detector.feedData(
        MavlinkCommandBuilder.serializeMavlinkMessage(
          message,
          wireVersion: MavlinkWireVersion.v2,
        ),
      );

      expect(observed, [MavlinkWireVersion.v1, MavlinkWireVersion.v2]);
    });
  });
}
