/// ArduPilot 设备 ID（DEVID）解码，对齐 Mission Planner `Device.DeviceStructure`。
/// 参考：https://github.com/ArduPilot/ardupilot/blob/master/Tools/scripts/decode_devid.py
library;

enum ArduPilotBusType {
  unknown(0, 'UNKNOWN'),
  i2c(1, 'I2C'),
  spi(2, 'SPI'),
  uavcan(3, 'UAVCAN'),
  sitl(4, 'SITL'),
  msp(5, 'MSP'),
  serial(6, 'SERIAL');

  const ArduPilotBusType(this.value, this.label);
  final int value;
  final String label;

  static ArduPilotBusType fromValue(int value) {
    return ArduPilotBusType.values.firstWhere(
      (e) => e.value == value,
      orElse: () => ArduPilotBusType.unknown,
    );
  }
}

class ArduPilotDevIdInfo {
  final String paramName;
  final int devId;

  const ArduPilotDevIdInfo({
    required this.paramName,
    required this.devId,
  });

  ArduPilotBusType get busType =>
      ArduPilotBusType.fromValue(devId & 0x7);

  int get bus => (devId >> 3) & 0x1f;

  int get address => (devId >> 8) & 0xff;

  int get devTypeCode => (devId >> 16) & 0xff;

  String get devTypeLabel {
    if (busType == ArduPilotBusType.uavcan) {
      return 'SENSOR_ID#$devTypeCode';
    }

    final upper = paramName.toUpperCase();
    if (upper.contains('COMP')) {
      return _compassTypeName(devTypeCode);
    }
    if (upper.contains('BARO')) {
      return _baroTypeName(devTypeCode);
    }
    if (upper.contains('ARSPD') || upper.contains('ASP')) {
      return _airspeedTypeName(devTypeCode);
    }
    if (upper.contains('INS')) {
      return _imuTypeName(devTypeCode);
    }
    return _imuTypeName(devTypeCode);
  }
}

/// 是否为 Mission Planner ConfigHWIDs 页展示的 HWID 参数名。
bool isArduPilotHwidParamName(String name) {
  final upper = name.toUpperCase();
  return (upper.contains('_ID') || upper.contains('_DEVID')) &&
      !upper.contains('_IDX') &&
      !upper.contains('FRSKY');
}

/// 从飞控参数表提取 HWID 行（按参数名排序）。
List<ArduPilotDevIdInfo> extractArduPilotHwidRows(
  Map<String, dynamic> parameters,
) {
  final rows = <ArduPilotDevIdInfo>[];
  for (final entry in parameters.entries) {
    final name = entry.key.toString();
    if (!isArduPilotHwidParamName(name)) continue;
    final raw = entry.value;
    final id = raw is num ? raw.toInt() : int.tryParse(raw.toString());
    if (id == null) continue;
    rows.add(ArduPilotDevIdInfo(paramName: name, devId: id));
  }
  rows.sort((a, b) => a.paramName.compareTo(b.paramName));
  return rows;
}

String _compassTypeName(int code) {
  const map = {
    0x01: 'HMC5883_OLD',
    0x07: 'HMC5883',
    0x02: 'LSM303D',
    0x04: 'AK8963',
    0x05: 'BMM150',
    0x06: 'LSM9DS1',
    0x08: 'LIS3MDL',
    0x09: 'AK09916',
    0x0A: 'IST8310',
    0x0B: 'ICM20948',
    0x0C: 'MMC3416',
    0x0D: 'QMC5883L',
    0x0E: 'MAG3110',
    0x0F: 'SITL',
    0x10: 'IST8308',
    0x11: 'RM3100',
    0x12: 'RM3100_2',
    0x13: 'MMC5883',
    0x14: 'AK09918',
    0x15: 'AK09915',
    0x16: 'QMC5883P',
    0x17: 'BMM350',
    0x18: 'IIS2MDC',
    0x19: 'LIS2MDL',
  };
  return map[code] ?? 'UNKNOWN(0x${code.toRadixString(16).toUpperCase().padLeft(2, '0')})';
}

String _imuTypeName(int code) {
  const map = {
    0x09: 'BMI160',
    0x10: 'L3G4200D',
    0x11: 'ACC_LSM303D',
    0x12: 'ACC_BMA180',
    0x13: 'ACC_MPU6000',
    0x16: 'ACC_MPU9250',
    0x17: 'ACC_IIS328DQ',
    0x18: 'ACC_LSM9DS1',
    0x21: 'GYR_MPU6000',
    0x22: 'GYR_L3GD20',
    0x24: 'GYR_MPU9250',
    0x25: 'GYR_I3G4250D',
    0x26: 'GYR_LSM9DS1',
    0x27: 'INS_ICM20789',
    0x28: 'INS_ICM20689',
    0x29: 'INS_BMI055',
    0x2A: 'SITL',
    0x2B: 'INS_BMI088',
    0x2C: 'INS_ICM20948',
    0x2D: 'INS_ICM20648',
    0x2E: 'INS_ICM20649',
    0x2F: 'INS_ICM20602',
    0x30: 'INS_ICM20601',
    0x31: 'INS_ADIS1647X',
    0x32: 'SERIAL',
    0x33: 'INS_ICM40609',
    0x34: 'INS_ICM42688',
    0x35: 'INS_ICM42605',
    0x36: 'INS_ICM40605',
    0x37: 'INS_IIM42652',
    0x38: 'BMI270',
    0x39: 'INS_BMI085',
    0x3A: 'INS_ICM42670',
    0x3B: 'INS_ICM45686',
    0x3C: 'INS_SCHA63T',
    0x3D: 'INS_IIM42653',
  };
  return map[code] ?? 'UNKNOWN(0x${code.toRadixString(16).toUpperCase().padLeft(2, '0')})';
}

String _baroTypeName(int code) {
  const map = {
    0x01: 'BARO_SITL',
    0x02: 'BARO_BMP085',
    0x03: 'BARO_BMP280',
    0x04: 'BARO_BMP388',
    0x05: 'BARO_DPS280',
    0x06: 'BARO_DPS310',
    0x07: 'BARO_FBM320',
    0x08: 'BARO_ICM20789',
    0x09: 'BARO_KELLERLD',
    0x0A: 'BARO_LPS2XH',
    0x0B: 'BARO_MS5611',
    0x0C: 'BARO_SPL06',
    0x0D: 'BARO_DRONECAN',
    0x0E: 'BARO_MSP',
    0x0F: 'BARO_ICP101XX',
    0x10: 'BARO_ICP201XX',
    0x11: 'BARO_MS5607',
    0x12: 'BARO_MS5837_30BA',
    0x13: 'BARO_MS5637',
    0x14: 'BARO_BMP390',
    0x15: 'BARO_BMP581',
    0x16: 'BARO_SPA06',
    0x17: 'BARO_AUAV',
    0x18: 'BARO_MS5837_02BA',
  };
  return map[code] ?? 'UNKNOWN(0x${code.toRadixString(16).toUpperCase().padLeft(2, '0')})';
}

String _airspeedTypeName(int code) {
  const map = {
    0x01: 'AIRSPEED_SITL',
    0x02: 'AIRSPEED_MS4525',
    0x03: 'AIRSPEED_MS5525',
    0x04: 'AIRSPEED_DLVR',
    0x05: 'AIRSPEED_MSP',
    0x06: 'AIRSPEED_SDP3X',
    0x07: 'AIRSPEED_DRONECAN',
    0x08: 'AIRSPEED_ANALOG',
    0x09: 'AIRSPEED_NMEA',
    0x0A: 'AIRSPEED_ASP5033',
  };
  return map[code] ?? 'UNKNOWN(0x${code.toRadixString(16).toUpperCase().padLeft(2, '0')})';
}
