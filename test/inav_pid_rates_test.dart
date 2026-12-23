import 'package:agc_flutter/screens/inav/widgets/inav_expo_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// pid_tuning「Rates & Expo」子页 expo 曲线与卡片布局回归。
///
/// 官方依据：
/// - `tabs/pid_tuning.js:47-58` `drawExpoCanvas()`（起点/终点/控制点/线宽）；
/// - `tabs/pid_tuning.js:60-100` `drawRollPitchYawExpo()`（roll/pitch 与 yaw
///   叠在同一张 canvas，`#a00000` / `#00a000`）；
/// - `tabs/pid_tuning.html:477,526`（`canvas 200x117`）；
/// - `src/css/tabs/pid_tuning.css:404-425`（`pid-slider-row`：标签 150px + 数字框）。
void main() {
  group('inavExpoControlY 复刻 drawExpoCanvas 的二次贝塞尔控制点', () {
    const h = 117.0;

    test('expo=0 时控制点落在中线（曲线退化为直线）', () {
      expect(inavExpoControlY(0, h), closeTo(h / 2, 1e-9));
    });

    test('expo=1 时控制点落在底边（曲线最弯）', () {
      expect(inavExpoControlY(1, h), closeTo(h, 1e-9));
    });

    test('expo=0.5 时控制点为 3/4 高度', () {
      expect(inavExpoControlY(0.5, h), closeTo(h * 0.75, 1e-9));
    });

    test('越界值官方直接 return（不绘制）', () {
      expect(inavExpoControlY(-0.01, h), isNull);
      expect(inavExpoControlY(1.01, h), isNull);
    });
  });

  group('InavExpoChart 尺寸与配色对齐官方', () {
    test('默认尺寸 = 官方 canvas 200x117，EZ Tune 预览 250x200', () {
      expect(inavExpoChartWidth, 200);
      expect(inavExpoChartHeight, 117);
      expect(inavEzExpoChartWidth, 250);
      expect(inavEzExpoChartHeight, 200);
    });

    test('曲线颜色 #a00000 / #00a000', () {
      expect(inavExpoRollPitchColor, const Color(0xFFA00000));
      expect(inavExpoYawColor, const Color(0xFF00A000));
      expect(InavExpoCurve.rollPitch(0.3).color, inavExpoRollPitchColor);
      expect(InavExpoCurve.yaw(0.3).color, inavExpoYawColor);
    });

    testWidgets('渲染尺寸固定为 200x117', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: Center(
            child: InavExpoChart(curves: [
              InavExpoCurve(value: 0.4, color: inavExpoRollPitchColor),
              InavExpoCurve(value: 0.7, color: inavExpoYawColor),
            ]),
          ),
        ),
      ));
      final size = tester.getSize(find.byType(InavExpoChart));
      expect(size.width, inavExpoChartWidth);
      expect(size.height, inavExpoChartHeight);
    });

    testWidgets('越界曲线不抛异常（官方提前 return）', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: InavExpoChart(curves: [
            InavExpoCurve(value: 2.0, color: inavExpoYawColor),
          ]),
        ),
      ));
      expect(tester.takeException(), isNull);
    });
  });

  group('Rates 卡片在三端宽度不溢出', () {
    // 复刻 `_PidAxisCard` 的尺寸预算：页面 8px 内边距 + 卡片 8px 内边距 +
    // `pid-slider-row`（标签 150 + 数字框 96）。手机 390 宽是下限。
    Widget card(Widget? chart) {
      final body = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Stabilized Rates'),
          for (var i = 0; i < 2; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  const SizedBox(width: 150, child: Text('Roll & Pitch (%)')),
                  SizedBox(
                    width: 96,
                    child: TextFormField(initialValue: '$i'),
                  ),
                ],
              ),
            ),
        ],
      );
      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(8),
        color: const Color(0xFF8ECAE6),
        child: chart == null
            ? body
            : LayoutBuilder(
                builder: (context, c) {
                  if (c.maxWidth < 448) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [Align(alignment: Alignment.centerLeft, child: chart), body],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [Expanded(child: body), chart],
                  );
                },
              ),
      );
    }

    for (final entry in const {
      '手机 390x844': Size(390, 844),
      '平板 834x1112': Size(834, 1112),
      '桌面 1280x800': Size(1280, 800),
    }.entries) {
      testWidgets('${entry.key} 有图卡片不溢出', (tester) async {
        final errors = <String>[];
        final prev = FlutterError.onError;
        FlutterError.onError = (d) => errors.add(d.exceptionAsString());
        addTearDown(() => FlutterError.onError = prev);

        tester.view.physicalSize = entry.value;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(8),
              child: card(const InavExpoChart(curves: [
                InavExpoCurve(value: 0.4, color: inavExpoRollPitchColor),
                InavExpoCurve(value: 0.7, color: inavExpoYawColor),
              ])),
            ),
          ),
        ));
        await tester.pump();
        expect(errors.where((e) => e.contains('overflow')), isEmpty);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
