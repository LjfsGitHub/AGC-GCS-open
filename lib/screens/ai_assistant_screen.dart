import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:provider/provider.dart';
import 'dart:async' show unawaited;
import 'dart:convert';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:image_gallery_saver_plus/image_gallery_saver_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/ai_assistant/ai_assistant_service.dart';
import '../services/ai_assistant/ai_reply_speech.dart';
import '../services/ai_assistant/yuanqi_api_service.dart';
import '../services/ai_assistant/models/yuanqi_response.dart';
import '../providers/ai_context_registry_provider.dart';
import '../providers/ai_feature_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/telemetry_provider.dart';
import '../services/storage_service.dart';
import '../models/screen_context.dart';
import '../l10n/app_localizations.dart';
import '../services/connection_service.dart' show ProtocolType;
import '../services/voice_control/voice_control_service.dart';
import '../widgets/agc/agc.dart';
import '../theme/agc_tokens.dart';
import '../utils/app_text.dart';

/// 消息类型
enum MessageType {
  user,
  assistant,
}

/// 消息数据
class ChatMessage {
  final MessageType type;
  final String content;
  final DateTime timestamp;

  ChatMessage({
    required this.type,
    required this.content,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();
}

/// AI助手问答界面
class AIAssistantScreen extends StatefulWidget {
  /// 当前界面上下文（可选）
  final ScreenContext? screenContext;

  /// 自定义顶栏标题（如首页「AI调参」入口）；未设置时使用默认 AI 助手标题。
  final String? titleOverride;

  const AIAssistantScreen({
    super.key,
    this.screenContext,
    this.titleOverride,
  });

  @override
  State<AIAssistantScreen> createState() => _AIAssistantScreenState();
}

class _AIAssistantScreenState extends State<AIAssistantScreen> {
  final AIAssistantService _assistantService = AIAssistantService.instance;
  final StorageService _storageService = StorageService();
  final YuanqiApiService _yuanqiService = YuanqiApiService.instance;
  final TextEditingController _inputController = TextEditingController();
  final List<ChatMessage> _messages = [];
  final ScrollController _scrollController = ScrollController();
  bool _isLoading = false;
  bool _chatDictating = false;
  bool _hasLoadedHistory = false;

  bool get _hasPendingAssistantReply =>
      _isLoading &&
      _messages.isNotEmpty &&
      _messages.last.type == MessageType.assistant &&
      _messages.last.content.trim().isEmpty;

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  // 清洗非标准 Markdown 链接/图片：把 "(url|w*h|...)" 变成 "(url)"
  String _sanitizeMarkdown(String input) {
    return input.replaceAllMapped(
      RegExp(r'(!?\[[^\]]*\]\()([^\)]+)\)'),
      (m) {
        final prefix = m.group(1)!;
        final inner = (m.group(2) ?? '').trim();
        final urlOnly = inner.split('|').first.trim();
        return '$prefix$urlOnly)';
      },
    );
  }

  Future<void> _openLink(String? href) async {
    if (href == null || href.trim().isEmpty) return;
    final uri = Uri.tryParse(href.trim());
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _copyToClipboard(String text, {String? successToast}) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (successToast != null) _toast(successToast);
  }

  Future<void> _requestPhotoPermissionIfNeeded() async {
    try {
      final statusAddOnly = await Permission.photosAddOnly.request();
      if (statusAddOnly.isGranted) return;
    } catch (_) {}
    try {
      final statusPhotos = await Permission.photos.request();
      if (statusPhotos.isGranted) return;
    } catch (_) {}
    try {
      await Permission.storage.request();
    } catch (_) {}
  }

  Future<void> _saveImageToGallery(Uri uri) async {
    try {
      await _requestPhotoPermissionIfNeeded();
      final dio = Dio();
      final resp = await dio.get<List<int>>(
        uri.toString(),
        options: Options(
          responseType: ResponseType.bytes,
          followRedirects: true,
          receiveTimeout: const Duration(seconds: 20),
        ),
      );
      final bytes = Uint8List.fromList(resp.data ?? const <int>[]);
      if (bytes.isEmpty) {
        _toast(_t(zh: '图片下载失败', en: 'Image download failed'));
        return;
      }
      final result = await ImageGallerySaverPlus.saveImage(
        bytes,
        quality: 95,
        name: 'agc_ai_${DateTime.now().millisecondsSinceEpoch}',
      );
      final ok = (result is Map &&
          (result['isSuccess'] == true || result['success'] == true));
      _toast(ok
          ? _t(zh: '图片已保存到相册', en: 'Image saved to gallery')
          : _t(zh: '保存失败（请检查权限）', en: 'Save failed (please check permission)'));
    } catch (e) {
      _toast(_t(zh: '保存失败: $e', en: 'Save failed: $e'));
    }
  }

  void _showImageActions(Uri uri) {
    showAgcCenterSheet(
      context: context,
      builder: (context) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.save_alt),
              title: Text(_t(zh: '保存图片', en: 'Save image')),
              onTap: () async {
                Navigator.of(context).pop();
                await _saveImageToGallery(uri);
              },
            ),
            ListTile(
              leading: const Icon(Icons.link),
              title: Text(_t(zh: '复制图片链接', en: 'Copy image link')),
              onTap: () async {
                Navigator.of(context).pop();
                await _copyToClipboard(uri.toString(),
                    successToast: _t(zh: '已复制链接', en: 'Link copied'));
              },
            ),
          ],
        );
      },
    );
  }

  void _showImageViewer(Uri uri) {
    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.85),
      builder: (context) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(12),
          child: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  minScale: 0.5,
                  maxScale: 4.0,
                  child: GestureDetector(
                    onLongPress: () => _showImageActions(uri),
                    child: CachedNetworkImage(
                      imageUrl: uri.toString(),
                      fit: BoxFit.contain,
                      placeholder: (context, url) => const Center(
                        child: CircularProgressIndicator(),
                      ),
                      errorWidget: (context, url, error) => const Center(
                        child: Icon(Icons.broken_image, color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 0,
                top: 0,
                child: IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, color: Colors.white),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_loadKnowledgeBase());
      unawaited(_loadChatHistory());
    });
  }

  @override
  void dispose() {
    AiReplySpeech.stopPlayback();
    if (_chatDictating) {
      final v = VoiceControlService.instance;
      unawaited(() async {
        try {
          await v.stopListening();
        } catch (_) {}
        v.endAiDictationInput();
      }());
    }
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// 加载知识库
  Future<void> _loadKnowledgeBase() async {
    await _assistantService.loadKnowledgeBase();
  }

  /// 加载聊天历史记录
  Future<void> _loadChatHistory() async {
    if (_hasLoadedHistory) return;

    await _storageService.init();
    final historyJson = _storageService.getString('ai_chat_history');

    if (historyJson != null && historyJson.isNotEmpty) {
      try {
        final List<dynamic> history = jsonDecode(historyJson);
        if (!mounted) return;
        setState(() {
          _messages.clear();
          for (final item in history) {
            _messages.add(ChatMessage(
              type: item['type'] == 'user'
                  ? MessageType.user
                  : MessageType.assistant,
              content: item['content'] ?? '',
              timestamp: item['timestamp'] != null
                  ? DateTime.parse(item['timestamp'])
                  : DateTime.now(),
            ));
          }
          _hasLoadedHistory = true;
        });
        // 滚动到底部
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _scrollToBottom();
        });
        return;
      } catch (e) {
        debugPrint('❌ [AIAssistant] 加载聊天历史失败: $e');
      }
    }

    // 如果没有历史记录，添加欢迎消息
    if (_messages.isEmpty) {
      setState(() {
        _messages.add(ChatMessage(
          type: MessageType.assistant,
          content: AppLocalizations.of(context)!.helloAiAssistant,
        ));
        _hasLoadedHistory = true;
      });
    }
  }

  /// 保存聊天历史记录
  Future<void> _saveChatHistory() async {
    await _storageService.init();
    try {
      final historyJson = jsonEncode(_messages
          .map((msg) => {
                'type': msg.type == MessageType.user ? 'user' : 'assistant',
                'content': msg.content,
                'timestamp': msg.timestamp.toIso8601String(),
              })
          .toList());
      await _storageService.setString('ai_chat_history', historyJson);
    } catch (e) {
      debugPrint('❌ [AIAssistant] 保存聊天历史失败: $e');
    }
  }

  /// 发送消息
  Future<void> _sendMessage() async {
    final text = _inputController.text.trim();
    if (text.isEmpty || _isLoading) {
      return;
    }
    if (!context.read<AuthProvider>().isLoggedIn) {
      _toast(AppLocalizations.of(context)!.aiRequiresLoginToUse);
      return;
    }

    // 添加用户消息
    setState(() {
      _messages.add(ChatMessage(type: MessageType.user, content: text));
      _isLoading = true;
    });
    _inputController.clear();
    _scrollToBottom();

    final assistantIdx = _messages.length;
    setState(() {
      _messages.add(ChatMessage(type: MessageType.assistant, content: ''));
    });
    AiReplySpeech.beginStreamingReply();
    _scrollToBottom();

    try {
      // 获取当前参数和遥测数据
      final provider = Provider.of<TelemetryProvider>(context, listen: false);
      final parameters = provider.parameters;
      final telemetryData = provider.telemetryData;

      // 获取AI回答（SSE 流式；界面与朗读随增量更新）
      final answer = await _assistantService.answerQuestion(
        text,
        currentParameters: parameters.isNotEmpty ? parameters : null,
        currentTelemetryData: telemetryData,
        screenContext: widget.screenContext,
        onAssistantDelta: (acc) {
          if (!mounted) return;
          AiReplySpeech.feedStreamingReplyMarkdown(acc);
          setState(() {
            if (assistantIdx < _messages.length) {
              _messages[assistantIdx] = ChatMessage(
                type: MessageType.assistant,
                content: acc,
              );
            }
          });
          _scrollToBottom();
        },
      );

      if (!mounted) return;
      setState(() {
        if (assistantIdx < _messages.length) {
          _messages[assistantIdx] = ChatMessage(
            type: MessageType.assistant,
            content: answer,
          );
        }
        _isLoading = false;
      });
      _scrollToBottom();
      _saveChatHistory();
      unawaited(AiReplySpeech.finishStreamingReplyMarkdown(answer));
    } catch (e) {
      AiReplySpeech.stopPlayback();
      if (!mounted) return;
      setState(() {
        if (assistantIdx < _messages.length) {
          _messages[assistantIdx] = ChatMessage(
            type: MessageType.assistant,
            content:
                AppLocalizations.of(context)!.sorryErrorOccurred(e.toString()),
          );
        } else {
          _messages.add(ChatMessage(
            type: MessageType.assistant,
            content:
                AppLocalizations.of(context)!.sorryErrorOccurred(e.toString()),
          ));
        }
        _isLoading = false;
      });
      _scrollToBottom();
      _saveChatHistory();
    }
  }

  Future<void> _sendParameterValidation() async {
    if (!mounted) return;
    if (_isLoading) return;

    final aiFeature = context.read<AIFeatureProvider>();
    if (!aiFeature.isAiUnlocked) {
      _toast(AppLocalizations.of(context)!.aiRequiresLoginToUse);
      return;
    }
    if (!aiFeature.aiFeatureEnabled) {
      _toast(_t(
          zh: AppText.ui('AI 功能未启用，请先在 AI 设置中开启'),
          en: 'AI feature is disabled, please enable it in AI settings first'));
      return;
    }
    if (!aiFeature.aiParameterValidationEnabled) {
      _toast(_t(
          zh: AppText.ui('AI 参数校验未启用，请先在 AI 设置中开启'),
          en: 'AI parameter validation is disabled, please enable it in AI settings first'));
      return;
    }

    final provider = context.read<TelemetryProvider>();
    if (!provider.isConnected) {
      _toast(_t(
          zh: AppText.ui('未连接飞控，无法进行参数校验'),
          en: 'Flight controller not connected, unable to validate parameters'));
      return;
    }
    final protocol = provider.currentProtocol;
    if (protocol != ProtocolType.mavlink && protocol != ProtocolType.mavlink2) {
      _toast(_t(
          zh: AppText.ui('当前不是 MAVLink 协议连接，无法进行参数校验'),
          en: 'Current connection is not MAVLink, unable to validate parameters'));
      return;
    }

    // 优先取全局注册的“当前页面上下文”（能拿到当前输入框值）；如果没有则回退到传入的 screenContext
    ScreenContext? ctx;
    try {
      ctx = context.read<AiContextRegistryProvider>().buildCurrentContext();
    } catch (_) {
      // ignore
    }
    ctx ??= widget.screenContext;

    if (ctx == null) {
      _toast(_t(
          zh: AppText.ui('未获取到当前页面参数。请先打开需要校验的设置页面（如：快速设置-固定翼/垂起）'),
          en: 'Current page parameters not found. Please open a settings page to validate first.'));
      return;
    }
    if (ctx.relatedParameters == null || ctx.relatedParameters!.isEmpty) {
      _toast(AppLocalizations.of(context)!.aiParameterValidationNotSupported);
      return;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.aiParameterValidation),
        content: Text(_t(
            zh: AppText.ui('将当前页面参数发送给 AI 进行校验并给出优化建议，是否继续？'),
            en: 'Send current page parameters to AI for validation and optimization suggestions. Continue?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(AppLocalizations.of(context)!.confirm),
          ),
        ],
      ),
    );
    if (ok != true) return;

    final telemetry = provider.telemetryData;
    final messageForApi = _buildParameterValidationPrompt(ctx, telemetry);
    final screenName = ctx.name;

    if (!mounted) return;
    setState(() {
      _messages.add(ChatMessage(
        type: MessageType.user,
        content: _t(
            zh: '${AppText.ui('[AI校验] 页面：')}${screenName}${AppText.ui('（已发送当前页参数）')}',
            en: '[AI validation] Page: $screenName (current page parameters sent)'),
      ));
      _isLoading = true;
    });
    _scrollToBottom();

    try {
      await _yuanqiService.initialize();
      final resp = await _yuanqiService.chatCompletions(messageForApi);
      final isApiError =
          resp != null && resp.eventType == YuanqiEventType.error;
      final content = (resp == null)
          ? _t(
              zh: AppText.ui('元气 API 未返回结果，请稍后重试。'),
              en: 'Yuanqi API returned no result, please try again later.')
          : (isApiError
              ? _t(
                  zh: '${AppText.ui('元气 API 调用失败: ')}${resp.content}',
                  en: 'Yuanqi API call failed: ${resp.content}')
              : resp.content);

      if (!mounted) return;
      setState(() {
        _messages
            .add(ChatMessage(type: MessageType.assistant, content: content));
        _isLoading = false;
      });
      _scrollToBottom();
      _saveChatHistory();
      if (resp != null && !isApiError) {
        unawaited(AiReplySpeech.speakReplyIfEnabled(content));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _messages.add(ChatMessage(
          type: MessageType.assistant,
          content:
              AppLocalizations.of(context)!.sorryErrorOccurred(e.toString()),
        ));
        _isLoading = false;
      });
      _scrollToBottom();
      _saveChatHistory();
    }
  }

  String _buildParameterValidationPrompt(ScreenContext ctx, dynamic telemetry) {
    final buffer = StringBuffer();
    buffer.writeln(
        '【系统角色】你是一个飞控参数专家，擅长分析 MAVLink 飞控（如 ArduPilot/PX4）参数设置的合理性。请用中文回答，回答要专业、准确、可执行。');
    buffer.writeln('');
    buffer.writeln('【任务】请对“当前页面参数”进行校验，检查是否存在设置问题/冲突/危险值，并给出优化建议。');
    buffer.writeln('');
    buffer.writeln('【页面】${ctx.name}');
    if (ctx.description != null && ctx.description!.trim().isNotEmpty) {
      buffer.writeln('【页面说明】${ctx.description}');
    }
    buffer.writeln('');
    buffer.writeln('【飞控信息】');
    try {
      // TelemetryData 有 firmwareDisplay/autopilotType/mavType 等字段
      final fw = (telemetry.firmwareDisplay ?? telemetry.firmwareName ?? AppText.ui('未知'))
          .toString();
      buffer.writeln('${AppText.ui('固件：')}${fw}');
      buffer.writeln(
          'autopilotType：${telemetry.autopilotType}  mavType：${telemetry.mavType}');
    } catch (_) {
      // ignore
    }
    if (ctx.extraInfo != null && ctx.extraInfo!.isNotEmpty) {
      for (final entry in ctx.extraInfo!.entries) {
        final v = entry.value;
        if (v == null) continue;
        final s = v.toString().trim();
        if (s.isEmpty) continue;
        buffer.writeln('${entry.key}：$s');
      }
    }
    buffer.writeln('');
    buffer.writeln('【当前页面参数】');
    final entries = ctx.relatedParameters!.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    for (final e in entries) {
      buffer.writeln('${e.key} = ${e.value}');
    }
    buffer.writeln('');
    buffer.writeln('【输出要求】');
    buffer.writeln(AppText.ui('1) 用条目列出发现的问题（如有），并标注级别：严重/警告/建议。'));
    buffer.writeln(AppText.ui('2) 每条说明原因，并给出可执行的修改建议（建议值/建议范围/注意事项）。'));
    buffer.writeln(AppText.ui('3) 若参数总体合理，也请给出 1-3 条可选优化建议。'));
    return buffer.toString();
  }

  /// 滚动到底部
  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final aiFeature = context.watch<AIFeatureProvider>();
    return AgcPageScaffold(
      title: widget.titleOverride ?? AppLocalizations.of(context)!.aiAssistant,
      accentColor: AgcPalette.system,
      actions: [
        if (aiFeature.isAiUnlocked && aiFeature.aiParameterValidationEnabled)
          IconButton(
            tooltip: AppLocalizations.of(context)!.aiParameterValidation,
            icon: const Icon(Icons.fact_check),
            onPressed: _sendParameterValidation,
          ),
      ],
      bottomBar: _buildInputArea(),
      body: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.all(16),
        itemCount: _messages.length +
            (_isLoading && !_hasPendingAssistantReply ? 1 : 0),
        itemBuilder: (context, index) {
          if (index < _messages.length) {
            return _buildMessageItem(_messages[index]);
          } else {
            return _buildLoadingIndicator();
          }
        },
      ),
    );
  }

  /// 构建消息项
  Widget _buildMessageItem(ChatMessage message) {
    final isUser = message.type == MessageType.user;
    final ColorScheme glass = Theme.of(context).colorScheme;
    final isPendingAssistant = !isUser && message.content.trim().isEmpty;
    final data = _sanitizeMarkdown(message.content);

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        mainAxisAlignment:
            isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isUser) ...[
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: AgcStatus.info.withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              child:
                  const Icon(Icons.smart_toy, color: AgcStatus.info, size: 20),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isUser
                    ? AgcStatus.info.withValues(alpha: 0.2)
                    : glass.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(AgcRadius.md),
              ),
              child: isPendingAssistant
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor:
                                AlwaysStoppedAnimation<Color>(AgcStatus.info),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _t(zh: '正在思考...', en: 'Thinking...'),
                          style: TextStyle(
                            color: glass.onSurfaceVariant,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    )
                  : SelectionArea(
                      child: MarkdownBody(
                        data: data,
                        styleSheet: MarkdownStyleSheet(
                          p: TextStyle(
                            color: isUser
                                ? Theme.of(context).colorScheme.onPrimary
                                : glass.onSurface,
                            fontSize: 14,
                          ),
                          strong: TextStyle(
                            color: isUser
                                ? Theme.of(context).colorScheme.onPrimary
                                : glass.onSurface,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                          a: const TextStyle(
                            color: AgcStatus.info,
                            decoration: TextDecoration.underline,
                          ),
                          code: TextStyle(
                            color: isUser
                                ? Theme.of(context).colorScheme.onPrimary
                                : glass.onSurface,
                            fontSize: 13,
                            fontFamily: 'monospace',
                            backgroundColor: glass.surfaceContainerHigh,
                          ),
                        ),
                        onTapLink: (text, href, title) => _openLink(href),
                        imageBuilder: (uri, title, alt) {
                          final maxW = MediaQuery.of(context).size.width * 0.7;
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: GestureDetector(
                              onTap: () => _showImageViewer(uri),
                              onLongPress: () => _showImageActions(uri),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: maxW.clamp(220.0, 520.0),
                                  maxHeight: 320,
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: CachedNetworkImage(
                                    imageUrl: uri.toString(),
                                    fit: BoxFit.contain,
                                    placeholder: (context, url) => Container(
                                      height: 160,
                                      alignment: Alignment.center,
                                      color: glass.surfaceContainerHigh,
                                      child: const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2),
                                      ),
                                    ),
                                    errorWidget: (context, url, error) =>
                                        Container(
                                      height: 160,
                                      alignment: Alignment.center,
                                      color: glass.surfaceContainerHigh,
                                      child: Icon(Icons.broken_image,
                                          color: glass.onSurfaceVariant),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ),
          if (isUser) ...[
            const SizedBox(width: 8),
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: AgcStatus.success.withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              child:
                  const Icon(Icons.person, color: AgcStatus.success, size: 20),
            ),
          ],
        ],
      ),
    );
  }

  /// 构建加载指示器
  Widget _buildLoadingIndicator() {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: AgcStatus.info.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.smart_toy, color: AgcStatus.info, size: 20),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: glass.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(AgcRadius.md),
            ),
            child: const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(AgcStatus.info),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 构建输入区域
  Widget _buildInputArea() {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final loc = AppLocalizations.of(context)!;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: glass.surface,
        border: Border(
          top: BorderSide(
            color: glass.outlineVariant,
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _inputController,
              style: TextStyle(color: glass.onSurface, fontSize: 14),
              decoration: InputDecoration(
                hintText: loc.inputYourQuestion,
                hintStyle: TextStyle(color: glass.onSurfaceVariant),
                filled: true,
                fillColor: glass.surfaceContainerHighest,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide(
                    color: glass.outlineVariant.withValues(alpha: 0.3),
                    width: 1,
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide(
                    color: glass.outlineVariant.withValues(alpha: 0.3),
                    width: 1,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: const BorderSide(
                    color: AgcStatus.info,
                    width: 2,
                  ),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
              ),
              onSubmitted: (_) => _sendMessage(),
              maxLines: null,
              textInputAction: TextInputAction.send,
            ),
          ),
          if (!kIsWeb) ...[
            IconButton(
              tooltip: _chatDictating ? loc.aiVoiceInputStop : loc.aiVoiceInput,
              icon: Icon(
                _chatDictating ? Icons.mic : Icons.mic_none,
                color: _chatDictating ? AgcStatus.danger : AgcStatus.info,
              ),
              onPressed: _isLoading ? null : _toggleChatVoiceDictation,
            ),
          ],
          const SizedBox(width: 8),
          IconButton(
            icon: _isLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(AgcStatus.info),
                    ),
                  )
                : const Icon(Icons.send, color: AgcStatus.info),
            onPressed: _isLoading ? null : _sendMessage,
            tooltip: loc.send,
          ),
        ],
      ),
    );
  }

  Future<void> _toggleChatVoiceDictation() async {
    if (!mounted) return;
    final loc = AppLocalizations.of(context)!;
    if (kIsWeb) {
      _toast(loc.aiVoiceInputUnavailable);
      return;
    }
    if (_isLoading) return;

    final svc = VoiceControlService.instance;
    if (_chatDictating) {
      await svc.stopListening();
      svc.endAiDictationInput();
      if (mounted) setState(() => _chatDictating = false);
      return;
    }

    await svc.cancelListening();
    svc.endAiDictationInput();

    final prefix = _inputController.text;
    void applyRecognized(String recognized) {
      if (!mounted) return;
      final spacer =
          prefix.isNotEmpty && recognized.trim().isNotEmpty ? ' ' : '';
      setState(() {
        _inputController.text = prefix + spacer + recognized;
        _inputController.selection = TextSelection.collapsed(
          offset: _inputController.text.length,
        );
      });
    }

    svc.beginAiDictationInput(
      onPartial: applyRecognized,
      onFinal: applyRecognized,
      onSessionEnded: () {
        if (mounted) setState(() => _chatDictating = false);
      },
    );

    final ok = await svc.initialize(notifyError: false);
    if (!ok || !mounted) {
      svc.endAiDictationInput();
      _toast(loc.aiVoiceInputInitFailed);
      return;
    }

    final started = await svc.startListening(notifyError: false);
    if (!started || !mounted) {
      svc.endAiDictationInput();
      _toast(loc.aiVoiceInputInitFailed);
      return;
    }

    setState(() => _chatDictating = true);
  }
}
