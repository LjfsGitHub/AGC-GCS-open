import 'dart:async';
import 'dart:typed_data';

import 'package:agc_flutter/features/rtk/correction_parser_hub.dart';
import 'package:agc_flutter/features/rtk/receiver_profiles/receiver_profile_service.dart';
import 'package:agc_flutter/features/rtk/rtk_models.dart';
import 'package:agc_flutter/features/rtk/sources/rtk_correction_source.dart';
import 'package:agc_flutter/features/rtk/sources/rtk_source_factory.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('RtkSourceFactory can build all source types', () {
    for (final type in RtkDataSourceType.values) {
      final source = RtkSourceFactory.create(type);
      expect(source, isNotNull);
    }
  });

  test('ReceiverProfileService emits config commands to source', () async {
    final fake = _FakeSource();
    final service = ReceiverProfileService();
    final result = await service.applyProfile(
      type: RtkReceiverType.unicore,
      source: fake,
      fixedBase: false,
      surveyDurationSec: 120,
      surveyAccuracyM: 1.5,
    );
    expect(result.commandCount > 0, isTrue);
    expect(result.successCount, result.commandCount);
    expect(fake.writes, isNotEmpty);
    final merged = String.fromCharCodes(fake.writes.expand((e) => e));
    expect(merged, contains('mode base time 120'));
    expect(merged, contains('saveconfig'));
  });

  test('ReceiverProfileService waits for UBX ACK', () async {
    final fake = _FakeSource(autoAckUbx: true);
    final service = ReceiverProfileService();
    final result = await service.applyProfile(
      type: RtkReceiverType.ublox,
      source: fake,
      fixedBase: false,
      surveyDurationSec: 90,
      surveyAccuracyM: 1.2,
    );
    expect(result.success, isTrue);
    expect(result.commandCount, greaterThan(0));
    expect(fake.writes, isNotEmpty);
  });

  test('ReceiverProfileService retries UBX command when first ACK misses', () async {
    final fake = _FakeSource(autoAckUbx: true, dropFirstAckPerCommand: true);
    final service = ReceiverProfileService();
    final result = await service.applyProfile(
      type: RtkReceiverType.ublox,
      source: fake,
      fixedBase: true,
      surveyDurationSec: 60,
      surveyAccuracyM: 2.0,
    );
    expect(result.success, isTrue);
    expect(fake.writes.length, greaterThan(result.commandCount));
  });

  test('ReceiverProfileService reports failed commands when ACK missing', () async {
    final fake = _FakeSource(autoAckUbx: false);
    final service = ReceiverProfileService();
    final result = await service.applyProfile(
      type: RtkReceiverType.ublox,
      source: fake,
      fixedBase: true,
      surveyDurationSec: 60,
      surveyAccuracyM: 2.0,
      ackRetryCount: 1,
      ackTimeoutMs: 200,
    );
    expect(result.success, isFalse);
    expect(result.failedCommands, isNotEmpty);
    expect(result.successCount, lessThan(result.commandCount));
    expect(result.failures, isNotEmpty);
    expect(
      result.failures
          .any((e) => e.reason == ReceiverProfileFailureReason.ackTimeout),
      isTrue,
    );
  });

  test('CorrectionParserHub decodes RTCM1005 and base position', () {
    final hub = CorrectionParserHub();
    final stats = RtkRuntimeStats();
    BasePosition? base;
    int callbackCount = 0;
    final frame = _buildRtcm1005Frame(
      ecefXM: 6378137.0,
      ecefYM: 0.0,
      ecefZM: 0.0,
    );
    hub.feed(
      frame,
      stats,
      onRtcm: (f, t) {
        callbackCount++;
        expect(t, 1005);
        expect(f, isNotEmpty);
      },
      onBasePosition: (b) => base = b,
    );
    expect(callbackCount, 1);
    expect(stats.rtcmFrames, 1);
    expect(stats.rtcmTypeCounts[1005], 1);
    expect(stats.baseRtcmLastSeenAt, isNotNull);
    expect(base, isNotNull);
    expect(base!.lat.abs() < 0.01, isTrue);
    expect(base!.lon.abs() < 0.01, isTrue);
  });

  test('CorrectionParserHub marks constellation health by RTCM type', () {
    final hub = CorrectionParserHub();
    final stats = RtkRuntimeStats();
    hub.feed(
      _buildRtcmTypeOnlyFrame(1074),
      stats,
      onRtcm: (_, __) {},
      onBasePosition: (_) {},
    );
    hub.feed(
      _buildRtcmTypeOnlyFrame(1084),
      stats,
      onRtcm: (_, __) {},
      onBasePosition: (_) {},
    );
    hub.feed(
      _buildRtcmTypeOnlyFrame(1094),
      stats,
      onRtcm: (_, __) {},
      onBasePosition: (_) {},
    );
    hub.feed(
      _buildRtcmTypeOnlyFrame(1124),
      stats,
      onRtcm: (_, __) {},
      onBasePosition: (_) {},
    );
    expect(stats.gpsRtcmLastSeenAt, isNotNull);
    expect(stats.glonassRtcmLastSeenAt, isNotNull);
    expect(stats.galileoRtcmLastSeenAt, isNotNull);
    expect(stats.beidouRtcmLastSeenAt, isNotNull);
  });
}

class _FakeSource extends RtkCorrectionSource {
  _FakeSource({this.autoAckUbx = false, this.dropFirstAckPerCommand = false});

  final bool autoAckUbx;
  final bool dropFirstAckPerCommand;
  final List<List<int>> writes = <List<int>>[];
  final StreamController<Uint8List> _streamController =
      StreamController<Uint8List>.broadcast();
  final Map<String, int> _writeCountPerCmd = <String, int>{};

  @override
  bool get isRunning => true;

  @override
  Stream<Uint8List> get stream => _streamController.stream;

  @override
  Future<void> start(RtkSourceConfig config) async {}

  @override
  Future<void> stop() async {
    await _streamController.close();
  }

  @override
  Future<void> write(Uint8List data) async {
    writes.add(data);
    if (autoAckUbx && data.length >= 6 && data[0] == 0xB5 && data[1] == 0x62) {
      final cls = data[2];
      final id = data[3];
      final len = data[4] | (data[5] << 8);
      final key = '$cls-$id-$len';
      final count = (_writeCountPerCmd[key] ?? 0) + 1;
      _writeCountPerCmd[key] = count;
      if (dropFirstAckPerCommand && count == 1) {
        return;
      }
      _streamController.add(_buildUbxAck(cls, id));
    }
  }
}

Uint8List _buildRtcm1005Frame({
  required double ecefXM,
  required double ecefYM,
  required double ecefZM,
}) {
  final payloadBits = <int>[];
  void addUnsigned(int value, int bits) {
    for (int i = bits - 1; i >= 0; i--) {
      payloadBits.add((value >> i) & 1);
    }
  }

  void addSigned(int value, int bits) {
    final mask = (1 << bits) - 1;
    addUnsigned(value & mask, bits);
  }

  addUnsigned(1005, 12); // msg id
  addUnsigned(1, 12); // station id
  addUnsigned(0, 6); // ITRF
  addUnsigned(1, 1); // GPS
  addUnsigned(1, 1); // GLO
  addUnsigned(1, 1); // GAL
  addUnsigned(0, 1); // ref station
  addSigned((ecefXM / 0.0001).round(), 38); // X
  addUnsigned(0, 1); // oscillator
  addUnsigned(0, 1); // reserved
  addSigned((ecefYM / 0.0001).round(), 38); // Y
  addUnsigned(0, 2); // quarter cycle indicator
  addSigned((ecefZM / 0.0001).round(), 38); // Z

  final payloadLen = (payloadBits.length + 7) ~/ 8;
  final payload = Uint8List(payloadLen);
  for (int i = 0; i < payloadBits.length; i++) {
    if (payloadBits[i] == 1) {
      payload[i ~/ 8] |= (1 << (7 - (i % 8)));
    }
  }

  final frameNoCrc = BytesBuilder(copy: false)
    ..add([0xD3, (payloadLen >> 8) & 0x03, payloadLen & 0xFF])
    ..add(payload);
  final noCrc = frameNoCrc.toBytes();
  final crc = _crc24q(noCrc);
  final out = BytesBuilder(copy: false)
    ..add(noCrc)
    ..add([(crc >> 16) & 0xFF, (crc >> 8) & 0xFF, crc & 0xFF]);
  return out.toBytes();
}

int _crc24q(Uint8List bytes) {
  int crc = 0;
  for (final b in bytes) {
    crc ^= (b << 16);
    for (int i = 0; i < 8; i++) {
      crc <<= 1;
      if ((crc & 0x1000000) != 0) {
        crc ^= 0x1864CFB;
      }
    }
  }
  return crc & 0xFFFFFF;
}

Uint8List _buildRtcmTypeOnlyFrame(int msgType) {
  final bits = <int>[];
  for (int i = 11; i >= 0; i--) {
    bits.add((msgType >> i) & 1);
  }
  while (bits.length % 8 != 0) {
    bits.add(0);
  }
  final payload = Uint8List(bits.length ~/ 8);
  for (int i = 0; i < bits.length; i++) {
    if (bits[i] == 1) {
      payload[i ~/ 8] |= (1 << (7 - (i % 8)));
    }
  }
  final noCrc = Uint8List.fromList([0xD3, 0x00, payload.length, ...payload]);
  final crc = _crc24q(noCrc);
  return Uint8List.fromList(
      [...noCrc, (crc >> 16) & 0xFF, (crc >> 8) & 0xFF, crc & 0xFF]);
}

Uint8List _buildUbxAck(int cls, int id) {
  final payload = [cls & 0xFF, id & 0xFF];
  final frame = <int>[0xB5, 0x62, 0x05, 0x01, 0x02, 0x00, ...payload];
  var a = 0;
  var b = 0;
  for (var i = 2; i < frame.length; i++) {
    a = (a + frame[i]) & 0xFF;
    b = (b + a) & 0xFF;
  }
  return Uint8List.fromList([...frame, a, b]);
}
