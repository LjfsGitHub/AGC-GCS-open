import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/telemetry_provider.dart';
import '../../services/connection_service.dart';
import '../../protocol/mavlink_command_builder.dart';
import '../../utils/custom_alert.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

/// 设置模块基类，提供通用的参数设置方法
mixin SettingsBase {
  BuildContext get context;

  /// 同步设置参数（等待完成，参考QGC实现）
  Future<void> setParameterSync(String paramName, double paramValue) async {
    final connectionService = ConnectionService();

    if (!connectionService.isConnected) {
      if (context.mounted) {
        CustomAlert.showError(context,
            AppLocalizations.of(context)!.notConnectedCannotSetParameters);
      }
      return;
    }

    try {
      // 发送参数设置命令
      final provider = Provider.of<TelemetryProvider>(context, listen: false);
      final fcT = provider.resolveMavlinkAutopilotCommandTarget();
      final targetSystem = fcT.$1;
      final targetComponent = fcT.$2;

      const int paramType = 9; // MAV_PARAM_TYPE_REAL32

      final success = await MavlinkCommandBuilder.setParam(
        connectionService,
        targetSystem,
        targetComponent,
        paramName,
        paramValue,
        paramType,
      );

      if (!success) {
        return;
      }

      // 如果设置成功，立即更新本地参数缓存
      provider.updateParameter(paramName, paramValue, paramType);
      debugPrint('✅ [参数设置] 参数 $paramName 设置成功: $paramValue');

      // 等待参数确认（最多等待2秒）
      bool confirmed = false;
      int retryCount = 0;
      const maxRetries = 20; // 最多重试20次（每次100ms，总共2秒）

      while (!confirmed && retryCount < maxRetries) {
        await Future.delayed(const Duration(milliseconds: 100));

        // 检查参数是否已更新
        final currentValue = provider.parameters[paramName];
        if (currentValue != null) {
          // 允许小的浮点数误差（0.001）
          if ((currentValue.toDouble() - paramValue).abs() < 0.001) {
            confirmed = true;
            break;
          }
        }

        retryCount++;
      }

      if (!confirmed) {
        debugPrint('⚠️ [参数设置] 参数 $paramName 设置超时');
      }
    } catch (e) {
      debugPrint('❌ [参数设置] 设置参数 $paramName 失败: $e');
      if (context.mounted) {
        final localizations = AppLocalizations.of(context)!;
        CustomAlert.showError(
            context, '${localizations.setParameterFailed}: $e');
      }
    }
  }

  /// 设置参数（异步，不等待确认）
  Future<void> setParameter(String paramName, double paramValue) async {
    final connectionService = ConnectionService();

    if (!connectionService.isConnected) {
      if (context.mounted) {
        CustomAlert.showError(context,
            AppLocalizations.of(context)!.notConnectedCannotSetParameters);
      }
      return;
    }

    try {
      final provider = Provider.of<TelemetryProvider>(context, listen: false);
      final fcT = provider.resolveMavlinkAutopilotCommandTarget();
      final targetSystem = fcT.$1;
      final targetComponent = fcT.$2;

      const int paramType = 9; // MAV_PARAM_TYPE_REAL32

      final success = await MavlinkCommandBuilder.setParam(
        connectionService,
        targetSystem,
        targetComponent,
        paramName,
        paramValue,
        paramType,
      );

      if (success) {
        provider.updateParameter(paramName, paramValue, paramType);
        debugPrint('✅ [参数设置] 参数 $paramName 设置请求已发送: $paramValue');
      } else {
        debugPrint('❌ [参数设置] 参数 $paramName 设置失败');
      }
    } catch (e) {
      debugPrint('❌ [参数设置] 设置参数 $paramName 失败: $e');
      if (context.mounted) {
        final localizations = AppLocalizations.of(context)!;
        CustomAlert.showError(
            context, '${localizations.setParameterFailed}: $e');
      }
    }
  }
}
