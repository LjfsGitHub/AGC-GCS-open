import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_led_strip.dart';
import 'package:agc_flutter/providers/inav/led_strip_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/led_page.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_led_grid.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_led_mode_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// LED 灯带布线画布对齐测试（第 32 轮）。
///
/// 官方事实来源：
/// - 网格 16×16 = 256 格：`tabs/led_strip.js:229`
/// - 布线模式点格子取「最小空缺序号」：`:489-515`
/// - 朝向推荐 `suggestDirection()`：`:145-162`
/// - 叠加位适用性四个判定：`:938-1000`
/// - 颜色块赋色 + 无基础功能自动补 `c`：`:355-408`
/// - 撤销栈 Ctrl+Z：`:12`、`:74-84`、`:466-471`
void main() {
  group('朝向推荐（官方 suggestDirection 逐字移植）', () {
    test('四角 / 四边 / 中间', () {
      expect(InavLedStripConstants.suggestDirections(0, 0), 'nw');
      expect(InavLedStripConstants.suggestDirections(15, 0), 'ne');
      expect(InavLedStripConstants.suggestDirections(0, 15), 'sw');
      expect(InavLedStripConstants.suggestDirections(15, 15), 'se');
      expect(InavLedStripConstants.suggestDirections(8, 0), 'n');
      expect(InavLedStripConstants.suggestDirections(8, 15), 's');
      expect(InavLedStripConstants.suggestDirections(0, 8), 'w');
      expect(InavLedStripConstants.suggestDirections(15, 8), 'e');
      // 中间区域官方不给方向（返回空串）。
      expect(InavLedStripConstants.suggestDirections(8, 8), '');
      expect(InavLedStripConstants.suggestDirections(3, 3), 'nw');
      expect(InavLedStripConstants.suggestDirections(12, 12), 'se');
      expect(InavLedStripConstants.suggestDirections(4, 4), '');
    });

    test('方向字母串 → 位掩码（位序 n e s w u d）', () {
      expect(InavLedStripConstants.directionMaskOf('n'), 1);
      expect(InavLedStripConstants.directionMaskOf('e'), 2);
      expect(InavLedStripConstants.directionMaskOf('sw'), 4 | 8);
      expect(InavLedStripConstants.directionMaskOf('nw'), 1 | 8);
      expect(InavLedStripConstants.directionMaskOf(''), 0);
      expect(InavLedStripConstants.directionMaskOf('xyz'), 0);
    });
  });

  group('布线：导线序号分配', () {
    InavLedStripProvider seeded(int n) {
      final p = InavLedStripProvider(mspProvider: MspProvider());
      addTearDown(p.dispose);
      p.debugSeed(
          leds: List<InavLedStripLed>.generate(
              n, (i) => InavLedStripLed.empty(i)));
      return p;
    }

    test('每次分配最小空缺序号，并按格子位置自动推荐朝向', () {
      final p = seeded(8);
      expect(p.placedCount, 0);
      expect(p.nextFreeWireNumber(), 0);

      expect(p.assignWireAt(2, 3), 0);
      final first = p.ledAt(2, 3)!;
      expect(first.index, 0);
      expect(first.x, 2);
      expect(first.y, 3);
      // (2,3) 在左上角区 → nw
      expect(first.directionLetters(), ['n', 'w']);
      expect(p.placedCount, 1);

      expect(p.assignWireAt(6, 4), 1);
      expect(p.ledAt(6, 4)!.directionLetters(), isEmpty);
      expect(p.nextFreeWireNumber(), 2);
    });

    test('同一格不能重复布线；槽位用尽后返回 null', () {
      final p = seeded(2);
      expect(p.assignWireAt(1, 1), 0);
      expect(p.assignWireAt(1, 1), isNull);
      expect(p.assignWireAt(2, 2), 1);
      expect(p.assignWireAt(3, 3), isNull);
      expect(p.placedCount, 2);
    });

    test('清掉中间一颗后，下一颗会复用这个序号（官方取最小缺口）', () {
      final p = seeded(4);
      p.assignWireAt(0, 0); // 序号 0
      p.assignWireAt(1, 0); // 序号 1
      p.assignWireAt(2, 0); // 序号 2
      p.clearWireAt(1, 0);
      expect(p.placedCount, 2);
      expect(p.nextFreeWireNumber(), 1);
      expect(p.assignWireAt(5, 5), 1);
      expect(p.ledAt(5, 5)!.index, 1);
    });

    test('框选按传入顺序（阅读顺序）依次布线', () {
      final p = seeded(6);
      // y=2 行、x=0..2，键 = y*16+x
      final cells = [2 * 16 + 0, 2 * 16 + 1, 2 * 16 + 2];
      final assigned = p.assignWiresToCells(cells);
      expect(assigned, [0, 1, 2]);
      expect(p.ledAt(0, 2)!.index, 0);
      expect(p.ledAt(1, 2)!.index, 1);
      expect(p.ledAt(2, 2)!.index, 2);
    });

    test('清除全部布线把所有槽位复位成空槽', () {
      final p = seeded(4);
      p.assignWireAt(0, 0);
      p.assignWireAt(1, 1);
      p.clearAllWires();
      expect(p.placedCount, 0);
      for (var i = 0; i < 4; i++) {
        expect(p.byIndex(i)!.isPlaced, isFalse);
      }
    });

    test('撤销回到上一步（含连续操作逐个回退）', () {
      final p = seeded(4);
      p.assignWireAt(0, 0);
      p.assignWireAt(1, 0);
      expect(p.placedCount, 2);
      expect(p.undo(), isTrue);
      expect(p.placedCount, 1);
      expect(p.undo(), isTrue);
      expect(p.placedCount, 0);
      expect(p.undo(), isFalse);
      expect(p.canUndo, isFalse);
    });

    test('清除一格也可撤销', () {
      final p = seeded(2);
      p.assignWireAt(4, 4);
      p.clearWireAt(4, 4);
      expect(p.placedCount, 0);
      expect(p.undo(), isTrue);
      expect(p.ledAt(4, 4)!.index, 0);
    });
  });

  group('选择集操作：功能 / 叠加 / 方向 / 颜色', () {
    InavLedStripProvider threePlaced() {
      final p = InavLedStripProvider(mspProvider: MspProvider());
      addTearDown(p.dispose);
      final leds =
          List<InavLedStripLed>.generate(4, (i) => InavLedStripLed.empty(i));
      p.debugSeed(leds: leds);
      p.assignWireAt(0, 0);
      p.assignWireAt(1, 0);
      p.assignWireAt(2, 0);
      return p;
    }

    test('叠加位适用性矩阵（官方四个判定函数）', () {
      const c = 0, f = 1, a = 2, l = 3, s = 4, g = 5, r = 6, h = 7;
      bool allowed(int base, int bit) =>
          InavLedStripProvider.overlayAllowed(base, bit);

      // t(0)/o(1)/e(6)：只有 c/a/f 能用（areModifiersActive）
      for (final bit in [0, 1, 6]) {
        expect(allowed(c, bit), isTrue);
        expect(allowed(a, bit), isTrue);
        expect(allowed(f, bit), isTrue);
        expect(allowed(l, bit), isFalse);
        expect(allowed(s, bit), isFalse);
        expect(allowed(g, bit), isFalse);
        expect(allowed(r, bit), isFalse);
        expect(allowed(h, bit), isFalse);
      }
      // b(2)/n(3) 闪烁类：同样只有 c/a/f
      for (final bit in [2, 3]) {
        expect(allowed(c, bit), isTrue);
        expect(allowed(f, bit), isTrue);
        expect(allowed(h, bit), isFalse);
      }
      // i(4) 指示灯：除通道 h 外都能用（areOverlaysActive）
      expect(allowed(h, 4), isFalse);
      for (final base in [c, f, a, l, s, g, r]) {
        expect(allowed(base, 4), isTrue);
      }
      // w(5) 警告：isWarningActive + areOverlaysActive，只有 c/a/f
      expect(allowed(c, 5), isTrue);
      expect(allowed(a, 5), isTrue);
      expect(allowed(f, 5), isTrue);
      expect(allowed(l, 5), isFalse);
      expect(allowed(g, 5), isFalse);
      expect(allowed(r, 5), isFalse);
    });

    test('给选中灯设基础功能；Ring 清掉 t/o/b/n 叠加', () {
      final p = threePlaced();
      // 先给 0 号加 t + i 两个叠加
      p.toggleOverlay([0], 0, true);
      p.toggleOverlay([0], 4, true);
      expect(p.byIndex(0)!.overlayLetters(), ['t', 'i']);

      p.applyBaseFunction([0, 1], 6); // Ring
      expect(p.byIndex(0)!.baseFunctionLetter(), 'r');
      expect(p.byIndex(0)!.overlayLetters(), ['i']);
      expect(p.byIndex(1)!.baseFunctionLetter(), 'r');
      // 3 号是空槽，不在集合里也不受影响
      expect(p.byIndex(3)!.isPlaced, isFalse);
    });

    test('电池/RSSI/GPS 会清掉 w/t/o/b/n，只留 i', () {
      final p = threePlaced();
      for (final bit in [0, 1, 2, 4, 5]) {
        p.toggleOverlay([1], bit, true);
      }
      expect(p.byIndex(1)!.overlayLetters(), ['t', 'o', 'b', 'i', 'w']);
      p.applyBaseFunction([1], 3); // Battery
      expect(p.byIndex(1)!.overlayLetters(), ['i']);
    });

    test('叠加勾选受基础功能限制，取消不受限制', () {
      final p = threePlaced();
      // 通道（h）不在 areOverlaysActive 白名单里：t 和 i 都不允许。
      p.applyBaseFunction([0], 7);
      p.toggleOverlay([0], 0, true);
      p.toggleOverlay([0], 4, true);
      expect(p.byIndex(0)!.overlayMask, 0);
      // 换成「颜色」（c）后 i 就能加了。
      p.applyBaseFunction([0], 0);
      p.toggleOverlay([0], 4, true);
      expect(p.byIndex(0)!.overlayLetters(), ['i']);
      // 取消勾选永远生效（不受适用性限制）。
      p.toggleOverlay([0], 4, false);
      expect(p.byIndex(0)!.overlayLetters(), isEmpty);
    });

    test('持续闪烁与着陆闪烁互斥（官方 b/n 二选一）', () {
      final p = threePlaced();
      p.toggleOverlay([0], 2, true);
      expect(p.byIndex(0)!.overlayLetters(), ['b']);
      p.toggleOverlay([0], 3, true);
      expect(p.byIndex(0)!.overlayLetters(), ['n']);
      p.toggleOverlay([0], 2, true);
      expect(p.byIndex(0)!.overlayLetters(), ['b']);
    });

    test('方向按钮作用在集合上，可加可减', () {
      final p = threePlaced();
      p.toggleDirection([0, 1], 1, true); // E
      expect(p.byIndex(0)!.directionLetters(), contains('e'));
      expect(p.byIndex(1)!.directionLetters(), contains('e'));
      p.toggleDirection([0, 1], 1, false);
      expect(p.byIndex(0)!.directionLetters(), isNot(contains('e')));
    });

    test('颜色块给集合赋色，并保持基础功能为 c', () {
      final p = threePlaced();
      p.setColorOnLeds([0, 1, 2], 5);
      for (final i in [0, 1, 2]) {
        expect(p.byIndex(i)!.color, 5);
        expect(p.byIndex(i)!.baseFunctionLetter(), 'c');
      }
      // 越界颜色被夹到 0..15
      p.setColorOnLeds([0], 99);
      expect(p.byIndex(0)!.color, 15);
    });

    test('操作不改变灯带长度（只覆盖已有槽位）', () {
      final p = threePlaced();
      p.assignWiresToCells([0, 1, 2, 3, 4, 5]);
      expect(p.leds!.length, 4);
      expect(p.placedCount, 4);
    });
  });

  group('页面：三端版面与画布交互', () {
    Future<InavLedStripProvider> pumpPage(WidgetTester tester, Size size,
        {int count = 8}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final p = InavLedStripProvider(mspProvider: MspProvider());
      addTearDown(p.dispose);
      p.debugSeed(
        leds: List<InavLedStripLed>.generate(
            count, (i) => InavLedStripLed.empty(i)),
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<InavLedStripProvider>.value(
          value: p,
          child: const MaterialApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: InavLedPage()),
          ),
        ),
      );
      await tester.pump();
      return p;
    }

    double cellSize(WidgetTester tester) =>
        tester.getSize(find.byType(InavLedGridCanvas)).width / 16;

    Future<void> tapCell(WidgetTester tester, int x, int y) async {
      await tester.ensureVisible(find.byType(InavLedGridCanvas));
      await tester.pumpAndSettle();
      final origin = tester.getTopLeft(find.byType(InavLedGridCanvas));
      final cell = cellSize(tester);
      await tester.tapAt(origin + Offset((x + 0.5) * cell, (y + 0.5) * cell));
      await tester.pumpAndSettle();
    }

    testWidgets('三端都能渲染网格与三个步骤块，无溢出', (tester) async {
      for (final size in const [
        Size(390, 844),
        Size(834, 1112),
        Size(1280, 800)
      ]) {
        final p = await pumpPage(tester, size);
        expect(find.byType(InavLedGridCanvas), findsOneWidget, reason: '$size');
        expect(find.textContaining('位置和方向'), findsOneWidget, reason: '$size');
        expect(find.textContaining('功能'), findsWidgets, reason: '$size');
        expect(find.textContaining('颜色'), findsWidgets, reason: '$size');
        expect(tester.takeException(), isNull, reason: '$size');
        expect(p.placedCount, 0);
      }
    });

    testWidgets('开启布线模式后点格子：分配序号 + 自动朝向 + 计数变化', (tester) async {
      final p = await pumpPage(tester, const Size(1280, 800));
      expect(find.text('0'), findsWidgets); // placed-count 0
      expect(p.placedCount, 0);

      await tester.tap(find.text('布线模式'));
      await tester.pumpAndSettle();

      await tapCell(tester, 2, 3);
      expect(p.placedCount, 1);
      final led = p.ledAt(2, 3)!;
      expect(led.index, 0);
      expect(led.directionLetters(), ['n', 'w']);
      // 界面上的计数文本跟着变
      expect(find.text('1'), findsWidgets);
    });

    testWidgets('布线模式下拖拽框选：按顺序给多格布线', (tester) async {
      final p = await pumpPage(tester, const Size(1280, 800), count: 20);
      await tester.tap(find.text('布线模式'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byType(InavLedGridCanvas));
      await tester.pumpAndSettle();
      final origin = tester.getTopLeft(find.byType(InavLedGridCanvas));
      final cell = cellSize(tester);
      final start = origin + Offset(cell * 1.2, cell * 5.2);
      final end = origin + Offset(cell * 4.8, cell * 7.8);
      final gesture = await tester.startGesture(start);
      await gesture.moveTo(end, timeStamp: const Duration(milliseconds: 60));
      await gesture.up();
      await tester.pumpAndSettle();

      // 覆盖 x=1..4, y=5..7 共 12 格
      expect(p.placedCount, 12);
      expect(p.ledAt(1, 5)!.index, 0);
      expect(p.ledAt(4, 7)!.index, 11);
    });

    testWidgets('非布线模式点击只选不布线；点调色板给选中灯赋色', (tester) async {
      final p = await pumpPage(tester, const Size(1280, 800));
      await tester.tap(find.text('布线模式'));
      await tester.pumpAndSettle();
      await tapCell(tester, 4, 4);
      await tester.tap(find.text('布线模式')); // 关掉布线模式
      await tester.pumpAndSettle();

      expect(p.placedCount, 1);
      await tapCell(tester, 4, 4);
      expect(p.placedCount, 1); // 没再分配新序号

      // 调色板第 6 个色块（下标 5）
      final swatch = find.descendant(
        of: find.byType(InavLedPaletteBlock),
        matching: find.text('5'),
      );
      await tester.ensureVisible(swatch);
      await tester.pumpAndSettle();
      await tester.tap(swatch);
      await tester.pumpAndSettle();
      expect(p.ledAt(4, 4)!.color, 5);
    });

    testWidgets('清除所有布线后可撤销恢复', (tester) async {
      final p = await pumpPage(tester, const Size(1280, 800));
      await tester.tap(find.text('布线模式'));
      await tester.pumpAndSettle();
      await tapCell(tester, 1, 1);
      await tapCell(tester, 2, 1);
      expect(p.placedCount, 2);

      await tester.tap(find.text('清除所有布线'));
      await tester.pumpAndSettle();
      expect(p.placedCount, 0);

      await tester.tap(find.text('撤销'));
      await tester.pumpAndSettle();
      expect(p.placedCount, 2);
    });

    testWidgets('功能下拉作用在选中的灯上', (tester) async {
      final p = await pumpPage(tester, const Size(1280, 800));
      await tester.tap(find.text('布线模式'));
      await tester.pumpAndSettle();
      await tapCell(tester, 6, 6);
      await tester.tap(find.text('布线模式'));
      await tester.pumpAndSettle();
      await tapCell(tester, 6, 6);

      final dropdown = find.byType(DropdownButtonFormField<int>).first;
      await tester.ensureVisible(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('GPS').last);
      await tester.pumpAndSettle();
      expect(p.ledAt(6, 6)!.baseFunctionLetter(), 'g');
    });
  });
}
