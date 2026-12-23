import '../firmware/apm/ap_arming_check_mask.dart';
import '../models/telemetry_data.dart';
import '../protocol/mavlink_command_builder.dart';
import '../services/fc_settings_param_manifest.dart';
import '../utils/compass_calibration_utils.dart';
import '../utils/rc_link_health.dart';
import '../utils/vehicle_type_detector.dart';

/// 概况健康芯片三色语义。
enum OverviewHealthLevel { ok, fault, disabled }

/// 单颗状态芯片的数据。
class OverviewHealthItem {
  const OverviewHealthItem({
    required this.id,
    required this.label,
    required this.level,
    this.detail,
    this.suggestion,
    this.relatedScreen,
  });

  final String id;
  final String label;
  final OverviewHealthLevel level;
  final String? detail;
  final String? suggestion;
  /// 对应 [FcSettingsScreenId] 常量字符串。
  final String? relatedScreen;

  bool get isFault => level == OverviewHealthLevel.fault;
}

/// 概况页文案（由 UI / l10n 注入）。
class OverviewHealthLabels {
  const OverviewHealthLabels({
    required this.gyro,
    required this.accelerometer,
    required this.compass,
    required this.barometer,
    required this.airspeed,
    required this.gps,
    required this.rc,
    required this.battery,
    required this.motor,
    required this.prearm,
    required this.logging,
    required this.ahrs,
    required this.geofence,
    required this.obstacle,
    required this.notDetected,
    required this.notEnabled,
    required this.notReady,
    required this.unhealthy,
    required this.notCalibrated,
    required this.ready,
    required this.gpsNotLocked,
    required this.gpsLocked,
    required this.satellites,
    required this.rcNotConnected,
    required this.batteryLow,
    required this.loggingNotReady,
    required this.notConfigured,
    required this.referenceOnly,
    required this.calibrateCompass,
    required this.calibrateAccel,
    required this.waitGps,
    required this.checkRc,
    required this.checkPower,
  });

  final String gyro;
  final String accelerometer;
  final String compass;
  final String barometer;
  final String airspeed;
  final String gps;
  final String rc;
  final String battery;
  final String motor;
  final String prearm;
  final String logging;
  final String ahrs;
  final String geofence;
  final String obstacle;
  final String notDetected;
  final String notEnabled;
  final String notReady;
  final String unhealthy;
  final String notCalibrated;
  final String ready;
  final String gpsNotLocked;
  final String gpsLocked;
  final String satellites;
  final String rcNotConnected;
  final String batteryLow;
  final String loggingNotReady;
  final String notConfigured;
  final String referenceOnly;
  final String calibrateCompass;
  final String calibrateAccel;
  final String waitGps;
  final String checkRc;
  final String checkPower;
}

/// 评估结果。
class OverviewHealthReport {
  const OverviewHealthReport({
    required this.items,
    required this.prearmOk,
  });

  final List<OverviewHealthItem> items;
  final bool prearmOk;

  List<OverviewHealthItem> get faultItems =>
      items.where((e) => e.level == OverviewHealthLevel.fault).toList();
}

/// ARMING_CHECK 位掩码（与 arming_check_settings.dart 一致）。
abstract final class ArmingCheckBits {
  static const int all = 1;
  static const int baro = 2;
  static const int compass = 4;
  static const int gps = 8;
  static const int ins = 16;
  static const int rc = 64;
  static const int battery = 256;
  static const int airspeed = 512;
  static const int logging = 1024;
}

/// MAVLink SYS_STATUS 传感器位。
abstract final class MavSysStatusSensor {
  static const int gyro = 1 << 0;
  static const int accel = 1 << 1;
  static const int mag = 1 << 2;
  static const int baro = 1 << 3;
  static const int airspeed = 1 << 4;
  static const int gps = 1 << 5;
  static const int rcReceiver = 1 << 16;
  static const int gyro2 = 1 << 17;
  static const int accel2 = 1 << 18;
  static const int mag2 = 1 << 19;
}

/// 从遥测与参数计算概况健康芯片列表。
class OverviewHealthEvaluator {
  OverviewHealthEvaluator._();

  static OverviewHealthReport evaluate({
    required TelemetryData telemetry,
    required Map<String, dynamic> parameters,
    required bool isConnected,
    required OverviewHealthLabels labels,
  }) {
    final isPx4 =
        telemetry.autopilotType == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4;
    final vehicleType = VehicleTypeDetector.detectVehicleType(
      parameters,
      telemetry.mavType,
      firmwareVersion: telemetry.firmwareVersion,
      firmwareName: telemetry.firmwareName,
    );
    final armCheck =
        ApArmingCheckMask.enableViewFromParameters(parameters) ?? 1;

    final ctx = _EvalContext(
      telemetry: telemetry,
      parameters: parameters,
      isConnected: isConnected,
      labels: labels,
      isPx4: isPx4,
      vehicleType: vehicleType,
      armCheck: armCheck,
    );

    final sensorItems = <OverviewHealthItem>[
      ctx.gyroItem(),
      ctx.accelItem(),
      ctx.compassItem(),
      ctx.baroItem(),
      ctx.rcItem(),
      ctx.batteryItem(),
      ctx.motorItem(),
      ctx.gpsItem(),
      if (ctx.shouldShowAirspeed()) ctx.airspeedItem(),
      ctx.loggingItem(),
      ctx.ahrsItem(),
      ctx.geofenceItem(),
      ctx.obstacleItem(),
    ];

    final fcPrearmOk = telemetry.prearmOk;
    final hasHealthFaults =
        sensorItems.any((e) => e.level == OverviewHealthLevel.fault);
    // 飞控 prearm 位为真，但概况芯片仍有故障（如遥控器未连接）时，不得提示可解锁
    final effectivePrearmOk = fcPrearmOk && !hasHealthFaults;

    final items = <OverviewHealthItem>[
      ...sensorItems,
      ctx.prearmItem(effectiveOk: effectivePrearmOk),
    ];

    return OverviewHealthReport(
      items: items,
      prearmOk: effectivePrearmOk,
    );
  }

  static int? _readIntParam(Map<String, dynamic> parameters, String name) {
    try {
      final key = parameters.keys.firstWhere(
        (k) => k.toString().toUpperCase() == name.toUpperCase(),
      );
      final v = parameters[key];
      if (v == null) return null;
      return v is int ? v : (v as num).toInt();
    } catch (_) {
      return null;
    }
  }

  static bool _armingCheckEnabled(int armCheck, int bit) {
    if (armCheck == 0) return false;
    if (armCheck == ArmingCheckBits.all) return true;
    return (armCheck & bit) != 0;
  }
}

class _EvalContext {
  _EvalContext({
    required this.telemetry,
    required this.parameters,
    required this.isConnected,
    required this.labels,
    required this.isPx4,
    required this.vehicleType,
    required this.armCheck,
  });

  final TelemetryData telemetry;
  final Map<String, dynamic> parameters;
  final bool isConnected;
  final OverviewHealthLabels labels;
  final bool isPx4;
  final VehicleType vehicleType;
  final int armCheck;

  int get sensorsPresent => telemetry.sensorsPresent;
  int get sensorsEnabled => telemetry.sensorsEnabled;
  int get sensorsHealth => telemetry.sensorsHealth;

  bool isSensorPresent(int flag) => (sensorsPresent & flag) != 0;

  bool isSensorReady(int flag) =>
      (sensorsPresent & flag) != 0 &&
      (sensorsEnabled & flag) != 0 &&
      (sensorsHealth & flag) != 0;

  bool checkEnabled(int bit) =>
      isPx4 || OverviewHealthEvaluator._armingCheckEnabled(armCheck, bit);

  OverviewHealthItem _item({
    required String id,
    required String label,
    required bool checkOn,
    required bool hardwareConfigured,
    required bool healthy,
    bool sensorEnabled = true,
    String? faultDetail,
    String? suggestion,
    String? screen,
  }) {
    if (!hardwareConfigured) {
      return OverviewHealthItem(
        id: id,
        label: label,
        level: OverviewHealthLevel.disabled,
        detail: labels.notConfigured,
      );
    }
    if (!sensorEnabled || !checkOn) {
      return OverviewHealthItem(
        id: id,
        label: label,
        level: OverviewHealthLevel.disabled,
        detail: labels.notEnabled,
      );
    }
    if (healthy) {
      return OverviewHealthItem(
        id: id,
        label: label,
        level: OverviewHealthLevel.ok,
      );
    }
    return OverviewHealthItem(
      id: id,
      label: label,
      level: OverviewHealthLevel.fault,
      detail: faultDetail ?? labels.notReady,
      suggestion: suggestion,
      relatedScreen: screen,
    );
  }

  String _sensorFaultText(int flag) {
    if (!isSensorPresent(flag)) return labels.notDetected;
    if ((sensorsEnabled & flag) == 0) return labels.notEnabled;
    if ((sensorsHealth & flag) == 0) return labels.unhealthy;
    return labels.notReady;
  }

  bool _gyroHealthy() {
    if (isPx4 && (OverviewHealthEvaluator._readIntParam(parameters, 'CAL_GYRO0_ID') ?? 0) > 0) {
      return isSensorReady(MavSysStatusSensor.gyro) ||
          isSensorReady(MavSysStatusSensor.gyro2) ||
          sensorsPresent == 0;
    }
    return isSensorReady(MavSysStatusSensor.gyro) ||
        isSensorReady(MavSysStatusSensor.gyro2);
  }

  OverviewHealthItem gyroItem() => _item(
        id: 'gyro',
        label: labels.gyro,
        checkOn: checkEnabled(ArmingCheckBits.ins),
        hardwareConfigured: isPx4
            ? true
            : isSensorPresent(MavSysStatusSensor.gyro) ||
                isSensorPresent(MavSysStatusSensor.gyro2) ||
                sensorsPresent != 0,
        healthy: _gyroHealthy(),
        faultDetail: _sensorFaultText(MavSysStatusSensor.gyro),
        screen: FcSettingsScreenId.calibration,
      );

  bool _accelCalibrated(int index) {
    final inst = index == 0 ? '' : '${index + 1}';
    if (isPx4) {
      final prime = parameters['CAL_ACC_PRIME']?.toInt();
      final calIndex =
          (index == 0 && prime != null && prime >= 0 && prime <= 2)
              ? prime
              : index;
      final calId =
          OverviewHealthEvaluator._readIntParam(parameters, 'CAL_ACC${calIndex}_ID') ?? 0;
      if (calId <= 0) return false;
      final xOff = parameters['CAL_ACC${calIndex}_XOFF']?.toDouble() ?? 0.0;
      final yOff = parameters['CAL_ACC${calIndex}_YOFF']?.toDouble() ?? 0.0;
      final zOff = parameters['CAL_ACC${calIndex}_ZOFF']?.toDouble() ?? 0.0;
      const eps2 = 1e-12;
      if ((xOff * xOff + yOff * yOff + zOff * zOff) > eps2) return true;
      final xScale = parameters['CAL_ACC${calIndex}_XSCALE']?.toDouble() ?? 1.0;
      final yScale = parameters['CAL_ACC${calIndex}_YSCALE']?.toDouble() ?? 1.0;
      final zScale = parameters['CAL_ACC${calIndex}_ZSCALE']?.toDouble() ?? 1.0;
      const scaleEps = 1e-6;
      return (xScale - 1.0).abs() > scaleEps ||
          (yScale - 1.0).abs() > scaleEps ||
          (zScale - 1.0).abs() > scaleEps;
    }

    final devIdKey = index == 0
        ? 'INS_ACC_ID'
        : (index == 1 ? 'INS_ACC2_ID' : 'INS_ACC3_ID');
    final insAccId = parameters[devIdKey]?.toInt() ?? 0;
    if (insAccId <= 0) return false;

    final insUseValue = parameters['INS_USE'];
    if (insUseValue != null && ((insUseValue.toInt() & (1 << index)) == 0)) {
      return false;
    }

    double readFirst(List<String> keys, {double fallback = 0.0}) {
      for (final key in keys) {
        final v = parameters[key];
        if (v != null) return v.toDouble();
      }
      return fallback;
    }

    final offsX = index == 0
        ? readFirst(['INS_ACCOFFS_X', 'INS_ACC_OFFS_X'])
        : readFirst(['INS_ACC${inst}OFFS_X', 'INS_ACC${inst}_OFFS_X']);
    final offsY = index == 0
        ? readFirst(['INS_ACCOFFS_Y', 'INS_ACC_OFFS_Y'])
        : readFirst(['INS_ACC${inst}OFFS_Y', 'INS_ACC${inst}_OFFS_Y']);
    final offsZ = index == 0
        ? readFirst(['INS_ACCOFFS_Z', 'INS_ACC_OFFS_Z'])
        : readFirst(['INS_ACC${inst}OFFS_Z', 'INS_ACC${inst}_OFFS_Z']);
    const eps2 = 1e-12;
    if ((offsX * offsX + offsY * offsY + offsZ * offsZ) > eps2) return true;

    final scalX = index == 0
        ? readFirst(['INS_ACCSCAL_X', 'INS_ACC_SCAL_X'], fallback: 1.0)
        : readFirst(['INS_ACC${inst}SCAL_X', 'INS_ACC${inst}_SCAL_X'],
            fallback: 1.0);
    final scalY = index == 0
        ? readFirst(['INS_ACCSCAL_Y', 'INS_ACC_SCAL_Y'], fallback: 1.0)
        : readFirst(['INS_ACC${inst}SCAL_Y', 'INS_ACC${inst}_SCAL_Y'],
            fallback: 1.0);
    final scalZ = index == 0
        ? readFirst(['INS_ACCSCAL_Z', 'INS_ACC_SCAL_Z'], fallback: 1.0)
        : readFirst(['INS_ACC${inst}SCAL_Z', 'INS_ACC${inst}_SCAL_Z'],
            fallback: 1.0);
    const scaleEps = 1e-6;
    return (scalX - 1.0).abs() > scaleEps ||
        (scalY - 1.0).abs() > scaleEps ||
        (scalZ - 1.0).abs() > scaleEps;
  }

  bool _accelHealthy() {
    final sysOk = isSensorReady(MavSysStatusSensor.accel) ||
        isSensorReady(MavSysStatusSensor.accel2);
    if (isPx4) {
      final hasId =
          (OverviewHealthEvaluator._readIntParam(parameters, 'CAL_ACC0_ID') ?? 0) > 0;
      return hasId && _accelCalibrated(0) && (sysOk || sensorsPresent == 0);
    }
    final hasId = (parameters['INS_ACC_ID']?.toInt() ?? 0) > 0;
    if (!hasId && !isSensorPresent(MavSysStatusSensor.accel)) return false;
    return sysOk && _accelCalibrated(0);
  }

  OverviewHealthItem accelItem() => _item(
        id: 'accel',
        label: labels.accelerometer,
        checkOn: checkEnabled(ArmingCheckBits.ins),
        hardwareConfigured: isPx4
            ? true
            : (parameters['INS_ACC_ID']?.toInt() ?? 0) > 0 ||
                isSensorPresent(MavSysStatusSensor.accel),
        healthy: _accelHealthy(),
        faultDetail: !_accelCalibrated(0)
            ? labels.notCalibrated
            : _sensorFaultText(MavSysStatusSensor.accel),
        suggestion: labels.calibrateAccel,
        screen: FcSettingsScreenId.calibration,
      );

  /// ArduPilot 4.x 可用的罗盘槽位：设备 ID > 0 且已启用。
  List<int> _configuredEnabledCompassSlots() {
    final slots = <int>[];
    for (var i = 0; i < kCompassSlotCount; i++) {
      if (compassSlotDevId(parameters, i) > 0 &&
          compassSlotEnabled(parameters, i)) {
        slots.add(i);
      }
    }
    return slots;
  }

  bool _anyCompassSlotConfigured() {
    for (var i = 0; i < kCompassSlotCount; i++) {
      if (compassSlotDevId(parameters, i) > 0) return true;
    }
    return false;
  }

  bool _compassSensorEnabled() {
    if (isPx4) {
      return (OverviewHealthEvaluator._readIntParam(parameters, 'CAL_MAG0_ID') ??
              0) >
          0;
    }
    return _configuredEnabledCompassSlots().isNotEmpty;
  }

  bool _airspeedSensorEnabled() {
    if (parameters.containsKey('ARSPD_USE')) {
      return (parameters['ARSPD_USE']?.toInt() ?? 0) > 0;
    }
    if (parameters.containsKey('ARSPD_ENABLE')) {
      return (parameters['ARSPD_ENABLE']?.toInt() ?? 0) > 0;
    }
    return isSensorPresent(MavSysStatusSensor.airspeed) &&
        (sensorsEnabled & MavSysStatusSensor.airspeed) != 0;
  }

  bool _compassCalibrated(int compassIndex) {
    if (isPx4) {
      final magId =
          OverviewHealthEvaluator._readIntParam(parameters, 'CAL_MAG${compassIndex}_ID') ?? 0;
      if (magId <= 0) return false;
      final xOff = parameters['CAL_MAG${compassIndex}_XOFF']?.toDouble() ?? 0.0;
      final yOff = parameters['CAL_MAG${compassIndex}_YOFF']?.toDouble() ?? 0.0;
      final zOff = parameters['CAL_MAG${compassIndex}_ZOFF']?.toDouble() ?? 0.0;
      const eps2 = 1e-12;
      return (xOff * xOff + yOff * yOff + zOff * zOff) > eps2;
    }
    if (compassIndex < 0 || compassIndex >= kCompassSlotCount) return false;
    if (!compassSlotEnabled(parameters, compassIndex)) return false;
    return isCompassSlotCalibrated(parameters, compassIndex);
  }

  bool _compassHealthy() {
    final sysOk =
        isSensorReady(MavSysStatusSensor.mag) || isSensorReady(MavSysStatusSensor.mag2);
    if (isPx4) {
      final hasId =
          (OverviewHealthEvaluator._readIntParam(parameters, 'CAL_MAG0_ID') ?? 0) > 0;
      return hasId && _compassCalibrated(0) && (sysOk || sensorsPresent == 0);
    }
    final enabledSlots = _configuredEnabledCompassSlots();
    if (enabledSlots.isEmpty) return false;
    return sysOk && enabledSlots.every((i) => _compassCalibrated(i));
  }

  OverviewHealthItem compassItem() => _item(
        id: 'compass',
        label: labels.compass,
        checkOn: checkEnabled(ArmingCheckBits.compass),
        hardwareConfigured: isPx4
            ? true
            : _anyCompassSlotConfigured() ||
                isSensorPresent(MavSysStatusSensor.mag),
        sensorEnabled: _compassSensorEnabled(),
        healthy: _compassHealthy(),
        faultDetail: isPx4
            ? (!_compassCalibrated(0)
                ? labels.notCalibrated
                : _sensorFaultText(MavSysStatusSensor.mag))
            : (_configuredEnabledCompassSlots()
                    .any((i) => !_compassCalibrated(i))
                ? labels.notCalibrated
                : _sensorFaultText(MavSysStatusSensor.mag)),
        suggestion: labels.calibrateCompass,
        screen: FcSettingsScreenId.calibration,
      );

  OverviewHealthItem baroItem() => _item(
        id: 'baro',
        label: labels.barometer,
        checkOn: checkEnabled(ArmingCheckBits.baro),
        hardwareConfigured: isPx4
            ? true
            : isSensorPresent(MavSysStatusSensor.baro) || sensorsPresent != 0,
        healthy: isSensorReady(MavSysStatusSensor.baro) ||
            (isPx4 && sensorsPresent == 0),
        faultDetail: _sensorFaultText(MavSysStatusSensor.baro),
        screen: FcSettingsScreenId.calibration,
      );

  bool _rcHealthy() => RcLinkHealth.isGcsRcLinkOk(telemetry);

  OverviewHealthItem rcItem() => _item(
        id: 'rc',
        label: labels.rc,
        // 遥控器连接为安全前提，不受 ARMING_CHECK 位开关影响
        checkOn: true,
        hardwareConfigured: true,
        healthy: _rcHealthy(),
        faultDetail: labels.rcNotConnected,
        suggestion: labels.checkRc,
        screen: FcSettingsScreenId.calibration,
      );

  bool _batteryHealthy() {
    if (isPx4) {
      final src = OverviewHealthEvaluator._readIntParam(parameters, 'BAT1_SOURCE') ?? 0;
      if (src <= 0) return true;
    } else {
      final monitor = parameters['BATT_MONITOR']?.toInt() ?? 0;
      if (monitor <= 0) return true;
    }
    final voltage = telemetry.voltageBattery / 1000.0;
    if (voltage > 0 && voltage < 10.0) return false;
    if (telemetry.batteryRemaining > 0 && telemetry.batteryRemaining < 15) {
      return false;
    }
    return true;
  }

  bool _batteryConfigured() {
    if (isPx4) {
      return (OverviewHealthEvaluator._readIntParam(parameters, 'BAT1_SOURCE') ?? 0) > 0;
    }
    return (parameters['BATT_MONITOR']?.toInt() ?? 0) > 0;
  }

  OverviewHealthItem batteryItem() => _item(
        id: 'battery',
        label: labels.battery,
        checkOn: checkEnabled(ArmingCheckBits.battery),
        hardwareConfigured: _batteryConfigured(),
        healthy: _batteryHealthy(),
        faultDetail: labels.batteryLow,
        suggestion: labels.checkPower,
        screen: FcSettingsScreenId.power,
      );

  bool _motorConfigured() {
    for (int i = 1; i <= 16; i++) {
      final fn = parameters['SERVO${i}_FUNCTION']?.toInt() ??
          parameters['RC${i}_FUNCTION']?.toInt();
      if (fn != null && fn >= 33 && fn <= 40) return true;
    }
    return false;
  }

  OverviewHealthItem motorItem() => _item(
        id: 'motor',
        label: labels.motor,
        checkOn: true,
        hardwareConfigured: _motorConfigured(),
        healthy: isConnected && _motorConfigured(),
        faultDetail: labels.notConfigured,
        suggestion: labels.referenceOnly,
        screen: FcSettingsScreenId.output,
      );

  bool _gpsHealthy() {
    // GPS_RAW_INT.fixType 比 SYS_STATUS GPS 健康位更可靠，避免健康位抖动误报故障。
    if (telemetry.hasGpsFix) return true;
    if (isSensorPresent(MavSysStatusSensor.gps)) {
      return isSensorReady(MavSysStatusSensor.gps);
    }
    if (isPx4) {
      final armWoGps =
          OverviewHealthEvaluator._readIntParam(parameters, 'COM_ARM_WO_GPS') ?? 0;
      if (armWoGps > 0) return true;
    }
    return telemetry.gpsFixType >= 2;
  }

  OverviewHealthItem gpsItem() {
    final checkOn = isPx4
        ? (OverviewHealthEvaluator._readIntParam(parameters, 'COM_ARM_WO_GPS') ?? 0) == 0
        : checkEnabled(ArmingCheckBits.gps);
    return _item(
      id: 'gps',
      label: labels.gps,
      checkOn: checkOn,
      hardwareConfigured: true,
      healthy: _gpsHealthy(),
      faultDetail: telemetry.gpsFixType == 1
          ? labels.gpsNotLocked
          : labels.notDetected,
      suggestion: labels.waitGps,
      screen: FcSettingsScreenId.gps,
    );
  }

  bool shouldShowAirspeed() {
    if (isPx4) return vehicleType == VehicleType.plane;
    final arspdDevId = parameters['ARSPD_DEVID']?.toInt() ?? 0;
    final arspdUse = parameters['ARSPD_USE']?.toInt() ?? 0;
    return (vehicleType == VehicleType.plane || vehicleType == VehicleType.vtol) &&
        (arspdDevId > 0 || arspdUse > 0 || isSensorPresent(MavSysStatusSensor.airspeed));
  }

  bool _airspeedCalibrated() {
    final arspdDevId = parameters['ARSPD_DEVID']?.toInt() ?? 0;
    if (arspdDevId <= 0) return false;
    final arspdUse = parameters['ARSPD_USE']?.toInt() ?? 0;
    if (arspdUse == 0) return false;
    final offset = parameters['ARSPD_OFFSET']?.toDouble() ?? 0.0;
    return offset != 0.0;
  }

  bool _airspeedConfigured() {
    final arspdDevId = parameters['ARSPD_DEVID']?.toInt() ?? 0;
    final arspdUse = parameters['ARSPD_USE']?.toInt() ?? 0;
    return arspdDevId > 0 && arspdUse > 0;
  }

  OverviewHealthItem airspeedItem() => _item(
        id: 'airspeed',
        label: labels.airspeed,
        checkOn: checkEnabled(ArmingCheckBits.airspeed),
        hardwareConfigured: _airspeedConfigured() ||
            isSensorPresent(MavSysStatusSensor.airspeed),
        sensorEnabled: _airspeedSensorEnabled(),
        healthy: isSensorReady(MavSysStatusSensor.airspeed) &&
            _airspeedCalibrated(),
        faultDetail: !_airspeedCalibrated()
            ? labels.notCalibrated
            : _sensorFaultText(MavSysStatusSensor.airspeed),
        screen: FcSettingsScreenId.calibration,
      );

  bool _loggingConfigured() {
    return parameters.containsKey('ARMING_LOG') ||
        parameters.containsKey('LOG_BITMASK') ||
        parameters.containsKey('LOG_BACKEND_TYPE');
  }

  bool _loggingHealthy() {
    final armingLog = OverviewHealthEvaluator._readIntParam(parameters, 'ARMING_LOG');
    if (armingLog != null && armingLog == 0) return true;
    final bitmask = OverviewHealthEvaluator._readIntParam(parameters, 'LOG_BITMASK') ?? 0;
    if (bitmask == 0) return false;
    return true;
  }

  OverviewHealthItem loggingItem() => _item(
        id: 'logging',
        label: labels.logging,
        checkOn: checkEnabled(ArmingCheckBits.logging),
        hardwareConfigured: _loggingConfigured(),
        healthy: _loggingHealthy(),
        faultDetail: labels.loggingNotReady,
        screen: FcSettingsScreenId.armingCheck,
      );

  bool _ahrsConfigured() {
    return parameters.containsKey('AHRS_EKF_TYPE') ||
        parameters.containsKey('EKF2_ENABLE') ||
        parameters.containsKey('EKF_TYPE');
  }

  OverviewHealthItem ahrsItem() => _item(
        id: 'ahrs',
        label: labels.ahrs,
        checkOn: true,
        hardwareConfigured: _ahrsConfigured(),
        healthy: _ahrsConfigured() && isConnected,
        faultDetail: labels.notConfigured,
        suggestion: labels.referenceOnly,
        screen: FcSettingsScreenId.calibration,
      );

  bool _geofenceConfigured() {
    final fenceEnable = OverviewHealthEvaluator._readIntParam(parameters, 'FENCE_ENABLE') ??
        OverviewHealthEvaluator._readIntParam(parameters, 'GF_ENABLE');
    return fenceEnable != null && fenceEnable > 0;
  }

  OverviewHealthItem geofenceItem() => _item(
        id: 'geofence',
        label: labels.geofence,
        checkOn: true,
        hardwareConfigured: _geofenceConfigured(),
        healthy: _geofenceConfigured(),
        faultDetail: labels.notConfigured,
        screen: FcSettingsScreenId.failsafe,
      );

  bool _obstacleConfigured() {
    final avoid = OverviewHealthEvaluator._readIntParam(parameters, 'AVOID_ENABLE') ??
        OverviewHealthEvaluator._readIntParam(parameters, 'PRX1_TYPE') ??
        OverviewHealthEvaluator._readIntParam(parameters, 'PRX_TYPE');
    return avoid != null && avoid > 0;
  }

  OverviewHealthItem obstacleItem() => _item(
        id: 'obstacle',
        label: labels.obstacle,
        checkOn: true,
        hardwareConfigured: _obstacleConfigured(),
        healthy: _obstacleConfigured(),
        faultDetail: labels.notConfigured,
        screen: FcSettingsScreenId.failsafe,
      );

  OverviewHealthItem prearmItem({required bool effectiveOk}) {
    return OverviewHealthItem(
      id: 'prearm',
      label: labels.prearm,
      level: effectiveOk ? OverviewHealthLevel.ok : OverviewHealthLevel.fault,
      detail: effectiveOk ? null : labels.notReady,
      suggestion: effectiveOk ? null : labels.checkRc,
      relatedScreen: FcSettingsScreenId.armingCheck,
    );
  }
}
