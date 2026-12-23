import 'package:flutter/foundation.dart';
import '../../services/parameter_metadata_service.dart';
import '../../services/storage_service.dart';
import 'rules/parameter_rules.dart';
import 'models/yuanqi_response.dart';
import 'yuanqi_api_service.dart';
import '../../utils/app_text.dart';

/// 参数验证结果
class ParameterValidationResult {
  final String parameterName;
  final ValidationLevel level; // 错误、警告、信息
  final String message;
  final String? suggestion; // 修复建议
  final Map<String, dynamic>? metadata; // 额外信息

  ParameterValidationResult({
    required this.parameterName,
    required this.level,
    required this.message,
    this.suggestion,
    this.metadata,
  });
}

/// 验证级别
enum ValidationLevel {
  error, // 错误：必须修复
  warning, // 警告：建议修复
  info, // 信息：仅供参考
}

/// 参数验证服务
/// 用于检测参数设置是否合理
class ParameterValidationService {
  static ParameterValidationService? _instance;
  static ParameterValidationService get instance {
    _instance ??= ParameterValidationService._();
    return _instance!;
  }

  ParameterValidationService._();

  final ParameterRules _rules = ParameterRules.instance;
  final StorageService _storageService = StorageService();

  /// 验证单个参数
  Future<ParameterValidationResult?> validateParameter(
    String parameterName,
    double parameterValue,
    Map<String, double> allParameters,
  ) async {
    // 获取参数元数据
    final metadata =
        ParameterMetadataService.instance.getParameterMetadata(parameterName);

    // 1. 检查参数值是否在范围内
    if (metadata?.min != null && parameterValue < metadata!.min!) {
      return ParameterValidationResult(
        parameterName: parameterName,
        level: ValidationLevel.error,
        message:
            '${AppText.ui('参数值 ')}${parameterValue.toStringAsFixed(2)}${AppText.ui(' 小于最小值 ')}${metadata.min}',
        suggestion: '${AppText.ui('请将参数值设置为至少 ')}${metadata.min}',
        metadata: {'min': metadata.min, 'max': metadata.max},
      );
    }

    if (metadata?.max != null && parameterValue > metadata!.max!) {
      return ParameterValidationResult(
        parameterName: parameterName,
        level: ValidationLevel.error,
        message:
            '${AppText.ui('参数值 ')}${parameterValue.toStringAsFixed(2)}${AppText.ui(' 大于最大值 ')}${metadata.max}',
        suggestion: '${AppText.ui('请将参数值设置为最多 ')}${metadata.max}',
        metadata: {'min': metadata.min, 'max': metadata.max},
      );
    }

    // 2. 检查参数依赖关系
    final dependencyCheck =
        _rules.checkDependencies(parameterName, parameterValue, allParameters);
    if (dependencyCheck != null) {
      return dependencyCheck;
    }

    // 3. 检查参数冲突
    final conflictCheck =
        _rules.checkConflicts(parameterName, parameterValue, allParameters);
    if (conflictCheck != null) {
      return conflictCheck;
    }

    // 4. 检查推荐值范围
    final recommendationCheck = _rules.checkRecommendations(
        parameterName, parameterValue, allParameters);
    if (recommendationCheck != null) {
      return recommendationCheck;
    }

    // 5. AI 增强验证（可选，如果启用了 AI 验证且 API Key 已配置）
    final aiValidationResult = await _performAIValidation(
      parameterName,
      parameterValue,
      allParameters,
      metadata,
    );
    if (aiValidationResult != null) {
      return aiValidationResult;
    }

    return null; // 参数验证通过
  }

  /// 执行 AI 增强验证（使用腾讯元气 API）
  Future<ParameterValidationResult?> _performAIValidation(
    String parameterName,
    double parameterValue,
    Map<String, double> allParameters,
    dynamic metadata,
  ) async {
    await _storageService.init();
    final token = _storageService.getToken();
    if (token == null || token.isEmpty) {
      return null;
    }
    final isAIEnabled =
        _storageService.getBool('ai_parameter_validation_enabled', false);
    if (!isAIEnabled) {
      return null;
    }

    try {
      final userPrompt = _buildParameterValidationPrompt(
        parameterName,
        parameterValue,
        allParameters,
        metadata,
      );
      // 单条消息：系统角色 + 用户提示
      final combinedMessage =
          '【系统角色】你是一个飞控参数专家，擅长分析 ArduPilot 参数设置的合理性。请用中文回答，回答要简洁、专业、准确。\n\n【用户请求】\n$userPrompt';

      await YuanqiApiService.instance.initialize();
      final response =
          await YuanqiApiService.instance.chatCompletions(combinedMessage);

      if (response == null || response.eventType == YuanqiEventType.error) {
        debugPrint('❌ [ParameterValidation] 元气 API 未返回有效结果');
        return null;
      }
      if (response.content.isEmpty) {
        return null;
      }
      return _parseAIValidationResponse(parameterName, response.content);
    } catch (e) {
      debugPrint('❌ [ParameterValidation] AI 验证失败: $e');
      return null;
    }
  }

  /// 构建参数验证提示词
  String _buildParameterValidationPrompt(
    String parameterName,
    double parameterValue,
    Map<String, double> allParameters,
    dynamic metadata,
  ) {
    final buffer = StringBuffer();

    buffer.writeln(AppText.ui('请分析以下参数设置是否合理：'));
    buffer.writeln('');
    buffer.writeln('${AppText.ui('参数名称：')}${parameterName}');
    buffer.writeln('${AppText.ui('当前值：')}${parameterValue}');

    if (metadata != null) {
      if (metadata.min != null) {
        buffer.writeln('${AppText.ui('最小值：')}${metadata.min}');
      }
      if (metadata.max != null) {
        buffer.writeln('${AppText.ui('最大值：')}${metadata.max}');
      }
      if (metadata.description != null && metadata.description.isNotEmpty) {
        buffer.writeln('${AppText.ui('描述：')}${metadata.description}');
      }
    }

    buffer.writeln('');
    buffer.writeln(AppText.ui('当前所有参数（前20个相关参数）：'));
    int count = 0;
    for (final entry in allParameters.entries) {
      if (entry.key.contains(parameterName.split('_')[0]) || count < 20) {
        buffer.writeln('  ${entry.key} = ${entry.value}');
        count++;
      }
    }

    buffer.writeln('');
    buffer.writeln(AppText.ui('请评估：'));
    buffer.writeln(AppText.ui('1. 参数值是否在合理范围内？'));
    buffer.writeln(AppText.ui('2. 是否存在依赖关系问题？'));
    buffer.writeln(AppText.ui('3. 是否存在与其他参数的冲突？'));
    buffer.writeln(AppText.ui('4. 是否有优化建议？'));
    buffer.writeln('');
    buffer.writeln(AppText.ui('请用以下格式回答：'));
    buffer.writeln(AppText.ui('如果参数设置合理，回复"合理"。'));
    buffer.writeln(AppText.ui('如果存在问题，请指出问题类型（范围/依赖/冲突/优化）和具体建议。'));

    return buffer.toString();
  }

  /// 解析 AI 验证响应
  ParameterValidationResult? _parseAIValidationResponse(
    String parameterName,
    String aiResponse,
  ) {
    final responseLower = aiResponse.toLowerCase();

    // 如果 AI 认为合理，不返回结果
    if (responseLower.contains('合理') &&
        !responseLower.contains('不合理') &&
        !responseLower.contains('问题')) {
      return null;
    }

    // 提取问题类型和级别
    ValidationLevel level = ValidationLevel.info;
    String message = AppText.ui('AI 分析：');

    if (responseLower.contains('Error') || responseLower.contains('严重')) {
      level = ValidationLevel.error;
    } else if (responseLower.contains('警告') || responseLower.contains('建议')) {
      level = ValidationLevel.warning;
    }

    // 提取建议
    String? suggestion;
    if (responseLower.contains('建议') || responseLower.contains('应该')) {
      final suggestionMatch =
          RegExp(r'建议[：:](.+?)(?:\n|$)').firstMatch(aiResponse);
      if (suggestionMatch != null) {
        suggestion = suggestionMatch.group(1)?.trim();
      } else {
        // 如果没有明确的建议格式，使用 AI 响应的主要部分
        suggestion = aiResponse.length > 200
            ? '${aiResponse.substring(0, 200)}...'
            : aiResponse;
      }
    }

    message += aiResponse.length > 100
        ? '${aiResponse.substring(0, 100)}...'
        : aiResponse;

    return ParameterValidationResult(
      parameterName: parameterName,
      level: level,
      message: message,
      suggestion: suggestion,
      metadata: {'source': 'ai'},
    );
  }

  /// 验证所有参数
  Future<List<ParameterValidationResult>> validateAllParameters(
    Map<String, double> parameters, {
    Function(int current, int total)? onProgress,
  }) async {
    final results = <ParameterValidationResult>[];
    final total = parameters.length;
    int current = 0;

    debugPrint('🔍 [ParameterValidation] 开始验证 $total 个参数...');

    for (final entry in parameters.entries) {
      current++;

      // 报告进度
      if (onProgress != null) {
        onProgress(current, total);
      }

      // 每处理 50 个参数输出一次日志
      if (current % 50 == 0 || current == total) {
        debugPrint(
            '🔍 [ParameterValidation] 进度: $current/$total (${(current / total * 100).toStringAsFixed(1)}%)');
      }

      try {
        final result = await validateParameter(
          entry.key,
          entry.value,
          parameters,
        ).timeout(
          const Duration(seconds: 5), // 单个参数验证超时 5 秒
          onTimeout: () {
            debugPrint('⏱️ [ParameterValidation] 参数 ${entry.key} 验证超时');
            return null;
          },
        );

        if (result != null) {
          results.add(result);
        }
      } catch (e) {
        debugPrint('❌ [ParameterValidation] 参数 ${entry.key} 验证失败: $e');
        // 验证失败不影响其他参数，继续处理
      }
    }

    debugPrint(
        '✅ [ParameterValidation] 验证完成: 共 $total 个参数，发现 ${results.length} 个问题');

    // 按严重程度排序：错误 > 警告 > 信息
    results.sort((a, b) {
      final levelOrder = {
        ValidationLevel.error: 0,
        ValidationLevel.warning: 1,
        ValidationLevel.info: 2,
      };
      return levelOrder[a.level]!.compareTo(levelOrder[b.level]!);
    });

    return results;
  }

  /// 获取参数优化建议
  Future<List<String>> getOptimizationSuggestions(
    Map<String, double> parameters,
  ) async {
    final suggestions = <String>[];

    // 检查常见优化项
    final optimizationChecks = _rules.getOptimizationSuggestions(parameters);
    suggestions.addAll(optimizationChecks);

    return suggestions;
  }
}
