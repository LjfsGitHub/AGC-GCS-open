import '../../utils/app_text.dart';
class HealthTextLocalizer {
  static String localizeCategory(String text, {required bool isEnglish}) {
    if (!isEnglish) return text;
    const map = <String, String>{
      'GPS': 'GPS',
      '电池': 'Battery',
      '传感器': 'Sensors',
      '系统': 'System',
      '连接': 'Connection',
    };
    return map[text] ?? text;
  }

  static String localizeMessage(String text, {required bool isEnglish}) {
    if (!isEnglish) return text;

    final exact = <String, String>{
      'GPS未定位或信号质量差': 'GPS not fixed or signal quality is poor',
      '未检测到传感器': 'No sensors detected',
      '与飞控连接已断开': 'Flight controller connection lost',
      '已解锁但GPS未定位': 'Vehicle is armed but GPS is not fixed',
    };
    final hit = exact[text];
    if (hit != null) return hit;

    final batteryLowCritical =
        RegExp(r'^电池电压过低 \(([-\d.]+)V\)$').firstMatch(text);
    if (batteryLowCritical != null) {
      return 'Battery voltage is too low (${batteryLowCritical.group(1)}V)';
    }

    final batteryLow = RegExp(r'^电池电压较低 \(([-\d.]+)V\)$').firstMatch(text);
    if (batteryLow != null) {
      return 'Battery voltage is low (${batteryLow.group(1)}V)';
    }

    final batteryRemain = RegExp(r'^电池电量剩余 (\d+)%$').firstMatch(text);
    if (batteryRemain != null) {
      return 'Battery remaining ${batteryRemain.group(1)}%';
    }

    final batteryCurrent = RegExp(r'^电池电流异常高 \(([-\d.]+)A\)$').firstMatch(text);
    if (batteryCurrent != null) {
      return 'Battery current is abnormally high (${batteryCurrent.group(1)}A)';
    }

    final satCount = RegExp(r'^GPS卫星数量较少 \((\d+)颗\)$').firstMatch(text);
    if (satCount != null) {
      return 'Low GPS satellite count (${satCount.group(1)})';
    }

    final gpsAccuracy = RegExp(r'^GPS精度较低 \(水平: ([-\d.]+)m, 垂直: ([-\d.]+)m\)$')
        .firstMatch(text);
    if (gpsAccuracy != null) {
      return 'Low GPS accuracy (Horizontal: ${gpsAccuracy.group(1)}m, Vertical: ${gpsAccuracy.group(2)}m)';
    }

    final systemStatus = RegExp(r'^系统状态: (.+)$').firstMatch(text);
    if (systemStatus != null) {
      return 'System status: ${_localizeSystemState(systemStatus.group(1)!)}';
    }

    final sensorAbnormal = RegExp(r'^(.+)状态异常$').firstMatch(text);
    if (sensorAbnormal != null) {
      return '${_localizeSensorName(sensorAbnormal.group(1)!)} status abnormal';
    }

    final updateDelay = RegExp(r'^数据更新延迟 \((\d+)秒\)$').firstMatch(text);
    if (updateDelay != null) {
      return 'Telemetry update delayed (${updateDelay.group(1)}s)';
    }

    return text;
  }

  static String localizeSuggestion(String text, {required bool isEnglish}) {
    if (!isEnglish) return text;

    final exact = <String, String>{
      '请检查GPS天线连接和位置，确保在开阔区域':
          'Check GPS antenna connection and position, and ensure open sky view',
      '建议等待更多卫星锁定，至少6颗卫星可获得良好定位':
          'Wait for more satellites; at least 6 are recommended for stable positioning',
      'GPS精度不足，建议等待GPS信号稳定':
          'GPS precision is insufficient. Wait for GPS signal to stabilize',
      '请立即降落并更换电池': 'Land immediately and replace the battery',
      '建议准备降落，电池电量不足': 'Prepare to land, battery capacity is low',
      '请检查电机和电调是否正常': 'Check whether motors and ESCs are functioning properly',
      '请检查传感器连接': 'Check sensor connections',
      '请立即检查飞控状态，必要时降落':
          'Check flight controller status immediately and land if necessary',
      '系统已失控！请立即采取紧急措施，准备降落':
          'System is in emergency state. Take immediate action and prepare to land',
      '建议等待GPS定位后再起飞': 'Wait for GPS fix before takeoff',
      '请检查通信链路（蓝牙/USB/网络）': 'Check communication link (Bluetooth/USB/Network)',
      '请检查通信链路质量': 'Check communication link quality',
    };
    final hit = exact[text];
    if (hit != null) return hit;

    final sensorHint = RegExp(r'^请检查(.+)连接和校准$').firstMatch(text);
    if (sensorHint != null) {
      return 'Check ${_localizeSensorName(sensorHint.group(1)!)} connection and calibration';
    }

    return text;
  }

  static String _localizeSensorName(String name) {
    const map = <String, String>{
      '陀螺仪': 'Gyroscope',
      '加速度计': 'Accelerometer',
      '磁力计': 'Magnetometer',
      '气压计': 'Barometer',
      '空速计': 'Airspeed Sensor',
      '光流': 'Optical Flow',
      'GPS': 'GPS',
    };
    return map[name] ?? name;
  }

  static String _localizeSystemState(String state) {
    const map = <String, String>{
      '未初始化': 'Uninitialized',
      '启动中': 'Booting',
      '校准中': 'Calibrating',
      '待机': 'Standby',
      '激活': 'Active',
      '关键状态（故障保护）': 'Critical (Failsafe)',
      '紧急状态（失控）': 'Emergency (Out of control)',
      '关机': 'Power off',
      '终止': 'Terminated',
      '未知状态': 'Unknown state',
    };
    return map[state] ?? state;
  }
}
