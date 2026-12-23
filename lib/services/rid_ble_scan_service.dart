import 'dart:async';
import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../models/rid_detected_aircraft.dart';
import '../opendroneid/rid_packed_decoder.dart';

/// BLE 扫描 OpenDroneID：Service Data UUID **0xFFFA**（ASTM）为主，Manufacturer **0x085D** 为辅。
class RidBleScanService {
  RidBleScanService._();
  static final RidBleScanService instance = RidBleScanService._();

  /// `flutter_blue_plus` 仅提供 Android / iOS 实现；桌面等会抛 [UnsupportedError]。
  static bool get bleScanPlatformSupported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// F3411 广播用 16-bit UUID 0xFFFA 的 128-bit 形式（与 opendroneid / receiver-android 一致）。
  static final Guid _astmRemoteIdServiceGuid =
      Guid('0000fffa-0000-1000-8000-00805f9b34fb');

  StreamSubscription<List<ScanResult>>? _sub;
  void Function(RidDetectedAircraft aircraft)? onAircraft;

  bool get isScanning => _sub != null;

  Future<void> start() async {
    await stop();
    if (!bleScanPlatformSupported) return;
    try {
      if (await FlutterBluePlus.isSupported == false) return;
    } on UnsupportedError {
      return;
    }
    try {
      await FlutterBluePlus.adapterState
          .where((s) => s == BluetoothAdapterState.on)
          .first
          .timeout(const Duration(seconds: 4));
    } catch (_) {
      return;
    }

    _sub = FlutterBluePlus.scanResults.listen((results) {
      final now = DateTime.now();
      for (final r in results) {
        final mac = r.device.remoteId.str;
        final adv = r.advertisementData;

        // 1) Service Data 0xFFFA + 0x0D（ASTM 主流路径）
        var decodedFromServiceData = false;
        final sd = adv.serviceData;
        if (sd.isNotEmpty) {
          for (final e in sd.entries) {
            if (e.key != _astmRemoteIdServiceGuid) continue;
            final raw = e.value;
            if (raw.isEmpty) continue;
            final rawBytes = raw is Uint8List ? raw : Uint8List.fromList(raw);
            final aircraft = RidPackedDecoder.instance.decodeBleAstmServiceData(
              rawBytes,
              mac: mac,
              rssi: r.rssi,
              receivedAt: now,
            );
            if (aircraft != null) {
              onAircraft?.call(aircraft);
              decodedFromServiceData = true;
            }
          }
        }

        // 2) Manufacturer Specific 0x085D（仅 Service Data 未解码时尝试）
        final md = adv.manufacturerData;
        if (md.isEmpty || decodedFromServiceData) continue;
        for (final e in md.entries) {
          if (e.key != RidPackedDecoder.astmBluetoothCompanyId &&
              e.key != RidPackedDecoder.astmBluetoothCompanyIdSwappedKey) {
            continue;
          }
          final raw = e.value;
          if (raw.isEmpty) continue;
          final rawBytes = raw is Uint8List ? raw : Uint8List.fromList(raw);
          final aircraft = RidPackedDecoder.instance.decodeBleManufacturerData(
            rawBytes,
            mac: mac,
            rssi: r.rssi,
            receivedAt: now,
          );
          if (aircraft != null) {
            onAircraft?.call(aircraft);
          }
        }
      }
    });

    await FlutterBluePlus.startScan(
      androidUsesFineLocation: true,
      continuousUpdates: true,
      continuousDivisor: 2,
    );
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    try {
      await FlutterBluePlus.stopScan();
    } catch (_) {}
  }
}
