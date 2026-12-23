import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_pid_tuning_models.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_ez_tune_panel.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_expo_chart.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_web_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// pid_tuning「PIDmain」子页 EZ Tune 区块的结构 / 数值 / 三端布局回归。
///
/// 官方依据：
/// - `tabs/pid_tuning.html:22-35`：绿底 `#2a9d8f` 的启用盒（tips + `.toggle`）；
/// - `tabs/pid_tuning.html:37-196`：`div.for-ez-tune` 里 **4 张** `pid-sliders-axis`
///   轴色卡（roll=filter Hz、pitch=5 行、yaw=rate+expo、3=snappiness）；
/// - `src/css/tabs/pid_tuning.css:404-425`：`pid-slider-row` label 150px + 白底数字框；
/// - `src/css/tabs/pid_tuning.css:435-464`：卡内边距 `.5em`/下距 `1em` 与四轴底色；
/// - `js/gui.js:371-409`：数字框右侧线性滑杆（EZ Tune 无 `data-normal-max`）；
/// - `js/pid_tuning.js:262-272`：各字段取值范围；
/// - `js/pid_tuning.js:198-232`：预览数值公式；
/// - `src/css/tabs/ez_tune.css:1-35`：`.ez-tune-preview` `#8ecae6`、表头 `#3EA5D4`、
///   单元格 `#A8D6EC`、`border-collapse:separate`（默认 2px 缝）。
const InavEzTune _defaultEz = InavEzTune(
  enabled: true,
  filterHz: 80,
  axisRatio: 100,
  response: 100,
  damping: 100,
  stability: 100,
  aggressiveness: 100,
  rate: 100,
  expo: 100,
  snappiness: 50,
);

const List<String> _fieldKeys = [
  'ez_tune_filter_hz',
  'ez_tune_axis_ratio',
  'ez_tune_response',
  'ez_tune_damping',
  'ez_tune_stability',
  'ez_tune_aggressiveness',
  'ez_tune_rate',
  'ez_tune_expo',
  'ez_tune_snappiness',
];

/// 官方 `pid_tuning.html:37-196` 的 4 张轴色卡（`data-axis` 即测试锚点）。
const List<String> _boxKeys = [
  'ez_box_roll',
  'ez_box_pitch',
  'ez_box_yaw',
  'ez_box_3',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget host(Widget child) => MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(8),
            child: child,
          ),
        ),
      );

  Future<void> pumpFields(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(host(InavEzTuneFields(
      ez: _defaultEz,
      enabled: true,
      onChanged: (_) {},
    )));
    await tester.pump();
  }

  group('常量对齐官方 CSS / JS', () {
    test('label 150px、数字框 75px（pid_tuning.css:404-412 / gui.js:398-402）', () {
      expect(inavEzLabelWidth, 150);
      expect(inavEzInputWidth, 75);
    });

    test('轴底色（pid_tuning.css:444-464）', () {
      expect(InavWebColors.pidAxisRoll, const Color(0xFF8ECAE6));
      expect(InavWebColors.pidAxisPitch, const Color(0xFF00B4D8));
      expect(InavWebColors.pidAxisYaw, const Color(0xFFE9C46A));
      expect(inavPidAxis3Color, const Color(0xFFF4A261));
    });

    test('expo 曲线画布 250x200（pid_tuning.html:188-190）', () {
      expect(inavEzExpoChartWidth, 250);
      expect(inavEzExpoChartHeight, 200);
    });

    test('卡片与行间距按 12px 根字号的 em 换算', () {
      // .pid-sliders-axis{ padding:.5em; margin-bottom:1em }（pid_tuning.css:435-438）
      expect(inavEzCardPadding, 6);
      expect(inavEzCardGap, 12);
      // tips 行内 style="padding:1em"（pid_tuning.html:40 等）
      expect(inavEzTipPadding, 12);
      // .pid-slider-row span{ margin-right:2em }（pid_tuning.css:410-415）
      expect(inavEzRowGap, 24);
    });
  });

  group('<strong> 富文本', () {
    test('把官方 tips 的强调段切成粗体', () {
      const base = TextStyle(fontSize: 12);
      const strong = TextStyle(fontSize: 12, fontWeight: FontWeight.w700);
      final spans = inavStrongSpans(
        '按 <strong>5 寸桨</strong> 110 起步',
        base: base,
        strong: strong,
      );
      expect(spans.map((s) => s.text).toList(),
          ['按 ', '5 寸桨', ' 110 起步']);
      expect(spans[1].style!.fontWeight, FontWeight.w700);
      expect(spans[0].style!.fontWeight, isNull);
    });

    test('没有标签时只有一段', () {
      final spans = inavStrongSpans('plain',
          base: const TextStyle(), strong: const TextStyle());
      expect(spans.length, 1);
      expect(spans.single.text, 'plain');
    });
  });

  group('PIDmain EZ Tune 控件集合', () {
    testWidgets('9 个官方字段 + 4 张轴色卡', (tester) async {
      await pumpFields(tester, const Size(1280, 800));
      expect(tester.takeException(), isNull);

      for (final k in _fieldKeys) {
        expect(find.byKey(ValueKey(k)), findsOneWidget, reason: '缺字段 $k');
      }
      for (final k in _boxKeys) {
        expect(find.byKey(ValueKey(k)), findsOneWidget, reason: '缺盒子 $k');
      }
      // 官方 `.for-ez-tune` 只有 4 张卡，不是每个字段一张
      expect(find.byType(InavEzBox), findsNWidgets(4));
      // 9 个字段各有一条线性滑杆（gui.js sliderize）
      expect(find.byType(Slider), findsNWidgets(9));
    });

    testWidgets('pitch 卡内是 5 行（轴比/响应/阻尼/稳定性/侵略性）', (tester) async {
      await pumpFields(tester, const Size(1280, 800));
      expect(tester.takeException(), isNull);
      final pitch = find.byKey(const ValueKey('ez_box_pitch'));
      expect(
        find.descendant(of: pitch, matching: find.byType(InavEzNumberRow)),
        findsNWidgets(5),
      );
      // yaw 卡 2 行、roll/axis3 各 1 行
      expect(
        find.descendant(
            of: find.byKey(const ValueKey('ez_box_yaw')),
            matching: find.byType(InavEzNumberRow)),
        findsNWidgets(2),
      );
      expect(
        find.descendant(
            of: find.byKey(const ValueKey('ez_box_roll')),
            matching: find.byType(InavEzNumberRow)),
        findsOneWidget,
      );
      expect(
        find.descendant(
            of: find.byKey(const ValueKey('ez_box_3')),
            matching: find.byType(InavEzNumberRow)),
        findsOneWidget,
      );
    });

    testWidgets('手机 390 / 平板 834 / 桌面 1280 均不溢出', (tester) async {
      for (final size in const [
        Size(390, 844),
        Size(834, 1112),
        Size(1280, 800)
      ]) {
        await pumpFields(tester, size);
        expect(tester.takeException(), isNull, reason: '$size 溢出');
        expect(find.byType(Slider), findsNWidgets(9));
      }
    });

    testWidgets('数字框输入按官方范围钳位（filterHz 20~300）', (tester) async {
      InavEzTune? got;
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(host(InavEzTuneFields(
        ez: _defaultEz,
        enabled: true,
        onChanged: (v) => got = v,
      )));
      await tester.pump();

      await tester.enterText(find.byKey(const ValueKey('ez_tune_filter_hz')), '999');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(got?.filterHz, 300); // js/pid_tuning.js:262 max=300

      await tester.enterText(find.byKey(const ValueKey('ez_tune_filter_hz')), '5');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(got?.filterHz, 20); // min=20
    });
  });

  group('预览面板（pid_tuning.js:198-232 口径）', () {
    testWidgets('roll/pitch/yaw PID 与 rate/expo 数值', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(host(const InavEzTunePreview(ez: _defaultEz)));
      await tester.pump();
      expect(tester.takeException(), isNull);

      // roll/pitch: 40/75/23/100（RP_DEFAULT 原值，factor=100，axisRatio=100）
      expect(find.text('40'), findsNWidgets(2));
      expect(find.text('75'), findsNWidgets(2));
      expect(find.text('23'), findsNWidgets(2));
      // yaw: 45/80/0/100（yawScale(100)=1）
      expect(find.text('45'), findsOneWidget);
      expect(find.text('80'), findsOneWidget);
      // rate 100 → 30 + 60*100/200 = 60 → 600dps；yaw 少 100dps
      expect(find.text('600 dps'), findsNWidgets(2));
      expect(find.text('500 dps'), findsOneWidget);
      // expo 100 → 40 + 60*0.5 = 70%
      expect(find.text('70%'), findsNWidgets(3));

      expect(find.byType(InavExpoChart), findsOneWidget);
      final chart = tester.getSize(find.byType(InavExpoChart));
      expect(chart.width, 250);
      expect(chart.height, 200);
    });

    testWidgets('手机 390 宽预览不溢出', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(host(const InavEzTunePreview(ez: _defaultEz)));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byType(InavExpoChart), findsOneWidget);
    });
  });
}
