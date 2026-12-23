import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../utils/yuanqi_style_id.dart';
import '../storage_service.dart';
import 'models/yuanqi_response.dart';

/// 腾讯云智能体开发平台 API 服务
/// 封装腾讯云智能体开发平台 HTTP SSE API 调用逻辑
class YuanqiApiService {
  static YuanqiApiService? _instance;
  static YuanqiApiService get instance {
    _instance ??= YuanqiApiService._();
    return _instance!;
  }

  YuanqiApiService._();

  // API 配置
  static const String _apiUrl =
      'https://wss.lke.cloud.tencent.com/v1/qbot/chat/sse';
  static const String _botAppKey = 'YOUR_YUANQI_BOT_APP_KEY';

  bool _isInitialized = false;
  String? _sessionId;
  String? _visitorBizId;

  /// 登出、换账号后调用，使下次 [initialize] 按当前存储重新绑定 `visitor_biz_id`。
  void reset() {
    _isInitialized = false;
    _sessionId = null;
    _visitorBizId = null;
  }

  int? _parseUserId(Map<String, dynamic>? info) {
    if (info == null) return null;
    final v = info['id'];
    if (v is int && v > 0) return v;
    if (v is num && v > 0) return v.toInt();
    if (v is String) {
      final n = int.tryParse(v);
      if (n != null && n > 0) return n;
    }
    return null;
  }

  Future<String> _resolveVisitorBizIdFromStorage() async {
    final storage = StorageService();
    await storage.init();
    final token = storage.getToken();
    if (token != null && token.isNotEmpty) {
      final uid = _parseUserId(storage.getUserInfo());
      if (uid != null) {
        return 'agc_$uid';
      }
    }
    return storage.getOrCreateYuanqiAnonymousVisitorBizId();
  }

  /// 初始化服务；默认按登录态绑定 `visitor_biz_id`（`agc_<用户id>` 或持久化匿名 id）。
  Future<void> initialize({String? sessionId, String? visitorBizId}) async {
    try {
      if (visitorBizId != null && visitorBizId.isNotEmpty) {
        _visitorBizId = visitorBizId;
        _sessionId = (sessionId != null && sessionId.isNotEmpty)
            ? sessionId
            : generateYuanqiStyleId();
        if (_sessionId == null || _sessionId!.isEmpty) {
          _sessionId = generateYuanqiStyleId();
        }
        _isInitialized = true;
        debugPrint(
            '✅ [YuanqiAPI] 服务初始化完成(显式visitor), sessionId: $_sessionId, visitorBizId: $_visitorBizId');
        return;
      }

      final targetVisitor = await _resolveVisitorBizIdFromStorage();
      if (_isInitialized &&
          _visitorBizId != null &&
          _visitorBizId == targetVisitor &&
          _sessionId != null &&
          _sessionId!.isNotEmpty &&
          (sessionId == null || sessionId.isEmpty)) {
        return;
      }

      _visitorBizId = targetVisitor;
      if (sessionId != null && sessionId.isNotEmpty) {
        _sessionId = sessionId;
      } else {
        _sessionId = generateYuanqiStyleId();
      }
      if (_sessionId == null || _sessionId!.isEmpty) {
        _sessionId = generateYuanqiStyleId();
      }
      if (_visitorBizId == null || _visitorBizId!.isEmpty) {
        _visitorBizId = generateYuanqiStyleId();
      }

      _isInitialized = true;
      debugPrint(
          '✅ [YuanqiAPI] 服务初始化完成, sessionId: $_sessionId, visitorBizId: $_visitorBizId');
    } catch (e) {
      debugPrint('❌ [YuanqiAPI] 初始化失败: $e');
      _isInitialized = false;
      _sessionId = null;
      _visitorBizId = null;
      rethrow;
    }
  }

  /// 生成会话 ID，符合文档要求：^[a-zA-Z0-9_-]{2,64}$
  String _generateSessionId() => generateYuanqiStyleId();

  /// 发送消息并获取回复（SSE流式响应）
  /// [message] 用户消息内容
  /// [onEvent] 事件回调函数，用于处理流式响应
  /// [requestId] 请求ID，用于消息串联
  /// [useNewSession] 为 true 时，仅使用新的 `session_id`，`visitor_biz_id` 与当前用户一致（隔离多轮历史）
  Future<YuanqiResponse?> chatCompletions(
    String message, {
    Function(YuanqiResponse)? onEvent,
    String? requestId,
    bool useNewSession = false,
  }) async {
    String sessionIdForRequest;
    String visitorBizIdForRequest;

    if (useNewSession) {
      if (!_isInitialized || _visitorBizId == null) {
        try {
          await initialize();
        } catch (e) {
          debugPrint('❌ [YuanqiAPI] 初始化失败，无法发送消息: $e');
          return YuanqiResponse(
            content: 'Service initialization failed, please try again later',
            eventType: YuanqiEventType.error,
          );
        }
      }
      if (_visitorBizId == null || _visitorBizId!.isEmpty) {
        debugPrint('❌ [YuanqiAPI] useNewSession 需要有效 visitor_biz_id');
        return YuanqiResponse(
          content: 'Unable to initialize visitor ID, please try again later',
          eventType: YuanqiEventType.error,
        );
      }
      sessionIdForRequest = _generateSessionId();
      visitorBizIdForRequest = _visitorBizId!;
      debugPrint(
          '📡 [YuanqiAPI] 本次请求使用新会话 session（useNewSession=true），visitor 不变');
    } else {
      // 确保服务已初始化
      if (!_isInitialized || _sessionId == null || _visitorBizId == null) {
        try {
          await initialize();
        } catch (e) {
          debugPrint('❌ [YuanqiAPI] 初始化失败，无法发送消息: $e');
          return YuanqiResponse(
            content: 'Service initialization failed, please try again later',
            eventType: YuanqiEventType.error,
          );
        }
      }
      if (_sessionId == null || _visitorBizId == null) {
        debugPrint('❌ [YuanqiAPI] 会话ID或访客ID为空');
        return YuanqiResponse(
          content:
              'Unable to initialize session ID or visitor ID, please try again later',
          eventType: YuanqiEventType.error,
        );
      }
      sessionIdForRequest = _sessionId!;
      visitorBizIdForRequest = _visitorBizId!;
    }

    try {
      // 生成请求ID
      final reqId =
          requestId ?? DateTime.now().millisecondsSinceEpoch.toString();

      // 构建请求体（对齐文档 https://cloud.tencent.com/document/product/1759/105561）
      final requestData = <String, dynamic>{
        'bot_app_key': _botAppKey,
        'session_id': sessionIdForRequest,
        'visitor_biz_id': visitorBizIdForRequest,
        'content': message,
        'request_id': reqId,
        'incremental': true,
        'streaming_throttle': 5,
        'stream': 'enable',
        'visitor_labels': <dynamic>[],
        'custom_variables': <String, String>{},
      };

      final messagePreview =
          message.length > 50 ? '${message.substring(0, 50)}...' : message;
      debugPrint(
          '📡 [YuanqiAPI] 发送请求: sessionId=$sessionIdForRequest, content=$messagePreview');

      // 发送HTTP SSE请求
      final request = http.Request('POST', Uri.parse(_apiUrl));
      request.headers['Content-Type'] = 'application/json';
      request.headers['Accept'] = 'text/event-stream';
      request.body = jsonEncode(requestData);

      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 60),
        onTimeout: () {
          throw TimeoutException('请求超时');
        },
      );

      debugPrint('📥 [YuanqiAPI] 响应状态码: ${streamedResponse.statusCode}');

      // 接受200（OK）和202（Accepted）状态码，202通常用于异步处理
      if (streamedResponse.statusCode != 200 &&
          streamedResponse.statusCode != 202) {
        final errorBody = await streamedResponse.stream.bytesToString();
        debugPrint('❌ [YuanqiAPI] 请求失败: ${streamedResponse.statusCode}');
        debugPrint('❌ [YuanqiAPI] 错误详情: $errorBody');
        return YuanqiResponse(
          content: 'Request failed: ${streamedResponse.statusCode}',
          eventType: YuanqiEventType.error,
        );
      }

      debugPrint('✅ [YuanqiAPI] 开始接收SSE流式响应...');

      // 解析SSE流
      String accumulatedContent = '';
      YuanqiResponse? finalResponse;
      String currentEventType = '';
      StringBuffer dataBuffer = StringBuffer();

      await for (final chunk
          in streamedResponse.stream.transform(utf8.decoder)) {
        debugPrint('📦 [YuanqiAPI] 收到数据块: ${chunk.length} 字符');
        final lines = chunk.split('\n');

        for (final line in lines) {
          final trimmedLine = line.trim();

          // 空行表示一个完整的事件结束，处理累积的数据
          if (trimmedLine.isEmpty) {
            if (dataBuffer.isNotEmpty) {
              try {
                final dataStr = dataBuffer.toString();
                debugPrint('🔍 [YuanqiAPI] 解析数据: $dataStr');
                final decodedData = jsonDecode(dataStr);
                if (decodedData is! Map<String, dynamic>) {
                  debugPrint('⚠️ [YuanqiAPI] 数据格式错误，不是Map: $dataStr');
                  dataBuffer.clear();
                  currentEventType = '';
                  continue;
                }
                final data = decodedData;
                final type = data['type'] as String? ?? currentEventType;

                debugPrint(
                    '📋 [YuanqiAPI] 事件类型: $type, 当前类型: $currentEventType');

                if (type == null || type.isEmpty) {
                  debugPrint('⚠️ [YuanqiAPI] 事件类型为空，跳过');
                  dataBuffer.clear();
                  currentEventType = '';
                  continue;
                }

                // 文档：data 为 {"type":"xxx","payload":{...}}，error 事件为 {"type":"error","error":{...}} 无 payload
                final payloadData = data['payload'];
                final payload = payloadData is Map<String, dynamic>
                    ? payloadData
                    : (data is Map<String, dynamic>
                        ? data
                        : <String, dynamic>{});

                debugPrint('📄 [YuanqiAPI] Payload: $payload');

                final response = YuanqiResponse.fromSSEEvent(type, payload);

                // 回复事件：文档规定先回显用户消息(is_from_self=true)，再返回机器人回复(is_from_self=false)，只处理机器人回复
                if (response.eventType == YuanqiEventType.reply) {
                  if (response.isFromSelf) {
                    debugPrint('📤 [YuanqiAPI] 跳过用户消息回显');
                    dataBuffer.clear();
                    currentEventType = '';
                    continue;
                  }
                  // incremental=true 时 content 为增量，需追加而非覆盖（文档：增量输出的内容）
                  accumulatedContent += response.content;
                  debugPrint(
                      '💬 [YuanqiAPI] 收到回复内容: +${response.content.length} 字符, 累计: ${accumulatedContent.length}, isFinal: ${response.isFinal}');
                  final newResponse = YuanqiResponse(
                    content: accumulatedContent,
                    isFinal: response.isFinal,
                    isFromSelf: false,
                    recordId: response.recordId,
                    sessionId: response.sessionId,
                    requestId: response.requestId,
                    eventType: response.eventType,
                  );
                  finalResponse = newResponse;

                  if (onEvent != null) {
                    debugPrint('📞 [YuanqiAPI] 调用onEvent回调');
                    onEvent(newResponse);
                  }

                  if (response.isFinal) {
                    debugPrint(
                        '✅ [YuanqiAPI] 收到最终回复，内容长度: ${accumulatedContent.length}');
                    return newResponse;
                  }
                } else if (response.eventType == YuanqiEventType.error) {
                  debugPrint('❌ [YuanqiAPI] 收到错误事件: ${response.content}');
                  return response;
                } else {
                  debugPrint('ℹ️ [YuanqiAPI] 收到其他事件: ${response.eventType}');
                  // 其他事件（token_stat, reference, thought等）也通过回调通知
                  if (onEvent != null) {
                    onEvent(response);
                  }
                }

                // 清空buffer，准备接收下一个事件
                dataBuffer.clear();
                currentEventType = '';
              } catch (e, stackTrace) {
                debugPrint('⚠️ [YuanqiAPI] 解析SSE数据失败: $e');
                debugPrint('⚠️ [YuanqiAPI] 堆栈: $stackTrace');
                debugPrint('⚠️ [YuanqiAPI] 原始数据: ${dataBuffer.toString()}');
                dataBuffer.clear();
                currentEventType = '';
              }
            }
          }

          // 解析SSE格式：event:xxx 或 data:xxx
          if (trimmedLine.startsWith('event:')) {
            currentEventType = trimmedLine.substring(6).trim();
            debugPrint('📨 [YuanqiAPI] 收到事件类型标识: $currentEventType');
          } else if (trimmedLine.startsWith('data:')) {
            final dataStr = trimmedLine.substring(5).trim();
            if (dataStr.isNotEmpty) {
              debugPrint('📝 [YuanqiAPI] 收到数据行: ${dataStr.length} 字符');
              // SSE的data可能是多行JSON，需要累积
              // 如果buffer不为空，追加数据（可能是多行JSON的一部分）
              if (dataBuffer.isNotEmpty) {
                // 尝试解析当前buffer，如果成功说明是完整的事件，需要先处理
                try {
                  final existingData = jsonDecode(dataBuffer.toString());
                  if (existingData is Map<String, dynamic>) {
                    // 如果已存在完整数据，说明是新的事件，先处理旧的
                    debugPrint('🔄 [YuanqiAPI] 检测到新事件，先处理旧数据');
                    // 注意：这里不立即处理，等空行时统一处理
                    // 但需要清空buffer以接收新数据
                    dataBuffer.clear();
                  }
                } catch (_) {
                  // 解析失败，说明是未完成的JSON，继续累积
                  debugPrint('📎 [YuanqiAPI] 继续累积多行JSON数据');
                }
              }
              // 追加数据（如果是第一行，直接写入；如果是多行，追加）
              if (dataBuffer.isEmpty) {
                dataBuffer.write(dataStr);
              } else {
                // 多行JSON，需要添加换行或直接拼接
                dataBuffer.write(dataStr);
              }
            }
          } else if (trimmedLine.isNotEmpty) {
            // 记录未识别的行，帮助调试
            debugPrint('❓ [YuanqiAPI] 未识别的SSE行: $trimmedLine');
          }
        }
      }

      debugPrint('🏁 [YuanqiAPI] SSE流接收完成');

      // 处理最后可能剩余的数据
      if (dataBuffer.isNotEmpty) {
        debugPrint('🔚 [YuanqiAPI] 处理最后剩余数据: ${dataBuffer.toString()}');
        try {
          final dataStr = dataBuffer.toString();
          final data = jsonDecode(dataStr);
          if (data is! Map<String, dynamic>) {
            debugPrint('⚠️ [YuanqiAPI] 最后数据格式错误: $dataStr');
            dataBuffer.clear();
          } else {
            final type = data['type'] as String? ?? currentEventType;

            if (type != null && type.isNotEmpty) {
              final payloadData = data['payload'];
              final payload = payloadData is Map<String, dynamic>
                  ? payloadData
                  : (data is Map<String, dynamic> ? data : <String, dynamic>{});
              final response = YuanqiResponse.fromSSEEvent(type, payload);

              if (response.eventType == YuanqiEventType.reply &&
                  !response.isFromSelf) {
                accumulatedContent += response.content;
                debugPrint(
                    '💬 [YuanqiAPI] 最后数据中的回复内容: +${response.content.length} 字符');
                final newResponse = YuanqiResponse(
                  content: accumulatedContent,
                  isFinal: response.isFinal,
                  isFromSelf: false,
                  recordId: response.recordId,
                  sessionId: response.sessionId,
                  requestId: response.requestId,
                  eventType: response.eventType,
                );
                finalResponse = newResponse;

                if (onEvent != null) {
                  onEvent(newResponse);
                }

                if (response.isFinal) {
                  return newResponse;
                }
              }
            }
          }
        } catch (e) {
          debugPrint('⚠️ [YuanqiAPI] 解析最后SSE数据失败: $e');
        }
      }

      // 如果没有收到最终回复，返回累积的内容
      debugPrint(
          '📊 [YuanqiAPI] 流处理完成 - finalResponse: ${finalResponse != null}, accumulatedContent: ${accumulatedContent.length} 字符');
      if (finalResponse != null) {
        debugPrint(
            '✅ [YuanqiAPI] 返回最终响应，内容长度: ${finalResponse.content.length}');
        return finalResponse;
      } else if (accumulatedContent.isNotEmpty) {
        debugPrint('✅ [YuanqiAPI] 返回累积内容，长度: ${accumulatedContent.length}');
        return YuanqiResponse(
          content: accumulatedContent,
          isFinal: true,
          eventType: YuanqiEventType.reply,
        );
      } else {
        debugPrint('❌ [YuanqiAPI] 未收到任何有效回复');
        return YuanqiResponse(
          content:
              'No valid response received. Please check network connection or try again later',
          eventType: YuanqiEventType.error,
        );
      }
    } on TimeoutException catch (e) {
      debugPrint('❌ [YuanqiAPI] 请求超时: $e');
      return YuanqiResponse(
        content: 'Request timeout: $e',
        eventType: YuanqiEventType.error,
      );
    } on http.ClientException catch (e) {
      debugPrint('❌ [YuanqiAPI] 网络错误: $e');
      return YuanqiResponse(
        content: 'Network error: $e',
        eventType: YuanqiEventType.error,
      );
    } catch (e, stackTrace) {
      debugPrint('❌ [YuanqiAPI] 未知错误: $e');
      debugPrint('❌ [YuanqiAPI] 堆栈: $stackTrace');
      return YuanqiResponse(
        content: 'Unknown error: $e',
        eventType: YuanqiEventType.error,
      );
    }
  }

  /// 检查服务是否已初始化
  bool get isInitialized => _isInitialized;

  /// 获取当前会话ID
  String? get sessionId => _sessionId;

  /// 获取当前访客ID
  String? get visitorBizId => _visitorBizId;
}
