import 'package:flutter/material.dart';

import '../../theme/agc_tokens.dart';

/// 横屏遥测 HUD 视觉（对齐 agc-telemetry-landscape-mockup）。
///
/// 颜色按当前主题 brightness 解析（深色 Space / 浅色 Daylight）；由 HUD 在
/// build 时调用 [applyBrightness] 设置，调用点仍用 `TelemetryHudTheme.xxx`。
abstract final class TelemetryHudTheme {
  static bool _light = false;

  /// 在 HUD 构建早期调用，使后续 getter / CustomPainter 取到正确主题色。
  static void applyBrightness(Brightness brightness) {
    _light = brightness == Brightness.light;
  }

  static bool get isLight => _light;

  static Color get cyan =>
      _light ? AgcDaylightColors.cyan : AgcSpaceColors.cyan;
  static Color get topBarBg =>
      _light ? const Color(0xF2FFFFFF) : const Color(0xF205070B);
  static Color get panelBg =>
      _light ? const Color(0xF2FFFFFF) : const Color(0xE60D141D);
  static Color get chipBg =>
      _light ? const Color(0xF2EEF1F5) : const Color(0xE6111A24);
  static Color get chipBorder =>
      _light ? AgcDaylightColors.lineStrong : AgcSpaceColors.lineStrong;
  static Color get labelMuted =>
      _light ? AgcDaylightColors.textSecondary : AgcSpaceColors.textSecondary;
  static Color get textPrimary =>
      _light ? AgcDaylightColors.textPrimary : AgcSpaceColors.textPrimary;
  static Color get signalGood =>
      _light ? AgcDaylightColors.missionGreen : AgcSpaceColors.missionGreen;
  static Color get recordDot =>
      _light ? AgcDaylightColors.dangerRed : AgcSpaceColors.dangerRed;
  // 罗盘表盘恒为深色仪表，刻度始终用浅色。
  static const Color compassTick = Color(0xB3FFFFFF);

  /// 遥测顶栏总高度（DJI RC 等横屏设备上尽量紧凑，减少遮挡视频）。
  static const double topBarHeight = 30;
  static const double sidePanelWidthCompact = 340;
  static const double sidePanelWidthDesktop = 340;
  /// 4G 追踪（状态 / 极速榜等）嵌入时略加宽。
  static const double sidePanelWidthDtu = 340;
  static const double sidePanelMargin = 10;
  static const double panelRadius = 14;
  static const double toolLeft = 16;
  /// 左右两列悬浮按钮与 30px 顶栏保持同一视觉尺度：间距 8、圆角 8、图标 18。
  static const double toolGap = 8;
  static const double backButtonSize = 38;
  static const double toolButtonSize = 36;
  /// 左侧工具列（返回 / 定位等）占用宽度，供 STATUSTEXT 气泡等 overlay 避让。
  static const double leftRailClearance = toolLeft + backButtonSize + 12;
  static const double attitudeSize = 176;
  static const double attitudeBottom = 18;
  /// 姿态球右侧 ALT/V.S 竖尺宽度（含内边距，与 [_SideTape] 一致）。
  static const double attitudeSideTapeWidth = 78;
  static const double attitudeSideTapeGap = 6;

  /// 姿态球 + 侧向 ALT/V.S 尺的包围盒（用于拖动边界计算）。
  static double attitudeBlockWidth([double size = attitudeSize]) =>
      size + attitudeSideTapeGap + attitudeSideTapeWidth;
  static double attitudeBlockHeight([double size = attitudeSize]) =>
      size + size * 0.14;

  static double sidePanelWidth({required bool compact}) => sidePanelWidthDtu;

  static BoxDecoration panelDecoration({BorderRadius? radius}) {
    return BoxDecoration(
      color: panelBg,
      borderRadius: radius,
      border: Border.all(color: cyan.withValues(alpha: 0.28)),
      boxShadow: [
        BoxShadow(
          color: cyan.withValues(alpha: 0.08),
          blurRadius: 22,
          offset: const Offset(0, 12),
        ),
      ],
    );
  }
}
