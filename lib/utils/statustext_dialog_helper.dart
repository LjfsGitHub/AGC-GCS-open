import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'custom_alert.dart';
import 'statustext_localizer.dart';

/// 用于在无 BuildContext 处（如 TelemetryProvider）展示 MAVLink 253 STATUSTEXT 弹窗。
/// 由 main 在 MaterialApp 构建前设置 [navigatorKey]，弹窗使用根 context 显示。
class StatustextDialogHelper {
  static GlobalKey<NavigatorState>? _navigatorKey;

  static String? _lastText;
  static DateTime? _lastTime;
  static const Duration _throttleDuration = Duration(seconds: 3);

  static String? _lastVoiceSnackText;
  static DateTime? _lastVoiceSnackTime;

  /// 设置根 Navigator 的 GlobalKey，由 main.dart 在创建 MaterialApp 时调用。
  static void setNavigatorKey(GlobalKey<NavigatorState> key) {
    _navigatorKey = key;
  }

  /// 根 [MaterialApp] 下可用于 [Localizations] 的 context（避免业务页 import main.dart 产生环依赖）。
  static BuildContext? get maybeRootContext => _navigatorKey?.currentContext;

  /// 显示飞控 STATUSTEXT 弹窗。按 severity 选择样式；同一条/相似内容 3 秒内不重复弹窗。
  /// 使用 addPostFrameCallback 延后到下一帧再显示，避免在 build 阶段插入 Overlay 导致黑屏或异常。
  /// 语音识别等短时提示（根 [Navigator] 的 [ScaffoldMessenger]，避免错误 Overlay context）。
  static void showVoiceControlSnackBar(
    String message, {
    Duration duration = const Duration(seconds: 3),
    bool isError = false,
  }) {
    if (message.trim().isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = _navigatorKey?.currentContext;
      if (context == null || !context.mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      if (messenger == null) return;
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(message),
          duration: duration,
          behavior: SnackBarBehavior.floating,
          backgroundColor: isError ? Colors.red.shade800 : null,
        ),
      );
    });
  }

  /// 同一条语音提示在 [throttle] 内只显示一次，避免 STT 连续报错刷屏。
  static void showVoiceControlSnackBarThrottled(
    String message, {
    Duration throttle = const Duration(seconds: 4),
    bool isError = false,
  }) {
    if (message.trim().isEmpty) return;
    final now = DateTime.now();
    if (_lastVoiceSnackText == message &&
        _lastVoiceSnackTime != null &&
        now.difference(_lastVoiceSnackTime!) < throttle) {
      return;
    }
    _lastVoiceSnackText = message;
    _lastVoiceSnackTime = now;
    showVoiceControlSnackBar(message, isError: isError);
  }

  static void showStatustextDialog(int severity, String text) {
    if (text.trim().isEmpty) return;
    final now = DateTime.now();
    if (_lastText == text &&
        _lastTime != null &&
        now.difference(_lastTime!) < _throttleDuration) {
      return;
    }
    _lastText = text;
    _lastTime = now;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = _navigatorKey?.currentContext;
      if (context == null || !context.mounted) return;
      AppLocalizations? loc;
      final locale = Localizations.maybeLocaleOf(context);
      if (locale != null) {
        try {
          loc = lookupAppLocalizations(locale);
        } catch (_) {
          loc = null;
        }
      }
      final displayText =
          loc != null ? StatusTextLocalizer.localize(text, loc: loc) : text;
      final color = _colorForSeverity(severity);
      CustomAlert.show(context, displayText,
          color: color,
          duration: const Duration(seconds: 5),
          dismissible: true);
    });
  }

  static Color _colorForSeverity(int severity) {
    // MAV_SEVERITY: 0=EMERGENCY, 1=ALERT, 2=CRITICAL, 3=ERROR, 4=WARNING, 5=NOTICE, 6=INFO, 7=DEBUG
    if (severity <= 3) return Colors.red;
    if (severity == 4) return Colors.orange;
    return Colors.blue;
  }
}
