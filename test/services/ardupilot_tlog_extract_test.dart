import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:agc_flutter/protocol/mp_style/mavlink_packet_writer.dart';
import 'package:agc_flutter/services/ardupilot_log_pid/ardupilot_pid_log_extractor.dart';
import 'package:agc_flutter/services/ardupilot_log_pid/ardupilot_tlog_parser.dart';
import 'package:flutter_test/flutter_test.dart';

List<int> _beU64(int v) {
  final bd = ByteData(8);
  bd.setUint64(0, v, Endian.big);
  return bd.buffer.asUint8List();
}

List<int> _tlogRecord(int unixUsec, List<int> frame) =>
    <int>[..._beU64(unixUsec), ...frame];

void main() {
  test('parses MP tlog PARAM_VALUE + ATTITUDE + ATTITUDE_TARGET', () async {
    final w = MavlinkPacketWriter(systemId: 1, componentId: 1);
    final base = 1710000000 * 1000000;
    final bytes = <int>[];

    bytes.addAll(_tlogRecord(
      base,
      w.buildFrameV2(
        messageId: 0,
        payload: Uint8List.fromList([1, 3, 81, 5, 0, 0, 0, 3, 3]),
      ),
    ));
    bytes.addAll(_tlogRecord(base + 1000, w.buildParamValue(
      paramId: 'RLL_RATE_P',
      value: 0.14,
      paramType: 9,
    )));
    bytes.addAll(_tlogRecord(base + 2000, w.buildParamValue(
      paramId: 'Q_A_RAT_RLL_P',
      value: 0.18,
      paramType: 9,
    )));

    for (var i = 0; i < 16; i++) {
      final boot = 1000 + i * 20;
      final att = ByteData(28);
      att.setUint32(0, boot, Endian.little);
      att.setFloat32(4, 0.1, Endian.little);
      att.setFloat32(8, 0.05, Endian.little);
      att.setFloat32(12, 0.2, Endian.little);
      att.setFloat32(16, 0.3 + i * 0.01, Endian.little);
      att.setFloat32(20, 0.1, Endian.little);
      att.setFloat32(24, 0.05, Endian.little);
      final tgt = ByteData(37);
      tgt.setUint32(0, boot, Endian.little);
      tgt.setUint8(4, 0);
      for (var q = 0; q < 4; q++) {
        tgt.setFloat32(5 + q * 4, q == 0 ? 1 : 0, Endian.little);
      }
      tgt.setFloat32(21, 0.25, Endian.little);
      tgt.setFloat32(25, 0.08, Endian.little);
      tgt.setFloat32(29, 0.04, Endian.little);
      tgt.setFloat32(33, 0.4, Endian.little);
      bytes.addAll(_tlogRecord(
        base + 10000 + i * 20000,
        w.buildFrameV2(messageId: 83, payload: tgt.buffer.asUint8List()),
      ));
      bytes.addAll(_tlogRecord(
        base + 10100 + i * 20000,
        w.buildFrameV2(messageId: 30, payload: att.buffer.asUint8List()),
      ));
    }

    final dir = await Directory.systemTemp.createTemp('agc_tlog');
    final file = File('${dir.path}${Platform.pathSeparator}sample.tlog');
    await file.writeAsBytes(bytes, flush: true);
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    expect(ArdupilotTlogParser.pathLooksLikeTlog(file.path), isTrue);
    final ext = await ArdupilotPidLogExtractor.extractFromFile(file);
    expect(ext.parms['RLL_RATE_P'], closeTo(0.14, 1e-6));
    expect(ext.parms['Q_A_RAT_RLL_P'], closeTo(0.18, 1e-6));
    expect(ext.isQuadplaneDualRatePid, isTrue);
    expect(ext.rateSamples.length, greaterThanOrEqualTo(10));
    expect(ext.rateSamples.first.desRoll, closeTo(0.25 * 180 / math.pi, 0.2));
    expect(ext.rateFromAttProxy, isFalse);
  });

  test('falls back to ATT proxy when tlog has no ATTITUDE_TARGET', () async {
    final w = MavlinkPacketWriter(systemId: 1, componentId: 1);
    final base = 1710000000 * 1000000;
    final bytes = <int>[];
    for (var i = 0; i < 20; i++) {
      final att = ByteData(28);
      att.setUint32(0, 2000 + i * 50, Endian.little);
      att.setFloat32(4, 0.02 * i, Endian.little);
      att.setFloat32(8, 0.01 * i, Endian.little);
      att.setFloat32(12, 0.03 * i, Endian.little);
      att.setFloat32(16, 0.2, Endian.little);
      att.setFloat32(20, 0.1, Endian.little);
      att.setFloat32(24, 0.05, Endian.little);
      bytes.addAll(_tlogRecord(
        base + i * 50000,
        w.buildFrameV2(messageId: 30, payload: att.buffer.asUint8List()),
      ));
    }
    final dir = await Directory.systemTemp.createTemp('agc_tlog2');
    final file = File('${dir.path}${Platform.pathSeparator}att_only.tlog');
    await file.writeAsBytes(bytes, flush: true);
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    final ext = await ArdupilotPidLogExtractor.extractFromFile(file);
    expect(ext.rateFromAttProxy, isTrue);
    expect(ext.rateSamples.length, greaterThanOrEqualTo(10));
    expect(ext.warnings.any((w) => w.contains('PARAM_VALUE')), isTrue);
  });
}
