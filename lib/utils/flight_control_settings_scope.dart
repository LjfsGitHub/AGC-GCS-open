import 'package:flutter/foundation.dart';

/// 飞控设置界面全局可见性/交互状态。
/// [TelemetryProvider] 在 [isVisible] 为 true 时降低非关键 UI 刷新频率。
class FlightControlSettingsScope {
  FlightControlSettingsScope._();

  static final ValueNotifier<bool> isVisible = ValueNotifier<bool>(false);

  /// 用户正在滑动飞控设置内容区时为 true（可选加节流）。
  static final ValueNotifier<bool> isScrolling = ValueNotifier<bool>(false);

  /// 校准流程进行中（进度/RC 通道等需保持较高刷新率）。
  static final ValueNotifier<bool> calibrationActive = ValueNotifier<bool>(false);
}
