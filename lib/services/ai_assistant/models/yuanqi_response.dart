import '../../../utils/app_text.dart';
import 'package:flutter/foundation.dart';

/// 腾讯云智能体开发平台 SSE 事件类型
enum YuanqiEventType {
  reply, // 回复事件
  tokenStat, // token统计事件
  reference, // 参考来源事件
  error, // 错误事件
  thought, // 思考事件
  unknown, // 未知事件
}

/// 腾讯云智能体开发平台 API 响应模型
class YuanqiResponse {
  final String content;
  final bool isFinal;

  /// 是否为自己发出的消息（服务端回显用户消息时为 true，应跳过不展示）
  final bool isFromSelf;
  final String? recordId;
  final String? sessionId;
  final String? requestId;
  final YuanqiEventType eventType;
  final Map<String, dynamic>? rawData;

  YuanqiResponse({
    required this.content,
    this.isFinal = false,
    this.isFromSelf = false,
    this.recordId,
    this.sessionId,
    this.requestId,
    this.eventType = YuanqiEventType.reply,
    this.rawData,
  });

  /// 从SSE事件数据解析
  factory YuanqiResponse.fromSSEEvent(
      String eventType, Map<String, dynamic> payload) {
    try {
      String content = '';
      bool isFinal = false;
      String? recordId;
      String? sessionId;
      String? requestId;

      // 根据事件类型解析
      YuanqiEventType type;
      bool isFromSelf = false;
      switch (eventType) {
        case 'reply':
          type = YuanqiEventType.reply;
          content = payload['content'] as String? ?? '';
          isFinal = payload['is_final'] as bool? ?? false;
          isFromSelf = payload['is_from_self'] as bool? ?? false;
          recordId = payload['record_id'] as String?;
          sessionId = payload['session_id'] as String?;
          requestId = payload['request_id'] as String?;
          break;
        case 'token_stat':
          type = YuanqiEventType.tokenStat;
          // token统计事件不包含content
          recordId = payload['record_id'] as String?;
          sessionId = payload['session_id'] as String?;
          requestId = payload['request_id'] as String?;
          break;
        case 'reference':
          type = YuanqiEventType.reference;
          recordId = payload['record_id'] as String?;
          break;
        case 'error':
          type = YuanqiEventType.error;
          // 文档：error 事件 data 为 {"type":"error","error":{"code":...,"message":...}}，payload 可能为整段 data
          final error = payload['error'] as Map<String, dynamic>?;
          if (error != null) {
            final code = error['code'];
            final message = error['message'] as String?;
            content = '${AppText.ui('错误 (')}${code ?? 'unknown'}${'): '}${message ?? '未知错误'}';
          } else {
            content = AppText.ui('未知错误');
          }
          break;
        case 'thought':
          type = YuanqiEventType.thought;
          // 思考事件可能包含调试信息
          final procedures = payload['procedures'] as List?;
          if (procedures != null && procedures.isNotEmpty) {
            final firstProc = procedures[0] as Map<String, dynamic>?;
            final debugging = firstProc?['debugging'] as Map<String, dynamic>?;
            content = debugging?['content'] as String? ?? '';
          }
          recordId = payload['record_id'] as String?;
          sessionId = payload['session_id'] as String?;
          requestId = payload['request_id'] as String?;
          break;
        default:
          type = YuanqiEventType.unknown;
          debugPrint('⚠️ [YuanqiAPI] 未知事件类型: $eventType');
      }

      return YuanqiResponse(
        content: content,
        isFinal: isFinal,
        isFromSelf: isFromSelf,
        recordId: recordId,
        sessionId: sessionId,
        requestId: requestId,
        eventType: type,
        rawData: payload,
      );
    } catch (e, stackTrace) {
      debugPrint('❌ [YuanqiAPI] 解析SSE事件失败: $e');
      debugPrint('❌ [YuanqiAPI] 堆栈: $stackTrace');
      debugPrint('❌ [YuanqiAPI] 事件类型: $eventType, 数据: $payload');
      return YuanqiResponse(
        content: 'Failed to parse event: $e',
        eventType: YuanqiEventType.error,
      );
    }
  }
}
