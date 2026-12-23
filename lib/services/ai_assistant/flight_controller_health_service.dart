import 'package:flutter/foundation.dart';
import '../../providers/telemetry_provider.dart';
import '../../models/telemetry_data.dart';
import 'rules/health_rules.dart';
import '../../utils/app_text.dart';

/// 健康状态级别
enum HealthLevel {
  healthy, // 健康
  warning, // 警告
  critical, // 严重
}

/// 健康检查结果
class HealthCheckResult {
  final String category; // 类别：GPS、电池、传感器等
  final HealthLevel level;
  final String message;
  final String? suggestion;
  final Map<String, dynamic>? details;

  HealthCheckResult({
    required this.category,
    required this.level,
    required this.message,
    this.suggestion,
    this.details,
  });
}

/// 飞控健康状态报告
class HealthStatusReport {
  final HealthLevel overallLevel;
  final List<HealthCheckResult> checks;
  final DateTime timestamp;

  HealthStatusReport({
    required this.overallLevel,
    required this.checks,
    required this.timestamp,
  });

  int get errorCount =>
      checks.where((c) => c.level == HealthLevel.critical).length;
  int get warningCount =>
      checks.where((c) => c.level == HealthLevel.warning).length;
}

/// 飞控状态检测服务
/// 用于检测飞控状态是否正常
class FlightControllerHealthService {
  static FlightControllerHealthService? _instance;
  static FlightControllerHealthService get instance {
    _instance ??= FlightControllerHealthService._();
    return _instance!;
  }

  FlightControllerHealthService._();

  final HealthRules _rules = HealthRules.instance;

  /// 执行健康检查
  /// [telemetryData] 遥测数据
  /// [isConnected] 连接状态，如果为null则通过数据更新时间判断
  Future<HealthStatusReport> performHealthCheck(
    TelemetryData telemetryData, {
    bool? isConnected,
  }) async {
    final checks = <HealthCheckResult>[];

    // 1. GPS健康检查
    final gpsCheck = _rules.checkGpsHealth(telemetryData);
    if (gpsCheck != null) {
      checks.add(gpsCheck);
    }

    // 2. 电池健康检查
    final batteryCheck = _rules.checkBatteryHealth(telemetryData);
    if (batteryCheck != null) {
      checks.add(batteryCheck);
    }

    // 3. 传感器健康检查
    final sensorChecks = _rules.checkSensorHealth(telemetryData);
    checks.addAll(sensorChecks);

    // 4. 系统状态检查
    final systemCheck = _rules.checkSystemStatus(telemetryData);
    if (systemCheck != null) {
      checks.add(systemCheck);
    }

    // 5. 连接状态检查（优先使用传入的连接状态）
    final connectionCheck = _rules.checkConnectionStatus(
      telemetryData,
      isConnected: isConnected,
    );
    if (connectionCheck != null) {
      checks.add(connectionCheck);
    }

    // 确定整体健康级别
    HealthLevel overallLevel = HealthLevel.healthy;
    if (checks.any((c) => c.level == HealthLevel.critical)) {
      overallLevel = HealthLevel.critical;
    } else if (checks.any((c) => c.level == HealthLevel.warning)) {
      overallLevel = HealthLevel.warning;
    }

    return HealthStatusReport(
      overallLevel: overallLevel,
      checks: checks,
      timestamp: DateTime.now(),
    );
  }

  /// 获取健康状态摘要
  String getHealthSummary(HealthStatusReport report) {
    if (report.overallLevel == HealthLevel.healthy) {
      return AppText.ui('飞控状态正常');
    } else if (report.overallLevel == HealthLevel.warning) {
      return '${AppText.ui('飞控状态：')}${report.warningCount}${AppText.ui('个警告')}';
    } else {
      return '${AppText.ui('飞控状态：')}${report.errorCount}${AppText.ui('个严重问题')}';
    }
  }
}
