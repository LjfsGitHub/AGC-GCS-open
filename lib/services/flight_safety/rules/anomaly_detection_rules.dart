import '../flight_safety_monitoring_service.dart';
import '../../../models/telemetry_data.dart';
import 'dart:math' as math;
import '../../../utils/app_text.dart';

/// 异常检测规则库
/// 定义高度下降、IMU异常等检测规则
class AnomalyDetectionRules {
  static AnomalyDetectionRules? _instance;
  static AnomalyDetectionRules get instance {
    _instance ??= AnomalyDetectionRules._();
    return _instance!;
  }

  AnomalyDetectionRules._();

  // 检测阈值（可配置）
  static const double _criticalDescentRate = 10.0; // m/s，严重下降率
  static const double _warningDescentRate = 5.0; // m/s，警告下降率
  static const double _criticalAttitudeAngle = 60.0; // 度，严重姿态角
  static const double _warningAttitudeAngle = 45.0; // 度，警告姿态角
  static const double _criticalAngularVelocity = 300.0; // deg/s，严重角速度
  static const double _warningAngularVelocity = 200.0; // deg/s，警告角速度
  static const int _gpsLossTimeout = 3; // 秒，GPS丢失超时

  /// 检查高度快速下降
  AnomalyDetectionResult? checkAltitudeDescent(
    TelemetryData telemetryData,
    double? lastAltitude,
    DateTime? lastAltitudeTime,
  ) {
    if (lastAltitude == null || lastAltitudeTime == null) {
      return null; // 没有历史数据，无法计算下降率
    }

    final currentAltitude = telemetryData.relativeAltitudeM;
    final timeDelta =
        DateTime.now().difference(lastAltitudeTime).inMilliseconds /
            1000.0; // 秒

    if (timeDelta <= 0) {
      return null;
    }

    final altitudeDelta = currentAltitude - lastAltitude;
    final descentRate = -altitudeDelta / timeDelta; // 下降率为正

    if (descentRate > _criticalDescentRate) {
      return AnomalyDetectionResult(
        type: 'altitude_descent',
        level: AnomalyLevel.emergency,
        message: AppText.tr('高度快速下降！下降率: ${descentRate.toStringAsFixed(1)}m/s', 'Altitude dropping fast! Descent rate: ${descentRate.toStringAsFixed(1)}m/s'),
        suggestion: AppText.ui('请立即检查飞机状态，必要时执行紧急返航'),
        details: {
          'descentRate': descentRate,
          'currentAltitude': currentAltitude,
          'lastAltitude': lastAltitude,
        },
      );
    } else if (descentRate > _warningDescentRate) {
      return AnomalyDetectionResult(
        type: 'altitude_descent',
        level: AnomalyLevel.critical,
        message: AppText.tr('高度下降过快，下降率: ${descentRate.toStringAsFixed(1)}m/s', 'Altitude dropping too fast, descent rate: ${descentRate.toStringAsFixed(1)}m/s'),
        suggestion: AppText.ui('请检查飞机状态，准备执行返航'),
        details: {
          'descentRate': descentRate,
          'currentAltitude': currentAltitude,
        },
      );
    }

    return null;
  }

  /// 检查IMU姿态异常
  List<AnomalyDetectionResult> checkImuAnomalies(
    TelemetryData telemetryData,
    double? lastRoll,
    double? lastPitch,
    DateTime? lastAttitudeTime,
  ) {
    final anomalies = <AnomalyDetectionResult>[];

    // 检查姿态角异常
    final rollDeg = telemetryData.roll * 180 / math.pi;
    final pitchDeg = telemetryData.pitch * 180 / math.pi;

    if (rollDeg.abs() > _criticalAttitudeAngle ||
        pitchDeg.abs() > _criticalAttitudeAngle) {
      anomalies.add(AnomalyDetectionResult(
        type: 'imu_attitude',
        level: AnomalyLevel.emergency,
        message:
            '${AppText.ui('IMU姿态异常！Roll: ')}${rollDeg.toStringAsFixed(1)}${'°, Pitch: '}${pitchDeg.toStringAsFixed(1)}${'°'}',
        suggestion: AppText.ui('飞机姿态异常，请立即检查并执行紧急返航'),
        details: {
          'roll': rollDeg,
          'pitch': pitchDeg,
        },
      ));
    } else if (rollDeg.abs() > _warningAttitudeAngle ||
        pitchDeg.abs() > _warningAttitudeAngle) {
      anomalies.add(AnomalyDetectionResult(
        type: 'imu_attitude',
        level: AnomalyLevel.critical,
        message:
            '${AppText.ui('IMU姿态异常，Roll: ')}${rollDeg.toStringAsFixed(1)}${'°, Pitch: '}${pitchDeg.toStringAsFixed(1)}${'°'}',
        suggestion: AppText.ui('请检查飞机姿态，准备执行返航'),
        details: {
          'roll': rollDeg,
          'pitch': pitchDeg,
        },
      ));
    }

    // 检查角速度异常
    if (lastRoll != null && lastPitch != null && lastAttitudeTime != null) {
      final timeDelta =
          DateTime.now().difference(lastAttitudeTime).inMilliseconds / 1000.0;
      if (timeDelta > 0) {
        final rollSpeed =
            ((telemetryData.roll - lastRoll) * 180 / math.pi / timeDelta).abs();
        final pitchSpeed =
            ((telemetryData.pitch - lastPitch) * 180 / math.pi / timeDelta)
                .abs();

        if (rollSpeed > _criticalAngularVelocity ||
            pitchSpeed > _criticalAngularVelocity) {
          anomalies.add(AnomalyDetectionResult(
            type: 'imu_angular_velocity',
            level: AnomalyLevel.emergency,
            message:
                '${AppText.ui('IMU角速度异常！Roll速度: ')}${rollSpeed.toStringAsFixed(1)}${AppText.ui('°/s, Pitch速度: ')}${pitchSpeed.toStringAsFixed(1)}${'°/s'}',
            suggestion: AppText.ui('飞机旋转异常，请立即检查并执行紧急返航'),
            details: {
              'rollSpeed': rollSpeed,
              'pitchSpeed': pitchSpeed,
            },
          ));
        } else if (rollSpeed > _warningAngularVelocity ||
            pitchSpeed > _warningAngularVelocity) {
          anomalies.add(AnomalyDetectionResult(
            type: 'imu_angular_velocity',
            level: AnomalyLevel.critical,
            message:
                '${AppText.ui('IMU角速度异常，Roll速度: ')}${rollSpeed.toStringAsFixed(1)}${AppText.ui('°/s, Pitch速度: ')}${pitchSpeed.toStringAsFixed(1)}${'°/s'}',
            suggestion: AppText.ui('请检查飞机旋转状态'),
            details: {
              'rollSpeed': rollSpeed,
              'pitchSpeed': pitchSpeed,
            },
          ));
        }
      }
    }

    return anomalies;
  }

  /// 检查其他异常
  /// [isConnected] 底层连接状态（蓝牙/USB），如果为null则通过数据更新时间判断
  List<AnomalyDetectionResult> checkOtherAnomalies(
    TelemetryData telemetryData, {
    bool? isConnected,
  }) {
    final anomalies = <AnomalyDetectionResult>[];

    // GPS丢失检查
    if (telemetryData.gpsFixType < 2) {
      // 这里需要跟踪GPS丢失的时间，暂时简化处理
      anomalies.add(AnomalyDetectionResult(
        type: 'gps_loss',
        level: AnomalyLevel.critical,
        message: AppText.tr('GPS信号丢失', 'GPS signal lost'),
        suggestion: AppText.ui('请检查GPS天线连接，确保在开阔区域'),
        details: {
          'fixType': telemetryData.gpsFixType,
          'satellites': telemetryData.satellitesVisible,
        },
      ));
    }

    // 电池电压过低检查
    final voltage = telemetryData.voltage;
    if (voltage < 10.0) {
      anomalies.add(AnomalyDetectionResult(
        type: 'battery_low',
        level: AnomalyLevel.emergency,
        message: AppText.tr('电池电压极低！${voltage.toStringAsFixed(2)}V', 'Battery voltage critically low! ${voltage.toStringAsFixed(2)}V'),
        suggestion: AppText.ui('请立即降落并更换电池'),
        details: {
          'voltage': voltage,
          'remaining': telemetryData.batteryRemaining,
        },
      ));
    } else if (voltage < 11.0) {
      anomalies.add(AnomalyDetectionResult(
        type: 'battery_low',
        level: AnomalyLevel.critical,
        message: AppText.tr('电池电压过低，${voltage.toStringAsFixed(2)}V', 'Battery voltage too low, ${voltage.toStringAsFixed(2)}V'),
        suggestion: AppText.ui('建议立即返航或降落'),
        details: {
          'voltage': voltage,
          'remaining': telemetryData.batteryRemaining,
        },
      ));
    }

    // 连接状态检查（优化：同时考虑底层连接状态和MAVLink数据更新状态）
    final timeSinceUpdate = DateTime.now().difference(telemetryData.lastUpdate);
    final dataUpdateDelayed = timeSinceUpdate.inSeconds > 3; // 超过3秒未更新数据

    if (isConnected != null) {
      // 如果提供了底层连接状态，优先使用
      if (!isConnected) {
        // 底层连接已断开，明确显示"连接已断开"
        anomalies.add(AnomalyDetectionResult(
          type: 'connection_lost',
          level: AnomalyLevel.emergency,
          message: AppText.tr('与飞控连接已断开', 'Disconnected from flight controller'),
          suggestion: AppText.ui('请检查通信链路（蓝牙/USB/网络），必要时执行紧急返航'),
          details: {
            'lastUpdate': telemetryData.lastUpdate.toIso8601String(),
            'timeSinceUpdate': timeSinceUpdate.inSeconds,
          },
        ));
      } else if (dataUpdateDelayed) {
        // 底层连接存在，但数据更新延迟（可能是心跳包丢失或数据解析失败）
        // 显示警告而不是"连接已断开"
        anomalies.add(AnomalyDetectionResult(
          type: 'connection_delay',
          level: AnomalyLevel.warning,
          message: AppText.tr('数据更新延迟 (${timeSinceUpdate.inSeconds}秒)', 'Data update delay (${timeSinceUpdate.inSeconds}s)'),
          suggestion: AppText.ui('底层连接正常，但MAVLink数据更新延迟，请检查通信质量'),
          details: {
            'lastUpdate': telemetryData.lastUpdate.toIso8601String(),
            'timeSinceUpdate': timeSinceUpdate.inSeconds,
          },
        ));
      }
    } else {
      // 如果没有提供底层连接状态，通过数据更新频率来判断
      if (timeSinceUpdate.inSeconds > 5) {
        // 超过5秒未更新，认为连接已断开
        anomalies.add(AnomalyDetectionResult(
          type: 'connection_lost',
          level: AnomalyLevel.emergency,
          message: AppText.tr('与飞控连接已断开', 'Disconnected from flight controller'),
          suggestion: AppText.ui('请检查通信链路（蓝牙/USB/网络），必要时执行紧急返航'),
          details: {
            'lastUpdate': telemetryData.lastUpdate.toIso8601String(),
            'timeSinceUpdate': timeSinceUpdate.inSeconds,
          },
        ));
      }
    }

    return anomalies;
  }
}
