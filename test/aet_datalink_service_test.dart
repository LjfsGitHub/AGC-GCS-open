import 'dart:convert';

import 'package:agc_flutter/services/aet_datalink_service.dart';
import 'package:agc_flutter/services/connection_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AetDatalinkService maint parsing', () {
    late AetDatalinkService svc;

    setUp(() {
      svc = AetDatalinkService(ConnectionService());
      svc.setActive(true);
    });

    tearDown(() {
      svc.setActive(false);
      svc.dispose();
    });

    test('parses STATUS line with lora= field', () {
      svc.debugIngestMaintLine(
        'STATUS ver=2.2.1 lora=FAST sw=0 ov=0 mode=1 nid=0x12 addr=1 '
        'mask=0x1 enc=0 radio=1 freq=2400.0 sf=0x50 pair=1 pri=1 turn=1 '
        'slot=0 role=0 txf=10 rxf=20 wifi=0 usb=1 ok=100 drop=0',
      );
      final st = svc.status!;
      expect(st.firmwareVersion, '2.2.1');
      expect(st.loraMode, 'FAST');
      expect(st.paired, isTrue);
      expect(st.usbConnected, isTrue);
      expect(st.txFrames, 10);
      expect(st.rxFrames, 20);
    });

    test('extracts STATUS embedded after MAVLink-like prefix', () {
      final junk = List<int>.filled(8, 0xfd);
      final line = utf8.encode(
        'STATUS ver=2.2.0 lora=BALANCED mode=2 usb=1 ok=1 drop=0\n',
      );
      svc.debugIngestBytes([...junk, ...line]);
      expect(svc.status?.firmwareVersion, '2.2.0');
      expect(svc.status?.loraMode, 'BALANCED');
    });

    test('PEERS and VERSION update status fields', () {
      svc.debugIngestMaintLine('VERSION 2.2.1');
      expect(svc.status?.firmwareVersion, '2.2.1');
      svc.debugIngestMaintLine('PEERS count=2 mask=0x3');
      expect(svc.status?.peersSummary, 'PEERS count=2 mask=0x3');
    });

    test('busy only reflects user-initiated commands', () async {
      expect(svc.busy, isFalse);
      final fut = svc.refreshStatus();
      expect(svc.busy, isFalse);
      await fut;
      expect(svc.busy, isFalse);
    });
  });
}
