import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:agc_flutter/models/inav/inav_mission_models.dart';
import 'package:agc_flutter/protocol/msp/msp_frame.dart';
import 'package:agc_flutter/services/inav/mission_service.dart';
import 'package:agc_flutter/services/msp/msp_client.dart';

class _Record {
  final int code;
  final Uint8List payload;
  const _Record(this.code, this.payload);
}

class _FakeMspClient extends MspClient {
  final Map<int, List<Uint8List>> scripted;
  final List<_Record> sent = [];

  _FakeMspClient(this.scripted) : super();

  @override
  Future<MspResponse> request({
    bool allowWhenNonMspProtocol = false,
    required int code,
    Uint8List? payload,
    MspProtocolVersion version = MspProtocolVersion.v2,
    int flagV2 = 0,
    Duration timeout = const Duration(milliseconds: 800),
    int retries = 3,
    bool highPriority = false,
    bool usbMinTimeout = true,
    bool dedupe = true,
  }) async {
    sent.add(_Record(code, payload ?? Uint8List(0)));
    final list = scripted[code];
    final respPayload =
        (list != null && list.isNotEmpty) ? list.removeAt(0) : Uint8List(0);
    return MspResponse(
      frame: MspFrame(
          version: version,
          direction: MspDirection.fromFc,
          code: code,
          payload: respPayload,
          flagV2: flagV2),
      roundTrip: Duration.zero,
    );
  }
}

Uint8List _safehomePayload(int id, bool enabled, int lat, int lon) {
  final b = Uint8List(10);
  final bd = ByteData.sublistView(b);
  bd.setUint8(0, id);
  bd.setUint8(1, enabled ? 1 : 0);
  bd.setInt32(2, lat, Endian.little);
  bd.setInt32(6, lon, Endian.little);
  return b;
}

Uint8List _zonePayload({
  required int id,
  required int type,
  required int shape,
  required int minAlt,
  required int maxAlt,
  required int seaLevelRef,
  required int action,
  required int vertices,
}) {
  final b = Uint8List(14);
  final bd = ByteData.sublistView(b);
  bd.setUint8(0, id);
  bd.setUint8(1, type);
  bd.setUint8(2, shape);
  bd.setInt32(3, minAlt, Endian.little);
  bd.setInt32(7, maxAlt, Endian.little);
  bd.setUint8(11, seaLevelRef);
  bd.setUint8(12, action);
  bd.setUint8(13, vertices);
  return b;
}

Uint8List _vertexPayload(int zone, int vertex, int lat, int lon,
    {int radius = 0, bool circular = false}) {
  final b = Uint8List(circular ? 14 : 10);
  final bd = ByteData.sublistView(b);
  bd.setUint8(0, zone);
  bd.setUint8(1, vertex);
  bd.setInt32(2, lat, Endian.little);
  bd.setInt32(6, lon, Endian.little);
  if (circular) bd.setUint32(10, radius, Endian.little);
  return b;
}

void main() {
  group('Safehome', () {
    test('读满 8 个槽位，且空槽也能解析成 isBlank', () async {
      final responses = <int, List<Uint8List>>{
        0x2038: [
          _safehomePayload(0, true, 123456789, 234567890),
          for (var i = 1; i < InavMissionLimits.maxSafehomes; i++)
            _safehomePayload(i, false, 0, 0),
        ],
      };
      final client = _FakeMspClient(responses);
      final list = await InavMissionService(client).readSafehomes();

      expect(list, hasLength(InavMissionLimits.maxSafehomes));
      expect(list.first.enabled, isTrue);
      expect(list.first.latE7, 123456789);
      expect(list.first.lonDeg, closeTo(23.4567890, 1e-9));
      expect(list.first.isBlank, isFalse);
      expect(list[1].isBlank, isTrue);
      expect(client.sent.map((e) => e.code).toSet(), {0x2038});
      // 编号必须按 0..7 逐个问，编号写在载荷第 0 字节。
      expect([for (final r in client.sent) r.payload[0]], [0, 1, 2, 3, 4, 5, 6, 7]);
    });

    test('单个槽位失败不影响其余槽位（老固件没有 USE_SAFE_HOME）', () async {
      final client = _FakeMspClient({
        0x2038: [Uint8List(0), _safehomePayload(1, true, 1, 2)],
      });
      final list = await InavMissionService(client).readSafehomes();
      expect(list, hasLength(InavMissionLimits.maxSafehomes));
      expect(list[0].enabled, isFalse);
      expect(list[1].enabled, isTrue);
    });

    test('写入载荷固定 10 字节：编号/启用/lat/lon', () async {
      final client = _FakeMspClient({});
      await InavMissionService(client).writeSafehomes(const [
        InavSafehome(index: 2, enabled: true, latE7: -1234567, lonE7: 7654321),
      ]);
      expect(client.sent, hasLength(1));
      final p = client.sent.single.payload;
      expect(p, hasLength(10));
      expect(p[0], 2);
      expect(p[1], 1);
      final bd = ByteData.sublistView(p);
      expect(bd.getInt32(2, Endian.little), -1234567);
      expect(bd.getInt32(6, Endian.little), 7654321);
    });
  });

  group('Geozone', () {
    test('读到空载荷即停止，不再空转 63 次', () async {
      final client = _FakeMspClient({
        0x2210: [
          _zonePayload(
              id: 0,
              type: InavGeozoneType.exclusive,
              shape: InavGeozoneShape.circular,
              minAlt: 0,
              maxAlt: 12000,
              seaLevelRef: 0,
              action: InavGeozoneFenceAction.rth,
              vertices: 1),
          Uint8List(0), // 第二个槽位空 → 结束
        ],
        0x2212: [
          _vertexPayload(0, 0, 100000000, 200000000,
              radius: 5000, circular: true),
        ],
      });

      final zones = await InavMissionService(client).readGeozones();
      expect(zones, hasLength(1));
      expect(zones.single.isCircular, isTrue);
      expect(zones.single.maxAltitude, 12000);
      expect(zones.single.fenceAction, InavGeozoneFenceAction.rth);
      expect(zones.single.radius, 5000);
      expect(zones.single.vertices, hasLength(1));
      // 1 次 zone + 1 次 vertex + 1 次「探到空槽」= 3 次往返
      // （官方固定 63 次，我们按空槽提前收工）。
      expect(client.sent, hasLength(3));
    });

    test('多边形按顶点数逐个读', () async {
      final client = _FakeMspClient({
        0x2210: [
          _zonePayload(
              id: 0,
              type: InavGeozoneType.inclusive,
              shape: InavGeozoneShape.polygon,
              minAlt: 0,
              maxAlt: 0,
              seaLevelRef: 1,
              action: InavGeozoneFenceAction.avoid,
              vertices: 3),
          Uint8List(0),
        ],
        0x2212: [
          _vertexPayload(0, 0, 1, 2),
          _vertexPayload(0, 1, 3, 4),
          _vertexPayload(0, 2, 5, 6),
        ],
      });

      final zones = await InavMissionService(client).readGeozones();
      expect(zones, hasLength(1));
      expect(zones.single.isCircular, isFalse);
      expect(zones.single.vertices.map((v) => v.latE7), [1, 3, 5]);
      expect(zones.single.seaLevelRef, 1);
      // 1 次 zone + 3 次顶点 + 1 次探空槽。
      expect(client.sent, hasLength(5));
    });

    test('圆形写入 14 字节 zone + 14 字节顶点（半径跟在顶点 0 后）', () async {
      final client = _FakeMspClient({});
      await InavMissionService(client).writeGeozones(const [
        InavGeozone(
          index: 0,
          type: InavGeozoneType.inclusive,
          shape: InavGeozoneShape.circular,
          minAltitude: 0,
          maxAltitude: 0,
          seaLevelRef: 0,
          fenceAction: InavGeozoneFenceAction.none,
          vertices: [InavGeozoneVertex(number: 0, latE7: 11, lonE7: 22)],
          radius: 3000,
        ),
      ]);

      expect(client.sent.map((e) => e.code), [0x2211, 0x2213]);
      final zone = client.sent[0].payload;
      expect(zone, hasLength(14));
      // 固件要求圆形写 2 个顶点：顶点 0 + 半径（SET_GEOZONE_VERTEX 里 vertexId+1）。
      expect(zone[13], 2);

      final vertex = client.sent[1].payload;
      expect(vertex, hasLength(14));
      final vbd = ByteData.sublistView(vertex);
      expect(vbd.getInt32(2, Endian.little), 11);
      expect(vbd.getInt32(6, Endian.little), 22);
      expect(vbd.getUint32(10, Endian.little), 3000);
    });

    test('多边形写入按顶点数发 SET_GEOZONE_VERTICE', () async {
      final client = _FakeMspClient({});
      await InavMissionService(client).writeGeozones(const [
        InavGeozone(
          index: 1,
          type: InavGeozoneType.exclusive,
          shape: InavGeozoneShape.polygon,
          minAltitude: 100,
          maxAltitude: 2000,
          seaLevelRef: 0,
          fenceAction: InavGeozoneFenceAction.posHold,
          vertices: [
            InavGeozoneVertex(number: 0, latE7: 1, lonE7: 2),
            InavGeozoneVertex(number: 1, latE7: 3, lonE7: 4),
            InavGeozoneVertex(number: 2, latE7: 5, lonE7: 6),
          ],
          radius: 0,
        ),
      ]);

      expect(client.sent.map((e) => e.code),
          [0x2211, 0x2213, 0x2213, 0x2213]);
      final zone = client.sent[0].payload;
      expect(zone[0], 1);
      expect(zone[13], 3);
      expect(client.sent[2].payload[1], 1); // 顶点编号
    });
  });

  group('FW Approach', () {
    test('读回 15 字节字段顺序：进场高度/降落高度/方向/航向1/航向2/海拔基准', () async {
      final payload = Uint8List(15);
      final bd = ByteData.sublistView(payload);
      bd.setUint8(0, 0);
      bd.setInt32(1, 5000, Endian.little); // approachAlt
      bd.setInt32(5, 1000, Endian.little); // landAlt
      bd.setUint8(9, InavFwApproachDirection.right);
      bd.setInt16(10, 9000, Endian.little); // heading1
      bd.setInt16(12, 18000, Endian.little); // heading2
      bd.setUint8(14, 1);

      final client = _FakeMspClient({
        0x204A: [payload, Uint8List(0)],
      });
      final list = await InavMissionService(client).readFwApproaches();
      expect(list, hasLength(1));
      final a = list.single;
      expect(a.approachAltitude, 5000);
      expect(a.landAltitude, 1000);
      expect(a.direction, InavFwApproachDirection.right);
      expect(a.heading1, 9000);
      expect(a.heading2, 18000);
      expect(a.seaLevelRef, 1);
      expect(a.isBlank, isFalse);
    });

    test('写入载荷 15 字节，编号写在第 0 字节', () async {
      final client = _FakeMspClient({});
      await InavMissionService(client).writeFwApproaches(const [
        InavFwApproach(
          index: 3,
          approachAltitude: 7000,
          landAltitude: 500,
          direction: InavFwApproachDirection.left,
          heading1: -4500,
          heading2: 4500,
          seaLevelRef: 0,
        ),
      ]);
      final p = client.sent.single.payload;
      expect(p, hasLength(15));
      expect(p[0], 3);
      final bd = ByteData.sublistView(p);
      expect(bd.getInt32(1, Endian.little), 7000);
      expect(bd.getInt32(5, Endian.little), 500);
      expect(bd.getUint8(9), InavFwApproachDirection.left);
      expect(bd.getInt16(10, Endian.little), -4500);
      expect(bd.getInt16(12, Endian.little), 4500);
      expect(bd.getUint8(14), 0);
    });

    test('短包（老固件没开 USE_FW_AUTOLAND）直接停，不抛异常', () async {
      final client = _FakeMspClient({0x204A: [Uint8List(0)]});
      expect(await InavMissionService(client).readFwApproaches(), isEmpty);
    });
  });

  group('当前位置', () {
    test('无定位（fix=0）返回 null', () async {
      // MSP_RAW_GPS: fix(1) sats(1) lat(4) lon(4) alt(2) gspeed(1) course(2)
      final payload = Uint8List(15);
      final client = _FakeMspClient({106: [payload]});
      expect(await InavMissionService(client).readCurrentPosition(), isNull);
    });

    test('有定位时解析 E7 坐标', () async {
      final payload = Uint8List(15);
      final bd = ByteData.sublistView(payload);
      bd.setUint8(0, 1);
      bd.setInt32(3, 305000000, Endian.little);
      bd.setInt32(7, -1200000000, Endian.little);
      final client = _FakeMspClient({106: [payload]});
      final pos = await InavMissionService(client).readCurrentPosition();
      expect(pos, isNotNull);
      expect(pos!.latE7, 305000000);
      expect(pos.lonE7, -1200000000);
    });
  });
}
