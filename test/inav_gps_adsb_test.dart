import 'dart:typed_data';

import 'package:agc_flutter/models/inav/inav_adsb_models.dart';
import 'package:agc_flutter/models/inav/inav_serial_port.dart';
import 'package:agc_flutter/providers/inav/gps_provider.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_adsb_block.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';

/// GPS 页 ADSB 块（官方 `gps.html:176-195`）的对账测试。
///
/// 载荷布局来自 `fc_msp.c:1093-1118` / `MSPHelper.js:243-271`；
/// 门控规则来自 `gps.js:616-626`；功能位来自 `io/serial.h:42`。
void main() {
  const callsignLength = 8;

  Uint8List build({
    List<Map<String, Object>> vehicles = const [],
    int slots = 0,
    int vehicleMessages = 0,
    int heartbeatMessages = 0,
    bool truncateLast = false,
  }) {
    final b = BytesBuilder();
    b.addByte(slots);
    b.addByte(callsignLength);
    final head = ByteData(8)
      ..setUint32(0, vehicleMessages, Endian.little)
      ..setUint32(4, heartbeatMessages, Endian.little);
    b.add(head.buffer.asUint8List());

    for (var i = 0; i < vehicles.length; i++) {
      final v = vehicles[i];
      final cs = (v['callsign'] as String).padRight(callsignLength, '\u0000');
      final bytes = cs.codeUnits.take(callsignLength).toList();
      b.add(bytes);
      final tail = ByteData(21)
        ..setUint32(0, v['icao'] as int, Endian.little)
        ..setInt32(4, v['lat'] as int, Endian.little)
        ..setInt32(8, v['lon'] as int, Endian.little)
        ..setInt32(12, v['alt'] as int, Endian.little)
        ..setUint16(16, v['heading'] as int, Endian.little)
        ..setUint8(18, v['tslc'] as int)
        ..setUint8(19, v['emitter'] as int)
        ..setUint8(20, v['ttl'] as int);
      final tailBytes = tail.buffer.asUint8List();
      if (truncateLast && i == vehicles.length - 1) {
        b.add(tailBytes.sublist(0, 10));
      } else {
        b.add(tailBytes);
      }
    }
    return b.takeBytes();
  }

  Map<String, Object> vehicle({
    String callsign = 'TEST123',
    int icao = 0x4840D6,
    int lat = 390000000,
    int lon = 1160000000,
    int alt = 120000,
    int heading = 270,
    int tslc = 0,
    int emitter = 14,
    int ttl = 5,
  }) =>
      {
        'callsign': callsign,
        'icao': icao,
        'lat': lat,
        'lon': lon,
        'alt': alt,
        'heading': heading,
        'tslc': tslc,
        'emitter': emitter,
        'ttl': ttl,
      };

  group('载荷解析', () {
    test('头部两个 u32 计数 + 车辆字段逐项对齐官方', () {
      final s = parseInavAdsbVehicleList(
        build(
          slots: 3,
          vehicleMessages: 1234,
          heartbeatMessages: 5678,
          vehicles: [vehicle()],
        ),
      )!;
      expect(s.vehiclesCount, 3);
      expect(s.callsignLength, callsignLength);
      expect(s.vehiclePacketCount, 1234);
      expect(s.heartbeatPacketCount, 5678);
      // 声明 3 槽但只给了 1 条完整数据 → 只解析 1 条，不抛。
      expect(s.vehicles.length, 1);
      final v = s.vehicles.first;
      expect(v.callsign, 'TEST123');
      expect(v.icao, 0x4840D6);
      expect(v.latE7, 390000000);
      expect(v.latDeg, closeTo(39.0, 1e-6));
      expect(v.lonDeg, closeTo(116.0, 1e-6));
      expect(v.altCm, 120000);
      expect(v.altM, 1200.0);
      expect(v.headingDeg, 270);
      expect(v.emitterType, 14);
      expect(v.emitterName, 'UAV');
      expect(v.ttl, 5);
    });

    test('南半球/西半球坐标按 int32 读（不能当 u32）', () {
      final s = parseInavAdsbVehicleList(
        build(
          slots: 1,
          vehicles: [vehicle(lat: -338000000, lon: -705000000, heading: 90)],
        ),
      )!;
      expect(s.vehicles.single.latDeg, closeTo(-33.8, 1e-6));
      expect(s.vehicles.single.lonDeg, closeTo(-70.5, 1e-6));
    });

    test('呼号去掉 0 填充（官方只保留可打印 ASCII）', () {
      final s = parseInavAdsbVehicleList(
        build(slots: 1, vehicles: [vehicle(callsign: 'AB1')]),
      )!;
      expect(s.vehicles.single.callsign, 'AB1');
    });

    test('ttl=0 或坐标为 0 的空槽位不进可绘制列表', () {
      final s = parseInavAdsbVehicleList(
        build(
          slots: 3,
          vehicles: [
            vehicle(callsign: 'LIVE'),
            vehicle(callsign: 'STALE', ttl: 0),
            vehicle(callsign: 'NOPOS', lat: 0, lon: 0),
          ],
        ),
      )!;
      expect(s.vehicles.length, 3);
      expect(s.trackableVehicles.map((v) => v.callsign).toList(), ['LIVE']);
    });

    test('末条被截断时丢掉该条，前面完整的保留', () {
      final s = parseInavAdsbVehicleList(
        build(
          slots: 2,
          vehicles: [
            vehicle(callsign: 'OK1'),
            vehicle(callsign: 'BAD'),
          ],
          truncateLast: true,
        ),
      )!;
      expect(s.vehicles.map((v) => v.callsign).toList(), ['OK1']);
    });

    test('固件无 USE_ADSB 时回 10 字节全 0（fc_msp.c:1119-1124）', () {
      final s = parseInavAdsbVehicleList(Uint8List(10))!;
      expect(s.vehiclesCount, 0);
      expect(s.callsignLength, 0);
      expect(s.vehiclePacketCount, 0);
      expect(s.heartbeatPacketCount, 0);
      expect(s.vehicles, isEmpty);
    });

    test('载荷不足 10 字节 → null（命令不存在/超时）', () {
      expect(parseInavAdsbVehicleList(Uint8List(9)), isNull);
    });

    test('发射机类型表 20 项，越界回落 No info', () {
      expect(inavAdsbEmitterNames.length, 20);
      expect(inavAdsbEmitterNames[0], 'No info');
      expect(inavAdsbEmitterNames[7], 'Rotorcraft');
      expect(inavAdsbEmitterNames[14], 'UAV');
      expect(inavAdsbEmitterNames[19], 'Pint obstacle');
      final v = parseInavAdsbVehicleList(
        build(slots: 1, vehicles: [vehicle(emitter: 99)]),
      )!
          .vehicles
          .single;
      expect(v.emitterName, 'No info');
    });

    test('呼号为空时用 ICAO 十六进制兜底', () {
      final v = parseInavAdsbVehicleList(
        build(slots: 1, vehicles: [vehicle(callsign: '', icao: 0x4840D6)]),
      )!
          .vehicles
          .single;
      expect(v.displayName, 'ICAO 4840D6');
    });
  });

  group('机型图标（gps.js:46-66）', () {
    test('iconNum 表与官方逐项一致', () {
      expect(inavAdsbEmitterIconNums.length, inavAdsbEmitterNames.length);
      // 官方 ADSB_VEHICLE_TYPE 里几个非「缺省」的映射。
      expect(inavAdsbEmitterIconNums[0], 14); // No info
      expect(inavAdsbEmitterIconNums[1], 1); // Light
      expect(inavAdsbEmitterIconNums[5], 5); // Heavy
      expect(inavAdsbEmitterIconNums[7], 13); // Rotorcraft
      expect(inavAdsbEmitterIconNums[9], 6); // Glider
      expect(inavAdsbEmitterIconNums[11], 15); // Parachute
      expect(inavAdsbEmitterIconNums[14], 8); // UAV
      expect(inavAdsbEmitterIconNums[17], 9); // Surface
      expect(inavAdsbEmitterIconNums[19], 12); // Pint obstacle
      // 官方只有 1..15 号图。
      expect(inavAdsbEmitterIconNums.every((n) => n >= 1 && n <= 15), isTrue);
    });

    test('越界发射机类型回落 14 号「未知机型」图', () {
      final v = parseInavAdsbVehicleList(
        build(slots: 1, vehicles: [vehicle(emitter: 200)]),
      )!
          .vehicles
          .single;
      expect(v.emitterIconNum, 14);
      expect(v.emitterIconAsset, 'assets/images/adsb/adsb_14.png');
    });

    test('14 架机型图标全部随包可读（pubspec 已声明 assets/images/adsb/）', () async {
      for (final n in inavAdsbEmitterIconNums.toSet()) {
        final data = await rootBundle.load('assets/images/adsb/adsb_$n.png');
        expect(data.lengthInBytes, greaterThan(0), reason: 'adsb_$n.png');
      }
    });
  });

  group('悬停浮层（gps.js:436-444）', () {
    test('六行顺序与字段口径照官方', () {
      final v = parseInavAdsbVehicleList(
        build(slots: 1, vehicles: [vehicle()]),
      )!
          .vehicles
          .single;
      final rows = v.tooltipRows;
      expect(rows.map((r) => r.label).toList(),
          ['callsign', 'lat', 'lon', 'ASL', 'heading', 'type']);
      expect(rows[0].value, 'TEST123');
      expect(rows[1].value, '39'); // 390000000 / 1e7，JS 打 39 不是 39.0
      expect(rows[2].value, '116');
      expect(rows[3].value, '1200m'); // altCM / 100
      expect(rows[4].value, '270°');
      expect(rows[5].value, 'UAV');
    });

    test('小数坐标保留原始精度（与 JS Number.toString 一致）', () {
      final v = parseInavAdsbVehicleList(
        build(slots: 1, vehicles: [vehicle(lat: 473977000, lon: -705000000)]),
      )!
          .vehicles
          .single;
      expect(v.tooltipRows[1].value, '47.3977');
      expect(v.tooltipRows[2].value, '-70.5');
    });

    test('inavJsNumber 对整数值不带 .0', () {
      expect(inavJsNumber(39.0), '39');
      expect(inavJsNumber(-70.5), '-70.5');
      expect(inavJsNumber(0.0), '0');
      expect(inavJsNumber(1200.0), '1200');
    });
  });

  group('显示门控（gps.js:616-626）', () {
    test('固件 >= 8.0.0 才显示，7.x 不显示', () {
      expect(inavFirmwareAtLeast('8.0.0', '8.0.0'), isTrue);
      expect(inavFirmwareAtLeast('9.0.0', '8.0.0'), isTrue);
      expect(inavFirmwareAtLeast('8.0.0-RC1', '8.0.0'), isTrue);
      expect(inavFirmwareAtLeast('7.1.2', '8.0.0'), isFalse);
      expect(inavFirmwareAtLeast('8', '8.0.0'), isTrue);
      expect(inavFirmwareAtLeast('10.0.0', '8.0.0'), isTrue);
    });

    test('任一串口配了 TELEMETRY_MAVLINK(1<<8) 才算支持', () {
      InavSerialPort port(int mask) => InavSerialPort(
            identifier: 1,
            functionMask: mask,
            mspBaud: 115200,
            sensorsBaud: 115200,
            telemetryBaud: 115200,
            peripheralsBaud: 115200,
          );
      expect(inavPortsHaveMavlink([port(0x40)]), isFalse); // 只有 MSP
      expect(inavPortsHaveMavlink([port(0x40), port(0x100)]), isTrue);
      expect(inavPortsHaveMavlink([port(0x1FF)]), isTrue);
      expect(inavPortsHaveMavlink(const []), isFalse);
    });
  });

  group('ADSB 计数块', () {
    Widget wrap(Widget child) => MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => MediaQuery(
                data: const MediaQueryData(size: Size(390, 844)),
                child: SizedBox(width: 390, child: child),
              ),
            ),
          ),
        );

    testWidgets('两行计数按官方文案渲染，窄屏不溢出', (tester) async {
      final s = parseInavAdsbVehicleList(
        build(slots: 0, vehicleMessages: 4321, heartbeatMessages: 76),
      )!;
      await tester.pumpWidget(wrap(InavAdsbBlock(status: s)));
      expect(find.text('ADSB'), findsNothing); // 标题条由外层 InavWebSection 提供
      expect(find.text('4321'), findsOneWidget);
      expect(find.text('76'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('未收到数据时显示 0/0（官方初始值）', (tester) async {
      await tester.pumpWidget(wrap(const InavAdsbBlock()));
      expect(find.text('0'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });
  });
}
