/// PX4 Safety / Failsafe 参数清单（对齐 QGC SafetyComponent.qml）。
abstract final class Px4SafetyParams {
  static const List<String> lowBattery = [
    'COM_LOW_BAT_ACT',
    'BAT_LOW_THR',
    'BAT_CRIT_THR',
    'BAT_EMERGEN_THR',
  ];

  static const List<String> rcLoss = [
    'NAV_RCL_ACT',
    'COM_RC_LOSS_T',
  ];

  static const List<String> dataLink = [
    'NAV_DLL_ACT',
    'COM_DL_LOSS_T',
  ];

  static const List<String> geofence = [
    'GF_ACTION',
    'GF_MAX_HOR_DIST',
    'GF_MAX_VER_DIST',
  ];

  static const List<String> rtl = [
    'RTL_RETURN_ALT',
    'RTL_DESCEND_ALT',
    'RTL_LAND_DELAY',
    'COM_FAIL_ACT_T',
    'COM_POS_FS_EPH',
  ];

  static List<String> all() => [
    ...lowBattery,
    ...rcLoss,
    ...dataLink,
    ...geofence,
    ...rtl,
  ];
}

/// PX4 串口：物理口波特率 + MAVLink 实例（对齐 QGC ParameterFactMetaData）。
abstract final class Px4SerialParams {
  static const List<String> physicalBaud = [
    'SER_TEL1_BAUD',
    'SER_TEL2_BAUD',
    'SER_TEL3_BAUD',
    'SER_TEL4_BAUD',
    'SER_GPS1_BAUD',
    'SER_GPS2_BAUD',
    'SER_RC_BAUD',
  ];

  static const List<String> mavlinkInstance0 = [
    'MAV_0_CONFIG',
    'MAV_0_MODE',
    'MAV_0_RATE',
    'MAV_0_FORWARD',
  ];

  static const List<String> mavlinkInstance1 = [
    'MAV_1_CONFIG',
    'MAV_1_MODE',
    'MAV_1_RATE',
    'MAV_1_FORWARD',
  ];

  static const List<String> mavlinkInstance2 = [
    'MAV_2_CONFIG',
    'MAV_2_MODE',
    'MAV_2_RATE',
    'MAV_2_FORWARD',
  ];

  static List<String> all() => [
    ...physicalBaud,
    ...mavlinkInstance0,
    ...mavlinkInstance1,
    ...mavlinkInstance2,
  ];
}

/// CBRK 断路器：写入 magic number 表示「断路」，非 bool。
class Px4CircuitBreakerDef {
  final String paramName;
  final int enabledValue;
  final int disabledValue;

  const Px4CircuitBreakerDef({
    required this.paramName,
    required this.enabledValue,
    required this.disabledValue,
  });

  bool isBroken(int current) => current == disabledValue;
}

abstract final class Px4CircuitBreakerCatalog {
  static const List<Px4CircuitBreakerDef> defaults = [
    Px4CircuitBreakerDef(
      paramName: 'CBRK_IO_SAFETY',
      enabledValue: 0,
      disabledValue: 22027,
    ),
    Px4CircuitBreakerDef(
      paramName: 'CBRK_USB_CHK',
      enabledValue: 0,
      disabledValue: 197848,
    ),
    Px4CircuitBreakerDef(
      paramName: 'CBRK_VELPOSERR',
      enabledValue: 0,
      disabledValue: 201902,
    ),
    Px4CircuitBreakerDef(
      paramName: 'CBRK_AIRSPD_CHK',
      enabledValue: 0,
      disabledValue: 162128,
    ),
  ];
}
