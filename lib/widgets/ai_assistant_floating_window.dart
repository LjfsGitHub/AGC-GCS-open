import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:async';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:image_gallery_saver_plus/image_gallery_saver_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:provider/provider.dart';
import '../config/app_theme.dart';
import 'frosted_glass.dart';
import '../services/ai_assistant/ai_reply_speech.dart';
import '../services/ai_assistant/yuanqi_api_service.dart';
import '../services/ai_assistant/models/yuanqi_response.dart';
import '../services/storage_service.dart';
import '../models/screen_context.dart';
import '../l10n/app_localizations.dart';
import '../providers/ai_context_registry_provider.dart';
import '../providers/ai_feature_provider.dart';
import '../providers/telemetry_provider.dart';
import '../services/connection_service.dart' show ProtocolType;
import '../services/voice_control/voice_control_service.dart';
import '../screens/login_screen.dart';
import 'dart:convert';
import 'agc/agc_center_sheet.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// AI助手悬浮窗口状态
enum AIAssistantWindowState {
  normal, // 正常显示
  minimized, // Minimize
  fullscreen, // 全屏
}

/// AI助手悬浮窗口组件
class AIAssistantFloatingWindow extends StatefulWidget {
  final ScreenContext? screenContext;
  final VoidCallback? onClose;

  /// 独立全屏页（如首页「AI调参」入口）：与悬浮窗共用历史、流式回复与输入区。
  final bool standalone;

  const AIAssistantFloatingWindow({
    super.key,
    this.screenContext,
    this.onClose,
    this.standalone = false,
  });

  @override
  State<AIAssistantFloatingWindow> createState() =>
      _AIAssistantFloatingWindowState();
}

class _AIAssistantFloatingWindowState extends State<AIAssistantFloatingWindow> {
  AIAssistantWindowState _windowState = AIAssistantWindowState.normal;
  final StorageService _storageService = StorageService();

  // 手机端默认窗口尺寸（相对屏幕）
  static const double _mobileWidthFactor = 0.88;
  static const double _mobileHeightFactor = 0.62;
  static const double _mobileMaxHeightFactor = 0.78;
  static const double _mobileMargin = 24.0; // 预留边距，避免贴边显得拥挤

  // clamp 辅助：避免 upper < lower 触发 ArgumentError
  double _clampTo(double value, double lower, double upper) {
    if (upper < lower) return upper;
    return value.clamp(lower, upper);
  }

  // 位置 clamp：upper 可能为负（窗口大于屏幕），此时退化为 0
  double _clampPos(double value, double upper) {
    final safeUpper = upper < 0 ? 0.0 : upper;
    return value.clamp(0.0, safeUpper);
  }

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

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  Future<void> _onAIParameterValidationPressed() async {
    if (!mounted) return;
    if (_isTutorialLoading) {
      _toast(AppText.ui('正在生成回复，请稍后…'));
      return;
    }

    final aiFeature = context.read<AIFeatureProvider>();
    if (!aiFeature.isAiUnlocked) {
      _toast(_l10n?.aiRequiresLoginToUse ?? AppText.ui('请先登录后再使用 AI 功能。'));
      return;
    }
    if (!aiFeature.aiFeatureEnabled) {
      _toast(AppText.ui('AI 功能未启用，请先在 AI 设置中开启'));
      return;
    }
    if (!aiFeature.aiParameterValidationEnabled) {
      _toast(_t(
          zh: AppText.ui('AI 参数校验未启用，请先在 AI 设置中开启'),
          en: 'AI parameter validation is disabled, please enable it in AI settings first'));
      return;
    }

    final telemetryProvider = context.read<TelemetryProvider>();
    if (!telemetryProvider.isConnected) {
      _toast(AppText.ui('未连接飞控，无法进行参数校验'));
      return;
    }
    final protocol = telemetryProvider.currentProtocol;
    if (protocol != ProtocolType.mavlink && protocol != ProtocolType.mavlink2) {
      _toast(AppText.ui('当前不是 MAVLink 协议连接，无法进行参数校验'));
      return;
    }

    final ctx = context.read<AiContextRegistryProvider>().buildCurrentContext();
    if (ctx == null) {
      _toast(AppText.ui('未获取到当前页面参数。请先打开需要校验的设置页面（如：快速设置-固定翼/垂起）'));
      return;
    }
    if (ctx.relatedParameters == null || ctx.relatedParameters!.isEmpty) {
      _toast(_l10n?.aiParameterValidationNotSupported ?? AppText.ui('当前页面不支持AI参数验证'));
      return;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (context) {
        final glass = FrostedGlassTheme.of(context);
        return AlertDialog(
          backgroundColor: glass.panelBackground,
          title: Text(_l10n?.aiParameterValidation ??
              _t(zh: 'AI 参数校验', en: 'AI parameter validation')),
          content: Text(_t(
              zh: AppText.ui('将当前页面参数发送给 AI 进行校验并给出优化建议，是否继续？'),
              en: 'Send current page parameters to AI for validation and optimization suggestions. Continue?')),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(_l10n?.cancel ?? _t(zh: '取消', en: 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(_l10n?.confirm ?? _t(zh: '确认', en: 'Confirm')),
            ),
          ],
        );
      },
    );
    if (ok != true) return;

    final prompt = _buildPageParameterValidationPrompt(ctx);
    await _sendTutorialMessage(prompt, useNewSessionForThisRequest: true);
  }

  String _buildPageParameterValidationPrompt(ScreenContext ctx) {
    final telemetry = context.read<TelemetryProvider>().telemetryData;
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

    // 固件/机架信息（尽量提供）
    buffer.writeln('【飞控信息】');
    buffer.writeln(
        '${AppText.ui('固件：')}${telemetry.firmwareDisplay ?? telemetry.firmwareName ?? '未知'}');
    buffer.writeln(
        'autopilotType：${telemetry.autopilotType}  mavType：${telemetry.mavType}');
    if (ctx.extraInfo != null && ctx.extraInfo!.isNotEmpty) {
      for (final entry in ctx.extraInfo!.entries) {
        final k = entry.key;
        final v = entry.value;
        if (v == null) continue;
        final s = v.toString().trim();
        if (s.isEmpty) continue;
        buffer.writeln('$k：$s');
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
    buffer.writeln('');
    buffer.writeln('请**仅**根据上述【当前页面参数】和【页面】进行校验，不要输出与当前页面无关的故障排除、校准步骤或其他页面内容。');

    return buffer.toString();
  }

  Future<void> _copyToClipboard(String text, {String? successToast}) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (successToast != null) _toast(successToast);
  }

  Future<void> _requestPhotoPermissionIfNeeded() async {
    // Android 10+ 通常不需要存储权限（MediaStore），这里做尽力而为的授权
    try {
      final statusAddOnly = await Permission.photosAddOnly.request();
      if (statusAddOnly.isGranted) return;
    } catch (_) {
      // 某些平台没有 photosAddOnly
    }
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
        _toast(AppText.ui('图片下载失败'));
        return;
      }
      final result = await ImageGallerySaverPlus.saveImage(
        bytes,
        quality: 95,
        name: 'agc_ai_${DateTime.now().millisecondsSinceEpoch}',
      );
      final ok = (result is Map &&
          (result['isSuccess'] == true || result['success'] == true));
      _toast(ok ? '图片已保存到相册' : AppText.ui('保存失败（请检查权限）'));
    } catch (e) {
      _toast('${AppText.ui('保存失败: ')}${e}');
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
                await _copyToClipboard(uri.toString(), successToast: AppText.ui('已复制链接'));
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

  // 窗口位置和大小
  Offset _position = Offset.zero;
  Size _size = const Size(400, 600); // 默认大小
  // 最小大小：手机端默认窗口需要小于 400x600，否则会被 clamp 拉回大尺寸
  final Size _minSize = const Size(280, 320);
  final Size _maxSize = const Size(800, 1000); // 最大大小

  // 全屏前保存的窗口位置和大小
  Offset? _preFullscreenPosition;
  Size? _preFullscreenSize;

  // 拖动相关
  bool _isDragging = false;
  Offset _dragStartPosition = Offset.zero;
  Offset _dragStartOffset = Offset.zero;

  // 调整大小相关
  bool _isResizing = false;
  Offset _resizeStartPosition = Offset.zero;
  Size _resizeStartSize = Size.zero;
  String _resizeEdge = ''; // 'nw', 'ne', 'sw', 'se', 'n', 's', 'w', 'e'

  // 手机端缩放手势相关
  bool _isScaling = false;
  Size _scaleStartSize = Size.zero;

  // 腾讯元器API相关
  final YuanqiApiService _yuanqiService = YuanqiApiService.instance;
  final List<ChatMessage> _tutorialMessages = [];
  bool _isTutorialLoading = false;
  bool _tutorialDictating = false;
  String? _tutorialError;
  bool _tutorialInitialized = false;

  /// 初始化失败的原因是未登录（错误页按钮改为「去登录」，而不是无意义的「重试」）
  bool _tutorialNeedsLogin = false;

  /// 初始化看门狗：本地存储/服务初始化一旦卡住，兜底把错误页放出来，避免永久转圈
  Timer? _initGuardTimer;
  final ScrollController _tutorialScrollController = ScrollController();
  final TextEditingController _tutorialInputController =
      TextEditingController();

  bool get _hasPendingTutorialAssistantReply =>
      _isTutorialLoading &&
      _tutorialMessages.isNotEmpty &&
      _tutorialMessages.last.type == MessageType.assistant &&
      _tutorialMessages.last.content.trim().isEmpty;

  // 悬浮按键大小
  static const double _floatingButtonSize = 56.0;

  /// 安全获取本地化，避免 context 无效时崩溃
  AppLocalizations? get _l10n => mounted ? AppLocalizations.of(context) : null;

  @override
  void initState() {
    super.initState();
    if (widget.standalone) {
      _windowState = AIAssistantWindowState.fullscreen;
    } else {
      _loadWindowPosition();
    }
    _initYuanqiService();
  }

  void _handleStandaloneBack() {
    AiReplySpeech.stopPlayback();
    if (widget.onClose != null) {
      widget.onClose!();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  @override
  void dispose() {
    AiReplySpeech.stopPlayback();
    _cancelInitGuard();
    if (_tutorialDictating) {
      final v = VoiceControlService.instance;
      unawaited(() async {
        try {
          await v.stopListening();
        } catch (_) {}
        v.endAiDictationInput();
      }());
    }
    _tutorialInputController.dispose();
    _tutorialScrollController.dispose();
    super.dispose();
  }

  /// 加载窗口位置
  Future<void> _loadWindowPosition() async {
    if (_storageService.isInitialized) {
      final savedX = _storageService.getDouble('ai_assistant_window_x', 0.0);
      final savedY = _storageService.getDouble('ai_assistant_window_y', 0.0);
      final savedWidth =
          _storageService.getDouble('ai_assistant_window_width', _size.width);
      final savedHeight =
          _storageService.getDouble('ai_assistant_window_height', _size.height);

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          final screenSize = MediaQuery.of(context).size;
          final isMobile = screenSize.shortestSide < 600;
          final minWidth = _minSize.width > screenSize.width
              ? screenSize.width
              : _minSize.width;
          final minHeight = _minSize.height > screenSize.height
              ? screenSize.height
              : _minSize.height;

          // 根据屏幕大小动态计算实际大小
          Size actualSize;
          if (isMobile) {
            // 手机端：默认尺寸略小一些，避免遮挡主界面
            final maxWidthCandidate = (screenSize.width - _mobileMargin) > 0
                ? (screenSize.width - _mobileMargin)
                : screenSize.width;
            final maxHeightCandidate =
                (screenSize.height * _mobileMaxHeightFactor) > 0
                    ? (screenSize.height * _mobileMaxHeightFactor)
                    : screenSize.height;
            actualSize = Size(
              _clampTo(screenSize.width * _mobileWidthFactor, minWidth,
                  maxWidthCandidate),
              _clampTo(screenSize.height * _mobileHeightFactor, minHeight,
                  maxHeightCandidate),
            );
          } else {
            // 桌面端：使用保存的大小或默认大小
            actualSize = Size(
              savedWidth.clamp(_minSize.width, _maxSize.width),
              savedHeight.clamp(_minSize.height, _maxSize.height),
            );
          }

          // 兜底：避免窗口尺寸大于屏幕导致后续 clamp 崩溃（手机横屏等场景）
          actualSize = Size(
            actualSize.width > screenSize.width
                ? screenSize.width
                : actualSize.width,
            actualSize.height > screenSize.height
                ? screenSize.height
                : actualSize.height,
          );

          // 验证保存的位置是否有效
          if (savedX > 0 || savedY > 0) {
            // 检查位置是否会导致窗口超出屏幕
            if (savedX + actualSize.width <= screenSize.width &&
                savedY + actualSize.height <= screenSize.height &&
                savedX >= 0 &&
                savedY >= 0) {
              setState(() {
                _position = Offset(savedX, savedY);
                _size = actualSize;
              });
              return;
            }
          }

          // 如果位置无效或未保存，Center view
          setState(() {
            _size = actualSize;
            _position = Offset(
              (screenSize.width - actualSize.width) / 2,
              (screenSize.height - actualSize.height) / 2,
            );
          });
        }
      });
    }
  }

  /// 保存窗口位置和大小
  Future<void> _saveWindowPosition() async {
    if (_storageService.isInitialized) {
      await _storageService.setDouble('ai_assistant_window_x', _position.dx);
      await _storageService.setDouble('ai_assistant_window_y', _position.dy);
      await _storageService.setDouble('ai_assistant_window_width', _size.width);
      await _storageService.setDouble(
          'ai_assistant_window_height', _size.height);
    }
  }

  /// Minimize：Restore default初始大小并关闭悬浮窗（主界面不再显示）
  Future<void> _onMinimizePressed() async {
    AiReplySpeech.stopPlayback();
    await _storageService.init();
    await _storageService.setDouble('ai_assistant_window_width', 400);
    await _storageService.setDouble('ai_assistant_window_height', 600);
    if (widget.onClose != null) {
      widget.onClose!();
    } else {
      _toggleWindowState();
    }
  }

  /// 切换窗口状态（仅当未提供 onClose 时使用）
  void _toggleWindowState() {
    setState(() {
      if (_windowState == AIAssistantWindowState.normal) {
        AiReplySpeech.stopPlayback();
        _windowState = AIAssistantWindowState.minimized;
      } else {
        _windowState = AIAssistantWindowState.normal;
      }
    });
  }

  /// 切换全屏状态
  void _toggleFullscreen() {
    setState(() {
      if (_windowState == AIAssistantWindowState.fullscreen) {
        // 退出全屏，恢复之前的位置和大小
        _windowState = AIAssistantWindowState.normal;
        if (_preFullscreenPosition != null && _preFullscreenSize != null) {
          _position = _preFullscreenPosition!;
          _size = _preFullscreenSize!;
          _preFullscreenPosition = null;
          _preFullscreenSize = null;
        }
      } else {
        // 进入全屏，保存当前的位置和大小
        _preFullscreenPosition = _position;
        _preFullscreenSize = _size;
        _windowState = AIAssistantWindowState.fullscreen;
        final screenSize = MediaQuery.of(context).size;
        _position = Offset.zero;
        _size = screenSize;
      }
    });
    _saveWindowPosition();
  }

  /// 开始拖动窗口
  void _startDrag(DragStartDetails details) {
    _isDragging = true;
    _dragStartPosition = details.globalPosition;
    _dragStartOffset = _position;
  }

  /// 处理手机端缩放开始
  void _onScaleStart(ScaleStartDetails details) {
    if (_windowState == AIAssistantWindowState.normal) {
      _isScaling = true;
      _scaleStartSize = _size;
    }
  }

  /// 处理手机端缩放更新
  void _onScaleUpdate(ScaleUpdateDetails details) {
    if (_isScaling && _windowState == AIAssistantWindowState.normal) {
      final screenSize = MediaQuery.of(context).size;
      final scale = details.scale;
      final minWidth =
          _minSize.width > screenSize.width ? screenSize.width : _minSize.width;
      final minHeight = _minSize.height > screenSize.height
          ? screenSize.height
          : _minSize.height;
      final newWidth =
          _clampTo(_scaleStartSize.width * scale, minWidth, screenSize.width);
      final newHeight = _clampTo(
          _scaleStartSize.height * scale, minHeight, screenSize.height);

      setState(() {
        // scale 手势同时负责“拖动”（focalPointDelta）+ “缩放”（scale）
        // 这样手机端只需要 scale 识别器，避免与 pan 冲突。
        _position = Offset(
          _position.dx + details.focalPointDelta.dx,
          _position.dy + details.focalPointDelta.dy,
        );
        _size = Size(newWidth, newHeight);
        // 确保窗口不会超出屏幕（避免 upper<lower 的 clamp 崩溃）
        _position = Offset(
          _clampPos(_position.dx, screenSize.width - _size.width),
          _clampPos(_position.dy, screenSize.height - _size.height),
        );
      });
    }
  }

  /// 处理手机端缩放结束
  void _onScaleEnd(ScaleEndDetails details) {
    if (_isScaling) {
      _isScaling = false;
      _saveWindowPosition();
    }
  }

  /// 拖动窗口
  void _onDragUpdate(DragUpdateDetails details) {
    if (_isDragging &&
        _windowState == AIAssistantWindowState.normal &&
        _windowState != AIAssistantWindowState.fullscreen &&
        !_isScaling) {
      final delta = details.globalPosition - _dragStartPosition;
      setState(() {
        final screenSize = MediaQuery.of(context).size;
        final isMobile = screenSize.shortestSide < 600;

        // 根据屏幕大小动态计算实际大小
        Size actualSize = _size;
        if (isMobile) {
          // 手机端：使用当前保存的大小，确保在合理范围内
          final minWidth = _minSize.width > screenSize.width
              ? screenSize.width
              : _minSize.width;
          final minHeight = _minSize.height > screenSize.height
              ? screenSize.height
              : _minSize.height;
          actualSize = Size(
            _clampTo(_size.width, minWidth, screenSize.width),
            _clampTo(_size.height, minHeight, screenSize.height),
          );
        }

        final newX = _clampPos(_dragStartOffset.dx + delta.dx,
            screenSize.width - actualSize.width);
        final newY = _clampPos(_dragStartOffset.dy + delta.dy,
            screenSize.height - actualSize.height);
        _position = Offset(newX, newY);
      });
    }
  }

  /// 结束拖动
  void _onDragEnd(DragEndDetails details) {
    if (_isDragging) {
      _isDragging = false;
      _saveWindowPosition();
    }
    if (_isResizing) {
      _isResizing = false;
      _resizeEdge = '';
      _saveWindowPosition();
    }
  }

  /// 检查是否在调整边缘
  void _checkResizeEdge(Offset localPosition) {
    const edgeSize = 10.0;
    final width = _size.width;
    final height = _size.height;

    final isNearLeft = localPosition.dx < edgeSize;
    final isNearRight = localPosition.dx > width - edgeSize;
    final isNearTop = localPosition.dy < edgeSize;
    final isNearBottom = localPosition.dy > height - edgeSize;

    if (isNearTop && isNearLeft) {
      _resizeEdge = 'nw';
      _isResizing = true;
    } else if (isNearTop && isNearRight) {
      _resizeEdge = 'ne';
      _isResizing = true;
    } else if (isNearBottom && isNearLeft) {
      _resizeEdge = 'sw';
      _isResizing = true;
    } else if (isNearBottom && isNearRight) {
      _resizeEdge = 'se';
      _isResizing = true;
    } else if (isNearTop) {
      _resizeEdge = 'n';
      _isResizing = true;
    } else if (isNearBottom) {
      _resizeEdge = 's';
      _isResizing = true;
    } else if (isNearLeft) {
      _resizeEdge = 'w';
      _isResizing = true;
    } else if (isNearRight) {
      _resizeEdge = 'e';
      _isResizing = true;
    }
  }

  /// 更新窗口大小
  void _updateResize(Offset delta) {
    final screenSize = MediaQuery.of(context).size;
    setState(() {
      double newWidth = _resizeStartSize.width;
      double newHeight = _resizeStartSize.height;
      double newX = _position.dx;
      double newY = _position.dy;

      switch (_resizeEdge) {
        case 'nw':
          newWidth = (_resizeStartSize.width - delta.dx)
              .clamp(_minSize.width, _maxSize.width);
          newHeight = (_resizeStartSize.height + delta.dy)
              .clamp(_minSize.height, _maxSize.height);
          newX =
              _clampPos(_position.dx + delta.dx, screenSize.width - newWidth);
          newY =
              _clampPos(_position.dy - delta.dy, screenSize.height - newHeight);
          break;
        case 'ne':
          newWidth = (_resizeStartSize.width + delta.dx)
              .clamp(_minSize.width, _maxSize.width);
          newHeight = (_resizeStartSize.height + delta.dy)
              .clamp(_minSize.height, _maxSize.height);
          newY =
              _clampPos(_position.dy - delta.dy, screenSize.height - newHeight);
          break;
        case 'sw':
          newWidth = (_resizeStartSize.width - delta.dx)
              .clamp(_minSize.width, _maxSize.width);
          newHeight = (_resizeStartSize.height + delta.dy)
              .clamp(_minSize.height, _maxSize.height);
          newX =
              _clampPos(_position.dx + delta.dx, screenSize.width - newWidth);
          break;
        case 'se':
          newWidth = (_resizeStartSize.width + delta.dx)
              .clamp(_minSize.width, _maxSize.width);
          newHeight = (_resizeStartSize.height + delta.dy)
              .clamp(_minSize.height, _maxSize.height);
          break;
        case 'n':
          newHeight = (_resizeStartSize.height + delta.dy)
              .clamp(_minSize.height, _maxSize.height);
          newY =
              _clampPos(_position.dy - delta.dy, screenSize.height - newHeight);
          break;
        case 's':
          newHeight = (_resizeStartSize.height + delta.dy)
              .clamp(_minSize.height, _maxSize.height);
          break;
        case 'w':
          newWidth = (_resizeStartSize.width - delta.dx)
              .clamp(_minSize.width, _maxSize.width);
          newX =
              _clampPos(_position.dx + delta.dx, screenSize.width - newWidth);
          break;
        case 'e':
          newWidth = (_resizeStartSize.width + delta.dx)
              .clamp(_minSize.width, _maxSize.width);
          break;
      }

      _size = Size(newWidth, newHeight);
      _position = Offset(newX, newY);
    });
  }

  /// 初始化看门狗：超时未完成就放出错误页（防止存储/服务初始化卡死后永久「加载中」）
  void _armInitGuard() {
    _initGuardTimer?.cancel();
    _initGuardTimer = Timer(const Duration(seconds: 12), () {
      if (!mounted) return;
      if (_tutorialInitialized || _tutorialError != null) return;
      setState(() {
        _tutorialError = AppText.ui('AI 服务初始化超时，请检查网络后重试。');
      });
    });
  }

  void _cancelInitGuard() {
    _initGuardTimer?.cancel();
    _initGuardTimer = null;
  }

  /// 错误页按钮：未登录先去登录，回来后重新初始化
  Future<void> _retryTutorialInit() async {
    if (_tutorialNeedsLogin) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
      );
      if (!mounted) return;
    }
    setState(() {
      _tutorialError = null;
      _tutorialNeedsLogin = false;
      _tutorialInitialized = false;
    });
    _initYuanqiService();
  }

  /// 初始化腾讯元器API服务
  Future<void> _initYuanqiService() async {
    if (_tutorialInitialized) {
      return;
    }

    _armInitGuard();
    try {
      await _storageService.init();
      if ((_storageService.getToken() ?? '').isEmpty) {
        if (!mounted) return;
        _cancelInitGuard();
        setState(() {
          _tutorialNeedsLogin = true;
          _tutorialError =
              _l10n?.aiRequiresLoginToUse ?? AppText.ui('请先登录后再使用 AI 功能。');
        });
        return;
      }
      await _yuanqiService.initialize();
      if (!mounted) return;
      _cancelInitGuard();
      setState(() {
        _tutorialNeedsLogin = false;
        _tutorialInitialized = true;
      });

      // 加载历史对话
      await _loadTutorialHistory();
      if (!mounted) return;

      // 如果没有历史消息，发送欢迎消息
      if (_tutorialMessages.isEmpty) {
        await _sendTutorialMessage(AppText.ui('你好'));
      }
    } catch (e) {
      debugPrint('❌ [AI助手] 初始化腾讯元器API失败: $e');
      _cancelInitGuard();
      if (mounted) {
        setState(() {
          _tutorialError = '${AppText.ui('初始化失败: ')}${e}';
        });
      }
    }
  }

  /// 加载教程对话历史
  Future<void> _loadTutorialHistory() async {
    await _storageService.init();
    final historyJson = _storageService.getString('ai_tutorial_history');

    if (historyJson != null && historyJson.isNotEmpty) {
      try {
        final List<dynamic> history = jsonDecode(historyJson);
        if (!mounted) return;
        setState(() {
          _tutorialMessages.clear();
          for (final item in history) {
            _tutorialMessages.add(ChatMessage(
              type: item['type'] == 'user'
                  ? MessageType.user
                  : MessageType.assistant,
              content: item['content'] ?? '',
              timestamp: item['timestamp'] != null
                  ? DateTime.parse(item['timestamp'])
                  : DateTime.now(),
            ));
          }
        });
        _scrollTutorialToBottom();
      } catch (e) {
        debugPrint('❌ [AI助手] 加载教程历史失败: $e');
      }
    }
  }

  /// 保存教程对话历史
  Future<void> _saveTutorialHistory() async {
    await _storageService.init();
    try {
      final historyJson = jsonEncode(_tutorialMessages
          .map((msg) => {
                'type': msg.type == MessageType.user ? 'user' : 'assistant',
                'content': msg.content,
                'timestamp': msg.timestamp.toIso8601String(),
              })
          .toList());
      await _storageService.setString('ai_tutorial_history', historyJson);
    } catch (e) {
      debugPrint('❌ [AI助手] 保存教程历史失败: $e');
    }
  }

  /// 发送教程消息
  /// [useNewSessionForThisRequest] 为 true 时，本次请求使用独立会话（如 AI 参数校验），避免多轮历史干扰
  Future<void> _sendTutorialMessage(String message,
      {bool useNewSessionForThisRequest = false}) async {
    if (message.trim().isEmpty || _isTutorialLoading) {
      return;
    }
    if (!mounted) return;

    await _storageService.init();
    if ((_storageService.getToken() ?? '').isEmpty) {
      _toast(_l10n?.aiRequiresLoginToUse ?? AppText.ui('请先登录后再使用 AI 功能。'));
      return;
    }

    // 添加用户消息
    setState(() {
      _tutorialMessages
          .add(ChatMessage(type: MessageType.user, content: message));
      _isTutorialLoading = true;
      _tutorialError = null;
    });
    _tutorialInputController.clear();
    _scrollTutorialToBottom();
    _saveTutorialHistory();

    if (!mounted) return;
    // 添加一个临时的助手消息用于显示流式回复
    int assistantMessageIndex = _tutorialMessages.length;
    setState(() {
      _tutorialMessages.add(ChatMessage(
        type: MessageType.assistant,
        content: '',
      ));
    });
    AiReplySpeech.beginStreamingReply();

    try {
      String accumulatedContent = '';
      String thoughtContent = ''; // 思考过程内容，收到多少显示多少

      // 调用API，使用SSE流式响应
      final response = await _yuanqiService.chatCompletions(
        message,
        useNewSession: useNewSessionForThisRequest,
        onEvent: (event) {
          if (!mounted) return;
          if (event.eventType == YuanqiEventType.reply) {
            accumulatedContent = event.content;
            // 有回复内容时显示回复（不再显示思考中）
            final display = accumulatedContent;
            AiReplySpeech.feedStreamingReplyMarkdown(display);
            setState(() {
              if (assistantMessageIndex < _tutorialMessages.length) {
                _tutorialMessages[assistantMessageIndex] = ChatMessage(
                  type: MessageType.assistant,
                  content: display,
                );
              }
            });
            _scrollTutorialToBottom();
          } else if (event.eventType == YuanqiEventType.thought &&
              event.content.isNotEmpty) {
            // 思考事件：增量显示，收到多少显示多少
            thoughtContent += event.content;
            final display = thoughtContent.trim().isNotEmpty
                ? '${AppText.ui('思考中：')}${thoughtContent}'
                : AppText.ui('思考中…');
            setState(() {
              if (assistantMessageIndex < _tutorialMessages.length) {
                _tutorialMessages[assistantMessageIndex] = ChatMessage(
                  type: MessageType.assistant,
                  content: display,
                );
              }
            });
            _scrollTutorialToBottom();
          }
        },
      );

      if (response != null) {
        if (!mounted) return;
        if (response.eventType == YuanqiEventType.error) {
          AiReplySpeech.stopPlayback();
          setState(() {
            if (assistantMessageIndex < _tutorialMessages.length) {
              _tutorialMessages[assistantMessageIndex] = ChatMessage(
                type: MessageType.assistant,
                content: response.content,
              );
            }
            _isTutorialLoading = false;
            _tutorialError = response.content;
          });
        } else if (response.content.isNotEmpty) {
          setState(() {
            if (assistantMessageIndex < _tutorialMessages.length) {
              _tutorialMessages[assistantMessageIndex] = ChatMessage(
                type: MessageType.assistant,
                content: response.content,
              );
            }
            _isTutorialLoading = false;
          });
          unawaited(
              AiReplySpeech.finishStreamingReplyMarkdown(response.content));
        } else {
          AiReplySpeech.stopPlayback();
          setState(() {
            if (assistantMessageIndex < _tutorialMessages.length) {
              _tutorialMessages[assistantMessageIndex] = ChatMessage(
                type: MessageType.assistant,
                content: _t(zh: '未收到有效回复', en: 'No valid response received'),
              );
            }
            _isTutorialLoading = false;
          });
        }
        _scrollTutorialToBottom();
        _saveTutorialHistory();
      } else {
        throw Exception('API返回空响应');
      }
    } catch (e) {
      debugPrint('❌ [AI助手] 发送教程消息失败: $e');
      AiReplySpeech.stopPlayback();
      if (mounted) {
        setState(() {
          if (assistantMessageIndex < _tutorialMessages.length) {
            _tutorialMessages[assistantMessageIndex] = ChatMessage(
              type: MessageType.assistant,
              content: _t(
                  zh: '${AppText.ui('处理请求时发生错误：')}${e}',
                  en: 'Sorry, an error occurred while processing your request: $e'),
            );
          }
          _isTutorialLoading = false;
          _tutorialError = e.toString();
        });
        _scrollTutorialToBottom();
        _saveTutorialHistory();
      }
    }
  }

  /// 语音输入（与飞控语音控制共用识别引擎；听写模式下不解析飞控指令）。
  Future<void> _toggleTutorialVoiceDictation() async {
    if (!mounted) return;
    if (kIsWeb) {
      _toast(_l10n?.aiVoiceInputUnavailable ?? AppText.ui('当前平台不支持语音输入'));
      return;
    }
    if (_isTutorialLoading) return;

    final svc = VoiceControlService.instance;
    if (_tutorialDictating) {
      await svc.stopListening();
      svc.endAiDictationInput();
      if (mounted) setState(() => _tutorialDictating = false);
      return;
    }

    await svc.cancelListening();
    svc.endAiDictationInput();

    final prefix = _tutorialInputController.text;
    void applyRecognized(String recognized) {
      if (!mounted) return;
      final spacer =
          prefix.isNotEmpty && recognized.trim().isNotEmpty ? ' ' : '';
      setState(() {
        _tutorialInputController.text = prefix + spacer + recognized;
        _tutorialInputController.selection = TextSelection.collapsed(
          offset: _tutorialInputController.text.length,
        );
      });
    }

    svc.beginAiDictationInput(
      onPartial: applyRecognized,
      onFinal: applyRecognized,
      onSessionEnded: () {
        if (mounted) setState(() => _tutorialDictating = false);
      },
    );

    final ok = await svc.initialize(notifyError: false);
    if (!ok || !mounted) {
      svc.endAiDictationInput();
      _toast(_l10n?.aiVoiceInputInitFailed ?? AppText.ui('语音识别不可用'));
      return;
    }

    final started = await svc.startListening(notifyError: false);
    if (!started || !mounted) {
      svc.endAiDictationInput();
      _toast(_l10n?.aiVoiceInputInitFailed ?? AppText.ui('语音识别不可用'));
      return;
    }

    setState(() => _tutorialDictating = true);
  }

  /// 滚动教程到底部
  void _scrollTutorialToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _tutorialScrollController.hasClients) {
        _tutorialScrollController.animateTo(
          _tutorialScrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.standalone) {
      return _buildStandalonePage(context);
    }

    if (_windowState == AIAssistantWindowState.minimized) {
      return _buildFloatingButton();
    }

    final glass = FrostedGlassTheme.of(context);
    final screenSize = MediaQuery.of(context).size;
    final isMobile = screenSize.shortestSide < 600;

    // 全屏模式：使用整个屏幕
    if (_windowState == AIAssistantWindowState.fullscreen) {
      return Positioned(
        left: 0,
        top: 0,
        child: GestureDetector(
          child: Material(
            type: MaterialType.transparency,
            child: SizedBox(
              width: screenSize.width,
              height: screenSize.height,
              child: FrostedGlassContainer(
                borderRadius: BorderRadius.zero,
                backgroundColor: glass.panelBackground,
                child: Column(
                  children: [
                    _buildHeader(),
                    Expanded(
                      child: _buildContent(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    // 根据屏幕大小动态计算实际大小
    Size actualSize = _size;
    if (isMobile) {
      // 手机端：如果窗口大小未初始化，使用默认大小（宽度95%，高度75%）
      if (_size.width == 400 && _size.height == 600) {
        final minWidth = _minSize.width > screenSize.width
            ? screenSize.width
            : _minSize.width;
        final minHeight = _minSize.height > screenSize.height
            ? screenSize.height
            : _minSize.height;
        final maxWidthCandidate = (screenSize.width - _mobileMargin) > 0
            ? (screenSize.width - _mobileMargin)
            : screenSize.width;
        final maxHeightCandidate =
            (screenSize.height * _mobileMaxHeightFactor) > 0
                ? (screenSize.height * _mobileMaxHeightFactor)
                : screenSize.height;
        actualSize = Size(
          _clampTo(screenSize.width * _mobileWidthFactor, minWidth,
              maxWidthCandidate),
          _clampTo(screenSize.height * _mobileHeightFactor, minHeight,
              maxHeightCandidate),
        );
        _size = actualSize;
      } else {
        // 使用保存的大小，但确保在合理范围内
        final minWidth = _minSize.width > screenSize.width
            ? screenSize.width
            : _minSize.width;
        final minHeight = _minSize.height > screenSize.height
            ? screenSize.height
            : _minSize.height;
        actualSize = Size(
          _clampTo(_size.width, minWidth, screenSize.width),
          _clampTo(_size.height, minHeight, screenSize.height),
        );
      }
    } else {
      // 非手机端也要兜底：避免横屏/小窗口高度不足导致位置 clamp 崩溃
      actualSize = Size(
        actualSize.width > screenSize.width
            ? screenSize.width
            : actualSize.width,
        actualSize.height > screenSize.height
            ? screenSize.height
            : actualSize.height,
      );
    }

    // 确保窗口位置在屏幕范围内
    final clampedX =
        _clampPos(_position.dx, screenSize.width - actualSize.width);
    final clampedY =
        _clampPos(_position.dy, screenSize.height - actualSize.height);

    // 如果位置为0或超出范围，Center view
    final finalX = (clampedX == 0.0 && _position.dx == 0.0)
        ? (screenSize.width - actualSize.width) / 2
        : clampedX;
    final finalY = (clampedY == 0.0 && _position.dy == 0.0)
        ? (screenSize.height - actualSize.height) / 2
        : clampedY;

    // 确保窗口大小和位置有效
    if (actualSize.width <= 0 || actualSize.height <= 0) {
      return const SizedBox.shrink();
    }

    // 确保位置在屏幕范围内
    if (finalX < 0 ||
        finalY < 0 ||
        finalX + actualSize.width > screenSize.width ||
        finalY + actualSize.height > screenSize.height) {
      // 如果位置无效，Center view
      final centerX = (screenSize.width - actualSize.width) / 2;
      final centerY = (screenSize.height - actualSize.height) / 2;
      return Positioned(
        left: centerX,
        top: centerY,
        child: GestureDetector(
          // 手机端：支持双指缩放
          onScaleStart: isMobile ? _onScaleStart : null,
          onScaleUpdate: isMobile ? _onScaleUpdate : null,
          onScaleEnd: isMobile ? _onScaleEnd : null,
          // 注意：不要同时设置 pan + scale，否则 Flutter 会断言崩溃。
          onPanStart: isMobile
              ? null
              : (details) {
                  if (details.localPosition.dy < 40 &&
                      details.localPosition.dx < actualSize.width - 100) {
                    _startDrag(DragStartDetails(
                        globalPosition: details.globalPosition));
                  } else if (!_isDragging) {
                    _checkResizeEdge(details.localPosition);
                    if (_isResizing) {
                      _resizeStartPosition = details.globalPosition;
                      _resizeStartSize = actualSize;
                    }
                  }
                },
          onPanUpdate: isMobile
              ? null
              : (details) {
                  if (_isDragging && !_isScaling) {
                    _onDragUpdate(DragUpdateDetails(
                        globalPosition: details.globalPosition));
                  } else if (_isResizing) {
                    final delta = details.globalPosition - _resizeStartPosition;
                    _updateResize(delta);
                  }
                },
          onPanEnd: isMobile ? null : _onDragEnd,
          child: Material(
            type: MaterialType.transparency,
            child: Stack(
              children: [
                Container(
                  width: actualSize.width,
                  height: actualSize.height,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AgcRadius.md),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.25),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: FrostedGlassContainer(
                    borderRadius: BorderRadius.circular(AgcRadius.md),
                    backgroundColor: glass.panelBackground,
                    showBorder: true,
                    borderColor: glass.panelBorder,
                    child: Column(
                      children: [
                        _buildHeader(),
                        Expanded(
                          child: _buildContent(),
                        ),
                      ],
                    ),
                  ),
                ),
                // 手机端不显示调整边缘指示器（使用双指缩放）
                if (!isMobile) ..._buildResizeEdges(actualSize),
              ],
            ),
          ),
        ),
      );
    }

    return Positioned(
      left: finalX,
      top: finalY,
      child: GestureDetector(
        // 手机端：支持双指缩放
        onScaleStart: isMobile ? _onScaleStart : null,
        onScaleUpdate: isMobile ? _onScaleUpdate : null,
        onScaleEnd: isMobile ? _onScaleEnd : null,
        // 注意：不要同时设置 pan + scale，否则 Flutter 会断言崩溃。
        // 桌面端用 pan；手机端统一用 scale（scale 已包含 pan）。
        onPanStart: isMobile
            ? null
            : (details) {
                // 桌面端：只允许在标题栏拖动
                if (details.localPosition.dy < 40 &&
                    details.localPosition.dx < actualSize.width - 100) {
                  _startDrag(
                      DragStartDetails(globalPosition: details.globalPosition));
                }
                // 检查是否点击在调整边缘
                else if (!_isDragging) {
                  _checkResizeEdge(details.localPosition);
                  if (_isResizing) {
                    _resizeStartPosition = details.globalPosition;
                    _resizeStartSize = actualSize;
                  }
                }
              },
        onPanUpdate: isMobile
            ? null
            : (details) {
                if (_isDragging && !_isScaling) {
                  _onDragUpdate(DragUpdateDetails(
                      globalPosition: details.globalPosition));
                } else if (_isResizing) {
                  final delta = details.globalPosition - _resizeStartPosition;
                  _updateResize(delta);
                }
              },
        onPanEnd: isMobile ? null : _onDragEnd,
        child: Material(
          type: MaterialType.transparency,
          child: Stack(
            children: [
              Container(
                width: actualSize.width,
                height: actualSize.height,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AgcRadius.md),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.25),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: FrostedGlassContainer(
                  borderRadius: BorderRadius.circular(AgcRadius.md),
                  backgroundColor: glass.panelBackground,
                  showBorder: true,
                  borderColor: glass.panelBorder,
                  child: Column(
                    children: [
                      // 标题栏（可拖动）
                      _buildHeader(),
                      // 内容区域
                      Expanded(
                        child: _buildContent(),
                      ),
                    ],
                  ),
                ),
              ),
              // 调整边缘指示器（手机端不显示，使用双指缩放）
              if (!isMobile) ..._buildResizeEdges(actualSize),
            ],
          ),
        ),
      ),
    );
  }

  /// 首页等独立入口：全屏展示，与地站悬浮窗共用同一套对话逻辑与历史。
  Widget _buildStandalonePage(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);
    return Scaffold(
      backgroundColor: glass.panelBackground,
      body: SafeArea(
        child: FrostedGlassContainer(
          borderRadius: BorderRadius.zero,
          backgroundColor: glass.panelBackground,
          child: Column(
            children: [
              _buildHeader(),
              Expanded(child: _buildContent()),
            ],
          ),
        ),
      ),
    );
  }

  /// 构建标题栏
  Widget _buildHeader() {
    final isFullscreen =
        widget.standalone || _windowState == AIAssistantWindowState.fullscreen;
    final glass = FrostedGlassTheme.of(context);
    final aiFeature = context.watch<AIFeatureProvider>();
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: glass.buttonBackground,
        borderRadius: isFullscreen
            ? BorderRadius.zero
            : const BorderRadius.vertical(top: Radius.circular(12)),
      ),
      child: Row(
        children: [
          if (widget.standalone)
            IconButton(
              icon: Icon(Icons.arrow_back, color: glass.iconColor, size: 20),
              onPressed: _handleStandaloneBack,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            )
          else
            const Icon(Icons.school, color: Colors.blue, size: 20),
          const SizedBox(width: 8),
          Text(
            _l10n?.aiTuning ?? _t(zh: 'AI 调参', en: 'AI Tuning'),
            style: TextStyle(
              color: glass.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          const Spacer(),
          if (aiFeature.isAiUnlocked && aiFeature.aiParameterValidationEnabled)
            IconButton(
              icon: Icon(Icons.fact_check, color: glass.iconColor, size: 18),
              onPressed: _onAIParameterValidationPressed,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              tooltip:
                  _l10n?.aiParameterValidation ?? 'AI parameter validation',
            ),
          if (aiFeature.isAiUnlocked && aiFeature.aiParameterValidationEnabled)
            const SizedBox(width: 6),
          if (!widget.standalone) ...[
            IconButton(
              icon: Icon(
                _windowState == AIAssistantWindowState.fullscreen
                    ? Icons.fullscreen_exit
                    : Icons.fullscreen,
                color: glass.iconColor,
                size: 18,
              ),
              onPressed: _toggleFullscreen,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              tooltip: _windowState == AIAssistantWindowState.fullscreen
                  ? _t(zh: '退出全屏', en: 'Exit fullscreen')
                  : _t(zh: '全屏', en: 'Fullscreen'),
            ),
            const SizedBox(width: 4),
            IconButton(
              icon: Icon(Icons.minimize, color: glass.iconColor, size: 18),
              onPressed: _onMinimizePressed,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              tooltip:
                  _t(zh: '恢复默认尺寸并关闭', en: 'Restore default size and close'),
            ),
            const SizedBox(width: 4),
            IconButton(
              icon: Icon(Icons.close, color: glass.iconColor, size: 18),
              onPressed: () {
                AiReplySpeech.stopPlayback();
                if (widget.onClose != null) {
                  widget.onClose!();
                } else {
                  _toggleWindowState();
                }
              },
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
          ],
        ],
      ),
    );
  }

  /// 构建内容区域（仅 AI 调参）
  Widget _buildContent() {
    return _buildTutorialContent();
  }

  /// 构建教程内容（API对话界面）
  Widget _buildTutorialContent() {
    final glass = FrostedGlassTheme.of(context);

    // 错误提示：必须先于「加载中」判断，否则初始化失败（如未登录）会被
    // 永久转圈盖住，用户既看不到原因也点不到重试。
    if (_tutorialError != null && _tutorialMessages.isEmpty) {
      return Container(
        color: Colors.transparent,
        padding: const EdgeInsets.all(16),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                _tutorialNeedsLogin
                    ? Icons.lock_outline
                    : Icons.error_outline,
                color: _tutorialNeedsLogin ? Colors.orange : Colors.red,
                size: 48,
              ),
              const SizedBox(height: 16),
              Text(
                _tutorialError!,
                style: TextStyle(color: glass.textSecondary, fontSize: 14),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _retryTutorialInit,
                icon: Icon(
                  _tutorialNeedsLogin ? Icons.login : Icons.refresh,
                  size: 18,
                ),
                label: Text(_tutorialNeedsLogin
                    ? _t(zh: '去登录', en: 'Log in')
                    : (_l10n?.retry ?? _t(zh: '重试', en: 'Retry'))),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // 如果未初始化，显示初始化提示
    if (!_tutorialInitialized) {
      return Container(
        color: Colors.transparent,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(color: Colors.blue),
              const SizedBox(height: 16),
              Text(
                _l10n?.loading ?? _t(zh: '加载中...', en: 'Loading...'),
                style: TextStyle(color: glass.textSecondary, fontSize: 14),
              ),
            ],
          ),
        ),
      );
    }

    // 对话界面
    return Container(
      color: Colors.transparent,
      child: Column(
        children: [
          // 消息列表
          Expanded(
            child: ListView.builder(
              controller: _tutorialScrollController,
              padding: const EdgeInsets.all(12),
              itemCount: _tutorialMessages.length +
                  (_isTutorialLoading && !_hasPendingTutorialAssistantReply
                      ? 1
                      : 0),
              itemBuilder: (context, index) {
                if (index < _tutorialMessages.length) {
                  return _buildMessageItem(_tutorialMessages[index]);
                } else {
                  return _buildLoadingIndicator();
                }
              },
            ),
          ),
          // 输入区域
          _buildTutorialInputArea(),
        ],
      ),
    );
  }

  /// 构建教程输入区域
  Widget _buildTutorialInputArea() {
    final glass = FrostedGlassTheme.of(context);
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: glass.controlBackground,
        border: Border(
          top: BorderSide(
            color: glass.panelBorder.withOpacity(0.3),
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _tutorialInputController,
              style: TextStyle(color: glass.textPrimary, fontSize: AgcType.bodySmall),
              decoration: InputDecoration(
                hintText: _l10n?.inputYourQuestion ??
                    _t(zh: '请输入你的问题...', en: 'Enter your question...'),
                hintStyle: TextStyle(color: glass.textSecondary),
                filled: true,
                fillColor: glass.buttonBackground,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide(
                    color: glass.panelBorder.withOpacity(0.3),
                    width: 1,
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide(
                    color: glass.panelBorder.withOpacity(0.3),
                    width: 1,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: const BorderSide(
                    color: Colors.blue,
                    width: 2,
                  ),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
              ),
              onSubmitted: (_) =>
                  _sendTutorialMessage(_tutorialInputController.text),
              maxLines: null,
              textInputAction: TextInputAction.send,
            ),
          ),
          if (!kIsWeb) ...[
            IconButton(
              tooltip: _tutorialDictating
                  ? (_l10n?.aiVoiceInputStop ?? AppText.ui('停止聆听'))
                  : (_l10n?.aiVoiceInput ?? AppText.ui('语音输入')),
              icon: Icon(
                _tutorialDictating ? Icons.mic : Icons.mic_none,
                color: _tutorialDictating ? Colors.redAccent : Colors.blue,
                size: 20,
              ),
              onPressed:
                  _isTutorialLoading ? null : _toggleTutorialVoiceDictation,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            ),
          ],
          const SizedBox(width: 6),
          IconButton(
            icon: _isTutorialLoading
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.blue),
                    ),
                  )
                : const Icon(Icons.send, color: Colors.blue, size: 18),
            onPressed: _isTutorialLoading
                ? null
                : () => _sendTutorialMessage(_tutorialInputController.text),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ],
      ),
    );
  }

  /// 构建调整边缘指示器
  List<Widget> _buildResizeEdges(Size size) {
    return [
      // 四个角的指示器
      Positioned(
        top: -2,
        left: -2,
        child: Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: Colors.blue,
            shape: BoxShape.circle,
            border: Border.all(
                color: FrostedGlassTheme.of(context).panelBorder, width: 1),
          ),
        ),
      ),
      Positioned(
        top: -2,
        right: -2,
        child: Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: Colors.blue,
            shape: BoxShape.circle,
            border: Border.all(
                color: FrostedGlassTheme.of(context).panelBorder, width: 1),
          ),
        ),
      ),
      Positioned(
        bottom: -2,
        left: -2,
        child: Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: Colors.blue,
            shape: BoxShape.circle,
            border: Border.all(
                color: FrostedGlassTheme.of(context).panelBorder, width: 1),
          ),
        ),
      ),
      Positioned(
        bottom: -2,
        right: -2,
        child: Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: Colors.blue,
            shape: BoxShape.circle,
            border: Border.all(
                color: FrostedGlassTheme.of(context).panelBorder, width: 1),
          ),
        ),
      ),
    ];
  }

  /// 构建消息项
  Widget _buildMessageItem(ChatMessage message) {
    final isUser = message.type == MessageType.user;
    final glass = FrostedGlassTheme.of(context);
    final isPendingAssistant = !isUser && message.content.trim().isEmpty;
    final data = _sanitizeMarkdown(message.content);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment:
            isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isUser) ...[
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: Colors.blue.withOpacity(0.2),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.smart_toy, color: Colors.blue, size: 14),
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isUser
                    ? Colors.blue.withOpacity(0.2)
                    : glass.controlBackground,
                borderRadius: BorderRadius.circular(AgcRadius.sm),
              ),
              child: isPendingAssistant
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor:
                                AlwaysStoppedAnimation<Color>(Colors.blue),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _t(zh: '正在思考...', en: 'Thinking...'),
                          style: TextStyle(
                            color: glass.textSecondary,
                            fontSize: AgcType.bodySmall,
                          ),
                        ),
                      ],
                    )
                  : SelectionArea(
                      child: MarkdownBody(
                        data: data,
                        styleSheet: MarkdownStyleSheet(
                          p: TextStyle(color: glass.textPrimary, fontSize: AgcType.bodySmall),
                          strong: TextStyle(
                            color: glass.textPrimary,
                            fontSize: AgcType.bodySmall,
                            fontWeight: FontWeight.w700,
                          ),
                          em: TextStyle(
                            color: glass.textPrimary,
                            fontSize: AgcType.bodySmall,
                            fontStyle: FontStyle.italic,
                          ),
                          a: const TextStyle(
                            color: Colors.blue,
                            decoration: TextDecoration.underline,
                          ),
                          code: TextStyle(
                            color: glass.textPrimary,
                            fontSize: 11,
                            fontFamily: 'monospace',
                            backgroundColor: glass.buttonBackground,
                          ),
                          blockquote: TextStyle(color: glass.textSecondary),
                        ),
                        onTapLink: (text, href, title) => _openLink(href),
                        imageBuilder: (uri, title, alt) {
                          // 约束图片在气泡内的最大宽度，点击可放大预览
                          final maxW = MediaQuery.of(context).size.width * 0.6;
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: GestureDetector(
                              onTap: () => _showImageViewer(uri),
                              onLongPress: () => _showImageActions(uri),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: maxW.clamp(180.0, 360.0),
                                  maxHeight: 240,
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                                  child: CachedNetworkImage(
                                    imageUrl: uri.toString(),
                                    fit: BoxFit.contain,
                                    placeholder: (context, url) => Container(
                                      height: 120,
                                      alignment: Alignment.center,
                                      color: glass.buttonBackground,
                                      child: const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2),
                                      ),
                                    ),
                                    errorWidget: (context, url, error) =>
                                        Container(
                                      height: 120,
                                      alignment: Alignment.center,
                                      color: glass.buttonBackground,
                                      child: Icon(Icons.broken_image,
                                          color: glass.textSecondary),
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
            const SizedBox(width: 6),
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: Colors.green.withOpacity(0.2),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.person, color: Colors.green, size: 14),
            ),
          ],
        ],
      ),
    );
  }

  /// 构建加载指示器
  Widget _buildLoadingIndicator() {
    final glass = FrostedGlassTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: Colors.blue.withOpacity(0.2),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.smart_toy, color: Colors.blue, size: 14),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: glass.controlBackground,
              borderRadius: BorderRadius.circular(AgcRadius.sm),
            ),
            child: const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(Colors.blue),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 构建悬浮按钮
  Widget _buildFloatingButton() {
    return Positioned(
      left: _position.dx,
      top: _position.dy,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(_floatingButtonSize / 2),
          onTap: _toggleWindowState,
          child: Container(
            width: _floatingButtonSize,
            height: _floatingButtonSize,
            decoration: BoxDecoration(
              color: Colors.blue.withOpacity(0.9),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.3),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const Icon(
              Icons.school,
              color: Colors.white,
              size: 24,
            ),
          ),
        ),
      ),
    );
  }
}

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
