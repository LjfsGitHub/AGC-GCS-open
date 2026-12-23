import 'dart:typed_data';

import 'package:agc_flutter/models/rid_detected_aircraft.dart';
import 'package:agc_flutter/opendroneid/rid_packed_decoder.dart';
import 'package:agc_flutter/services/rid_observation_merge_service.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _basicIdMessage({
  required String id,
  int version = 1,
  int uaType = 2,
  int idType = RidOdidIdType.serialNumber,
}) {
  final m = Uint8List(25);
  m[0] = version & 0x0f;
  m[1] = ((idType & 0x0f) << 4) | (uaType & 0x0f);
  final bytes = id.codeUnits;
  for (var i = 0; i < bytes.length && i < 20; i++) {
    m[2 + i] = bytes[i];
  }
  return m;
}

Uint8List _locationMessage({
  required double lat,
  required double lon,
  int version = 1,
}) {
  final m = Uint8List(25);
  m[0] = 0x10 | (version & 0x0f);
  final bd = m.buffer.asByteData();
  bd.setInt32(5, (lat * 10000000).round(), Endian.little);
  bd.setInt32(9, (lon * 10000000).round(), Endian.little);
  return m;
}

Uint8List _systemMessage({
  required double opLat,
  required double opLon,
  int version = 1,
}) {
  final m = Uint8List(25);
  m[0] = 0x40 | (version & 0x0f);
  final bd = m.buffer.asByteData();
  bd.setInt32(2, (opLat * 10000000).round(), Endian.little);
  bd.setInt32(6, (opLon * 10000000).round(), Endian.little);
  return m;
}

Uint8List _operatorIdMessage({
  required String id,
  int version = 1,
}) {
  final m = Uint8List(25);
  m[0] = 0x50 | (version & 0x0f);
  final bytes = id.codeUnits;
  for (var i = 0; i < bytes.length && i < 20; i++) {
    m[2 + i] = bytes[i];
  }
  return m;
}

Uint8List _messagePack(List<Uint8List> messages) {
  final n = messages.length;
  final pack = Uint8List(3 + n * 25);
  pack[0] = 0xf1;
  pack[1] = 25;
  pack[2] = n;
  for (var i = 0; i < n; i++) {
    pack.setRange(3 + i * 25, 3 + (i + 1) * 25, messages[i]);
  }
  return pack;
}

RidDetectedAircraft _obs({
  required DateTime t,
  RidBasicIdSlot? basicId1,
  RidBasicIdSlot? basicId2,
  String? operatorId,
  double? operatorLatitude,
  double? operatorLongitude,
  int? rssi,
  String deviceKey = 'AA:BB:CC:DD:EE:FF',
}) {
  return RidDetectedAircraft(
    source: RidObservationSource.ble,
    lastSeen: t,
    deviceKey: deviceKey,
    basicId1: basicId1,
    basicId2: basicId2,
    operatorIdText: operatorId,
    operatorLatitude: operatorLatitude,
    operatorLongitude: operatorLongitude,
    rssi: rssi,
  );
}

void main() {
  group('RID decoder', () {
    test('accepts valid Basic ID and sets displayUasId', () {
      final raw = _basicIdMessage(id: 'DRONE12345');
      final decoded = RidPackedDecoder.instance.decodeBleAstmServiceData(
        raw,
        mac: 'AA:BB:CC:DD:EE:FF',
        rssi: -45,
        receivedAt: DateTime(2026, 1, 1, 10, 0, 0),
      );
      expect(decoded, isNotNull);
      expect(decoded!.displayUasId, 'DRONE12345');
      expect(decoded.basicId1?.idType, RidOdidIdType.serialNumber);
    });

    test('prefers CAA registration idType for displayUasId in message pack', () {
      final pack = _messagePack([
        _basicIdMessage(
          id: 'FD:26:A7:2C:BD:8D',
          idType: RidOdidIdType.serialNumber,
        ),
        _basicIdMessage(
          id: '897096',
          idType: RidOdidIdType.caaRegistrationId,
        ),
        _locationMessage(lat: 31.58, lon: 120.77),
      ]);
      final decoded = RidPackedDecoder.instance.decodeBleAstmServiceData(
        pack,
        mac: 'FD:26:A7:2C:BD:8D',
        rssi: -40,
        receivedAt: DateTime(2026, 1, 1, 10, 0, 0),
      );
      expect(decoded, isNotNull);
      expect(decoded!.displayUasId, '897096');
      expect(decoded.serialBasicId?.uasId, 'FD:26:A7:2C:BD:8D');
      expect(decoded.registrationBasicId?.uasId, '897096');
    });

    test('rejects suspicious short/basic-noise message', () {
      final raw = _basicIdMessage(id: '!!');
      final decoded = RidPackedDecoder.instance.decodeBleAstmServiceData(
        raw,
        mac: 'AA:BB:CC:DD:EE:FF',
        rssi: -55,
        receivedAt: DateTime(2026, 1, 1, 10, 0, 0),
      );
      expect(decoded, isNull);
    });

    test('rejects invalid location coordinates out of WGS84 range', () {
      final raw = _locationMessage(lat: 123.4567, lon: 222.8888);
      final decoded = RidPackedDecoder.instance.decodeBleAstmServiceData(
        raw,
        mac: 'AA:BB:CC:DD:EE:FF',
        rssi: -50,
        receivedAt: DateTime(2026, 1, 1, 10, 0, 0),
      );
      expect(decoded, isNull);
    });
  });

  group('RID merge by MAC', () {
    test('merges dual Basic ID and operator fields into one entry', () {
      final svc =
          RidObservationMergeService(staleTtl: const Duration(seconds: 20));
      final t0 = DateTime(2026, 1, 1, 10, 0, 0);
      const mac = 'FD:26:A7:2C:BD:8D';

      svc.ingest(_obs(
        t: t0,
        basicId1: const RidBasicIdSlot(
          idType: RidOdidIdType.caaRegistrationId,
          uasId: '897096',
        ),
        deviceKey: mac,
      ));
      svc.ingest(_obs(
        t: t0.add(const Duration(milliseconds: 500)),
        basicId1: const RidBasicIdSlot(
          idType: RidOdidIdType.serialNumber,
          uasId: 'FD:26:A7:2C:BD:8D',
        ),
        deviceKey: mac,
      ));
      svc.ingest(_obs(
        t: t0.add(const Duration(seconds: 1)),
        operatorLatitude: 31.587938,
        operatorLongitude: 120.772912,
        operatorId: '897096',
        deviceKey: mac,
      ));

      expect(svc.aircraft.length, 1);
      final a = svc.aircraft.single;
      expect(a.displayUasId, '897096');
      expect(a.serialBasicId?.uasId, 'FD:26:A7:2C:BD:8D');
      expect(a.operatorLatitude, 31.587938);
      expect(a.operatorIdText, '897096');
    });

    test('legacy split frames merge operator GPS onto registration entry', () {
      final svc =
          RidObservationMergeService(staleTtl: const Duration(seconds: 20));
      final t0 = DateTime(2026, 1, 1, 10, 0, 0);
      const mac = 'AA:BB:CC:DD:EE:FF';

      svc.ingest(_obs(
        t: t0,
        basicId1: const RidBasicIdSlot(
          idType: RidOdidIdType.caaRegistrationId,
          uasId: '897096',
        ),
        deviceKey: mac,
      ));
      svc.ingest(_obs(
        t: t0.add(const Duration(milliseconds: 300)),
        operatorLatitude: 31.58,
        operatorLongitude: 120.77,
        deviceKey: mac,
      ));

      expect(svc.aircraft.length, 1);
      expect(svc.aircraft.single.displayUasId, '897096');
      expect(svc.aircraft.single.operatorLatitude, 31.58);
    });

    test('prunes stale entries with ttl', () {
      final svc =
          RidObservationMergeService(staleTtl: const Duration(seconds: 10));
      final t0 = DateTime(2026, 1, 1, 10, 0, 0);
      svc.ingest(_obs(
        t: t0,
        basicId1: const RidBasicIdSlot(
          idType: RidOdidIdType.caaRegistrationId,
          uasId: 'OLD-ID',
        ),
        deviceKey: 'AA:BB:CC:DD:EE:01',
      ));
      svc.ingest(_obs(
        t: t0.add(const Duration(seconds: 12)),
        basicId1: const RidBasicIdSlot(
          idType: RidOdidIdType.caaRegistrationId,
          uasId: 'NEW-ID',
        ),
        deviceKey: 'AA:BB:CC:DD:EE:02',
      ));
      final ids =
          svc.aircraft.map((e) => e.displayUasId).whereType<String>().toList();
      expect(ids, contains('NEW-ID'));
      expect(ids, isNot(contains('OLD-ID')));
    });

    test('basic id slots merge by idType in mergePreferNewer', () {
      final base = _obs(
        t: DateTime(2026, 1, 1, 10, 0, 0),
        basicId1: const RidBasicIdSlot(
          idType: RidOdidIdType.caaRegistrationId,
          uasId: '897096',
        ),
      );
      final incoming = _obs(
        t: DateTime(2026, 1, 1, 10, 0, 1),
        basicId1: const RidBasicIdSlot(
          idType: RidOdidIdType.serialNumber,
          uasId: 'FD:26:A7:2C:BD:8D',
        ),
      );
      final merged = base.mergePreferNewer(incoming);
      expect(merged.registrationBasicId?.uasId, '897096');
      expect(merged.serialBasicId?.uasId, 'FD:26:A7:2C:BD:8D');
    });
  });

  group('RID decoder message pack with system', () {
    test('message pack with location and system decodes operator GPS', () {
      final pack = _messagePack([
        _basicIdMessage(
          id: '897096',
          idType: RidOdidIdType.caaRegistrationId,
        ),
        _locationMessage(lat: 31.58, lon: 120.77),
        _systemMessage(opLat: 31.587938, opLon: 120.772912),
        _operatorIdMessage(id: '897096'),
      ]);
      final decoded = RidPackedDecoder.instance.decodeBleAstmServiceData(
        pack,
        mac: 'AA:BB:CC:DD:EE:FF',
        rssi: -42,
        receivedAt: DateTime(2026, 1, 1, 10, 0, 0),
      );
      expect(decoded, isNotNull);
      expect(decoded!.displayUasId, '897096');
      expect(decoded.operatorLatitude, closeTo(31.587938, 0.0001));
      expect(decoded.operatorIdText, '897096');
    });
  });
}
