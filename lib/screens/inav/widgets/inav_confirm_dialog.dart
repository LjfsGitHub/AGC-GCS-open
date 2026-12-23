import 'package:flutter/material.dart';

/// 统一的 INAV 确认框。
///
/// 官方 configurator 大量使用 `dialog.confirm()`（`js/dialog.js`）：
/// 破坏性操作（重置 PID、选择新默认值、切混控档、保存围栏…）先弹一句
/// 警告再执行。我方此前直接执行，误触即丢配置。
///
/// 三端：`AlertDialog` 自带 `min/maxWidth` 约束（280..560），390 宽手机上
/// 标题/正文都会自动换行；这里再给正文套 `SingleChildScrollView`，
/// 避免超长文案在 320 窄窗下溢出。
Future<bool> inavConfirm(
  BuildContext context, {
  required String title,
  required String message,
  String? confirmLabel,
  String? cancelLabel,
  /// 危险操作用红色确认按钮（官方对「重置/覆盖」类用警告色）。
  bool danger = false,
}) async {
  final zh = Localizations.localeOf(context).languageCode.startsWith('zh');
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Text(message, style: const TextStyle(height: 1.45)),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(cancelLabel ?? (zh ? '取消' : 'Cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          style: danger
              ? FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFD32F2F),
                  foregroundColor: Colors.white,
                )
              : null,
          child: Text(confirmLabel ?? (zh ? '继续' : 'Continue')),
        ),
      ],
    ),
  );
  return result ?? false;
}
