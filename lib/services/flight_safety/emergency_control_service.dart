import 'package:flutter/foundation.dart';
import '../../services/connection_service.dart';
import '../../providers/telemetry_provider.dart';
import '../../protocol/mavlink_command_builder.dart';
import '../../services/storage_service.dart';
import '../../services/alert_service.dart';
import 'flight_safety_monitoring_service.dart';
import '../../utils/app_text.dart';

/// 紧急控制操作类型
enum EmergencyControlAction {
  rtl, // 返航
  land, // 降落
  disarm, // 解锁（仅在极端情况下）
}

/// 紧急控制日志条目
class EmergencyControlLogEntry {
  final EmergencyControlAction action;
  final DateTime timestamp;
  final String reason;
  final bool success;
  final String? errorMessage;

  EmergencyControlLogEntry({
    required this.action,
    required this.timestamp,
    required this.reason,
    required this.success,
    this.errorMessage,
  });
}

/// 紧急控制服务
/// 执行紧急控制动作（需要用户提前授权）
class EmergencyControlService {
  static EmergencyControlService? _instance;
  static EmergencyControlService get instance {
    _instance ??= EmergencyControlService._();
    return _instance!;
  }

  EmergencyControlService._();

  final StorageService _storageService = StorageService();
  final AlertService _alertService = AlertService();
  final ConnectionService _connectionService = ConnectionService();

  // 紧急控制日志
  final List<EmergencyControlLogEntry> _controlLog = [];
  static const int _maxLogEntries = 100;

  /// 检查用户是否授权紧急控制
  Future<bool> isAuthorized() async {
    if (!_storageService.isInitialized) {
      await _storageService.init();
    }
    return _storageService.getBool('allow_emergency_control', false);
  }

  /// 执行紧急返航
  Future<bool> executeRtl(TelemetryProvider provider, {String? reason}) async {
    // 检查授权
    if (!await isAuthorized()) {
      debugPrint('❌ [EmergencyControl] 用户未授权紧急控制');
      _alertService.addAlert(3, AppText.ui('紧急控制未授权，请在设置中启用'), 'EMERGENCY_CONTROL');
      return false;
    }

    // 检查连接
    if (!_connectionService.isConnected) {
      debugPrint('❌ [EmergencyControl] 未连接，无法执行返航');
      _alertService.addAlert(3, AppText.ui('未连接，无法执行返航'), 'EMERGENCY_CONTROL');
      _addLogEntry(
          EmergencyControlAction.rtl, reason ?? AppText.ui('未知原因'), false, 'Not connected');
      return false;
    }

    try {
      final fcT = provider.resolveMavlinkAutopilotCommandTarget();
      final targetSystem = fcT.$1;
      final targetComponent = fcT.$2;

      debugPrint('🚨 [EmergencyControl] 执行紧急返航');
      final result = await MavlinkCommandBuilder.sendRTLCommand(
        _connectionService,
        targetSystem,
        targetComponent,
      );

      if (result) {
        _alertService.addAlert(2, AppText.ui('紧急返航命令已发送'), 'EMERGENCY_CONTROL');
        _addLogEntry(EmergencyControlAction.rtl, reason ?? AppText.ui('异常检测触发'), true);
        return true;
      } else {
        _alertService.addAlert(3, AppText.ui('紧急返航命令发送失败'), 'EMERGENCY_CONTROL');
        _addLogEntry(
            EmergencyControlAction.rtl, reason ?? AppText.ui('异常检测触发'), false, AppText.ui('命令发送失败'));
        return false;
      }
    } catch (e) {
      debugPrint('❌ [EmergencyControl] 执行返航异常: $e');
      _alertService.addAlert(3, '${AppText.ui('执行返航异常: ')}${e}', 'EMERGENCY_CONTROL');
      _addLogEntry(
          EmergencyControlAction.rtl, reason ?? AppText.ui('异常检测触发'), false, e.toString());
      return false;
    }
  }

  /// 执行紧急降落
  Future<bool> executeLand(TelemetryProvider provider, {String? reason}) async {
    // 检查授权
    if (!await isAuthorized()) {
      debugPrint('❌ [EmergencyControl] 用户未授权紧急控制');
      _alertService.addAlert(3, AppText.ui('紧急控制未授权，请在设置中启用'), 'EMERGENCY_CONTROL');
      return false;
    }

    // 检查连接
    if (!_connectionService.isConnected) {
      debugPrint('❌ [EmergencyControl] 未连接，无法执行降落');
      _alertService.addAlert(3, AppText.ui('未连接，无法执行降落'), 'EMERGENCY_CONTROL');
      _addLogEntry(EmergencyControlAction.land, reason ?? AppText.ui('未知原因'), false,
          'Not connected');
      return false;
    }

    try {
      final fcT = provider.resolveMavlinkAutopilotCommandTarget();
      final targetSystem = fcT.$1;
      final targetComponent = fcT.$2;

      debugPrint('🚨 [EmergencyControl] 执行紧急降落');
      final result = await MavlinkCommandBuilder.sendLandCommand(
        _connectionService,
        targetSystem,
        targetComponent,
      );

      if (result) {
        _alertService.addAlert(2, AppText.ui('紧急降落命令已发送'), 'EMERGENCY_CONTROL');
        _addLogEntry(EmergencyControlAction.land, reason ?? AppText.ui('异常检测触发'), true);
        return true;
      } else {
        _alertService.addAlert(3, AppText.ui('紧急降落命令发送失败'), 'EMERGENCY_CONTROL');
        _addLogEntry(
            EmergencyControlAction.land, reason ?? AppText.ui('异常检测触发'), false, AppText.ui('命令发送失败'));
        return false;
      }
    } catch (e) {
      debugPrint('❌ [EmergencyControl] 执行降落异常: $e');
      _alertService.addAlert(3, '${AppText.ui('执行降落异常: ')}${e}', 'EMERGENCY_CONTROL');
      _addLogEntry(
          EmergencyControlAction.land, reason ?? AppText.ui('异常检测触发'), false, e.toString());
      return false;
    }
  }

  /// 执行紧急解锁（仅在极端情况下）
  Future<bool> executeDisarm(TelemetryProvider provider,
      {String? reason}) async {
    // 检查授权
    if (!await isAuthorized()) {
      debugPrint('❌ [EmergencyControl] 用户未授权紧急控制');
      _alertService.addAlert(3, AppText.ui('紧急控制未授权，请在设置中启用'), 'EMERGENCY_CONTROL');
      return false;
    }

    // 检查连接
    if (!_connectionService.isConnected) {
      debugPrint('❌ [EmergencyControl] 未连接，无法执行解锁');
      _alertService.addAlert(3, AppText.ui('未连接，无法执行解锁'), 'EMERGENCY_CONTROL');
      _addLogEntry(EmergencyControlAction.disarm, reason ?? AppText.ui('未知原因'), false,
          'Not connected');
      return false;
    }

    try {
      final fcT = provider.resolveMavlinkAutopilotCommandTarget();
      final targetSystem = fcT.$1;
      final targetComponent = fcT.$2;

      debugPrint('🚨 [EmergencyControl] 执行紧急解锁');
      final result = await MavlinkCommandBuilder.sendDisarmCommand(
        _connectionService,
        targetSystem,
        targetComponent,
      );

      if (result) {
        _alertService.addAlert(2, AppText.ui('紧急解锁命令已发送'), 'EMERGENCY_CONTROL');
        _addLogEntry(EmergencyControlAction.disarm, reason ?? AppText.ui('极端情况'), true);
        return true;
      } else {
        _alertService.addAlert(3, AppText.ui('紧急解锁命令发送失败'), 'EMERGENCY_CONTROL');
        _addLogEntry(
            EmergencyControlAction.disarm, reason ?? AppText.ui('极端情况'), false, AppText.ui('命令发送失败'));
        return false;
      }
    } catch (e) {
      debugPrint('❌ [EmergencyControl] 执行解锁异常: $e');
      _alertService.addAlert(3, '${AppText.ui('执行解锁异常: ')}${e}', 'EMERGENCY_CONTROL');
      _addLogEntry(
          EmergencyControlAction.disarm, reason ?? AppText.ui('极端情况'), false, e.toString());
      return false;
    }
  }

  /// 添加日志条目
  void _addLogEntry(
    EmergencyControlAction action,
    String reason,
    bool success, [
    String? errorMessage,
  ]) {
    _controlLog.add(EmergencyControlLogEntry(
      action: action,
      timestamp: DateTime.now(),
      reason: reason,
      success: success,
      errorMessage: errorMessage,
    ));

    // 限制日志数量
    if (_controlLog.length > _maxLogEntries) {
      _controlLog.removeAt(0);
    }
  }

  /// 获取控制日志
  List<EmergencyControlLogEntry> getControlLog() {
    return List.unmodifiable(_controlLog);
  }

  /// 清除日志
  void clearLog() {
    _controlLog.clear();
  }
}
