import 'dart:math' as math;

import '../../models/telemetry_data.dart';
import 'uom_config.dart';

class UomRidBuildResult {
  const UomRidBuildResult({
    required this.items,
    required this.flightTimestampMs,
    required this.unknownRatio,
  });

  final Map<int, List<int>> items;
  final int flightTimestampMs;
  final double unknownRatio;
}

class UomRidMapper {
  static const List<int> _requiredIds = <int>[
    1,
    2,
    4,
    5,
    6,
    7,
    8,
    9,
    10,
    13,
    15,
    16,
    17,
    18,
    19,
    20,
    21,
  ];

  UomRidBuildResult build(TelemetryData telemetry, UomConfig config) {
    final int flightTsMs = telemetry.systemTimeUnix > 0
        ? telemetry.systemTimeUnix * 1000
        : telemetry.lastUpdate.millisecondsSinceEpoch;
    final Set<int> selected = <int>{
      ..._requiredIds,
      ...config.enabledOptionalFields
    };

    final Map<int, List<int>> mapped = <int, List<int>>{};
    int unknownCount = 0;
    int unknownCapable = 0;

    List<int> markUnknown() {
      unknownCount += 1;
      return const <int>[];
    }

    // 001 唯一产品识别码：优先 flightControllerId，固定 20 字节 ASCII。
    mapped[1] = _asciiFixed(telemetry.flightControllerId ?? '', 20);

    // 002 实名登记标志：取最后 8 位，不足补 NULL。
    mapped[2] = _asciiFixed(_takeLast(config.registrationMark, 8), 8);

    // 003 运行类别（可选）
    if (selected.contains(3)) {
      mapped[3] = <int>[config.operationCategory.clamp(0, 15)];
    }

    // 004 无人机分类。
    mapped[4] = <int>[config.aircraftCategory.clamp(0, 15)];

    // 005 遥控站位置类型。
    mapped[5] = <int>[config.rcPositionType.clamp(0, 15)];

    // 006 遥控站位置：当前没有独立 GCS GNSS，先复用航空器位置。
    unknownCapable += 1;
    final rcPos =
        _encodeLonLatOrUnknown(telemetry.longitude, telemetry.latitude);
    if (_isAllFF(rcPos)) {
      markUnknown();
    }
    mapped[6] = rcPos;

    // 007 遥控站高度。
    unknownCapable += 1;
    final rcAlt = _encodeOffset2Bytes(
      telemetry.altitudeM,
      offset: 1000,
      scale: 2,
      unknownIfNaN: true,
    );
    if (_isAllZero(rcAlt)) {
      markUnknown();
    }
    mapped[7] = rcAlt;

    // 008 无人机位置。
    unknownCapable += 1;
    final uavPos =
        _encodeLonLatOrUnknown(telemetry.longitude, telemetry.latitude);
    if (_isAllFF(uavPos)) {
      markUnknown();
    }
    mapped[8] = uavPos;

    // 009 航迹角。
    unknownCapable += 1;
    final course = telemetry.courseOverGround > 0
        ? telemetry.courseOverGround
        : (telemetry.heading / 100.0);
    final courseEncoded =
        _encodeUint16ScaledOrUnknown(course, scale: 10, max: 3599);
    if (_isAllFF(courseEncoded)) {
      markUnknown();
    }
    mapped[9] = courseEncoded;

    // 010 地速。
    unknownCapable += 1;
    final speedEncoded = _encodeUint16ScaledOrUnknown(telemetry.groundSpeed,
        scale: 10, max: 65534);
    if (_isAllFF(speedEncoded)) {
      markUnknown();
    }
    mapped[10] = speedEncoded;

    if (selected.contains(11)) {
      mapped[11] = _encodeOffset2Bytes(
        telemetry.relativeAltitudeM,
        offset: 9000,
        scale: 2,
        unknownIfNaN: true,
      );
    }

    if (selected.contains(12)) {
      mapped[12] = _encodeVerticalSpeedByte(telemetry.vz);
    }

    // 013 大地高度。
    unknownCapable += 1;
    mapped[13] = _encodeOffset2Bytes(
      telemetry.altitudeM,
      offset: 1000,
      scale: 2,
      unknownIfNaN: true,
    );

    if (selected.contains(14)) {
      mapped[14] = _encodeOffset2Bytes(
        telemetry.altitudeM,
        offset: 1000,
        scale: 2,
        unknownIfNaN: true,
      );
    }

    // 015 运行状态。
    mapped[15] = <int>[telemetry.isArmed ? 2 : 1];

    // 016 坐标系。
    mapped[16] = <int>[config.coordSystemType.clamp(0, 15)];

    // 017/018/019 精度，优先根据 EPH/EPV 和速度估算。
    mapped[17] = <int>[_horizontalAccuracyCode(telemetry.gpsEph)];
    mapped[18] = <int>[_verticalAccuracyCode(telemetry.gpsEpv)];
    mapped[19] = <int>[
      _speedAccuracyCode(telemetry.groundSpeed, telemetry.gpsEph)
    ];

    // 020 时间戳（6字节小端，ms）
    mapped[20] = _encodeUInt48LE(flightTsMs);

    // 021 时间戳精度（默认 <=0.5s）。
    mapped[21] = const <int>[1];

    final ratio = unknownCapable <= 0 ? 0.0 : unknownCount / unknownCapable;
    return UomRidBuildResult(
      items: mapped,
      flightTimestampMs: flightTsMs,
      unknownRatio: ratio,
    );
  }

  List<int> _asciiFixed(String value, int len) {
    final raw = value.trim().codeUnits.where((int c) => c <= 0x7F).toList();
    if (raw.length >= len) {
      return raw.sublist(0, len);
    }
    return <int>[...raw, ...List<int>.filled(len - raw.length, 0)];
  }

  List<int> _encodeLonLatOrUnknown(double lon, double lat) {
    final bad = lon.isNaN || lat.isNaN || lon.abs() > 180 || lat.abs() > 90;
    if (bad) {
      return List<int>.filled(8, 0xFF);
    }
    final lonScaled = (lon * 1e7).round();
    final latScaled = (lat * 1e7).round();
    return <int>[
      ..._encodeInt32LE(lonScaled),
      ..._encodeInt32LE(latScaled),
    ];
  }

  List<int> _encodeOffset2Bytes(
    double value, {
    required int offset,
    required int scale,
    required bool unknownIfNaN,
  }) {
    if (value.isNaN && unknownIfNaN) {
      return const <int>[0x00, 0x00];
    }
    final encoded = ((value + offset) * scale).round().clamp(0, 0xFFFF);
    return _encodeUint16LE(encoded);
  }

  List<int> _encodeUint16ScaledOrUnknown(
    double value, {
    required int scale,
    required int max,
  }) {
    if (value.isNaN || value < 0) {
      return const <int>[0xFF, 0xFF];
    }
    final encoded = (value * scale).floor();
    if (encoded > max) {
      return const <int>[0xFF, 0xFF];
    }
    return _encodeUint16LE(encoded);
  }

  List<int> _encodeVerticalSpeedByte(double vzNed) {
    if (vzNed.isNaN) return const <int>[0xFF];
    final isDescending = vzNed > 0;
    final absSpeed = vzNed.abs();
    final mag = (absSpeed * 2).round().clamp(0, 0x7F);
    return <int>[(isDescending ? 0x80 : 0x00) | mag];
  }

  int _horizontalAccuracyCode(double ephMeters) {
    if (ephMeters.isNaN || ephMeters <= 0) return 0;
    if (ephMeters < 1) return 12;
    if (ephMeters < 3) return 11;
    if (ephMeters < 10) return 10;
    if (ephMeters < 30) return 9;
    if (ephMeters < 92.6) return 8;
    if (ephMeters < 185) return 7;
    if (ephMeters < 556) return 6;
    if (ephMeters < 926) return 5;
    if (ephMeters < 1852) return 4;
    return 1;
  }

  int _verticalAccuracyCode(double epvMeters) {
    if (epvMeters.isNaN || epvMeters <= 0) return 0;
    if (epvMeters < 1) return 6;
    if (epvMeters < 3) return 5;
    if (epvMeters < 10) return 4;
    if (epvMeters < 25) return 3;
    if (epvMeters < 45) return 2;
    if (epvMeters < 150) return 1;
    return 0;
  }

  int _speedAccuracyCode(double speed, double eph) {
    if (speed.isNaN || eph.isNaN) return 0;
    final derived = math.max(0.3, eph / 2.0);
    if (derived < 0.3) return 4;
    if (derived < 1) return 3;
    if (derived < 3) return 2;
    if (derived < 10) return 1;
    return 0;
  }

  List<int> _encodeInt32LE(int value) {
    final v = value & 0xFFFFFFFF;
    return <int>[
      v & 0xFF,
      (v >> 8) & 0xFF,
      (v >> 16) & 0xFF,
      (v >> 24) & 0xFF,
    ];
  }

  List<int> _encodeUint16LE(int value) =>
      <int>[value & 0xFF, (value >> 8) & 0xFF];

  List<int> _encodeUInt48LE(int value) {
    final v = value < 0 ? 0 : value;
    return <int>[
      v & 0xFF,
      (v >> 8) & 0xFF,
      (v >> 16) & 0xFF,
      (v >> 24) & 0xFF,
      (v >> 32) & 0xFF,
      (v >> 40) & 0xFF,
    ];
  }

  bool _isAllFF(List<int> bytes) => bytes.every((int b) => b == 0xFF);
  bool _isAllZero(List<int> bytes) => bytes.every((int b) => b == 0x00);

  String _takeLast(String v, int n) {
    final s = v.trim();
    if (s.length <= n) return s;
    return s.substring(s.length - n);
  }
}
