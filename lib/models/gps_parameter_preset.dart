/// GPS 快速设置参数预设（ArduPilot 官方推荐值）
enum GpsSetupMode {
  serial,
  can,
}

class GpsParameterPreset {
  /// 串口 GPS 预设：端口 n，波特率 230400，GPS1_TYPE=AUTO
  static Map<String, double> serialGpsParameters(
    int port,
    Map<String, double> existingParams,
  ) {
    final result = <String, double>{};
    result['SERIAL${port}_PROTOCOL'] = 5;
    result['SERIAL${port}_OPTIONS'] = 0;

    final hasBaud = existingParams.containsKey('SERIAL${port}_BAUD');
    final hasBaudrte = existingParams.containsKey('SERIAL${port}_BAUDRTE');
    if (hasBaud) {
      result['SERIAL${port}_BAUD'] = 230;
    }
    if (hasBaudrte) {
      result['SERIAL${port}_BAUDRTE'] = 230;
    }
    if (!hasBaud && !hasBaudrte) {
      result['SERIAL${port}_BAUDRTE'] = 230;
    }

    if (existingParams.containsKey('GPS1_TYPE')) {
      result['GPS1_TYPE'] = 1;
    } else if (existingParams.containsKey('GPS_TYPE')) {
      result['GPS_TYPE'] = 1;
    }

    if (existingParams.containsKey('GPS_AUTO_CONFIG')) {
      result['GPS_AUTO_CONFIG'] = 1;
    }

    // 从 CAN GPS 切回串口：撤销 GPS 专用 CAN 配置，但不关闭 CAN 总线（电调等可能仍在用）
    result.addAll(revertCanGpsCompanionParams(existingParams));

    return result;
  }

  /// 当前是否为 CAN GPS 模式（GPS1_TYPE/GPS_TYPE = 9）
  static bool isCanGpsActive(Map<String, dynamic> parameters) {
    final gpsType = parameters['GPS1_TYPE'] ?? parameters['GPS_TYPE'];
    return gpsType != null && gpsType.toInt() == 9;
  }

  /// 撤销 CAN GPS 配套参数（不关 CAN 总线）
  static Map<String, double> revertCanGpsCompanionParams(
    Map<String, double> existingParams,
  ) {
    final result = <String, double>{};

    if (existingParams.containsKey('GPS1_CAN_OVRIDE')) {
      result['GPS1_CAN_OVRIDE'] = 0;
    }

    // 清除 COMPASS_OPTIONS bit1（DroneCAN 罗盘自动替换），保留其他位
    if (existingParams.containsKey('COMPASS_OPTIONS')) {
      final current = existingParams['COMPASS_OPTIONS']!.toInt();
      final cleared = current & ~2;
      if (cleared != current) {
        result['COMPASS_OPTIONS'] = cleared.toDouble();
      }
    }

    return result;
  }

  /// CAN GPS 预设：CAN1 或 CAN2 + DroneCAN 罗盘相关参数
  /// 同时清除所有串口 GPS 配置（SERIALn_PROTOCOL=5 → None），避免与 CAN GPS 冲突
  static Map<String, double> canGpsParameters(
    int canBus,
    Map<String, double> existingParams,
  ) {
    final result = <String, double>{};

    // 清除已有串口 GPS 端口
    result.addAll(clearSerialGpsPorts(existingParams));

    if (canBus == 1) {
      if (existingParams.containsKey('CAN_P1_DRIVER')) {
        result['CAN_P1_DRIVER'] = 1;
      }
      if (existingParams.containsKey('CAN_D1_PROTOCOL')) {
        result['CAN_D1_PROTOCOL'] = 1;
      }
    } else {
      if (existingParams.containsKey('CAN_P2_DRIVER')) {
        result['CAN_P2_DRIVER'] = 1;
      }
      if (existingParams.containsKey('CAN_D2_PROTOCOL')) {
        result['CAN_D2_PROTOCOL'] = 1;
      }
    }

    if (existingParams.containsKey('GPS1_TYPE')) {
      result['GPS1_TYPE'] = 9;
    } else if (existingParams.containsKey('GPS_TYPE')) {
      result['GPS_TYPE'] = 9;
    }

    if (existingParams.containsKey('GPS_AUTO_CONFIG')) {
      result['GPS_AUTO_CONFIG'] = 2;
    }

    if (existingParams.containsKey('GPS1_CAN_OVRIDE')) {
      result['GPS1_CAN_OVRIDE'] = 0;
    }

    if (existingParams.containsKey('COMPASS_ENABLE')) {
      result['COMPASS_ENABLE'] = 1;
    }

    if (existingParams.containsKey('COMPASS_OPTIONS')) {
      result['COMPASS_OPTIONS'] = 2;
    }

    // ArduPilot 文档：不禁用 DroneCAN 罗盘驱动（bit 9）
    if (existingParams.containsKey('COMPASS_DISBLMSK')) {
      final current = existingParams['COMPASS_DISBLMSK']!.toInt();
      result['COMPASS_DISBLMSK'] = (current & ~(1 << 9)).toDouble();
    }

    return result;
  }

  /// 过滤出飞控实际存在的参数
  static Map<String, double> filterExisting(
    Map<String, double> preset,
    Map<String, double> existingParams,
  ) {
    return Map.fromEntries(
      preset.entries.where((e) => existingParams.containsKey(e.key)),
    );
  }

  static GpsSetupMode? detectModeFromParameters(Map<String, dynamic> parameters) {
    final gpsType = parameters['GPS1_TYPE'] ?? parameters['GPS_TYPE'];
    if (gpsType != null && gpsType.toInt() == 9) {
      return GpsSetupMode.can;
    }

    for (final key in parameters.keys) {
      final match = RegExp(r'^SERIAL(\d+)_PROTOCOL$').firstMatch(key.toString());
      if (match != null) {
        final val = parameters[key];
        if (val != null && val.toInt() == 5) {
          return GpsSetupMode.serial;
        }
      }
    }
    return null;
  }

  static int? detectSerialPortFromParameters(Map<String, dynamic> parameters) {
    for (final key in parameters.keys) {
      final match = RegExp(r'^SERIAL(\d+)_PROTOCOL$').firstMatch(key.toString());
      if (match != null) {
        final val = parameters[key];
        if (val != null && val.toInt() == 5) {
          return int.tryParse(match.group(1)!);
        }
      }
    }
    return null;
  }

  static int detectCanBusFromParameters(Map<String, dynamic> parameters) {
    final gpsType = parameters['GPS1_TYPE'] ?? parameters['GPS_TYPE'];
    if (gpsType == null || gpsType.toInt() != 9) return 1;

    final d2 = parameters['CAN_D2_PROTOCOL']?.toInt();
    final p2 = parameters['CAN_P2_DRIVER']?.toInt();
    if (d2 == 1 && (p2 ?? 0) >= 1) return 2;

    return 1;
  }

  /// 检测端口是否被非 GPS 协议占用，返回冲突协议值；无冲突返回 null
  static int? detectPortConflict(Map<String, dynamic> parameters, int port) {
    final protocol = parameters['SERIAL${port}_PROTOCOL'];
    if (protocol == null) return null;
    final p = protocol.toInt();
    if (p == 5 || p == 0 || p == -1) return null;
    return p;
  }

  /// 查找所有配置为 GPS（PROTOCOL=5）的串口
  static List<int> findSerialGpsPorts(Map<String, dynamic> parameters) {
    final ports = <int>[];
    for (final key in parameters.keys) {
      final match = RegExp(r'^SERIAL(\d+)_PROTOCOL$').firstMatch(key.toString());
      if (match != null) {
        final val = parameters[key];
        if (val != null && val.toInt() == 5) {
          final port = int.tryParse(match.group(1)!);
          if (port != null) ports.add(port);
        }
      }
    }
    ports.sort();
    return ports;
  }

  /// 将所有串口 GPS 端口设为 None（-1）
  static Map<String, double> clearSerialGpsPorts(
    Map<String, double> existingParams,
  ) {
    final result = <String, double>{};
    for (final key in existingParams.keys) {
      final match = RegExp(r'^SERIAL(\d+)_PROTOCOL$').firstMatch(key);
      if (match != null && existingParams[key]!.toInt() == 5) {
        result[key] = -1;
      }
    }
    return result;
  }

  static int detectMaxSerialPort(Map<String, dynamic> parameters) {
    int detectedMax = 8;
    for (final paramKey in parameters.keys) {
      final match = RegExp(r'^SERIAL(\d+)_BAUD$').firstMatch(paramKey.toString());
      if (match != null) {
        final portNum = int.tryParse(match.group(1) ?? '');
        if (portNum != null && portNum > detectedMax) {
          detectedMax = portNum;
        }
      }
    }
    return detectedMax;
  }
}
