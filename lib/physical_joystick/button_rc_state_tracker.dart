import 'models/axis_button_mapping.dart';

/// 按钮 RC 通道：开关切换 / 三档循环 的状态机。
class ButtonRcStateTracker {
  final Map<int, bool> _prevPressed = {};
  final Map<int, int> _toggleOn = {};
  final Map<int, int> _threeWayStep = {};

  void reset() {
    _prevPressed.clear();
    _toggleOn.clear();
    _threeWayStep.clear();
  }

  int resolvePwm({
    required int mappingIndex,
    required ButtonSourceMapping mapping,
    required bool pressed,
  }) {
    final key = mappingIndex;
    final was = _prevPressed[key] ?? false;
    _prevPressed[key] = pressed;

    switch (mapping.outputStyle) {
      case ButtonRcOutputStyle.momentary:
        return pressed ? mapping.pwmPressed : mapping.pwmReleased;
      case ButtonRcOutputStyle.toggle:
        if (pressed && !was) {
          _toggleOn[key] = (_toggleOn[key] ?? 0) == 0 ? 1 : 0;
        }
        return (_toggleOn[key] ?? 0) == 1
            ? mapping.pwmPressed
            : mapping.pwmReleased;
      case ButtonRcOutputStyle.threeWayCycle:
        if (pressed && !was) {
          _threeWayStep[key] = ((_threeWayStep[key] ?? 0) + 1) % 3;
        }
        return switch (_threeWayStep[key] ?? 0) {
          0 => mapping.pwmReleased,
          1 => mapping.pwmMid,
          _ => mapping.pwmPressed,
        };
    }
  }
}
