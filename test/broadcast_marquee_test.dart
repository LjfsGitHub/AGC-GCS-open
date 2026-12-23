import 'package:agc_flutter/widgets/broadcast_marquee_bar.dart';
import 'package:flutter_test/flutter_test.dart';

/// 公告跑马灯的「该不该滚」判定。
///
/// 背景：2026-11-20 实测首页空转 15% CPU（release），根因是公告栏
/// `_measureAndAnimate()` 无条件 `AnimationController.repeat()` ——
/// 文字放得下也在 60fps 空转，外面那条带模糊阴影的横幅跟着重画。
void main() {
  group('marqueeNeedsScroll', () {
    test('文字比可视宽窄 → 不滚', () {
      expect(
        marqueeNeedsScroll(
            textWidth: 300, viewportWidth: 800, motionDisabled: false),
        isFalse,
      );
    });

    test('文字超出可视宽 → 滚', () {
      expect(
        marqueeNeedsScroll(
            textWidth: 1400, viewportWidth: 800, motionDisabled: false),
        isTrue,
      );
    });

    test('几乎等宽（差 1px 内）→ 不滚，避免抖动', () {
      expect(
        marqueeNeedsScroll(
            textWidth: 800, viewportWidth: 800, motionDisabled: false),
        isFalse,
      );
      expect(
        marqueeNeedsScroll(
            textWidth: 799.4, viewportWidth: 800, motionDisabled: false),
        isFalse,
      );
      expect(
        marqueeNeedsScroll(
            textWidth: 802, viewportWidth: 800, motionDisabled: false),
        isTrue,
      );
    });

    test('系统开启「减少动态效果」→ 一律不滚', () {
      expect(
        marqueeNeedsScroll(
            textWidth: 4000, viewportWidth: 800, motionDisabled: true),
        isFalse,
      );
    });

    test('还没量到尺寸（0 宽）→ 不滚，等下一帧', () {
      expect(
        marqueeNeedsScroll(
            textWidth: 0, viewportWidth: 800, motionDisabled: false),
        isFalse,
      );
      expect(
        marqueeNeedsScroll(
            textWidth: 900, viewportWidth: 0, motionDisabled: false),
        isFalse,
      );
    });
  });
}
