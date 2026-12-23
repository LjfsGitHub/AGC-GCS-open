import 'package:flutter/foundation.dart';
import '../../models/telemetry_data.dart';
import '../../models/screen_context.dart';
import '../../services/parameter_metadata_service.dart';
import '../../services/storage_service.dart';
import 'knowledge_base_service.dart';
import 'models/yuanqi_response.dart';
import 'yuanqi_api_service.dart';
import '../../utils/app_text.dart';

/// AI助手服务
/// 用于回答用户问题，提供快速解答
class AIAssistantService {
  static AIAssistantService? _instance;
  static AIAssistantService get instance {
    _instance ??= AIAssistantService._();
    return _instance!;
  }

  AIAssistantService._();

  final KnowledgeBaseService _knowledgeBase = KnowledgeBaseService.instance;
  final StorageService _storageService = StorageService();
  bool _isKnowledgeBaseLoaded = false;

  /// 加载本地知识库
  Future<void> loadKnowledgeBase() async {
    if (_isKnowledgeBaseLoaded) {
      return;
    }

    try {
      // 初始化向量数据库（可选，用于未来可能的语义搜索）
      // await _vectorDB.initialize();

      // 加载知识库服务
      await _knowledgeBase.loadKnowledgeBase();

      // 加载参数说明（作为补充）
      final paramMetadata = ParameterMetadataService.instance;
      await paramMetadata.loadMetadata();

      _isKnowledgeBaseLoaded = true;
      debugPrint('✅ [AIAssistantService] 知识库加载完成');

      // 检查并启动默认文档的自动导入（后台进行）
      _knowledgeBase.checkAndStartAutoImport().catchError((e) {
        debugPrint('❌ [AIAssistantService] 自动导入启动失败: $e');
      });
    } catch (e) {
      debugPrint('❌ [AIAssistantService] 知识库加载失败: $e');
    }
  }

  /// 搜索本地知识库
  Future<List<String>> searchKnowledgeBase(String query) async {
    if (!_isKnowledgeBaseLoaded) {
      await loadKnowledgeBase();
    }

    // 使用新的知识库服务搜索
    final entries = await _knowledgeBase.search(query, maxResults: 5);
    return entries.map((e) => '【${e.title}】\n${e.content}').toList();
  }

  /// 回答问题（统一使用腾讯元气 API）
  /// [onAssistantDelta] 在 SSE 流式回复累计更新时回调（内容为当前累计 Markdown），用于界面与尽早 TTS。
  Future<String> answerQuestion(
    String question, {
    Map<String, double>? currentParameters,
    TelemetryData? currentTelemetryData,
    ScreenContext? screenContext,
    void Function(String accumulatedMarkdown)? onAssistantDelta,
  }) async {
    await _storageService.init();
    final token = _storageService.getToken();
    if (token == null || token.isEmpty) {
      return AppText.ui('请先登录后再使用 AI 功能。');
    }
    final isAIEnabled = _storageService.getBool('ai_qa_enabled', true);
    if (!isAIEnabled) {
      return AppText.ui('AI 智能问答未启用，请在「AI 设置」中开启。');
    }

    // 构建上下文（界面、参数、遥测），不查本地知识库
    String context = '';
    if (screenContext != null) {
      context += AppText.ui('=== 用户当前界面上下文 ===\n');
      context += screenContext.getContextDescription();
      context += '\n';
      if (screenContext.relatedParameters != null &&
          screenContext.relatedParameters!.isNotEmpty) {
        context += AppText.ui('当前界面相关参数：\n');
        for (final entry in screenContext.relatedParameters!.entries) {
          final info =
              ParameterMetadataService.instance.getParameterInfo(entry.key);
          context +=
              '${'  '}${entry.key}${' = '}${entry.value}${' ('}${info['desc'] ?? '无说明'}${')\n'}';
        }
        context += '\n';
      }
    }
    if (currentParameters != null && currentParameters.isNotEmpty) {
      if (screenContext?.relatedParameters == null ||
          screenContext!.relatedParameters!.isEmpty) {
        context += AppText.ui('=== 当前参数设置 ===\n');
        int paramCount = 0;
        for (final entry in currentParameters.entries) {
          if (paramCount >= 20) break;
          final info =
              ParameterMetadataService.instance.getParameterInfo(entry.key);
          context +=
              '${entry.key}${' = '}${entry.value}${' ('}${info['desc'] ?? '无说明'}${')\n'}';
          paramCount++;
        }
        context += '\n';
      }
    }
    if (currentTelemetryData != null) {
      context += AppText.ui('=== 当前遥测数据 ===\n');
      context += '${AppText.ui('飞行模式：')}${currentTelemetryData.flightMode}${'\n'}';
      context +=
          '${'GPS：'}${currentTelemetryData.satellitesVisible}${AppText.ui('颗卫星，定位类型：')}${currentTelemetryData.gpsFixType}${'\n'}';
      context +=
          '${AppText.ui('电池：')}${currentTelemetryData.voltage.toStringAsFixed(2)}${AppText.ui('V，剩余')}${currentTelemetryData.batteryRemaining}${'%\n'}';
      context +=
          '${AppText.ui('高度：')}${currentTelemetryData.relativeAltitudeM.toStringAsFixed(1)}${'m\n'}';
      context += '\n';
    }

    try {
      final combinedMessage = _buildQAPrompt(question, context);
      debugPrint('📝 [AIAssistant] 发送元气 API，提示长度: ${combinedMessage.length}');
      await YuanqiApiService.instance.initialize();
      final response = await YuanqiApiService.instance.chatCompletions(
        combinedMessage,
        onEvent: onAssistantDelta == null
            ? null
            : (YuanqiResponse r) {
                if (r.eventType == YuanqiEventType.reply &&
                    r.content.isNotEmpty) {
                  onAssistantDelta(r.content);
                }
              },
      );

      if (response == null) {
        debugPrint('❌ [AIAssistant] 元气 API 返回 null');
        return AppText.ui('元气 API 未返回结果，请稍后重试。');
      }
      if (response.eventType == YuanqiEventType.error) {
        debugPrint('❌ [AIAssistant] 元气 API 错误: ${response.content}');
        return '${AppText.ui('元气 API 调用failed: ')}${response.content}';
      }
      if (response.content.isEmpty) {
        debugPrint('⚠️ [AIAssistant] 元气 API 返回空内容');
        return AppText.ui('未收到有效回答，请重试。');
      }
      debugPrint('✅ [AIAssistant] 收到回答，长度: ${response.content.length}');
      return response.content;
    } catch (e, stackTrace) {
      debugPrint('❌ [AIAssistant] 元气 API 异常: $e');
      debugPrint('❌ [AIAssistant] 堆栈: $stackTrace');
      return '${AppText.ui('元气 API 调用失败: ')}${e}${AppText.ui('。请检查网络后重试。')}';
    }
  }

  /// 构建发给元气的单条消息（系统角色 + 上下文 + 用户问题）
  String _buildQAPrompt(String question, String context) {
    final buffer = StringBuffer();
    buffer.writeln(
        '【系统角色】你是一个飞控地面站 AI 助手，擅长回答 ArduPilot 飞控参数、飞行控制、故障排查等相关问题。请用中文回答，回答要准确、专业、易懂。');
    if (context.contains('用户当前界面上下文')) {
      buffer.writeln(AppText.ui('注意：用户当前正在特定的设置界面中，请根据界面上下文提供针对性的建议和回答。'));
    }
    buffer.writeln('');
    buffer.writeln('【上下文信息】');
    if (context.isNotEmpty) {
      buffer.writeln(context);
    }
    buffer.writeln('【用户问题】$question');
    buffer.writeln('');
    buffer.writeln(AppText.ui('请基于以上信息用中文回答。'));
    return buffer.toString();
  }

  /// 添加知识库条目（用于动态添加）
  Future<void> addKnowledgeEntry(String title, String content,
      {List<String>? tags}) async {
    final entry = KnowledgeEntry(
      id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
      title: title,
      content: content,
      type: KnowledgeEntryType.custom,
      createdAt: DateTime.now(),
      tags: tags ?? [],
    );
    await _knowledgeBase.addEntry(entry);
  }

  /// 从URL添加知识库条目
  Future<void> addKnowledgeFromUrl(String url,
      {String? title, List<String>? tags}) async {
    await _knowledgeBase.loadFromUrl(url, title: title, tags: tags);
  }

  /// 从文件添加知识库条目
  Future<void> addKnowledgeFromFile(String filePath,
      {String? title, List<String>? tags}) async {
    await _knowledgeBase.loadFromFile(filePath, title: title, tags: tags);
  }

  /// 获取知识库服务实例（用于管理界面）
  KnowledgeBaseService get knowledgeBaseService => _knowledgeBase;

  /// 清除知识库
  Future<void> clearKnowledgeBase() async {
    await _knowledgeBase.clearAll();
    _isKnowledgeBaseLoaded = false;
  }
}
