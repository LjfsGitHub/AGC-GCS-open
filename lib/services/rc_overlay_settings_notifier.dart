import 'package:flutter/foundation.dart';

/// 虚拟摇杆 / ELRS 主界面 overlay 配置变更通知（开关、rc_input_mode 等）。
class RcOverlaySettingsNotifier extends ChangeNotifier {
  RcOverlaySettingsNotifier._();

  static final RcOverlaySettingsNotifier instance =
      RcOverlaySettingsNotifier._();

  void notifyChanged() => notifyListeners();
}
