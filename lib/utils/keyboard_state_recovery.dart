import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Flutter 桌面端（Windows/macOS/Linux）偶发键状态不同步断言。
bool isKnownDesktopKeyboardAssertion(Object error) {
  if (error is! AssertionError) return false;
  final message = error.message?.toString() ?? error.toString();
  return message.contains('physical key is already pressed') ||
      message.contains('physical key is not pressed') ||
      message.contains('keysPressed.isNotEmpty') ||
      message.contains('no keys are in keysPressed') ||
      message.contains('Attempted to send a key down event');
}

/// 当前焦点是否在可编辑文本（TextField 等）内。
bool primaryFocusIsTextInput() {
  final ctx = FocusManager.instance.primaryFocus?.context;
  if (ctx == null) return false;
  return ctx.findAncestorStateOfType<EditableTextState>() != null;
}

/// debug 下清理 HardwareKeyboard 内部状态，避免断言后所有输入框无法键入。
void recoverHardwareKeyboardStateIfPossible() {
  assert(() {
    try {
      // @visibleForTesting：仅 debug 容错
      (HardwareKeyboard.instance as dynamic).clearState();
    } catch (_) {}
    return true;
  }());
}
