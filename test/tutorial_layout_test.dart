import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/config/tutorial_layout.dart';

void main() {
  group('TutorialLayout 多形态断点', () {
    test('手机竖屏 360：快速开始单列、机型筛选走横向 chips、隐藏次要文字', () {
      expect(TutorialLayout.useTwoColumns(360), isFalse);
      expect(TutorialLayout.useSideRail(360, 640), isFalse);
      expect(TutorialLayout.showTrailingLabel(360), isFalse);
      expect(TutorialLayout.showHeaderSummary(360), isFalse);
    });

    test('手机横屏 812x375：宽度够但高度不够，不能弹左侧栏', () {
      expect(TutorialLayout.useTwoColumns(812), isTrue);
      expect(TutorialLayout.useSideRail(812, 375), isFalse);
    });

    test('平板竖屏 768x1024 / 横屏 1024x768：左侧机型筛选', () {
      expect(TutorialLayout.useSideRail(768, 950), isTrue);
      expect(TutorialLayout.useSideRail(1024, 700), isTrue);
      expect(TutorialLayout.railWidth(768), 168.0);
      expect(TutorialLayout.railWidth(1024), 190.0);
      expect(TutorialLayout.useTwoColumns(768), isTrue);
    });

    test('桌面 1280x800：双列卡 + 侧栏，窗口缩窄能自动降级', () {
      expect(TutorialLayout.useSideRail(1280, 700), isTrue);
      expect(TutorialLayout.useTwoColumns(1280), isTrue);
      expect(TutorialLayout.useTwoColumns(520), isFalse);
      expect(TutorialLayout.useSideRail(520, 700), isFalse);
    });

    test('边界值不抖动', () {
      expect(TutorialLayout.useTwoColumns(559), isFalse);
      expect(TutorialLayout.useTwoColumns(560), isTrue);
      expect(TutorialLayout.useSideRail(720, 479), isFalse);
      expect(TutorialLayout.useSideRail(720, 480), isTrue);
      expect(TutorialLayout.showTrailingLabel(379), isFalse);
      expect(TutorialLayout.showTrailingLabel(380), isTrue);
    });
  });
}
