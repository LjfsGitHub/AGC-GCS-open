import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/utils/osd_canvas_layout.dart';

void main() {
  group('osdPaneModeFor', () {
    test('宽屏横屏走右侧栏，中宽横屏走底部并排，竖屏 / 窄屏走 Tab', () {
      expect(
        osdPaneModeFor(width: 1400, height: 800, portrait: false),
        OsdPaneMode.rail,
      );
      expect(
        osdPaneModeFor(width: 800, height: 600, portrait: false),
        OsdPaneMode.stacked,
      );
      expect(
        osdPaneModeFor(width: 1200, height: 800, portrait: true),
        OsdPaneMode.compact,
      );
      expect(
        osdPaneModeFor(width: 420, height: 800, portrait: false),
        OsdPaneMode.compact,
      );
      expect(
        osdPaneModeFor(width: 1400, height: 300, portrait: false),
        OsdPaneMode.compact,
      );
    });
  });

  OsdCanvasLayout resolve(
    double width,
    double height, {
    required OsdPaneMode mode,
    bool collapsed = false,
  }) {
    return resolveOsdCanvasLayout(
      width: width,
      height: height,
      mode: mode,
      toolsCollapsed: collapsed,
    );
  }

  void expect16x9(OsdCanvasLayout layout) {
    expect(layout.canvasWidth / layout.canvasHeight,
        closeTo(kOsdPreviewAspectRatio, 0.0001));
    expect(layout.canvasWidth, greaterThan(0));
    expect(layout.canvasHeight, greaterThan(0));
    expect(layout.canvasWidth,
        lessThanOrEqualTo(layout.canvasBoxWidth - kOsdCanvasChromeWidth + 0.01));
    expect(layout.canvasHeight,
        lessThanOrEqualTo(layout.canvasBoxHeight - kOsdCanvasChromeHeight + 0.01));
  }

  group('resolveOsdCanvasLayout', () {
    test('桌面宽屏：侧栏只占最小必需宽度，明显小于旧的 34% 切分', () {
      final layout = resolve(1400, 800, mode: OsdPaneMode.rail);
      expect(layout.toolsExtent, 280);
      expect(layout.toolsExtent, lessThan(1400 * 0.34));
      expect(layout.canvasBoxWidth, closeTo(1400 - 8 - 280, 0.01));
      expect16x9(layout);
      // 旧方案：侧栏 360，画布约 1022x575；新方案画布更大
      expect(layout.canvasWidth, greaterThan(1090));
    });

    test('超宽屏：富余空间给侧栏，画布达到高度受限下的理论最大', () {
      final layout = resolve(2200, 800, mode: OsdPaneMode.rail);
      expect(layout.toolsExtent, 360);
      expect16x9(layout);
      expect(layout.canvasHeight,
          closeTo(800 - kOsdCanvasChromeHeight, 0.01));
    });

    test('中屏横屏：设置栏不吃掉画布高度', () {
      final layout = resolve(800, 600, mode: OsdPaneMode.stacked);
      expect(layout.toolsExtent, 176);
      expect(layout.toolsExtent, lessThan(600 * 0.40));
      expect(layout.canvasBoxHeight, closeTo(600 - 8 - 176, 0.01));
      expect16x9(layout);
      expect(layout.canvasArea, greaterThan(240000));
    });

    test('手机竖屏：宽度受限时画布铺满宽度，富余垂直空间给工具区', () {
      final layout = resolve(390, 720, mode: OsdPaneMode.compact);
      expect(layout.toolsExtent, lessThanOrEqualTo(300));
      expect(layout.canvasWidth, closeTo(390 - kOsdCanvasChromeWidth, 0.01));
      expect16x9(layout);
      // 富余高度不会让画布变小
      final shorter = resolve(390, 520, mode: OsdPaneMode.compact);
      expect(layout.canvasArea, closeTo(shorter.canvasArea, 0.01));
    });

    test('专注模式：画布占满内容区，面积不小于展开时', () {
      const cases = <(double, double, OsdPaneMode)>[
        (1400, 800, OsdPaneMode.rail),
        (2200, 800, OsdPaneMode.rail),
        (800, 600, OsdPaneMode.stacked),
        (390, 720, OsdPaneMode.compact),
      ];
      for (final c in cases) {
        final expanded = resolve(c.$1, c.$2, mode: c.$3);
        final collapsed = resolve(c.$1, c.$2, mode: c.$3, collapsed: true);
        expect(collapsed.toolsExtent, 0);
        expect(collapsed.canvasBoxWidth, closeTo(c.$1, 0.01));
        expect(collapsed.canvasBoxHeight, closeTo(c.$2, 0.01));
        expect(collapsed.canvasArea, greaterThanOrEqualTo(expanded.canvasArea));
        expect16x9(collapsed);
      }
    });

    test('极小窗口：不产生负尺寸，设置栏自动退让', () {
      final layout = resolve(320, 180, mode: OsdPaneMode.compact);
      expect(layout.toolsExtent, greaterThanOrEqualTo(0));
      expect(layout.canvasBoxHeight, greaterThan(0));
      expect16x9(layout);
    });

    test('所有常见尺寸下 16:9 不变形且尺寸有界', () {
      for (final size in <(double, double)>[
        (1920, 1080),
        (1366, 768),
        (1024, 600),
        (800, 1280),
        (430, 932),
        (360, 640),
        (600, 360),
      ]) {
        final mode = osdPaneModeFor(
          width: size.$1,
          height: size.$2,
          portrait: size.$2 > size.$1,
        );
        final layout = resolve(size.$1, size.$2, mode: mode);
        expect16x9(layout);
        expect(layout.toolsExtent, greaterThanOrEqualTo(0));
        expect(layout.canvasBoxWidth, greaterThan(0));
        expect(layout.canvasBoxHeight, greaterThan(0));
      }
    });
  });
}
