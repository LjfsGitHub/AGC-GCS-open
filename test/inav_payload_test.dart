import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:agc_flutter/models/inav/inav_failsafe_config.dart';
import 'package:agc_flutter/models/inav/inav_mission_models.dart';
import 'package:agc_flutter/models/inav/inav_modes_models.dart';
import 'package:agc_flutter/models/inav/inav_serial_port.dart';
import 'package:agc_flutter/models/inav/inav_storage_models.dart';
import 'package:agc_flutter/protocol/msp/msp_frame.dart';
import 'package:agc_flutter/services/inav/blackbox_service.dart';
import 'package:agc_flutter/services/inav/failsafe_service.dart';
import 'package:agc_flutter/services/inav/mission_service.dart';
import 'package:agc_flutter/services/inav/modes_service.dart';
import 'package:agc_flutter/services/inav/ports_service.dart';
import 'package:agc_flutter/services/inav/receiver_service.dart';
import 'package:agc_flutter/services/inav/setup_service.dart';
import 'package:agc_flutter/services/msp/msp_client.dart';

class _RequestRecord {
  final int code;
  final Uint8List payload;
  const _RequestRecord(this.code, this.payload);
}

class _FakeMspClient extends MspClient {
  final Map<int, List<Uint8List>> scriptedResponses;
  final List<_RequestRecord> sent = [];

  _FakeMspClient(this.scriptedResponses) : super();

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
    sent.add(_RequestRecord(code, payload ?? Uint8List(0)));
    final list = scriptedResponses[code];
    final respPayload = (list != null && list.isNotEmpty) ? list.removeAt(0) : Uint8List(0);
    return MspResponse(
      frame: MspFrame(version: version, direction: MspDirection.fromFc, code: code, payload: respPayload, flagV2: flagV2),
      roundTrip: Duration.zero,
    );
  }
}

void main() {
  group('INAV payloads', () {
    test('Ports: decode + encode MSP2_CF_SERIAL_CONFIG', () async {
      // two ports, bytesPerPort=9
      final b = BytesBuilder(copy: false);
      // port0: id=1, functionMask=0x11223344, baudIdx msp=8(115200) sensors=7(57600) telem=8 peripherals=4(9600)
      b.add([1]);
      b.add(Uint8List(4)..buffer.asByteData().setUint32(0, 0x11223344, Endian.little));
      b.add([8, 7, 8, 4]);
      // port1: id=20, functionMask=0, baud idx all 0
      b.add([20]);
      b.add(Uint8List(4)..buffer.asByteData().setUint32(0, 0, Endian.little));
      b.add([0, 0, 0, 0]);

      final fake = _FakeMspClient({0x1009: [b.takeBytes()]});
      final svc = InavPortsService(fake);
      final ports = await svc.loadPorts();

      expect(ports.length, 2);
      expect(ports[0].identifier, 1);
      expect(ports[0].functionMask, 0x11223344);
      expect(ports[0].mspBaud, 115200);
      expect(ports[0].sensorsBaud, 57600);
      expect(ports[0].telemetryBaud, 115200);
      expect(ports[0].peripheralsBaud, 9600);

      expect(ports[1].identifier, 20);

      // encode
      await svc.savePorts([
        ports[0].copyWith(mspBaud: 57600),
        ports[1],
      ]);
      final last = fake.sent.last;
      expect(last.code, 0x100A);
      expect(last.payload.length, 18);
      // port0 msp baud index should be 7 (57600)
      expect(last.payload[5], 7);
    });

    test('Modes: decode slots + encode MSP_SET_MODE_RANGE uses slot index', () async {
      // 3 slots, each 4 bytes
      final payload = Uint8List.fromList([
        1, 0, 16, 20, // slot0 id=1 aux0 start=1300 end=1400
        0, 0, 0, 0, // slot1 empty
        8, 2, 8, 32, // slot2 id=8 aux2 start=1100 end=1700
      ]);
      final fake = _FakeMspClient({34: [payload]});
      final svc = InavModesService(fake);
      final ranges = await svc.loadModeRanges();
      expect(ranges.length, 3);
      expect(ranges[0].slotIndex, 0);
      expect(ranges[0].start, 900 + 16 * 25);
      expect(ranges[2].slotIndex, 2);
      expect(ranges[2].auxChannelIndex, 2);

      await svc.saveModeRanges(ranges);
      // should send 3 requests with payload length 5, first byte = slotIndex
      final setReqs = fake.sent.where((r) => r.code == 35).toList();
      expect(setReqs.length, 3);
      expect(setReqs[0].payload.length, 5);
      expect(setReqs[0].payload[0], 0);
      expect(setReqs[2].payload[0], 2);
    });

    test('Receiver: decode MSP_RX_CONFIG', () async {
      // Build minimal compatible payload following MSPHelper parsing order.
      final bytes = BytesBuilder(copy: false);
      bytes.addByte(2); // serialrx_provider
      bytes.add(Uint8List(2)..buffer.asByteData().setUint16(0, 1900, Endian.little)); // maxcheck
      bytes.add(Uint8List(2)..buffer.asByteData().setUint16(0, 1500, Endian.little)); // midrc
      bytes.add(Uint8List(2)..buffer.asByteData().setUint16(0, 1100, Endian.little)); // mincheck
      bytes.addByte(0); // spektrum bind
      bytes.add(Uint8List(2)..buffer.asByteData().setUint16(0, 900, Endian.little)); // rx_min
      bytes.add(Uint8List(2)..buffer.asByteData().setUint16(0, 2100, Endian.little)); // rx_max
      bytes.add([0, 0, 0, 0]); // bf compat
      bytes.addByte(0); // spirx_protocol
      bytes.add(Uint8List(4)..buffer.asByteData().setUint32(0, 0, Endian.little)); // spirx_id
      bytes.addByte(8); // spirx_channel_count
      bytes.addByte(0); // fpvCamAngle
      bytes.addByte(1); // receiver_type

      final fake = _FakeMspClient({44: [bytes.takeBytes()]});
      final svc = InavReceiverService(fake);
      final cfg = await svc.readRxConfig();
      expect(cfg.serialRxProvider, 2);
      expect(cfg.midRc, 1500);
      expect(cfg.rxMaxUsec, 2100);
      expect(cfg.receiverType, 1);
    });

    test('Setup: decode MSPV2_INAV_STATUS + ANALOG', () async {
      final status = BytesBuilder(copy: false);
      status.add(Uint8List(2)..buffer.asByteData().setUint16(0, 250, Endian.little)); // cycle
      status.add(Uint8List(2)..buffer.asByteData().setUint16(0, 1, Endian.little)); // i2c
      status.add(Uint8List(2)..buffer.asByteData().setUint16(0, 0x00FF, Endian.little)); // sensors
      status.add(Uint8List(2)..buffer.asByteData().setUint16(0, 123, Endian.little)); // cpu
      status.addByte(0x21); // profile=1, battery_profile=2
      status.add(Uint8List(4)..buffer.asByteData().setUint32(0, 0xAABBCCDD, Endian.little)); // armingFlags
      status.add(Uint8List.fromList([0, 0, 0, 0, 0, 0, 0])); // boxmode flags dummy
      status.addByte(0x03); // last byte -> mixer_profile=3

      final analog = BytesBuilder(copy: false);
      analog.addByte(0x21); // full=true, cap=false, state=0, cells=2
      analog.add(Uint8List(2)..buffer.asByteData().setUint16(0, 1234, Endian.little)); // 12.34V
      analog.add(Uint8List(2)..buffer.asByteData().setInt16(0, 250, Endian.little)); // 2.50A
      analog.add(Uint8List(4)..buffer.asByteData().setInt32(0, 12345, Endian.little)); // 123.45W
      analog.add(Uint8List(4)..buffer.asByteData().setInt32(0, 1000, Endian.little)); // mAh
      analog.add(Uint8List(4)..buffer.asByteData().setInt32(0, 2000, Endian.little)); // mWh
      analog.add(Uint8List(4)..buffer.asByteData().setUint32(0, 3000, Endian.little)); // remaining
      analog.addByte(55); // percent
      analog.add(Uint8List(2)..buffer.asByteData().setUint16(0, 900, Endian.little)); // rssi

      final fake = _FakeMspClient({0x2000: [status.takeBytes()], 0x2002: [analog.takeBytes()]});
      final svc = InavSetupService(fake);
      final s = await svc.readStatus();
      final a = await svc.readAnalog();
      expect(s.profile, 1);
      expect(s.batteryProfile, 2);
      expect(s.mixerProfile, 3);
      expect(s.armingFlags, 0xAABBCCDD);
      expect(a.voltageV, closeTo(12.34, 0.001));
      expect(a.currentA, closeTo(2.50, 0.001));
      expect(a.batteryPercent, 55);
      expect(a.rssi, 900);
    });

    test('Failsafe: encode MSP_SET_FAILSAFE_CONFIG length=20', () async {
      final fake = _FakeMspClient({76: [Uint8List(0)]});
      final svc = InavFailsafeService(fake);
      final cfg = InavFailsafeConfig(
        failsafeDelay: 1,
        failsafeOffDelay: 2,
        failsafeThrottle: 1200,
        failsafeKillSwitch: 1,
        failsafeThrottleLowDelay: 3,
        failsafeProcedure: 2,
        failsafeRecoveryDelay: 4,
        failsafeFwRollAngle: 5,
        failsafeFwPitchAngle: 6,
        failsafeFwYawRate: 7,
        failsafeStickMotionThreshold: 8,
        failsafeMinDistance: 9,
        failsafeMinDistanceProcedure: 1,
      );
      await svc.write(cfg);
      final req = fake.sent.last;
      expect(req.code, 76);
      expect(req.payload.length, 20);
      // first two bytes
      expect(req.payload[0], 1);
      expect(req.payload[1], 2);
    });

    test('Blackbox: decode summaries + encode MSP2_SET_BLACKBOX_CONFIG', () async {
      final df = BytesBuilder(copy: false);
      df.addByte(0x03); // ready+supported
      df.add(Uint8List(4)..buffer.asByteData().setUint32(0, 10, Endian.little));
      df.add(Uint8List(4)..buffer.asByteData().setUint32(0, 100, Endian.little));
      df.add(Uint8List(4)..buffer.asByteData().setUint32(0, 20, Endian.little));

      final sd = BytesBuilder(copy: false);
      sd.addByte(0x01);
      sd.addByte(2);
      sd.addByte(3);
      sd.add(Uint8List(4)..buffer.asByteData().setUint32(0, 400, Endian.little));
      sd.add(Uint8List(4)..buffer.asByteData().setUint32(0, 800, Endian.little));

      final bb = BytesBuilder(copy: false);
      bb.addByte(0x01);
      bb.addByte(2);
      bb.add(Uint8List(2)..buffer.asByteData().setUint16(0, 5, Endian.little));
      bb.add(Uint8List(2)..buffer.asByteData().setUint16(0, 6, Endian.little));
      bb.add(Uint8List(4)..buffer.asByteData().setUint32(0, 0x11223344, Endian.little));

      final fake = _FakeMspClient({
        70: [df.takeBytes()],
        79: [sd.takeBytes()],
        0x201A: [bb.takeBytes()],
        0x201B: [Uint8List(0)],
      });
      final svc = InavBlackboxService(fake);
      final d = await svc.readDataflashSummary();
      final s = await svc.readSdcardSummary();
      final c = await svc.readBlackboxConfigV2();
      expect(d.ready, true);
      expect(s.totalSizeKb, 800);
      expect(c?.includeFlags, 0x11223344);

      await svc.writeBlackboxConfigV2(const InavBlackboxConfig(supported: true, device: 1, rateNum: 2, rateDenom: 3, includeFlags: 0x01020304));
      final req = fake.sent.last;
      expect(req.code, 0x201B);
      // 固件只收 9 字节：device(1) + rateNum(2) + rateDenom(2) + flags(4)
      expect(req.payload.length, 9);
      expect(req.payload[0], 1); // device
    });

    test('Mission: encode MSP_SET_WP length=21 and EEPROM save uses [0]', () async {
      final info = Uint8List.fromList([0, 120, 1, 1]);
      final wp = Uint8List(21);
      final bd = ByteData.sublistView(wp);
      bd.setUint8(0, 1);
      bd.setUint8(1, 1);
      bd.setInt32(2, 100000000, Endian.little);
      bd.setInt32(6, 200000000, Endian.little);
      bd.setInt32(10, 300, Endian.little);
      bd.setInt16(14, 1, Endian.little);
      bd.setInt16(16, 2, Endian.little);
      bd.setInt16(18, 3, Endian.little);
      bd.setUint8(20, 0);

      final fake = _FakeMspClient({
        20: [info],
        118: [wp],
        209: [Uint8List(0)],
        19: [Uint8List(0)],
      });

      final svc = InavMissionService(fake);
      final loaded = await svc.loadWaypoints(loadFromEeprom: false);
      expect(loaded.length, 1);

      await svc.saveWaypoints(loaded, saveToEeprom: true);
      final setReq = fake.sent.where((r) => r.code == 209).first;
      expect(setReq.payload.length, 21);
      final saveReq = fake.sent.where((r) => r.code == 19).last;
      expect(saveReq.payload.length, 1);
      expect(saveReq.payload[0], 0);
    });
  });
}

