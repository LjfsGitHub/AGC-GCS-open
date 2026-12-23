import '../flight_controller_health_service.dart';
import '../../../models/telemetry_data.dart';
import '../../../utils/app_text.dart';

/// 健康检查规则库
/// 定义传感器、GPS、电池等健康检查规则
class HealthRules {
  static HealthRules? _instance;
  static HealthRules get instance {
    _instance ??= HealthRules._();
    return _instance!;
  }

  HealthRules._();

  /// 检查GPS健康状态
  HealthCheckResult? checkGpsHealth(TelemetryData telemetryData) {
    // GPS信号质量检查
    if (telemetryData.gpsFixType < 2) {
      return HealthCheckResult(
        category: 'GPS',
        level: HealthLevel.critical,
        message: AppText.tr('GPS未定位或信号质量差', 'GPS not fixed or poor signal quality'),
        suggestion: AppText.ui('请检查GPS天线连接和位置，确保在开阔区域'),
        details: {
          'fixType': telemetryData.gpsFixType,
          'satellites': telemetryData.satellitesVisible,
        },
      );
    }

    // 卫星数量检查
    if (telemetryData.satellitesVisible < 6) {
      return HealthCheckResult(
        category: 'GPS',
        level: HealthLevel.warning,
        message: AppText.tr('GPS卫星数量较少 (${telemetryData.satellitesVisible}颗)', 'Few GPS satellites (${telemetryData.satellitesVisible})'),
        suggestion: AppText.ui('建议等待更多卫星锁定，至少6颗卫星可获得良好定位'),
        details: {
          'satellites': telemetryData.satellitesVisible,
          'fixType': telemetryData.gpsFixType,
        },
      );
    }

    // GPS精度检查
    if (telemetryData.gpsEph > 3.0 || telemetryData.gpsEpv > 5.0) {
      return HealthCheckResult(
        category: 'GPS',
        level: HealthLevel.warning,
        message:
            '${AppText.ui('GPS精度较低 (水平: ')}${telemetryData.gpsEph.toStringAsFixed(2)}${AppText.ui('m, 垂直: ')}${telemetryData.gpsEpv.toStringAsFixed(2)}${'m)'}',
        suggestion: AppText.ui('GPS精度不足，建议等待GPS信号稳定'),
        details: {
          'eph': telemetryData.gpsEph,
          'epv': telemetryData.gpsEpv,
        },
      );
    }

    return null; // GPS健康
  }

  /// 检查电池健康状态
  HealthCheckResult? checkBatteryHealth(TelemetryData telemetryData) {
    final voltage = telemetryData.voltage; // V
    final current = telemetryData.current; // A
    final remaining = telemetryData.batteryRemaining; // %

    // 电池电压检查
    if (voltage < 10.0) {
      return HealthCheckResult(
        category: AppText.ui('电池'),
        level: HealthLevel.critical,
        message: AppText.tr('电池电压过低 (${voltage.toStringAsFixed(2)}V)', 'Battery voltage too low (${voltage.toStringAsFixed(2)}V)'),
        suggestion: AppText.ui('请立即降落并更换电池'),
        details: {
          'voltage': voltage,
          'remaining': remaining,
        },
      );
    } else if (voltage < 11.0) {
      return HealthCheckResult(
        category: AppText.ui('电池'),
        level: HealthLevel.warning,
        message: AppText.tr('电池电压较低 (${voltage.toStringAsFixed(2)}V)', 'Battery voltage low (${voltage.toStringAsFixed(2)}V)'),
        suggestion: AppText.ui('建议准备降落，电池电量不足'),
        details: {
          'voltage': voltage,
          'remaining': remaining,
        },
      );
    }

    // 电池剩余电量检查
    if (remaining < 20) {
      return HealthCheckResult(
        category: AppText.ui('电池'),
        level: HealthLevel.warning,
        message: AppText.tr('电池电量剩余 ${remaining}%', 'Battery remaining ${remaining}%'),
        suggestion: AppText.ui('建议准备返航或降落'),
        details: {
          'remaining': remaining,
          'voltage': voltage,
        },
      );
    }

    // 电流检查（异常高电流可能表示问题）
    if (current > 50.0) {
      return HealthCheckResult(
        category: AppText.ui('电池'),
        level: HealthLevel.warning,
        message: AppText.tr('电池电流异常高 (${current.toStringAsFixed(2)}A)', 'Battery current abnormally high (${current.toStringAsFixed(2)}A)'),
        suggestion: AppText.ui('请检查电机和电调是否正常'),
        details: {
          'current': current,
          'voltage': voltage,
        },
      );
    }

    return null; // 电池健康
  }

  /// 检查传感器健康状态
  List<HealthCheckResult> checkSensorHealth(TelemetryData telemetryData) {
    final results = <HealthCheckResult>[];

    // 检查传感器状态标志位
    // sensorsPresent: 传感器存在标志
    // sensorsEnabled: 传感器启用标志
    // sensorsHealth: 传感器健康标志

    if (telemetryData.sensorsPresent == 0) {
      results.add(HealthCheckResult(
        category: AppText.ui('传感器'),
        level: HealthLevel.critical,
        message: AppText.tr('未检测到传感器', 'No sensor detected'),
        suggestion: AppText.ui('请检查传感器连接'),
      ));
      return results;
    }

    // 检查传感器健康标志
    // 位0: 3D陀螺仪, 位1: 3D加速度计, 位2: 3D磁力计, 位3: 绝对压力, 位4: 差分压力, 位5: GPS, 位6: 光流
    final sensorNames = [AppText.ui('陀螺仪'), AppText.ui('加速度计'), AppText.ui('磁力计'), AppText.ui('气压计'), AppText.ui('空速计'), 'GPS', AppText.ui('光流')];
    for (int i = 0; i < 7; i++) {
      final sensorPresent = (telemetryData.sensorsPresent & (1 << i)) != 0;
      final sensorEnabled = (telemetryData.sensorsEnabled & (1 << i)) != 0;
      final sensorHealthy = (telemetryData.sensorsHealth & (1 << i)) != 0;

      if (sensorPresent && sensorEnabled && !sensorHealthy) {
        results.add(HealthCheckResult(
          category: AppText.ui('传感器'),
          level: HealthLevel.warning,
          message: AppText.tr('${sensorNames[i]}状态异常', '${sensorNames[i]} is unhealthy'),
          suggestion: '${AppText.ui('请检查')}${sensorNames[i]}${AppText.ui('连接和校准')}',
          details: {'sensorIndex': i},
        ));
      }
    }

    return results;
  }

  /// 检查系统状态
  HealthCheckResult? checkSystemStatus(TelemetryData telemetryData) {
    // 检查系统状态（MAV_STATE）
    // 0: 未初始化, 1: 启动中, 2: 校准中, 3: 待机, 4: 激活, 5: 关键, 6: 紧急, 7: 关机, 8: 终止
    final status = telemetryData.systemStatus;

    // 获取状态描述
    String getStatusDescription(int statusCode) {
      switch (statusCode) {
        case 0:
          return AppText.ui('未初始化');
        case 1:
          return AppText.ui('启动中');
        case 2:
          return AppText.ui('校准中');
        case 3:
          return AppText.ui('待机');
        case 4:
          return AppText.ui('激活');
        case 5:
          return AppText.ui('关键状态（故障保护）');
        case 6:
          return AppText.ui('紧急状态（失控）');
        case 7:
          return AppText.ui('关机');
        case 8:
          return AppText.ui('终止');
        default:
          return AppText.ui('未知状态');
      }
    }

    // 检查关键和紧急状态
    if (status == 5) {
      // MAV_STATE_CRITICAL: 系统处于非正常飞行模式（故障保护），但仍可导航
      return HealthCheckResult(
        category: AppText.ui('系统'),
        level: HealthLevel.critical,
        message: AppText.tr('系统状态: ${getStatusDescription(status)}', 'System status: ${getStatusDescription(status)}'),
        suggestion: AppText.ui('请立即检查飞控状态，必要时降落'),
        details: {'systemStatus': status},
      );
    } else if (status == 6) {
      // MAV_STATE_EMERGENCY: 系统失控，正在下降
      return HealthCheckResult(
        category: AppText.ui('系统'),
        level: HealthLevel.critical,
        message: AppText.tr('系统状态: ${getStatusDescription(status)}', 'System status: ${getStatusDescription(status)}'),
        suggestion: AppText.ui('系统已失控！请立即采取紧急措施，准备降落'),
        details: {'systemStatus': status},
      );
    }

    // 检查解锁状态
    if (telemetryData.isArmed) {
      // 解锁状态下检查关键参数
      if (telemetryData.gpsFixType < 2) {
        return HealthCheckResult(
          category: AppText.ui('系统'),
          level: HealthLevel.warning,
          message: AppText.tr('已解锁但GPS未定位', 'Armed but GPS not fixed'),
          suggestion: AppText.ui('建议等待GPS定位后再起飞'),
          details: {
            'armed': true,
            'gpsFixType': telemetryData.gpsFixType,
          },
        );
      }
    }

    return null;
  }

  /// 检查连接状态
  /// [telemetryData] 遥测数据
  /// [isConnected] 连接状态，如果为null则通过数据更新时间判断
  HealthCheckResult? checkConnectionStatus(
    TelemetryData telemetryData, {
    bool? isConnected,
  }) {
    // 如果提供了连接状态，优先使用
    if (isConnected != null) {
      if (!isConnected) {
        return HealthCheckResult(
          category: AppText.ui('连接'),
          level: HealthLevel.critical,
          message: AppText.tr('与飞控连接已断开', 'Disconnected from flight controller'),
          suggestion: AppText.ui('请检查通信链路（蓝牙/USB/网络）'),
          details: {
            'lastUpdate': telemetryData.lastUpdate.toIso8601String(),
          },
        );
      }
      // 连接正常，但检查数据更新频率
      final timeSinceUpdate =
          DateTime.now().difference(telemetryData.lastUpdate);
      if (timeSinceUpdate.inSeconds > 3) {
        return HealthCheckResult(
          category: AppText.ui('连接'),
          level: HealthLevel.warning,
          message: AppText.tr('数据更新延迟 (${timeSinceUpdate.inSeconds}秒)', 'Data update delay (${timeSinceUpdate.inSeconds}s)'),
          suggestion: AppText.ui('请检查通信链路质量'),
          details: {
            'delay': timeSinceUpdate.inSeconds,
          },
        );
      }
      return null; // 连接正常且数据更新及时
    }

    // 如果没有提供连接状态，通过数据更新频率来判断
    final timeSinceUpdate = DateTime.now().difference(telemetryData.lastUpdate);

    if (timeSinceUpdate.inSeconds > 5) {
      // 超过5秒未更新，认为连接已断开
      return HealthCheckResult(
        category: AppText.ui('连接'),
        level: HealthLevel.critical,
        message: AppText.tr('与飞控连接已断开', 'Disconnected from flight controller'),
        suggestion: AppText.ui('请检查通信链路（蓝牙/USB/网络）'),
        details: {
          'lastUpdate': telemetryData.lastUpdate.toIso8601String(),
          'delay': timeSinceUpdate.inSeconds,
        },
      );
    } else if (timeSinceUpdate.inSeconds > 3) {
      // 超过3秒但未超过5秒，可能是延迟
      return HealthCheckResult(
        category: AppText.ui('连接'),
        level: HealthLevel.warning,
        message: AppText.tr('数据更新延迟 (${timeSinceUpdate.inSeconds}秒)', 'Data update delay (${timeSinceUpdate.inSeconds}s)'),
        suggestion: AppText.ui('请检查通信链路质量'),
        details: {
          'delay': timeSinceUpdate.inSeconds,
        },
      );
    }

    return null; // 连接正常
  }
}
