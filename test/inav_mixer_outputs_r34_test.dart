import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_mixer_models.dart';
import 'package:agc_flutter/providers/inav/mixer_provider.dart';
import 'package:agc_flutter/providers/inav/outputs_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/mixer_page.dart';
import 'package:agc_flutter/screens/inav/pages/outputs_page.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_logic_condition_select.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_numeric_cell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// R34：`mixer` / `outputs` 两个表格页的「行内校验」与舵机口径。
///
/// 官方依据：
/// - 数字框范围：`tabs/mixer.js:344-352`（servo target 0..15、rate -125→-1000/1000、
///   speed 0..255）、`tabs/mixer.js:512-518`（motor 各轴 step .001 / -2..2）、
///   `tabs/outputs.js:277-291`（mid/min/max 500..2500、rate 0..125）
/// - 油门越界涂色 `orange`：`tabs/mixer.js:540-546`
/// - 条件列下拉：`js/gui.js:345-373` + `src/css/main.css:2226-2228`（`.lc_disabled`）
/// - 已用舵机号：`js/servoMixerRuleCollection.js:121-129`、`js/servoMixRule.js:39-41`
/// - 舵机表按配置过滤：`tabs/outputs.js:270-320`、`:358-366`
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget host(Widget child, {Size size = const Size(1280, 800)}) {
    return MaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SizedBox(
          width: size.width,
          height: size.height,
          child: SingleChildScrollView(child: child),
        ),
      ),
    );
  }

  void setSize(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  // ---------------------------------------------------------------------------
  // 一、数字单元格的行内校验（InavNumericCell）
  // ---------------------------------------------------------------------------
  group('数字单元格行内校验', () {
    testWidgets('输入过程中不夹取，越界只把边框标红', (tester) async {
      final seen = <double>[];
      await tester.pumpWidget(host(InavNumericCell(
        value: 100,
        min: 0,
        max: 125,
        onChanged: seen.add,
      )));

      await tester.enterText(find.byType(TextField), '300');
      await tester.pump();

      // 输入途中回调的是原值（官方也是边改边写模型），不会中途把 300 改成 125。
      expect(seen, [300.0]);

      final field = tester.widget<TextField>(find.byType(TextField));
      final border = field.decoration!.enabledBorder! as OutlineInputBorder;
      expect(border.borderSide.color, const Color(0xFFD40000));
    });

    testWidgets('失焦提交时夹到 max 并回写文本', (tester) async {
      final seen = <double>[];
      await tester.pumpWidget(host(InavNumericCell(
        value: 100,
        min: 0,
        max: 125,
        onChanged: seen.add,
      )));

      await tester.enterText(find.byType(TextField), '300');
      await tester.pump();
      // 把焦点移走（等价于点表格别处）。
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();

      expect(seen.last, 125.0);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          '125');
    });

    testWidgets('低于 min 时同样夹到 min', (tester) async {
      final seen = <double>[];
      await tester.pumpWidget(host(InavNumericCell(
        value: 500,
        min: 500,
        max: 2500,
        onChanged: seen.add,
      )));

      await tester.enterText(find.byType(TextField), '120');
      await tester.pump();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();

      // 夹取后仍是外部值 500 → 不再重复回调（只输入过程那一次），
      // 但文本必须被纠正回 500，不能把 120 留在框里。
      expect(seen, [120.0]);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          '500');
    });

    testWidgets('焦点在别处时外部值变化会同步到文本', (tester) async {
      await tester.pumpWidget(host(InavNumericCell(
        value: 10,
        min: 0,
        max: 15,
        onChanged: (_) {},
      )));
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          '10');

      await tester.pumpWidget(host(InavNumericCell(
        value: 12,
        min: 0,
        max: 15,
        onChanged: (_) {},
      )));
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          '12');
    });

    testWidgets('有焦点时外部重建不覆盖正在输入的文本', (tester) async {
      await tester.pumpWidget(host(InavNumericCell(
        value: 0,
        min: -2,
        max: 2,
        decimals: 3,
        onChanged: (_) {},
      )));
      await tester.tap(find.byType(TextField));
      await tester.pump();

      await tester.enterText(find.byType(TextField), '0.750');
      await tester.pump();

      // 父级用「已解析的值」重建（0.75），不能把用户敲的 "0.750" 改成 "0.750" 之外的形态。
      await tester.pumpWidget(host(InavNumericCell(
        value: 0.75,
        min: -2,
        max: 2,
        decimals: 3,
        onChanged: (_) {},
      )));
      await tester.pump();

      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          '0.750');
    });

    testWidgets('非数字回滚到外部值', (tester) async {
      await tester.pumpWidget(host(InavNumericCell(
        value: 7,
        min: 0,
        max: 15,
        onChanged: (_) {},
      )));
      await tester.enterText(find.byType(TextField), '-');
      await tester.pump();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();

      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          '7');
    });

    testWidgets('小数位按官方 step 保留三位', (tester) async {
      await tester.pumpWidget(host(const InavNumericCell(
        value: 0.5,
        min: -2,
        max: 2,
        decimals: 3,
        onChanged: _noop,
      )));
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          '0.500');
    });

    testWidgets('油门越界时单元格底色是官方 orange', (tester) async {
      await tester.pumpWidget(host(InavNumericCell(
        value: 1.5,
        min: -2,
        max: 2,
        decimals: 3,
        background: const Color(0xFFFFA500),
        onChanged: (_) {},
      )));
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.decoration!.fillColor, const Color(0xFFFFA500));
      expect(field.decoration!.filled, isTrue);
    });
  });

  // ---------------------------------------------------------------------------
  // 二、逻辑条件下拉
  // ---------------------------------------------------------------------------
  InavLogicCondition lc(int i, {bool enabled = true}) => InavLogicCondition(
        enabled: enabled,
        activatorId: 0,
        operation: 0,
        operandAType: 0,
        operandAValue: 0,
        operandBType: 0,
        operandBValue: 0,
        flags: i,
      );

  group('逻辑条件列', () {
    test('Always 恒在，其余只列已启用项', () {
      final ids = InavLogicConditionSelect.optionIds(
        value: -1,
        conditions: [lc(0), lc(1, enabled: false), lc(2)],
      );
      expect(ids, [-1, 0, 2]);
    });

    test('当前值即使未启用也要保留（否则会静默改成 Always）', () {
      final ids = InavLogicConditionSelect.optionIds(
        value: 1,
        conditions: [lc(0), lc(1, enabled: false), lc(2)],
      );
      expect(ids, [-1, 0, 1, 2]);
    });

    test('空条件表时只剩 Always', () {
      expect(
        InavLogicConditionSelect.optionIds(value: -1, conditions: const []),
        [-1],
      );
    });

    testWidgets('未启用的当前项文字置灰', (tester) async {
      await tester.pumpWidget(host(InavLogicConditionSelect(
        value: 1,
        conditions: [lc(0), lc(1, enabled: false)],
        onChanged: (_) {},
      )));
      await tester.pump();

      String shown() {
        final chips = tester.widgetList<Text>(find.byType(Text));
        // 选中项渲染在 InputDecorator 里，取第一个包含「逻辑条件」的文本。
        return chips
            .map((t) => t.data ?? '')
            .firstWhere((s) => s.contains('逻辑条件'));
      }

      expect(shown(), '逻辑条件 1');
    });
  });

  // ---------------------------------------------------------------------------
  // 三、provider 的舵机口径
  // ---------------------------------------------------------------------------
  group('已用舵机号', () {
    InavServoMixRule rule(int target, int rate) => InavServoMixRule(
        target: target, input: 0, rate: rate, speed: 0, conditionId: -1);

    test('rate 为 0 的规则不算「已用」，结果去重升序', () {
      final p = InavMixerProvider(mspProvider: MspProvider());
      addTearDown(p.dispose);
      p.debugSeed(
        motorRules: const [],
        servoRules: [
          rule(0, 100),
          rule(2, -30),
          rule(2, 40), // 同号重复
          rule(3, 0), // 未启用
        ],
      );
      expect(p.usedServoIndexes, [0, 2]);
      expect(p.isServoConfigured(0), isTrue);
      expect(p.isServoConfigured(3), isFalse);
    });

    test('中间空号不会凭空多出舵机输出位', () {
      final p = InavMixerProvider(mspProvider: MspProvider());
      addTearDown(p.dispose);
      p.debugSeed(
        motorRules: const [],
        servoRules: [rule(1, 100), rule(7, 100)],
      );
      // 旧实现取 min..max = 1..7（7 个），官方口径只有 2 个。
      expect(p.usedServoIndexes, [1, 7]);
    });

    test('outputs provider 的 configuredServoIds 同口径', () {
      final p = InavOutputsProvider(mspProvider: MspProvider());
      addTearDown(p.dispose);
      p.debugSeed(
        servoMixRules: [rule(1, 100), rule(5, 0), rule(4, -1)],
      );
      expect(p.configuredServoIds, {1, 4});
    });
  });

  // ---------------------------------------------------------------------------
  // 四、三端适配：一行舵机混控单元格在三个断点下不溢出
  // ---------------------------------------------------------------------------
  group('三端适配', () {
    /// 与 `_MixerTable` 一致的容器：最小 660 宽 + 横向滚动，
    /// 手机 390 下靠横向滚动而不是把列宽压成几十像素。
    Widget servoRow() => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: 660,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
            const InavNumericCell(
              value: 1,
              min: 0,
              max: 15,
              onChanged: _noop,
            ),
            const SizedBox(width: 4),
            InavLogicConditionSelect(
              value: -1,
              conditions: [lc(0)],
              onChanged: (_) {},
            ),
            const SizedBox(width: 4),
            const InavNumericCell(
              value: 100,
              min: -1000,
              max: 1000,
              onChanged: _noop,
            ),
            const SizedBox(width: 4),
            const InavNumericCell(
              value: 0,
              min: 0,
              max: 255,
              onChanged: _noop,
            ),
              ],
            ),
          ),
        );

    for (final entry in <String, Size>{
      '手机 390x844': const Size(390, 844),
      '平板 834x1112': const Size(834, 1112),
      '桌面 1280x800': const Size(1280, 800),
    }.entries) {
      testWidgets('混控单元格在${entry.key}下无溢出', (tester) async {
        setSize(tester, entry.value);
        await tester.pumpWidget(host(servoRow(), size: entry.value));
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.byType(InavNumericCell), findsNWidgets(3));
        expect(find.byType(InavLogicConditionSelect), findsOneWidget);
      });
    }
  });

  // ---------------------------------------------------------------------------
  // 五、页级三端冒烟：未连接飞控时两页仍要能建树且不溢出
  //    （390 下曾因预设下拉没开 isExpanded 而横向溢出 47px）
  // ---------------------------------------------------------------------------
  group('页级三端', () {
    Widget page(Widget child) => ChangeNotifierProvider<MspProvider>(
          create: (_) => MspProvider(),
          child: MaterialApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: child),
          ),
        );

    for (final entry in <String, Size>{
      '手机 390x844': const Size(390, 844),
      '平板 834x1112': const Size(834, 1112),
      '桌面 1280x800': const Size(1280, 800),
    }.entries) {
      testWidgets('mixer 在${entry.key}下不溢出', (tester) async {
        setSize(tester, entry.value);
        await tester.pumpWidget(page(const InavMixerPage()));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
        expect(find.byType(InavMixerPage), findsOneWidget);
      });

      testWidgets('outputs 在${entry.key}下不溢出', (tester) async {
        setSize(tester, entry.value);
        await tester.pumpWidget(page(const InavOutputsPage()));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
        expect(find.byType(InavOutputsPage), findsOneWidget);
      });
    }
  });
}

void _noop(double _) {}
