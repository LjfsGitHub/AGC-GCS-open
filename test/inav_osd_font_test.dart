import 'dart:io';

import 'package:agc_flutter/models/inav/inav_osd.dart';
import 'package:agc_flutter/models/inav/inav_osd_element_names.dart';
import 'package:agc_flutter/models/inav/inav_osd_font.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_osd_preview.dart';
import 'package:agc_flutter/widgets/osd_font_renderer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// R48：MAX7456 `.mcm` 解析口径（官方 `tabs/osd.js:196-241`）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  String buildMcm(List<List<String>> chars) {
    final sb = StringBuffer('MAX7456\n');
    for (final lines in chars) {
      for (final line in lines) {
        sb.writeln(line);
      }
    }
    return sb.toString();
  }

  /// 一个字符 = 64 行 × 8 位；`lines[i]` 指定前几行，其余补 `11111111`（透明）。
  List<String> glyphLines(Map<int, String> override) {
    return List.generate(64, (i) => override[i] ?? '11111111');
  }

  test('首行不是 MAX7456 时放弃', () {
    expect(InavOsdFont.parse('NOTAFONT\n01010101'), isNull);
    expect(InavOsdFont.parse(''), isNull);
  });

  test('每字符 64 行、2-bit 拆值、只留 12×18=216 个像素', () {
    final font = InavOsdFont.parse(buildMcm([
      glyphLines({0: '10000000'}),
      glyphLines({}),
    ]))!;

    expect(font.charCount, 2);
    final first = font.glyph(0)!;
    expect(first.length, InavOsdFont.pixelsPerChar);
    // 第 1 行 8 位 '10000000' → 4 个 2-bit 值：2,0,0,0
    expect(first.sublist(0, 4), [2, 0, 0, 0]);
    // 第 2 行起全是 '11' → 3（官方 COLORS 没有 3，按透明处理）
    expect(first[4], 3);
    // 已知越界字符返回 null
    expect(font.glyph(2), isNull);
    expect(font.glyph(-1), isNull);
  });

  test('官方随包 default.mcm：两页共 512 个字形', () {
    final file = File('assets/images/osd/default.mcm');
    expect(file.existsSync(), isTrue,
        reason: '官方 default.mcm 应随包在 assets/images/osd/');
    final font = InavOsdFont.parse(file.readAsStringSync())!;

    // 512 = MAX7456 两页 × 256（官方 `FONT.draw` 支持 0..511）
    expect(font.charCount, 512);

    // 空格全透明
    expect(font.glyph(0x20)!.every((v) => v != 2), isTrue);

    // 'A'（0x41）应有实心白像素（该字库是细笔画，约 18 个）
    final a = font.glyph(0x41)!;
    expect(a.where((v) => v == 2).length, greaterThan(10));

    // 第二页符号（SYM_DIR_TO_HOME = 0x13C）也有真字形，不再是占位
    final dirToHome = font.glyph(0x13C)!;
    expect(dirToHome.where((v) => v == 2).isNotEmpty, isTrue);
  });

  testWidgets('渲染器加载 .mcm 后，预览盒按真字模绘制（含第二页）', (tester) async {
    await tester.runAsync(() => OsdFontRenderer.loadFont());
    expect(OsdFontRenderer.mcmFont?.charCount, 512);
    // 字形 Picture 缓存：第一页 ASCII 与第二页符号都要能取到
    expect(OsdFontRenderer.glyphPicture(0x41), isNotNull);
    expect(OsdFontRenderer.glyphPicture(0x13C), isNotNull);
    // 超出 512 的地址不出字形（官方 drawImage(undefined) 同样什么都不画）
    expect(OsdFontRenderer.glyphPicture(0x400), isNull);

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final items = <InavOsdItemPosition>[
      const InavOsdItemPosition(x: 0, y: 0, isVisible: true),
      const InavOsdItemPosition(x: 8, y: 4, isVisible: true),
    ];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 380,
            child: InavOsdPreviewBox(
              cols: 30,
              lines: 16,
              items: items,
              selectedItemId: 1,
              keyOf: (id) => kInavOsdElements[id]?.key ?? '',
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(InavOsdPreviewBox), findsOneWidget);
  });
}
