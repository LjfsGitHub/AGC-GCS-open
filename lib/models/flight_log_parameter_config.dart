import 'package:flutter/material.dart';
import 'flight_log_entry.dart';
import '../utils/app_text.dart';

/// 飞行日志Parameter configuration
/// 定义所有可用参数及其显示配置
class FlightLogParameter {
  final String id; // 参数ID（唯一标识）
  final String name; // 显示名称
  final String? unit; // 单位
  final bool defaultVisible; // 是否默认显示在数据面板
  final Color chartColor; // 图表颜色
  final double Function(FlightLogEntry) getValue; // 数据提取函数
  final bool Function(FlightLogEntry)? isAvailable; // 检查数据是否可用（可选）

  const FlightLogParameter({
    required this.id,
    required this.name,
    this.unit,
    this.defaultVisible = false,
    required this.chartColor,
    required this.getValue,
    this.isAvailable,
  });

  /// 格式化参数值
  String formatValue(FlightLogEntry entry) {
    final value = getValue(entry);
    if (unit != null) {
      return '${value.toStringAsFixed(1)} $unit';
    }
    return value.toStringAsFixed(1);
  }

  /// 检查数据是否可用
  bool checkAvailable(FlightLogEntry entry) {
    if (isAvailable != null) {
      return isAvailable!(entry);
    }
    // 默认检查（关键修复）：
    // 回放“看着没数据”常见原因之一是：参数值恰好为0（例如姿态在水平、速度为0、起始高度为0）
    // 但这些参数本应显示在数据面板中。对于默认可见的参数，默认认为“可用”。
    if (defaultVisible) return true;

    final value = getValue(entry);
    return value != 0.0;
  }
}

/// 参数分类
enum FlightLogParameterCategory {
  basic, // 基础信息
  gps, // GPS信息
  attitude, // 姿态信息
  battery, // 电池信息
  imu, // IMU数据
  compass, // 罗盘数据
  speed, // 速度数据
  control, // 控制调参数据
  navigation, // 导航调参数据
  power, // 功率数据
  environment, // 环境数据（气压、温度等）
}

/// 飞行日志Parameter configuration管理器
class FlightLogParameterConfig {
  static final List<FlightLogParameter> _allParameters = [
    // ========== 基础信息 ==========
    FlightLogParameter(
      id: 'flightMode',
      name: AppText.ui('飞行模式'),
      defaultVisible: true,
      chartColor: Colors.blue,
      getValue: (entry) => 0.0, // 飞行模式是字符串，不用于图表
      isAvailable: (entry) => entry.flightMode.isNotEmpty,
    ),

    // ========== GPS信息 ==========
    FlightLogParameter(
      id: 'altitude',
      name: AppText.ui('高度'),
      unit: 'm',
      defaultVisible: true,
      chartColor: Colors.green,
      getValue: (entry) => entry.relativeAltitude,
    ),
    FlightLogParameter(
      id: 'gpsStatus',
      name: AppText.ui('GPS状态'),
      defaultVisible: true,
      chartColor: Colors.cyan,
      getValue: (entry) => entry.gpsFixType.toDouble(),
      isAvailable: (entry) => entry.gpsFixType > 0,
    ),
    FlightLogParameter(
      id: 'satellites',
      name: AppText.ui('卫星数'),
      defaultVisible: true,
      chartColor: Colors.blue,
      getValue: (entry) => entry.satellitesVisible.toDouble(),
    ),
    FlightLogParameter(
      id: 'hdop',
      name: 'HDop',
      defaultVisible: true,
      chartColor: Colors.orange,
      getValue: (entry) => entry.gpsEph,
      isAvailable: (entry) => entry.gpsEph > 0,
    ),
    FlightLogParameter(
      id: 'gpsEpv',
      name: 'VDop',
      defaultVisible: false,
      chartColor: Colors.deepOrange,
      getValue: (entry) => entry.gpsEpv,
      isAvailable: (entry) => entry.gpsEpv > 0,
    ),

    // ========== 姿态信息 ==========
    FlightLogParameter(
      id: 'roll',
      name: 'Roll',
      unit: '°',
      defaultVisible: true,
      chartColor: Colors.red,
      getValue: (entry) => entry.roll * 180 / 3.141592653589793,
    ),
    FlightLogParameter(
      id: 'pitch',
      name: 'Pitch',
      unit: '°',
      defaultVisible: true,
      chartColor: Colors.green,
      getValue: (entry) => entry.pitch * 180 / 3.141592653589793,
    ),
    FlightLogParameter(
      id: 'yaw',
      name: 'Yaw',
      unit: '°',
      defaultVisible: true,
      chartColor: Colors.blue,
      getValue: (entry) => entry.yaw * 180 / 3.141592653589793,
    ),

    // ========== 速度数据 ==========
    FlightLogParameter(
      id: 'speed',
      name: AppText.ui('速度'),
      unit: 'km/h',
      defaultVisible: true,
      chartColor: Colors.purple,
      getValue: (entry) => entry.groundSpeed * 3.6,
    ),
    FlightLogParameter(
      id: 'airSpeed',
      name: AppText.ui('空速'),
      unit: 'km/h',
      defaultVisible: false,
      chartColor: Colors.purpleAccent,
      getValue: (entry) => entry.airSpeed * 3.6,
      isAvailable: (entry) => entry.airSpeed > 0,
    ),
    FlightLogParameter(
      id: 'vx',
      name: 'Vx',
      unit: 'm/s',
      defaultVisible: false,
      chartColor: Colors.redAccent,
      getValue: (entry) => entry.vx,
    ),
    FlightLogParameter(
      id: 'vy',
      name: 'Vy',
      unit: 'm/s',
      defaultVisible: false,
      chartColor: Colors.greenAccent,
      getValue: (entry) => entry.vy,
    ),
    FlightLogParameter(
      id: 'vz',
      name: 'Vz',
      unit: 'm/s',
      defaultVisible: false,
      chartColor: Colors.blueAccent,
      getValue: (entry) => entry.vz,
    ),

    // ========== 电池信息 ==========
    FlightLogParameter(
      id: 'voltage',
      name: AppText.ui('电压'),
      unit: 'V',
      defaultVisible: true,
      chartColor: Colors.yellow,
      getValue: (entry) => entry.voltageBattery / 1000.0,
      isAvailable: (entry) => entry.voltageBattery > 0,
    ),
    FlightLogParameter(
      id: 'current',
      name: AppText.ui('电流'),
      unit: 'A',
      defaultVisible: false,
      chartColor: Colors.orange,
      getValue: (entry) => entry.currentBattery / 100.0,
      isAvailable: (entry) => entry.currentBattery > 0,
    ),
    FlightLogParameter(
      id: 'batteryRemaining',
      name: AppText.ui('电量'),
      unit: '%',
      defaultVisible: false,
      chartColor: Colors.lime,
      getValue: (entry) => entry.batteryRemaining.toDouble(),
      isAvailable: (entry) => entry.batteryRemaining > 0,
    ),

    // ========== IMU数据 ==========
    FlightLogParameter(
      id: 'accX',
      name: 'AccX',
      unit: 'm/s²',
      defaultVisible: false,
      chartColor: Colors.red,
      getValue: (entry) => entry.accX,
      isAvailable: (entry) => entry.accX != 0.0,
    ),
    FlightLogParameter(
      id: 'accY',
      name: 'AccY',
      unit: 'm/s²',
      defaultVisible: false,
      chartColor: Colors.green,
      getValue: (entry) => entry.accY,
      isAvailable: (entry) => entry.accY != 0.0,
    ),
    FlightLogParameter(
      id: 'accZ',
      name: 'AccZ',
      unit: 'm/s²',
      defaultVisible: false,
      chartColor: Colors.blue,
      getValue: (entry) => entry.accZ,
      isAvailable: (entry) => entry.accZ != 0.0,
    ),
    FlightLogParameter(
      id: 'gyrX',
      name: 'GyrX',
      unit: 'rad/s',
      defaultVisible: false,
      chartColor: Colors.redAccent,
      getValue: (entry) => entry.gyrX,
      isAvailable: (entry) => entry.gyrX != 0.0,
    ),
    FlightLogParameter(
      id: 'gyrY',
      name: 'GyrY',
      unit: 'rad/s',
      defaultVisible: false,
      chartColor: Colors.greenAccent,
      getValue: (entry) => entry.gyrY,
      isAvailable: (entry) => entry.gyrY != 0.0,
    ),
    FlightLogParameter(
      id: 'gyrZ',
      name: 'GyrZ',
      unit: 'rad/s',
      defaultVisible: false,
      chartColor: Colors.blueAccent,
      getValue: (entry) => entry.gyrZ,
      isAvailable: (entry) => entry.gyrZ != 0.0,
    ),

    // ========== 罗盘数据 ==========
    FlightLogParameter(
      id: 'magX',
      name: 'MagX',
      unit: 'gauss',
      defaultVisible: false,
      chartColor: Colors.red,
      getValue: (entry) => entry.magX,
      isAvailable: (entry) => entry.magX != 0.0,
    ),
    FlightLogParameter(
      id: 'magY',
      name: 'MagY',
      unit: 'gauss',
      defaultVisible: false,
      chartColor: Colors.green,
      getValue: (entry) => entry.magY,
      isAvailable: (entry) => entry.magY != 0.0,
    ),
    FlightLogParameter(
      id: 'magZ',
      name: 'MagZ',
      unit: 'gauss',
      defaultVisible: false,
      chartColor: Colors.blue,
      getValue: (entry) => entry.magZ,
      isAvailable: (entry) => entry.magZ != 0.0,
    ),

    // ========== 航向信息 ==========
    FlightLogParameter(
      id: 'heading',
      name: AppText.ui('航向'),
      unit: '°',
      defaultVisible: false,
      chartColor: Colors.cyan,
      getValue: (entry) => entry.heading / 100.0, // 转换为度
      isAvailable: (entry) => entry.heading != 0,
    ),
    FlightLogParameter(
      id: 'courseOverGround',
      name: AppText.ui('对地航向'),
      unit: '°',
      defaultVisible: false,
      chartColor: Colors.cyanAccent,
      getValue: (entry) => entry.courseOverGround,
      isAvailable: (entry) => entry.courseOverGround != 0.0,
    ),

    // ========== 高度信息 ==========
    FlightLogParameter(
      id: 'absoluteAltitude',
      name: AppText.ui('绝对高度'),
      unit: 'm',
      defaultVisible: false,
      chartColor: Colors.greenAccent,
      getValue: (entry) => entry.altitude,
      isAvailable: (entry) => entry.altitude != 0.0,
    ),

    // ========== 速度分量 ==========
    FlightLogParameter(
      id: 'vx',
      name: 'Vx',
      unit: 'm/s',
      defaultVisible: false,
      chartColor: Colors.redAccent,
      getValue: (entry) => entry.vx,
      isAvailable: (entry) => entry.vx != 0.0,
    ),
    FlightLogParameter(
      id: 'vy',
      name: 'Vy',
      unit: 'm/s',
      defaultVisible: false,
      chartColor: Colors.greenAccent,
      getValue: (entry) => entry.vy,
      isAvailable: (entry) => entry.vy != 0.0,
    ),
    FlightLogParameter(
      id: 'vz',
      name: 'Vz',
      unit: 'm/s',
      defaultVisible: false,
      chartColor: Colors.blueAccent,
      getValue: (entry) => entry.vz,
      isAvailable: (entry) => entry.vz != 0.0,
    ),

    // ========== 角速度 ==========
    FlightLogParameter(
      id: 'rollSpeed',
      name: AppText.ui('Roll速度'),
      unit: 'rad/s',
      defaultVisible: false,
      chartColor: Colors.red,
      getValue: (entry) => entry.rollSpeed,
      isAvailable: (entry) => entry.rollSpeed != 0.0,
    ),
    FlightLogParameter(
      id: 'pitchSpeed',
      name: AppText.ui('Pitch速度'),
      unit: 'rad/s',
      defaultVisible: false,
      chartColor: Colors.green,
      getValue: (entry) => entry.pitchSpeed,
      isAvailable: (entry) => entry.pitchSpeed != 0.0,
    ),
    FlightLogParameter(
      id: 'yawSpeed',
      name: AppText.ui('Yaw速度'),
      unit: 'rad/s',
      defaultVisible: false,
      chartColor: Colors.blue,
      getValue: (entry) => entry.yawSpeed,
      isAvailable: (entry) => entry.yawSpeed != 0.0,
    ),

    // ========== GPS精度信息 ==========
    FlightLogParameter(
      id: 'gpsEph',
      name: AppText.ui('GPS水平精度'),
      unit: 'm',
      defaultVisible: false,
      chartColor: Colors.orange,
      getValue: (entry) => entry.gpsEph,
      isAvailable: (entry) => entry.gpsEph > 0,
    ),
    FlightLogParameter(
      id: 'gpsEpv',
      name: AppText.ui('GPS垂直精度'),
      unit: 'm',
      defaultVisible: false,
      chartColor: Colors.deepOrange,
      getValue: (entry) => entry.gpsEpv,
      isAvailable: (entry) => entry.gpsEpv > 0,
    ),

    // ========== 本地位置NED ==========
    FlightLogParameter(
      id: 'localX',
      name: 'LocalX',
      unit: 'm',
      defaultVisible: false,
      chartColor: Colors.red,
      getValue: (entry) => entry.localX,
      isAvailable: (entry) => entry.localX != 0.0,
    ),
    FlightLogParameter(
      id: 'localY',
      name: 'LocalY',
      unit: 'm',
      defaultVisible: false,
      chartColor: Colors.green,
      getValue: (entry) => entry.localY,
      isAvailable: (entry) => entry.localY != 0.0,
    ),
    FlightLogParameter(
      id: 'localZ',
      name: 'LocalZ',
      unit: 'm',
      defaultVisible: false,
      chartColor: Colors.blue,
      getValue: (entry) => entry.localZ,
      isAvailable: (entry) => entry.localZ != 0.0,
    ),

    // ========== 本地速度NED ==========
    FlightLogParameter(
      id: 'localVx',
      name: 'LocalVx',
      unit: 'm/s',
      defaultVisible: false,
      chartColor: Colors.redAccent,
      getValue: (entry) => entry.localVx,
      isAvailable: (entry) => entry.localVx != 0.0,
    ),
    FlightLogParameter(
      id: 'localVy',
      name: 'LocalVy',
      unit: 'm/s',
      defaultVisible: false,
      chartColor: Colors.greenAccent,
      getValue: (entry) => entry.localVy,
      isAvailable: (entry) => entry.localVy != 0.0,
    ),
    FlightLogParameter(
      id: 'localVz',
      name: 'LocalVz',
      unit: 'm/s',
      defaultVisible: false,
      chartColor: Colors.blueAccent,
      getValue: (entry) => entry.localVz,
      isAvailable: (entry) => entry.localVz != 0.0,
    ),

    // ========== 系统信息 ==========
    FlightLogParameter(
      id: 'rssi',
      name: 'RSSI',
      unit: '%',
      defaultVisible: false,
      chartColor: Colors.purple,
      getValue: (entry) => entry.rssi.toDouble(),
      isAvailable: (entry) => entry.rssi > 0,
    ),
    FlightLogParameter(
      id: 'load',
      name: AppText.ui('负载'),
      unit: '%',
      defaultVisible: false,
      chartColor: Colors.purpleAccent,
      getValue: (entry) => entry.load.toDouble(),
      isAvailable: (entry) => entry.load > 0,
    ),

    // ========== 控制调参数据 (CTUN) ==========
    FlightLogParameter(
      id: 'navRoll',
      name: AppText.ui('期望Roll'),
      unit: '°',
      defaultVisible: false,
      chartColor: Colors.red,
      getValue: (entry) => entry.navRoll,
      isAvailable: (entry) => entry.navRoll != 0.0,
    ),
    FlightLogParameter(
      id: 'navPitch',
      name: AppText.ui('期望Pitch'),
      unit: '°',
      defaultVisible: false,
      chartColor: Colors.green,
      getValue: (entry) => entry.navPitch,
      isAvailable: (entry) => entry.navPitch != 0.0,
    ),
    FlightLogParameter(
      id: 'throttleOut',
      name: AppText.ui('输出油门'),
      unit: '%',
      defaultVisible: false,
      chartColor: Colors.orange,
      getValue: (entry) => entry.throttleOut,
      isAvailable: (entry) => entry.throttleOut != 0.0,
    ),
    FlightLogParameter(
      id: 'throttleIn',
      name: AppText.ui('输入油门'),
      unit: '%',
      defaultVisible: false,
      chartColor: Colors.deepOrange,
      getValue: (entry) => entry.throttleIn,
      isAvailable: (entry) => entry.throttleIn != 0.0,
    ),
    FlightLogParameter(
      id: 'baroAlt',
      name: AppText.ui('气压高度'),
      unit: 'm',
      defaultVisible: false,
      chartColor: Colors.cyan,
      getValue: (entry) => entry.baroAlt,
      isAvailable: (entry) => entry.baroAlt != 0.0,
    ),
    FlightLogParameter(
      id: 'sonarAlt',
      name: AppText.ui('声纳高度'),
      unit: 'm',
      defaultVisible: false,
      chartColor: Colors.teal,
      getValue: (entry) => entry.sonarAlt,
      isAvailable: (entry) => entry.sonarAlt != 0.0,
    ),

    // ========== 导航调参数据 (NTUN/PSC) ==========
    FlightLogParameter(
      id: 'navDistance',
      name: AppText.ui('到航点距离'),
      unit: 'm',
      defaultVisible: false,
      chartColor: Colors.blue,
      getValue: (entry) => entry.navDistance,
      isAvailable: (entry) => entry.navDistance != 0.0,
    ),
    FlightLogParameter(
      id: 'navBearing',
      name: AppText.ui('导航航向'),
      unit: '°',
      defaultVisible: false,
      chartColor: Colors.blueAccent,
      getValue: (entry) => entry.navBearing,
      isAvailable: (entry) => entry.navBearing != 0.0,
    ),
    FlightLogParameter(
      id: 'targetBearing',
      name: AppText.ui('目标航向'),
      unit: '°',
      defaultVisible: false,
      chartColor: Colors.lightBlue,
      getValue: (entry) => entry.targetBearing,
      isAvailable: (entry) => entry.targetBearing != 0.0,
    ),
    FlightLogParameter(
      id: 'altitudeError',
      name: AppText.ui('高度误差'),
      unit: 'm',
      defaultVisible: false,
      chartColor: Colors.amber,
      getValue: (entry) => entry.altitudeError,
      isAvailable: (entry) => entry.altitudeError != 0.0,
    ),
    FlightLogParameter(
      id: 'crosstrackError',
      name: AppText.ui('横向误差'),
      unit: 'm',
      defaultVisible: false,
      chartColor: Colors.orange,
      getValue: (entry) => entry.crosstrackError,
      isAvailable: (entry) => entry.crosstrackError != 0.0,
    ),
    FlightLogParameter(
      id: 'airspeedError',
      name: AppText.ui('空速误差'),
      unit: 'm/s',
      defaultVisible: false,
      chartColor: Colors.deepOrange,
      getValue: (entry) => entry.airspeedError,
      isAvailable: (entry) => entry.airspeedError != 0.0,
    ),
    FlightLogParameter(
      id: 'targetAltitude',
      name: AppText.ui('目标高度'),
      unit: 'm',
      defaultVisible: false,
      chartColor: Colors.green,
      getValue: (entry) => entry.targetAltitude,
      isAvailable: (entry) => entry.targetAltitude != 0.0,
    ),
    FlightLogParameter(
      id: 'targetAirspeed',
      name: AppText.ui('目标空速'),
      unit: 'm/s',
      defaultVisible: false,
      chartColor: Colors.lightGreen,
      getValue: (entry) => entry.targetAirspeed,
      isAvailable: (entry) => entry.targetAirspeed != 0.0,
    ),

    // ========== 功率数据 (POWR) ==========
    FlightLogParameter(
      id: 'power',
      name: AppText.ui('功率'),
      unit: 'W',
      defaultVisible: false,
      chartColor: Colors.yellow,
      getValue: (entry) => entry.power,
      isAvailable: (entry) => entry.power != 0.0,
    ),
    FlightLogParameter(
      id: 'energy',
      name: AppText.ui('能量'),
      unit: 'Wh',
      defaultVisible: false,
      chartColor: Colors.yellowAccent,
      getValue: (entry) => entry.energy,
      isAvailable: (entry) => entry.energy != 0.0,
    ),

    // ========== 气压数据 (BAR/BARO) ==========
    FlightLogParameter(
      id: 'pressure',
      name: AppText.ui('气压'),
      unit: 'Pa',
      defaultVisible: false,
      chartColor: Colors.indigo,
      getValue: (entry) => entry.pressure,
      isAvailable: (entry) => entry.pressure != 0.0,
    ),
    FlightLogParameter(
      id: 'temperature',
      name: AppText.ui('温度'),
      unit: '°C',
      defaultVisible: false,
      chartColor: Colors.indigoAccent,
      getValue: (entry) => entry.temperature,
      isAvailable: (entry) => entry.temperature != 0.0,
    ),
  ];

  /// 获取所有参数
  static List<FlightLogParameter> getAllParameters() {
    return List.unmodifiable(_allParameters);
  }

  /// 根据ID获取参数
  static FlightLogParameter? getParameterById(String id) {
    try {
      return _allParameters.firstWhere((p) => p.id == id);
    } catch (e) {
      return null;
    }
  }

  /// 获取默认可见的参数ID列表
  static Set<String> getDefaultVisibleParameterIds() {
    return _allParameters
        .where((p) => p.defaultVisible)
        .map((p) => p.id)
        .toSet();
  }

  /// 根据分类获取参数
  static Map<FlightLogParameterCategory, List<FlightLogParameter>>
      getParametersByCategory() {
    final Map<FlightLogParameterCategory, List<FlightLogParameter>> result = {};
    final seenIds = <String>{};

    for (final param in _allParameters) {
      // `_allParameters` 中曾出现同 id 重复定义，只保留首条以免选择器里出现两行相同项
      if (!seenIds.add(param.id)) continue;

      FlightLogParameterCategory category;

      if (param.id == 'flightMode') {
        category = FlightLogParameterCategory.basic;
      } else if ([
        'altitude',
        'absoluteAltitude',
        'gpsStatus',
        'satellites',
        'hdop',
        'gpsEph',
        'gpsEpv',
        'courseOverGround'
      ].contains(param.id)) {
        category = FlightLogParameterCategory.gps;
      } else if ([
        'roll',
        'pitch',
        'yaw',
        'rollSpeed',
        'pitchSpeed',
        'yawSpeed',
        'heading'
      ].contains(param.id)) {
        category = FlightLogParameterCategory.attitude;
      } else if (['voltage', 'current', 'batteryRemaining', 'load']
          .contains(param.id)) {
        category = FlightLogParameterCategory.battery;
      } else if (['accX', 'accY', 'accZ', 'gyrX', 'gyrY', 'gyrZ']
          .contains(param.id)) {
        category = FlightLogParameterCategory.imu;
      } else if (['magX', 'magY', 'magZ'].contains(param.id)) {
        category = FlightLogParameterCategory.compass;
      } else if ([
        'speed',
        'airSpeed',
        'vx',
        'vy',
        'vz',
        'localVx',
        'localVy',
        'localVz'
      ].contains(param.id)) {
        category = FlightLogParameterCategory.speed;
      } else if ([
        'navRoll',
        'navPitch',
        'throttleOut',
        'throttleIn',
        'baroAlt',
        'sonarAlt'
      ].contains(param.id)) {
        category = FlightLogParameterCategory.control;
      } else if ([
        'navDistance',
        'navBearing',
        'targetBearing',
        'altitudeError',
        'crosstrackError',
        'airspeedError',
        'targetAltitude',
        'targetAirspeed'
      ].contains(param.id)) {
        category = FlightLogParameterCategory.navigation;
      } else if (['power', 'energy'].contains(param.id)) {
        category = FlightLogParameterCategory.power;
      } else if (['pressure', 'temperature'].contains(param.id)) {
        category = FlightLogParameterCategory.environment;
      } else {
        category = FlightLogParameterCategory.basic;
      }

      result.putIfAbsent(category, () => []).add(param);
    }

    return result;
  }

  /// 获取分类名称
  static String getCategoryName(FlightLogParameterCategory category) {
    switch (category) {
      case FlightLogParameterCategory.basic:
        return AppText.ui('基础信息');
      case FlightLogParameterCategory.gps:
        return AppText.ui('GPS信息');
      case FlightLogParameterCategory.attitude:
        return AppText.ui('姿态信息');
      case FlightLogParameterCategory.battery:
        return AppText.ui('电池信息');
      case FlightLogParameterCategory.imu:
        return AppText.ui('IMU数据');
      case FlightLogParameterCategory.compass:
        return AppText.ui('罗盘数据');
      case FlightLogParameterCategory.speed:
        return AppText.ui('速度数据');
      case FlightLogParameterCategory.control:
        return AppText.ui('控制调参数据');
      case FlightLogParameterCategory.navigation:
        return AppText.ui('导航调参数据');
      case FlightLogParameterCategory.power:
        return AppText.ui('功率数据');
      case FlightLogParameterCategory.environment:
        return AppText.ui('环境数据');
    }
  }
}
