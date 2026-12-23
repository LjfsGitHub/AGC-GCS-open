import '../parameter_validation_service.dart';
import '../../../utils/app_text.dart';

/// 参数规则库
/// 定义参数依赖关系、冲突规则、推荐值范围
class ParameterRules {
  static ParameterRules? _instance;
  static ParameterRules get instance {
    _instance ??= ParameterRules._();
    return _instance!;
  }

  ParameterRules._();

  /// 检查参数依赖关系
  /// 例如：Q_ENABLE=1需要相关参数
  ParameterValidationResult? checkDependencies(
    String parameterName,
    double parameterValue,
    Map<String, double> allParameters,
  ) {
    // Q_ENABLE相关依赖
    if (parameterName == 'Q_ENABLE' && parameterValue == 1) {
      // 检查是否设置了Q_FRAME_CLASS
      if (!allParameters.containsKey('Q_FRAME_CLASS') ||
          allParameters['Q_FRAME_CLASS'] == 0) {
        return ParameterValidationResult(
          parameterName: parameterName,
          level: ValidationLevel.warning,
          message: AppText.tr('Q_ENABLEEnabled，但Q_FRAME_CLASS未设置', 'Q_ENABLE is Enabled but Q_FRAME_CLASS is not set'),
          suggestion: AppText.ui('请设置Q_FRAME_CLASS参数以配置QuadPlane类型'),
        );
      }
    }

    // CAN总线驱动依赖
    if (parameterName.startsWith('CAN_P') &&
        parameterName.endsWith('_DRIVER') &&
        parameterValue > 0) {
      final canNum =
          parameterName.replaceAll('CAN_P', '').replaceAll('_DRIVER', '');
      final canBaudKey = 'CAN_P${canNum}_BAUD';
      if (!allParameters.containsKey(canBaudKey) ||
          allParameters[canBaudKey] == 0) {
        return ParameterValidationResult(
          parameterName: parameterName,
          level: ValidationLevel.warning,
          message: AppText.tr('CAN驱动Enabled，但波特率未设置', 'CAN driver is Enabled but the baud rate is not set'),
          suggestion: '${AppText.ui('请设置')}${canBaudKey}${AppText.ui('参数')}',
        );
      }
    }

    // GPS类型依赖
    if (parameterName == 'GPS_TYPE' && parameterValue > 0) {
      // GPS类型设置后，相关GPS参数应该可见
      // 这里主要检查是否有基本的GPS参数
      if (!allParameters.containsKey('GPS1_GNSS_MODE')) {
        return ParameterValidationResult(
          parameterName: parameterName,
          level: ValidationLevel.info,
          message: AppText.tr('GPS类型已设置，请检查相关GPS参数', 'GPS type is set; check the related GPS parameters'),
          suggestion: AppText.ui('请检查GPS1_GNSS_MODE等GPS相关参数'),
        );
      }
    }

    // 电池监控依赖
    if (parameterName == 'BATT_MONITOR' && parameterValue > 0) {
      if (!allParameters.containsKey('BATT_CAPACITY') ||
          allParameters['BATT_CAPACITY'] == 0) {
        return ParameterValidationResult(
          parameterName: parameterName,
          level: ValidationLevel.warning,
          message: AppText.tr('电池监控Enabled，但电池容量未设置', 'Battery monitor is Enabled but the capacity is not set'),
          suggestion: AppText.ui('请设置BATT_CAPACITY参数'),
        );
      }
    }

    return null;
  }

  /// 检查参数冲突
  /// 例如：FRAME_TYPE与Q_FRAME_CLASS冲突
  ParameterValidationResult? checkConflicts(
    String parameterName,
    double parameterValue,
    Map<String, double> allParameters,
  ) {
    // FRAME_TYPE和Q_FRAME_CLASS冲突检查
    if (parameterName == 'FRAME_TYPE') {
      final qEnable = allParameters['Q_ENABLE'] ?? 0;
      if (qEnable == 1) {
        // QuadPlane模式下，FRAME_TYPE应该与Q_FRAME_CLASS兼容
        final qFrameClass = allParameters['Q_FRAME_CLASS'] ?? 0;
        if (qFrameClass > 0 && parameterValue != 2) {
          // Q_FRAME_CLASS通常对应固定翼（FRAME_TYPE=2）
          return ParameterValidationResult(
            parameterName: parameterName,
            level: ValidationLevel.warning,
            message: AppText.tr('FRAME_TYPE与Q_FRAME_CLASS可能不兼容', 'FRAME_TYPE and Q_FRAME_CLASS may be incompatible'),
            suggestion: AppText.ui('QuadPlane模式下，FRAME_TYPE通常应为2（固定翼）'),
          );
        }
      }
    }

    // RC通道范围冲突
    if (parameterName.endsWith('_MIN') || parameterName.endsWith('_MAX')) {
      final channelNum =
          parameterName.replaceAll(RegExp(r'RC(\d+)_(MIN|MAX)'), r'$1');
      if (channelNum != parameterName) {
        final minKey = 'RC${channelNum}_MIN';
        final maxKey = 'RC${channelNum}_MAX';
        if (allParameters.containsKey(minKey) &&
            allParameters.containsKey(maxKey)) {
          final minVal = allParameters[minKey]!;
          final maxVal = allParameters[maxKey]!;
          if (minVal >= maxVal) {
            return ParameterValidationResult(
              parameterName: parameterName,
              level: ValidationLevel.error,
              message:
                  '${'RC'}${channelNum}${'_MIN ('}${minVal}${AppText.ui(') 必须小于 RC')}${channelNum}${'_MAX ('}${maxVal}${')'}',
              suggestion: AppText.ui('请调整RC通道的最小值和最大值'),
            );
          }
        }
      }
    }

    return null;
  }

  /// 检查推荐值范围
  ParameterValidationResult? checkRecommendations(
    String parameterName,
    double parameterValue,
    Map<String, double> allParameters,
  ) {
    // RC通道推荐值
    if (parameterName.startsWith('RC') &&
        (parameterName.endsWith('_MIN') || parameterName.endsWith('_MAX'))) {
      if (parameterValue < 1000 || parameterValue > 2000) {
        return ParameterValidationResult(
          parameterName: parameterName,
          level: ValidationLevel.warning,
          message:
              '${AppText.ui('RC通道值 ')}${parameterValue.toStringAsFixed(0)}${AppText.ui(' 不在推荐范围内 (1000-2000)')}',
          suggestion: AppText.ui('建议将RC通道值设置在1000-2000之间'),
        );
      }
    }

    // 串口波特率推荐值
    if (parameterName.endsWith('_BAUD')) {
      final commonBaudRates = [
        9600,
        19200,
        38400,
        57600,
        115200,
        230400,
        460800,
        921600
      ];
      if (!commonBaudRates.contains(parameterValue.toInt())) {
        return ParameterValidationResult(
          parameterName: parameterName,
          level: ValidationLevel.info,
          message: AppText.tr('波特率 ${parameterValue.toInt()} 不是常用值', 'Baud rate ${parameterValue.toInt()} is not a common value'),
          suggestion:
              AppText.ui('常用波特率：9600, 19200, 38400, 57600, 115200, 230400, 460800, 921600'),
        );
      }
    }

    // 电池容量推荐值
    if (parameterName == 'BATT_CAPACITY') {
      if (parameterValue < 100 || parameterValue > 50000) {
        return ParameterValidationResult(
          parameterName: parameterName,
          level: ValidationLevel.warning,
          message: AppText.tr('电池容量 ${parameterValue.toStringAsFixed(0)}mAh 可能不合理', 'Battery capacity ${parameterValue.toStringAsFixed(0)}mAh may be unreasonable'),
          suggestion: AppText.ui('请确认电池容量设置正确（通常在100-50000mAh之间）'),
        );
      }
    }

    return null;
  }

  /// 获取优化建议
  List<String> getOptimizationSuggestions(Map<String, double> parameters) {
    final suggestions = <String>[];

    // 检查是否有未设置的根参数
    final rootParameters = {
      'Q_ENABLE',
      'CAN_P1_DRIVER',
      'CAN_P2_DRIVER',
      'EK3_ENABLE',
      'GPS_TYPE',
      'BATT_MONITOR',
      'ARSPD_TYPE'
    };
    for (final rootParam in rootParameters) {
      if (!parameters.containsKey(rootParam)) {
        suggestions.add('${AppText.ui('建议检查根参数 ')}${rootParam}${AppText.ui(' 是否需要启用')}');
      }
    }

    // 检查RC通道配置
    int configuredChannels = 0;
    for (int i = 1; i <= 16; i++) {
      if (parameters.containsKey('RC${i}_MIN') &&
          parameters.containsKey('RC${i}_MAX')) {
        configuredChannels++;
      }
    }
    if (configuredChannels == 0) {
      suggestions.add(AppText.ui('建议配置至少4个RC通道（RC1-RC4）'));
    }

    return suggestions;
  }
}
