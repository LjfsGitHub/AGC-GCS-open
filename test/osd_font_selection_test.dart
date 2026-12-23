import 'package:agc_flutter/widgets/osd_font_renderer.dart';
import 'package:agc_flutter/widgets/osd_text_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// ArduPilot OSD 预览 vs INAV OSD 预览：同一字符码必须用不同字库。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  bool isMcmPainter(CustomPaint w) =>
      w.painter?.runtimeType.toString().contains('Mcm') ?? false;
  bool isPngPainter(CustomPaint w) =>
      w.painter?.runtimeType.toString() == '_OsdCharPainter';

  testWidgets('INAV 走 .mcm，ArduPilot 预览走 clarity.png', (tester) async {
    await tester.runAsync(() => OsdFontRenderer.loadFont());
    expect(OsdFontRenderer.mcmFont, isNotNull);
    expect(OsdFontRenderer.fontImage, isNotNull);

    // 0x9A 在 Mission Planner 字库是安培，在 INAV 字库是 mph。
    expect(
      OsdFontRenderer.buildCharWidget(0x9A, 12).runtimeType.toString(),
      contains('Mcm'),
    );
    expect(
      OsdFontRenderer.buildCharWidget(0x9A, 12, preferMcm: false)
          .runtimeType
          .toString(),
      isNot(contains('Mcm')),
    );

    Future<void> pumpCurrent({required bool useMcmFont}) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: OsdTextWidget(
            itemKey: 'CURRENT',
            cellWidth: 12,
            cellHeight: 18,
            useMcmFont: useMcmFont,
          ),
        ),
      ));
    }

    await pumpCurrent(useMcmFont: true);
    expect(find.byWidgetPredicate((w) => w is CustomPaint && isMcmPainter(w)),
        findsOneWidget);

    await pumpCurrent(useMcmFont: false);
    expect(find.byWidgetPredicate((w) => w is CustomPaint && isPngPainter(w)),
        findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is CustomPaint && isMcmPainter(w)),
        findsNothing);
  });
}
