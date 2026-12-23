import 'package:flutter/foundation.dart';

/// 任务规划模式全局开关（与 [MissionPlanningEmbedded] 业务状态分离，仅用于模式感知）。
class MissionPlanningController extends ChangeNotifier {
  bool _active = false;

  bool get isActive => _active;

  void enterMode() {
    if (_active) return;
    _active = true;
    notifyListeners();
  }

  void exitMode() {
    if (!_active) return;
    _active = false;
    notifyListeners();
  }
}
