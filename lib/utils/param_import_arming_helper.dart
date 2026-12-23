import 'package:flutter/foundation.dart';
import '../firmware/firmware_plugin_registry.dart';
import '../protocol/mavlink_command_builder.dart';
import '../services/connection_service.dart';

/// 参数导入期间屏蔽 ARMING_RUDDER（杆式解锁）、强制 ARMING_REQUIRE=1（需 GCS 解锁），避免写参/重启时飞控处于解锁状态。
/// 使用方式：写参开始前调用 [suppressArmingRudderBeforeImport] 与 [suppressArmingRequireBeforeImport]，写参结束后调用对应的 restore。
class ParamImportArmingHelper {
  static const String _paramName = 'ARMING_RUDDER';
  static const double _suppressValue = 0.0;
  static const int _paramType = 9; // MAV_PARAM_TYPE_REAL32

  static const String _armingRequireParamName = 'ARMING_REQUIRE';
  static const double _armingRequireSuppressValue =
      1.0; // 1=需 GCS 等才能解锁，避免导入时飞控处于解锁状态
  static const int _armingRequireParamType = 9; // MAV_PARAM_TYPE_REAL32

  /// 写参前：将 ARMING_RUDDER 置 0，并从待写映射中移除（写入时跳过），返回原值及目标值。
  ///
  /// [paramsToWriteMaps] 待写入的参数映射列表（如 rootParamsToSet、otherParams），会从所有映射中移除 ARMING_RUDDER。
  /// 返回 (original, intended)：原值为飞控当前值，目标值为配置中的值；恢复时优先用 intended，否则用 original。
  static Future<({double? original, double? intended})>
      suppressArmingRudderBeforeImport(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    Map<String, double>? currentParameters,
    List<Map<String, double>> paramsToWriteMaps,
  ) async {
    if (FirmwarePluginRegistry.isPx4) return (original: null, intended: null);
    final original = currentParameters?[_paramName]?.toDouble();
    double? intended;
    for (final m in paramsToWriteMaps) {
      intended ??= m.remove(_paramName);
    }

    if (!connectionService.isConnected) {
      if (intended != null && paramsToWriteMaps.isNotEmpty) {
        paramsToWriteMaps.first[_paramName] = intended;
      }
      return (original: original, intended: intended);
    }

    try {
      final ok = await MavlinkCommandBuilder.setParam(
        connectionService,
        targetSystem,
        targetComponent,
        _paramName,
        _suppressValue,
        _paramType,
      );
      if (ok) {
        if (kDebugMode) {
          debugPrint(
              '🔒 [ParamImportArming] ARMING_RUDDER 已临时设为 0，写参结束后将恢复为 ${intended ?? original}');
        }
      } else {
        if (kDebugMode) {
          debugPrint(
              '⚠️ [ParamImportArming] 设置 ARMING_RUDDER=0 失败（可能机型不支持），继续写参');
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('⚠️ [ParamImportArming] 设置 ARMING_RUDDER=0 异常: $e');
      }
    }

    return (original: original, intended: intended);
  }

  /// 写参后：恢复 ARMING_RUDDER 为目标值。
  ///
  /// [value] 来自 [suppressArmingRudderBeforeImport] 的 intended 或 original；若为 null 则跳过。
  static Future<void> restoreArmingRudderAfterImport(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    double? value,
  ) async {
    if (value == null || !connectionService.isConnected) return;

    try {
      final ok = await MavlinkCommandBuilder.setParam(
        connectionService,
        targetSystem,
        targetComponent,
        _paramName,
        value,
        _paramType,
      );
      if (ok && kDebugMode) {
        debugPrint('🔒 [ParamImportArming] ARMING_RUDDER 已恢复为 $value');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('⚠️ [ParamImportArming] 恢复 ARMING_RUDDER 异常: $e');
      }
    }
  }

  /// 写参前：将 ARMING_REQUIRE 置 1（需 GCS 才能解锁），并从待写映射中移除，返回原值及目标值。
  /// ARMING_REQUIRE=0 时导入参数会导致飞控处于解锁状态，故导入期间强制为 1；导入后不恢复，由本软件始终保留为 1。
  static Future<({double? original, double? intended})>
      suppressArmingRequireBeforeImport(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    Map<String, double>? currentParameters,
    List<Map<String, double>> paramsToWriteMaps,
  ) async {
    final original = currentParameters?[_armingRequireParamName]?.toDouble();
    double? intended;
    for (final m in paramsToWriteMaps) {
      intended ??= m.remove(_armingRequireParamName);
    }

    if (!connectionService.isConnected) {
      if (intended != null && paramsToWriteMaps.isNotEmpty) {
        paramsToWriteMaps.first[_armingRequireParamName] = intended;
      }
      return (original: original, intended: intended);
    }

    try {
      final ok = await MavlinkCommandBuilder.setParam(
        connectionService,
        targetSystem,
        targetComponent,
        _armingRequireParamName,
        _armingRequireSuppressValue,
        _armingRequireParamType,
      );
      if (ok) {
        if (kDebugMode) {
          debugPrint(
              '🔒 [ParamImportArming] ARMING_REQUIRE 已临时设为 1，写参结束后将恢复为 ${intended ?? original}');
        }
      } else {
        if (kDebugMode) {
          debugPrint(
              '⚠️ [ParamImportArming] 设置 ARMING_REQUIRE=1 失败（可能机型不支持），继续写参');
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('⚠️ [ParamImportArming] 设置 ARMING_REQUIRE=1 异常: $e');
      }
    }

    return (original: original, intended: intended);
  }

  /// 写参后：恢复 ARMING_REQUIRE 为目标值（当前策略为导入后不恢复，始终保留为 1，故调用方一般不调用此方法）。
  static Future<void> restoreArmingRequireAfterImport(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    double? value,
  ) async {
    if (value == null || !connectionService.isConnected) return;

    try {
      final ok = await MavlinkCommandBuilder.setParam(
        connectionService,
        targetSystem,
        targetComponent,
        _armingRequireParamName,
        value,
        _armingRequireParamType,
      );
      if (ok && kDebugMode) {
        debugPrint('🔒 [ParamImportArming] ARMING_REQUIRE 已恢复为 $value');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('⚠️ [ParamImportArming] 恢复 ARMING_REQUIRE 异常: $e');
      }
    }
  }
}
