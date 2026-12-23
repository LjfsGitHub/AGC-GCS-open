import 'package:agc_flutter/models/inav/inav_osd.dart';
import 'package:agc_flutter/models/inav/inav_osd_element_names.dart';
import 'package:agc_flutter/models/inav/inav_osd_preview.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_osd_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// OSD 预览盒（官方 `tabs/osd.js:3219-3304`）的数据层与三端布局回归。
///
/// 官方把每个元素的 `preview` 串铺进 `display_size` 字符缓冲，再按 MAX7456
/// 12×18 点阵逐格画；重叠格标红。这里的断言全部对着这套口径。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  String keyOf(int id) => kInavOsdElements[id]?.key ?? '';

  group('元素预览串', () {
    test('RSSI 用 SYM.RSSI(0x01) + 99', () {
      final s = inavOsdPreviewText('RSSI_VALUE');
      expect(s.codeUnitAt(0), InavOsdSym.rssi);
      expect(s.substring(1), '99');
    });

    test('电池电压把小数点换成半高小数点字符', () {
      final s = inavOsdPreviewText('MAIN_BATT_CELL_VOLTAGE');
      // 官方 FONT.embed_dot：'3.90' → <3+半点> <9+半点> '0'（点被并进数字字形）
      expect(s.codeUnits, [
        InavOsdSym.batt,
        0x33 + InavOsdSym.zeroHalfTrailingDot - 0x30,
        0x39 + InavOsdSym.zeroHalfLeadingDot - 0x30,
        0x30,
        InavOsdSym.volt,
      ]);
    });

    test('距离按单位切换后缀（metric/imperial）', () {
      final metric = inavOsdPreviewText('DISTANCE_TO_HOME');
      expect(metric.codeUnitAt(0), InavOsdSym.home);
      expect(metric.endsWith(String.fromCharCode(InavOsdSym.distKm)), isTrue);
      final imperial = inavOsdPreviewText('DISTANCE_TO_HOME', units: 0);
      expect(imperial.endsWith(String.fromCharCode(InavOsdSym.distMi)), isTrue);
    });

    test('高度按单位切换后缀（ft/m）', () {
      expect(
        inavOsdPreviewText('ALTITUDE', units: 0).endsWith(
            String.fromCharCode(InavOsdSym.altFt)),
        isTrue,
      );
      expect(
        inavOsdPreviewText('ALTITUDE').endsWith(
            String.fromCharCode(InavOsdSym.altM)),
        isTrue,
      );
    });

    test('图形类元素（人工地平线）没有字符预览', () {
      // 官方用 AH_CROSSHAIRS / AH_BAR9 系列多格图形，不是一行字符。
      expect(inavOsdPreviewText('ARTIFICIAL_HORIZON'), isEmpty);
      expect(inavOsdPreviewText('CROSSHAIRS'), isEmpty);
    });
  });

  group('预览缓冲', () {
    InavOsdItemPosition p(int x, int y, {bool visible = true}) =>
        InavOsdItemPosition(x: x, y: y, isVisible: visible);

    test('只铺可见且在视口内的元素', () {
      final items = [
        p(0, 0), // 0 = RSSI_VALUE → 0x01 '9' '9'
        p(0, 1), // 1 = MAIN_BATT_VOLTAGE → BATT ...
        p(9, 9, visible: false), // 2 = CROSSHAIRS 显式隐藏
        p(40, 0), // 3 超出 30 列，落不进视口
      ];
      final buf = buildInavOsdPreview(
        cols: 30,
        lines: 16,
        items: items,
        keyOf: keyOf,
      );
      expect(buf.at(0, 0)!.charCode, InavOsdSym.rssi);
      expect(buf.at(1, 0)!.charCode, 0x39); // '9'
      expect(buf.at(0, 1)!.charCode, InavOsdSym.batt);
      expect(buf.at(9, 9), isNull);
      expect(buf.hasOverlap, isFalse);
    });

    test('同一格被两个元素占用时后者覆盖并标红', () {
      final items = [
        p(0, 0), // RSSI：0x01 '9' '9'
        p(1, 0), // 电池：0x63 ...
      ];
      final buf = buildInavOsdPreview(
        cols: 30,
        lines: 16,
        items: items,
        keyOf: keyOf,
      );
      final cell = buf.at(1, 0)!;
      expect(cell.itemId, 1);
      expect(cell.charCode, InavOsdSym.batt);
      expect(cell.overlap, isTrue);
      expect(buf.hasOverlap, isTrue);
      // 0 号元素只剩第 0 格
      expect(buf.at(0, 0)!.itemId, 0);
      expect(buf.at(0, 0)!.overlap, isFalse);
    });

    test('超右边界丢弃字符、\\n 换行', () {
      final items = [p(28, 0), p(0, 5)];
      final buf = buildInavOsdPreview(
        cols: 30,
        lines: 16,
        items: items,
        keyOf: keyOf,
        previewOverride: {0: 'abcdef', 1: 'XY\nZ'},
      );
      // 28,29 放下 a b，c d e f 越界丢弃（不换行）
      expect(buf.at(28, 0)!.charCode, 0x61);
      expect(buf.at(29, 0)!.charCode, 0x62);
      expect(buf.at(28, 1), isNull);
      expect(buf.at(29, 1), isNull);
      // 换行落到下一行行首
      expect(buf.at(0, 5)!.charCode, 0x58);
      expect(buf.at(1, 5)!.charCode, 0x59);
      expect(buf.at(0, 6)!.charCode, 0x5A);
    });

    test('boundsOf 给出元素占用的格子范围', () {
      final items = [p(3, 4)];
      final buf = buildInavOsdPreview(
        cols: 30,
        lines: 16,
        items: items,
        keyOf: keyOf,
        previewOverride: {0: 'AB'},
      );
      final b = buf.boundsOf(0)!;
      expect(b.x0, 3);
      expect(b.y0, 4);
      expect(b.x1, 4);
      expect(b.y1, 4);
      expect(buf.boundsOf(99), isNull);
    });
  });

  group('预览盒三端布局', () {
    const sizes = <String, Size>{
      '手机 390x844': Size(390, 844),
      '平板 834x1112': Size(834, 1112),
      '桌面 1280x800': Size(1280, 800),
    };

    for (final entry in sizes.entries) {
      testWidgets('预览盒在${entry.key}下不溢出', (tester) async {
        tester.view.physicalSize = entry.value;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        // 30×16（PAL/NTSC）与 53×20（HD）两种网格都放一遍。
        for (final grid in const [(30, 16), (53, 20)]) {
          final items = <InavOsdItemPosition>[
            for (var i = 0; i < 60; i++)
              InavOsdItemPosition(
                x: (i * 3) % grid.$1,
                y: (i ~/ 10) % grid.$2,
                isVisible: i % 4 != 0,
              ),
          ];
          await tester.pumpWidget(MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: InavOsdPreviewBox(
                  cols: grid.$1,
                  lines: grid.$2,
                  items: items,
                  selectedItemId: 5,
                  keyOf: keyOf,
                ),
              ),
            ),
          ));
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(find.byType(InavOsdPreviewBox), findsOneWidget);
        }
      });
    }
  });
}
