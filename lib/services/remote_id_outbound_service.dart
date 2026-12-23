import 'dart:async';

import 'package:dart_mavlink/dialects/ardupilotmega.dart' as ap;
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../protocol/mavlink_command_builder.dart';
import '../providers/telemetry_provider.dart';
import 'connection_service.dart';
import 'remote_id_prefs.dart';
import 'storage_service.dart';

/// Throttled GCS position sample for Remote ID SYSTEM message (live GNSS).
class RemoteIdGcsPosition {
  RemoteIdGcsPosition._();
  static double? latitude;
  static double? longitude;
  static double? altitudeWgs84;
  static double? accuracyM;
  static double? headingDeg;
  static DateTime? updatedAt;

  static void setFromPosition(Position p) {
    latitude = p.latitude;
    longitude = p.longitude;
    altitudeWgs84 = p.altitude;
    accuracyM = p.accuracy;
    headingDeg = p.heading;
    updatedAt = DateTime.now();
  }

  static void setFixed(double lat, double lon, double alt) {
    latitude = lat;
    longitude = lon;
    altitudeWgs84 = alt;
    updatedAt = DateTime.now();
  }

  static void clear() {
    latitude = null;
    longitude = null;
    altitudeWgs84 = null;
    accuracyM = null;
    headingDeg = null;
    updatedAt = null;
  }

  static bool get isFresh {
    final t = updatedAt;
    if (t == null) return false;
    return DateTime.now().difference(t) <= const Duration(seconds: 5);
  }
}

/// Periodic OPEN_DRONE_ID_* outbound (aligned with QGC RemoteIDManager cadence).
class RemoteIdOutboundService {
  RemoteIdOutboundService._();
  static final RemoteIdOutboundService instance = RemoteIdOutboundService._();

  TelemetryProvider? _provider;
  Timer? _timer;
  StreamSubscription<Position>? _positionSubscription;
  final StorageService _storage = StorageService();

  static const double _unknownM = -1000.0;
  static int _timestampSince2019() {
    const epoch2019 = 1546300800; // 2019-01-01 00:00:00 UTC
    final now = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    final v = now - epoch2019;
    if (v < 0) return 0;
    if (v > 0xFFFFFFFF) return 0xFFFFFFFF;
    return v;
  }

  static List<int> _idOrMacZeros() => List<int>.filled(20, 0);

  static List<int> _asciiFixed(String s, int len) {
    final out = List<int>.filled(len, 0);
    var i = 0;
    for (final unit in s.codeUnits) {
      if (i >= len) break;
      if (unit >= 32 && unit < 127) {
        out[i++] = unit;
      }
    }
    return out;
  }

  void bindTelemetryProvider(TelemetryProvider provider) {
    _provider = provider;
  }

  void onTelemetryLinkReady(TelemetryProvider provider) {
    _provider = provider;
    _timer?.cancel();
    _timer =
        Timer.periodic(const Duration(seconds: 1), (_) => unawaited(_tick()));
    _refreshPositionSubscription();
  }

  void onTelemetryLinkClosed() {
    _timer?.cancel();
    _timer = null;
    _positionSubscription?.cancel();
    _positionSubscription = null;
    RemoteIdGcsPosition.clear();
  }

  /// Call when user changes Remote ID prefs from the settings screen.
  void onSettingsChanged() {
    _refreshPositionSubscription();
  }

  void dispose() {
    onTelemetryLinkClosed();
    _provider = null;
  }

  Future<void> _refreshPositionSubscription() async {
    await _storage.init();
    final live = _storage.getBool(RemoteIdPrefsKeys.locationLive, true);
    final send = _storage.getBool(RemoteIdPrefsKeys.sendEnabled, false);
    await _positionSubscription?.cancel();
    _positionSubscription = null;
    if (!live || !send) return;
    final svc = _provider?.connectionService;
    if (svc == null || !svc.isConnected) return;
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return;
      }
      _positionSubscription = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 2,
        ),
      ).listen(
        RemoteIdGcsPosition.setFromPosition,
        onError: (_) {},
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('⚠️ [RemoteID] position stream: $e');
      }
    }
  }

  Future<void> _tick() async {
    final provider = _provider;
    if (provider == null) return;
    final cs = provider.connectionService;
    if (!cs.isConnected) return;
    final proto = provider.currentProtocol;
    if (proto != ProtocolType.mavlink && proto != ProtocolType.mavlink2) {
      return;
    }

    await _storage.init();
    if (!_storage.getBool(RemoteIdPrefsKeys.sendEnabled, false)) return;

    if (_storage.getBool(RemoteIdPrefsKeys.requireArmStatus, true)) {
      if (provider.telemetryData.openDroneIdArmStatus == null) {
        return;
      }
    }

    final fcT = provider.resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fcT.$1;
    final targetComponent = fcT.$2;

    final live = _storage.getBool(RemoteIdPrefsKeys.locationLive, true);
    double opLat;
    double opLon;
    double opAlt;
    int opLocType;
    if (live) {
      if (!RemoteIdGcsPosition.isFresh ||
          RemoteIdGcsPosition.latitude == null ||
          RemoteIdGcsPosition.longitude == null) {
        try {
          final p = await Geolocator.getCurrentPosition(
            desiredAccuracy: LocationAccuracy.medium,
            timeLimit: const Duration(seconds: 2),
          );
          RemoteIdGcsPosition.setFromPosition(p);
        } catch (_) {}
      }
      if (!RemoteIdGcsPosition.isFresh ||
          RemoteIdGcsPosition.latitude == null ||
          RemoteIdGcsPosition.longitude == null) {
        return;
      }
      opLat = RemoteIdGcsPosition.latitude!;
      opLon = RemoteIdGcsPosition.longitude!;
      opAlt = RemoteIdGcsPosition.altitudeWgs84 ?? _unknownM;
      opLocType = ap.mavOdidOperatorLocationTypeLiveGnss;
    } else {
      opLat = _storage.getDouble(RemoteIdPrefsKeys.fixedLat, 0.0);
      opLon = _storage.getDouble(RemoteIdPrefsKeys.fixedLon, 0.0);
      opAlt = _storage.getDouble(RemoteIdPrefsKeys.fixedAlt, _unknownM);
      if (opLat < -90 || opLat > 90 || opLon < -180 || opLon > 180) {
        return;
      }
      opLocType = ap.mavOdidOperatorLocationTypeFixed;
    }

    final ts = _timestampSince2019();
    final sysMsg = ap.OpenDroneIdSystem(
      operatorLatitude: (opLat * 1e7).round(),
      operatorLongitude: (opLon * 1e7).round(),
      areaCeiling: _unknownM,
      areaFloor: _unknownM,
      operatorAltitudeGeo: opAlt,
      timestamp: ts,
      areaCount: 1,
      areaRadius: 0,
      targetSystem: targetSystem,
      targetComponent: targetComponent,
      idOrMac: _idOrMacZeros(),
      operatorLocationType: opLocType,
      classificationType: ap.mavOdidClassificationTypeUndeclared,
      categoryEu: ap.mavOdidCategoryEuUndeclared,
      classEu: ap.mavOdidClassEuUndeclared,
    );
    await MavlinkCommandBuilder.sendMavlinkMessage(cs, sysMsg);

    final uas = _storage.getString(RemoteIdPrefsKeys.uasId) ?? '';
    if (uas.trim().isNotEmpty) {
      final idType = _storage.getInt(
          RemoteIdPrefsKeys.idType, ap.mavOdidIdTypeSerialNumber);
      final uaType = _storage.getInt(
          RemoteIdPrefsKeys.uaType, ap.mavOdidUaTypeHelicopterOrMultirotor);
      final basic = ap.OpenDroneIdBasicId(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        idOrMac: _idOrMacZeros(),
        idType: idType,
        uaType: uaType,
        uasId: _asciiFixed(uas.trim(), 20),
      );
      await MavlinkCommandBuilder.sendMavlinkMessage(cs, basic);
    }

    if (_storage.getBool(RemoteIdPrefsKeys.sendOperator, false)) {
      final oid = _storage.getString(RemoteIdPrefsKeys.operatorId) ?? '';
      if (oid.trim().isNotEmpty) {
        final opMsg = ap.OpenDroneIdOperatorId(
          targetSystem: targetSystem,
          targetComponent: targetComponent,
          idOrMac: _idOrMacZeros(),
          operatorIdType: ap.mavOdidOperatorIdTypeCaa,
          operatorId: _asciiFixed(oid.trim(), 20),
        );
        await MavlinkCommandBuilder.sendMavlinkMessage(cs, opMsg);
      }
    }

    if (_storage.getBool(RemoteIdPrefsKeys.sendSelf, false)) {
      final desc = _storage.getString(RemoteIdPrefsKeys.selfDescription) ?? '';
      if (desc.trim().isNotEmpty) {
        final self = ap.OpenDroneIdSelfId(
          targetSystem: targetSystem,
          targetComponent: targetComponent,
          idOrMac: _idOrMacZeros(),
          descriptionType: ap.mavOdidDescTypeText,
          description: _asciiFixed(desc.trim(), 23),
        );
        await MavlinkCommandBuilder.sendMavlinkMessage(cs, self);
      }
    }
  }
}
