import 'package:agc_flutter/models/inav/inav_led_colors.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_led_mode_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// LED「模式颜色 + 调色板」对齐测试（第 18 轮）。
///
/// 官方事实来源：
/// - 调色板 `tabs/led_strip.html:182-199` + `tabs/led_strip.js:1195-1216 HsvToColor()`
/// - 模式颜色 `tabs/led_strip.html:146-174` + `led_strip.js:303-345`
/// - 固件下发顺序 `inav/src/main/fc/fc_msp.c:1331-1346`
///   （7 个模式 × 6 方向 + 9 条特殊色，特殊色 mode = LED_SPECIAL = 7）
void main() {
  group('HSV→Color 与官方 HsvToColor 一致', () {
    test('s 是反向饱和度：s=0 才是纯色', () {
      // 固件 `ledstrip.c:99` COLOR_RED = {0, 0, 255}
      final red = const InavLedHsvColor(h: 0, s: 0, v: 255).toColor();
      expect(red.toARGB32(), const Color(0xFFFF0000).toARGB32());

      // s=255 是去饱和（白），上一版用 s/255 会把它算成淡红。
      final white = const InavLedHsvColor(h: 0, s: 255, v: 255).toColor();
      expect(white.toARGB32(), const Color(0xFFFFFFFF).toARGB32());
    });

    test('s=0 且 v=0 官方返回空串，我方给透明', () {
      expect(const InavLedHsvColor(h: 0, s: 0, v: 0).toColor().a, 0);
    });

    test('v 缩放线性：v=128 约为纯色的一半亮度', () {
      final full = const InavLedHsvColor(h: 0, s: 0, v: 255).toColor();
      final half = const InavLedHsvColor(h: 0, s: 0, v: 128).toColor();
      expect(half.r, lessThan(full.r));
      expect(half.r, greaterThan(0.4));
    });

    test('默认调色板 16 项且 14/15 号是黑（固件只定义 14 个命名色）', () {
      expect(InavLedColorTables.defaultPalette.length, 16);
      expect(InavLedColorTables.defaultPalette[14].v, 0);
      expect(InavLedColorTables.defaultPalette[15].v, 0);
      // 2 号是红、1 号是白，对应 COLOR_RED / COLOR_WHITE
      expect(InavLedColorTables.defaultPalette[2].s, 0);
      expect(InavLedColorTables.defaultPalette[1].s, 255);
    });
  });

  group('模式颜色分组（固件 7 模式 + 9 特殊色）', () {
    // 复刻 `fc_msp.c:1331-1346` 的发送顺序。
    List<InavLedModeColor> firmwareTable() {
      final out = <InavLedModeColor>[];
      for (var mode = 0; mode < 7; mode++) {
        for (var dir = 0; dir < 6; dir++) {
          out.add(InavLedModeColor(mode: mode, direction: dir, color: mode));
        }
      }
      for (var i = 0; i < 9; i++) {
        out.add(InavLedModeColor(mode: 7, direction: i, color: i));
      }
      return out;
    }

    test('共 51 条，特殊色 mode 推导为 7（不是官方 HTML 写死的 6）', () {
      final table = firmwareTable();
      expect(table.length, 51);
      expect(InavLedColorTables.specialModeIndex(table), 7);
    });

    test('飞行模式列表含 Loiter(6)，且不含特殊色组', () {
      final modes = InavLedColorTables.flightModes(firmwareTable());
      expect(modes, [0, 1, 2, 3, 4, 5, 6]);
      expect(InavLedColorTables.flightModeLabel(6), '定点悬停');
    });

    test('老固件（6 模式 + 8 特殊色，特殊色 mode=6）仍推导为 6', () {
      final out = <InavLedModeColor>[];
      for (var mode = 0; mode < 6; mode++) {
        for (var dir = 0; dir < 6; dir++) {
          out.add(InavLedModeColor(mode: mode, direction: dir, color: 1));
        }
      }
      for (var i = 0; i < 8; i++) {
        out.add(InavLedModeColor(mode: 6, direction: i, color: 2));
      }
      expect(InavLedColorTables.specialModeIndex(out), 6);
      expect(InavLedColorTables.flightModes(out), [0, 1, 2, 3, 4, 5]);
    });

    test('特殊色文案覆盖 0..8（含固件新增 STROBE）', () {
      expect(InavLedColorTables.specialLabel(0), '未解锁');
      expect(InavLedColorTables.specialLabel(8), '爆闪');
    });
  });

  group('两块 UI 三端布局无溢出', () {
    const sizes = <String, Size>{
      '手机 390x844': Size(390, 844),
      '平板 834x1112': Size(834, 1112),
      '桌面 1280x800': Size(1280, 800),
    };

    List<InavLedModeColor> table() {
      final out = <InavLedModeColor>[];
      for (var mode = 0; mode < 7; mode++) {
        for (var dir = 0; dir < 6; dir++) {
          out.add(InavLedModeColor(mode: mode, direction: dir, color: dir));
        }
      }
      for (var i = 0; i < 9; i++) {
        out.add(InavLedModeColor(mode: 7, direction: i, color: i % 16));
      }
      return out;
    }

    Future<void> pumpAt(WidgetTester tester, Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    InavLedModeColorsBlock(
                      modeColors: table(),
                      palette: InavLedColorTables.defaultPalette,
                      selected: const InavLedModeColor(
                          mode: 0, direction: 2, color: 1),
                      zh: true,
                      onSelect: (_) {},
                    ),
                    const SizedBox(height: 12),
                    InavLedPaletteBlock(
                      palette: InavLedColorTables.defaultPalette,
                      selectedIndex: 2,
                      zh: true,
                      onSelect: (_) {},
                      onChanged: (_, __) {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    for (final entry in sizes.entries) {
      testWidgets('${entry.key} 无溢出', (tester) async {
        await pumpAt(tester, entry.value);
        expect(tester.takeException(), isNull);
        // 16 个色块 + 6 个方向按钮 + 9 特殊状态按钮都在
        expect(find.text('2'), findsWidgets);
        expect(find.text('已解锁'), findsOneWidget);
        expect(find.text('爆闪'), findsOneWidget);
      });
    }

    testWidgets('切换模式后方向按钮仍可点，色块回调带正确索引', (tester) async {
      InavLedModeColor? picked;
      int? swatch;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  InavLedModeColorsBlock(
                    modeColors: table(),
                    palette: InavLedColorTables.defaultPalette,
                    selected: null,
                    zh: true,
                    onSelect: (mc) => picked = mc,
                  ),
                  InavLedPaletteBlock(
                    palette: InavLedColorTables.defaultPalette,
                    selectedIndex: 0,
                    zh: true,
                    onSelect: (i) => swatch = i,
                    onChanged: (_, __) {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('北').first);
      await tester.pump();
      expect(picked?.mode, 0);
      expect(picked?.direction, 0);

      // 调色板第 5 个色块（下标 4，黄）
      await tester.tap(find.text('4'));
      await tester.pump();
      expect(swatch, 4);
    });
  });
}
