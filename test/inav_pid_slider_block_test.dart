import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_pid_tuning_models.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_pid_slider_block.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// pid_tuning「PIDmain」子页 `#pid-sliders` 区块的结构与滑杆映射回归。
///
/// 官方依据：
/// - `tabs/pid_tuning.html:198-282`：3 张 `pid-sliders-axis` + 每卡 h3 + 4 行
///   `pid-slider-row`（P/I/D/FF），数字框 `min=0 max=255`、range `min=0 max=1000`；
/// - `tabs/pid_tuning.js:326-353`：range↔数字的双向非线性映射，
///   0..800 -> 0..`data-normal-max`，801..1000 -> `normal-max+1`..255；
/// - `data-normal-max`：P=110 / I=110 / D=60 / FF=150（html `:204-278`）；
/// - `src/css/tabs/pid_tuning.css:444-459`：轴底色 roll `#8ecae6` /
///   pitch `#00b4d8` / yaw `#e9c46a`。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  InavPidData seeded() => InavPidData(
        banks: List<InavPidRow>.generate(
          11,
          (i) => InavPidRow(p: 10 + i, i: 20 + i, d: 30 + i, ff: 40 + i),
        ),
      );

  Future<void> pumpBlock(WidgetTester tester, Size size,
      {void Function(int, InavPidRow)? onChanged, bool enabled = true}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(8),
          child: InavPidSliders(
            pid: seeded(),
            enabled: enabled,
            onChanged: onChanged ?? (_, __) {},
          ),
        ),
      ),
    ));
    await tester.pump();
  }

  group('滑杆映射（pid_tuning.js:326-353）', () {
    test('细调区上界按官方 data-normal-max', () {
      expect(inavPidSliderFineMax['p'], 110); // html:204
      expect(inavPidSliderFineMax['i'], 110); // html:210
      expect(inavPidSliderFineMax['d'], 60); // html:216
      expect(inavPidSliderFineMax['ff'], 150); // html:222
      expect(inavPidSliderTrackMax, 1000); // html:204 range max
      expect(inavPidValueMax, 255); // html:203 number max
    });

    test('行程两端与细调区端点', () {
      expect(inavPidSliderToValue(0, 110), 0, reason: '滑杆最左 = 0');
      expect(inavPidSliderToValue(800, 110), 110, reason: '80% 处正好到 normal-max');
      expect(inavPidSliderToValue(801, 110), 111, reason: '越过 800 进入粗调区');
      expect(inavPidSliderToValue(1000, 110), 255, reason: '滑杆最右 = 255');
      expect(inavPidValueToSlider(0, 110), 0);
      expect(inavPidValueToSlider(110, 110), 800);
      expect(inavPidValueToSlider(255, 110), 1000);
    });

    test('D 行 normal-max=60 时值域仍落在 0..1000', () {
      // 官方 js:345 把分界写死成 110，D 行 61..110 会算出 >1000；我方用行内
      // fineMax 分界，不越界（唯一有意偏差）。
      for (int v = 0; v <= 255; v++) {
        final s = inavPidValueToSlider(v, 60);
        expect(s, inBounds(0, 1000), reason: 'value=$v');
      }
      expect(inavPidValueToSlider(60, 60), 800);
      expect(inavPidValueToSlider(61, 60), 801);
      expect(inavPidSliderToValue(1000, 60), 255);
    });

    test('往返一致（细调区与粗调区抽样）', () {
      for (final fineMax in <int>[60, 110, 150]) {
        for (final v in <int>[0, 1, 5, 23, 42, 60, 75, 100, 110, 111, 150, 200, 255]) {
          if (v > 255) continue;
          final s = inavPidValueToSlider(v, fineMax);
          expect(inavPidSliderToValue(s, fineMax), v,
              reason: 'fineMax=$fineMax value=$v slider=$s');
        }
      }
    });

    test('映射单调不减', () {
      for (final fineMax in <int>[60, 110, 150]) {
        int prev = -1;
        for (int s = 0; s <= 1000; s++) {
          final v = inavPidSliderToValue(s, fineMax);
          expect(v >= prev, isTrue, reason: 'fineMax=$fineMax s=$s');
          prev = v;
        }
      }
    });
  });

  group('区块结构', () {
    testWidgets('三张轴卡、12 根滑杆、滑杆量程 0..1000', (tester) async {
      await pumpBlock(tester, const Size(1280, 900));

      final sliders = tester.widgetList<Slider>(find.byType(Slider)).toList();
      expect(sliders.length, 12, reason: '3 轴 × P/I/D/FF');
      for (final s in sliders) {
        expect(s.min, 0);
        expect(s.max, inavPidSliderTrackMax.toDouble());
      }

      // 中文界面下的轴标题（app_zh.arb:5045-5047）
      final texts = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data)
          .whereType<String>()
          .toList();
      expect(texts.contains('横滚'), isTrue);
      expect(texts.contains('俯仰'), isTrue);
      expect(texts.contains('偏航'), isTrue);
    });

    testWidgets('轴卡底色取 pid_tuning.css:444-459', (tester) async {
      await pumpBlock(tester, const Size(1280, 900));
      final colors = tester
          .widgetList<Container>(find.byType(Container))
          .map((c) => c.color)
          .whereType<Color>()
          .toSet();
      expect(colors.contains(const Color(0xFF8ECAE6)), isTrue, reason: 'roll');
      expect(colors.contains(const Color(0xFF00B4D8)), isTrue, reason: 'pitch');
      expect(colors.contains(const Color(0xFFE9C46A)), isTrue, reason: 'yaw');
    });

    testWidgets('滑杆位置由值反推：P=10 -> 73', (tester) async {
      await pumpBlock(tester, const Size(1280, 900));
      // 第一张卡第一行（Roll/P），种子值 10，fineMax 110：
      // round(10/110*800) = 73
      final first = tester.widgetList<Slider>(find.byType(Slider)).first;
      expect(first.value, 73);
    });

    testWidgets('拖滑杆回调换算成 PID 值', (tester) async {
      int? bank;
      InavPidRow? row;
      await pumpBlock(tester, const Size(1280, 900),
          onChanged: (b, r) {
        bank = b;
        row = r;
      });

      final slider = find.byType(Slider).first;
      // 拖到最右 -> 255
      await tester.drag(slider, const Offset(2000, 0));
      await tester.pump();
      expect(bank, 0);
      expect(row?.p, 255);
    });

    testWidgets('禁用时不响应拖动', (tester) async {
      int calls = 0;
      await pumpBlock(tester, const Size(1280, 900),
          enabled: false, onChanged: (_, __) => calls++);
      final slider = tester.widget<Slider>(find.byType(Slider).first);
      expect(slider.onChanged, isNull);
      expect(calls, 0);
    });
  });

  group('三端布局无溢出', () {
    for (final size in const <Size>[
      Size(390, 844), // 手机
      Size(834, 1112), // 平板
      Size(1280, 800), // 桌面
    ]) {
      testWidgets('${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        await pumpBlock(tester, size);
        expect(tester.takeException(), isNull);
        // 每行「标签 + 数字框 + 滑杆」必须挤进可用宽度（含 8px 内边距）。
        final rowWidth = tester.getSize(find.byType(Slider).first).width;
        expect(rowWidth, greaterThan(60),
            reason: '滑杆被压得太窄说明布局溢出边缘');
      });
    }
  });
}

Matcher inBounds(int lo, int hi) => predicate<int>(
    (v) => v >= lo && v <= hi, 'in [$lo, $hi]');
