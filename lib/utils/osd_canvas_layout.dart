import 'dart:math' as math;

/// OSD 预览画布固定 16:9（与图传 / 眼镜画幅一致）。
const double kOsdPreviewAspectRatio = 16 / 9;

/// 画布容器的固定装饰占用：左右边框 + padding ≈ 10，标题栏 + padding ≈ 44。
/// 布局计算要用「容器内部」尺寸，否则算出来的最大内接画布会偏大。
const double kOsdCanvasChromeWidth = 10.0;
const double kOsdCanvasChromeHeight = 44.0;

/// 画布区与设置栏之间的间距。
const double kOsdPaneGap = 8.0;

/// 三档布局：桌面右侧栏 / 中屏底部左右分栏 / 手机底部 Tab。
/// 断点基于「内容区」约束与横竖屏，避免左侧导航栏把宽屏误判成窄屏。
enum OsdPaneMode { rail, stacked, compact }

OsdPaneMode osdPaneModeFor({
  required double width,
  required double height,
  required bool portrait,
}) {
  if (portrait || width < 600 || height < 360) return OsdPaneMode.compact;
  if (width >= 900) return OsdPaneMode.rail;
  return OsdPaneMode.stacked;
}

/// 设置栏在主轴上的最小 / 最大占位，以及画布区的最小可见尺寸。
/// rail 的主轴是宽度，stacked / compact 的主轴是高度。
double _minToolsExtent(OsdPaneMode mode) {
  switch (mode) {
    case OsdPaneMode.rail:
      return 280.0;
    case OsdPaneMode.stacked:
      return 176.0;
    case OsdPaneMode.compact:
      return 168.0;
  }
}

double _maxToolsExtent(OsdPaneMode mode) {
  switch (mode) {
    case OsdPaneMode.rail:
      return 360.0;
    case OsdPaneMode.stacked:
      return 300.0;
    case OsdPaneMode.compact:
      return 300.0;
  }
}

double _minCanvasExtent(OsdPaneMode mode) {
  switch (mode) {
    case OsdPaneMode.rail:
      return 260.0;
    case OsdPaneMode.stacked:
      return 200.0;
    case OsdPaneMode.compact:
      return 160.0;
  }
}

double _clampDouble(double value, double low, double high) =>
    value < low ? low : (value > high ? high : value);

/// 一次布局计算的结果。
///
/// [canvasBoxWidth] / [canvasBoxHeight] 是画布「容器」（含标题栏与边框）的尺寸，
/// [canvasWidth] / [canvasHeight] 是容器内部 16:9 不变形的最大内接画布尺寸。
class OsdCanvasLayout {
  final OsdPaneMode mode;
  final bool toolsCollapsed;
  final double canvasBoxWidth;
  final double canvasBoxHeight;
  final double toolsExtent;
  final double canvasWidth;
  final double canvasHeight;

  const OsdCanvasLayout({
    required this.mode,
    required this.toolsCollapsed,
    required this.canvasBoxWidth,
    required this.canvasBoxHeight,
    required this.toolsExtent,
    required this.canvasWidth,
    required this.canvasHeight,
  });

  double get canvasArea => canvasWidth * canvasHeight;
}

/// 画布优先的布局计算。
///
/// 旧实现按屏幕比例（宽度 34% / 高度 40%~42%）硬切设置栏，画布被动拿到剩余
/// 空间，宽屏与矮窗下会明显变小。这里反过来：
/// 1. 先算出「让 16:9 画布正好铺满另一轴」所需的画布容器主轴尺寸 ideal；
/// 2. 主轴上超出 ideal 的富余空间分给设置栏（这部分空间对画布面积没有贡献）；
/// 3. 富余不足时设置栏退到最小可用占位，画布拿走其余全部空间；
/// 4. 专注模式（[toolsCollapsed]）直接把设置栏收起，画布占满内容区。
///
/// 因此在任何宽高比下，画布都取到当前可得的最大 16:9 面积，且不会变形。
OsdCanvasLayout resolveOsdCanvasLayout({
  required double width,
  required double height,
  required OsdPaneMode mode,
  bool toolsCollapsed = false,
  double gap = kOsdPaneGap,
  double aspect = kOsdPreviewAspectRatio,
  double chromeWidth = kOsdCanvasChromeWidth,
  double chromeHeight = kOsdCanvasChromeHeight,
}) {
  final sideRail = mode == OsdPaneMode.rail;
  final mainAxis = sideRail ? width : height;
  final crossAxis = sideRail ? height : width;

  var toolsExtent = 0.0;
  if (!toolsCollapsed) {
    final idealCanvasBox = sideRail
        ? math.max(0.0, crossAxis - chromeHeight) * aspect + chromeWidth
        : math.max(0.0, crossAxis - chromeWidth) / aspect + chromeHeight;
    final surplus = mainAxis - gap - idealCanvasBox;
    toolsExtent = _clampDouble(
        surplus, _minToolsExtent(mode), _maxToolsExtent(mode));

    // 极小窗口：优先保住画布的最小可见尺寸，设置栏可以退到 0（自动隐藏）。
    final maxToolsForMinCanvas = mainAxis - gap - _minCanvasExtent(mode);
    if (maxToolsForMinCanvas < _minToolsExtent(mode)) {
      toolsExtent =
          math.max(0.0, math.min(toolsExtent, maxToolsForMinCanvas));
    }
  }

  final effectiveGap = toolsExtent > 0 ? gap : 0.0;
  final canvasMain =
      math.max(0.0, mainAxis - effectiveGap - toolsExtent);
  final boxWidth = sideRail ? canvasMain : width;
  final boxHeight = sideRail ? height : canvasMain;

  final innerWidth = math.max(0.0, boxWidth - chromeWidth);
  final innerHeight = math.max(0.0, boxHeight - chromeHeight);
  var canvasWidth = innerWidth;
  var canvasHeight = innerWidth / aspect;
  if (canvasHeight > innerHeight) {
    canvasHeight = innerHeight;
    canvasWidth = innerHeight * aspect;
  }

  return OsdCanvasLayout(
    mode: mode,
    toolsCollapsed: toolsCollapsed,
    canvasBoxWidth: boxWidth,
    canvasBoxHeight: boxHeight,
    toolsExtent: toolsExtent,
    canvasWidth: canvasWidth,
    canvasHeight: canvasHeight,
  );
}
