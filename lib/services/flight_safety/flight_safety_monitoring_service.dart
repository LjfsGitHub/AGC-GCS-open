import 'package:flutter/foundation.dart';
import 'dart:async';
import '../../providers/telemetry_provider.dart';
import '../../models/telemetry_data.dart';
import 'rules/anomaly_detection_rules.dart';
import '../../services/alert_service.dart';
import '../../services/voice_service.dart';
import 'emergency_control_service.dart';

/// 异常检测结果
class AnomalyDetectionResult {
  final String type; // 异常类型
  final AnomalyLevel level; // 严重程度
  final String message;
  final String? suggestion;
  final Map<String, dynamic>? details;
  final DateTime timestamp;

  AnomalyDetectionResult({
    required this.type,
    required this.level,
    required this.message,
    this.suggestion,
    this.details,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();
}

/// 异常级别
enum AnomalyLevel {
  warning, // 警告
  critical, // 严重
  emergency, // 紧急
}

/// 飞行安全监测服务
/// 实时监测飞行数据，检测异常情况
class FlightSafetyMonitoringService {
  static FlightSafetyMonitoringService? _instance;
  static FlightSafetyMonitoringService get instance {
    _instance ??= FlightSafetyMonitoringService._();
    return _instance!;
  }

  FlightSafetyMonitoringService._();

  final AnomalyDetectionRules _rules = AnomalyDetectionRules.instance;
  final AlertService _alertService = AlertService();
  final VoiceService _voiceService = VoiceService();
  final EmergencyControlService _emergencyControlService =
      EmergencyControlService.instance;

  bool _isMonitoring = false;
  bool _isArmed = false;
  Timer? _monitoringTimer;

  // 历史数据（用于计算变化率）
  double? _lastAltitude;
  DateTime? _lastAltitudeTime;
  double? _lastRoll;
  double? _lastPitch;
  DateTime? _lastAttitudeTime;

  // 异常检测结果
  final List<AnomalyDetectionResult> _recentAnomalies = [];
  static const int _maxRecentAnomalies = 50;

  /// 开始监测（仅在解锁后激活）
  void startMonitoring() {
    if (_isMonitoring) {
      return;
    }

    _isMonitoring = true;
    _isArmed = true;
    _lastAltitude = null;
    _lastAltitudeTime = null;
    _lastRoll = null;
    _lastPitch = null;
    _lastAttitudeTime = null;
    _recentAnomalies.clear();

    debugPrint('✅ [FlightSafetyMonitoring] 开始飞行安全监测');

    // 异常检测由外部 [checkTelemetryData] 在遥测路径驱动；此处不再使用空转的 10Hz 定时器，避免无谓唤醒。
    _monitoringTimer?.cancel();
    _monitoringTimer = null;
  }

  /// 停止监测
  void stopMonitoring() {
    if (!_isMonitoring) {
      return;
    }

    _isMonitoring = false;
    _isArmed = false;
    _monitoringTimer?.cancel();
    _monitoringTimer = null;

    debugPrint('⏸️ [FlightSafetyMonitoring] 停止飞行安全监测');
  }

  /// 检查遥测数据（由外部调用）
  /// [isConnected] 底层连接状态（蓝牙/USB），用于优化连接状态判断
  Future<List<AnomalyDetectionResult>> checkTelemetryData(
    TelemetryData telemetryData, {
    bool? isConnected,
  }) async {
    if (!_isMonitoring || !_isArmed) {
      return [];
    }

    final anomalies = <AnomalyDetectionResult>[];

    // 1. 检查高度快速下降
    final altitudeAnomaly = _rules.checkAltitudeDescent(
        telemetryData, _lastAltitude, _lastAltitudeTime);
    if (altitudeAnomaly != null) {
      anomalies.add(altitudeAnomaly);
      _handleAnomaly(altitudeAnomaly);
    }
    _lastAltitude = telemetryData.relativeAltitudeM;
    _lastAltitudeTime = DateTime.now();

    // 2. 检查IMU姿态异常
    final imuAnomalies = _rules.checkImuAnomalies(
        telemetryData, _lastRoll, _lastPitch, _lastAttitudeTime);
    for (final anomaly in imuAnomalies) {
      anomalies.add(anomaly);
      _handleAnomaly(anomaly);
    }
    _lastRoll = telemetryData.roll;
    _lastPitch = telemetryData.pitch;
    _lastAttitudeTime = DateTime.now();

    // 3. 检查其他异常（传入底层连接状态，优化连接状态判断）
    final otherAnomalies = _rules.checkOtherAnomalies(
      telemetryData,
      isConnected: isConnected,
    );
    for (final anomaly in otherAnomalies) {
      anomalies.add(anomaly);
      _handleAnomaly(anomaly);
    }

    // 保存最近的异常
    _recentAnomalies.addAll(anomalies);
    if (_recentAnomalies.length > _maxRecentAnomalies) {
      _recentAnomalies.removeRange(
          0, _recentAnomalies.length - _maxRecentAnomalies);
    }

    return anomalies;
  }

  /// 处理异常
  void _handleAnomaly(AnomalyDetectionResult anomaly) {
    // 添加到报警服务
    int severity;
    switch (anomaly.level) {
      case AnomalyLevel.warning:
        severity = 4; // WARNING
        break;
      case AnomalyLevel.critical:
        severity = 2; // CRITICAL
        break;
      case AnomalyLevel.emergency:
        severity = 0; // EMERGENCY
        break;
    }

    _alertService.addAlert(severity, anomaly.message, 'FLIGHT_SAFETY');

    // 语音播报（仅严重和紧急情况）
    if (anomaly.level == AnomalyLevel.critical ||
        anomaly.level == AnomalyLevel.emergency) {
      _voiceService.speak(anomaly.message, priority: true);
    }

    // 紧急情况下执行紧急控制（如果用户已授权）
    if (anomaly.level == AnomalyLevel.emergency) {
      _handleEmergencyControl(anomaly);
    }
  }

  /// 处理紧急控制
  Future<void> _handleEmergencyControl(AnomalyDetectionResult anomaly) async {
    // 检查用户授权
    final isAuthorized = await _emergencyControlService.isAuthorized();
    if (!isAuthorized) {
      return; // 未授权，不执行紧急控制
    }

    // 根据异常类型执行相应的紧急控制
    switch (anomaly.type) {
      case 'altitude_descent':
      case 'imu_attitude':
      case 'imu_angular_velocity':
        // 高度快速下降或姿态异常，执行返航
        // 注意：这里需要通过TelemetryProvider获取，暂时注释
        // await _emergencyControlService.executeRtl(provider, reason: anomaly.message);
        debugPrint('🚨 [FlightSafety] 检测到紧急情况，建议执行返航: ${anomaly.message}');
        break;
      case 'battery_low':
        // 电池电压极低，执行降落
        // await _emergencyControlService.executeLand(provider, reason: anomaly.message);
        debugPrint('🚨 [FlightSafety] 检测到电池极低，建议执行降落: ${anomaly.message}');
        break;
      default:
        break;
    }
  }

  /// 获取最近的异常
  List<AnomalyDetectionResult> getRecentAnomalies() {
    return List.unmodifiable(_recentAnomalies);
  }

  /// 清除异常历史
  void clearAnomalyHistory() {
    _recentAnomalies.clear();
  }

  /// 检查是否正在监测
  bool get isMonitoring => _isMonitoring;

  /// 检查是否已解锁
  bool get isArmed => _isArmed;
}
