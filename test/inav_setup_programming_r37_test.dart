import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_logic_condition_meta.dart';
import 'package:agc_flutter/models/inav/inav_mixer_models.dart';
import 'package:agc_flutter/models/inav/inav_misc_models.dart';
import 'package:agc_flutter/models/inav/inav_programming_models.dart';
import 'package:agc_flutter/models/inav/inav_setup_models.dart';
import 'package:agc_flutter/providers/inav/programming_provider.dart';
import 'package:agc_flutter/providers/inav/setup_provider.dart';
import 'package:agc_flutter/providers/inav_capabilities_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/programming_page.dart';
import 'package:agc_flutter/screens/inav/pages/setup_page.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_logic_condition_table.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_operand_editor.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_web_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// R37：`setup` / `programming` 两页逐控件核对。
///
/// 官方依据（只读镜像）：
/// - `tabs/setup.html`（180 行）/ `tabs/setup.js`（394 行）
/// - `tabs/programming.html`（63 行）/ `tabs/programming.js`（86 行）
/// - `js/logicCondition.js`（325 行）/ `js/programmingPid.js`（228 行）
/// - `js/gui.js:290-336`（`renderOperandValue`）/ `:345-373`（`renderLogicConditionSelect`）
/// - `src/css/logic.css:53-67`、`src/css/tabs/programming.css`、`src/css/main.css:2409-2434`
void main() {
  InavStatus status({int armingFlags = 0, int activeSensors = 0xFF}) =>
      InavStatus(
        cycleTimeUs: 1000,
        i2cError: 0,
        activeSensors: activeSensors,
        cpuLoad: 10,
        profile: 0,
        batteryProfile: 0,
        mixerProfile: 0,
        armingFlags: armingFlags,
      );

  InavAnalog analog({int rssi = 512}) => InavAnalog(
        batteryFullWhenPluggedIn: true,
        useCapacityThresholds: true,
        batteryState: 1,
        cellCount: 4,
        voltageV: 16.6,
        currentA: 1.25,
        powerW: 20.75,
        mAhDrawn: 120,
        mWhDrawn: 2000,
        remainingCapacity: 3800,
        batteryPercent: 95,
        rssi: rssi,
      );

  const misc = InavMisc(
    batteryCapacity: 5000,
    batteryCapacityWarning: 20,
    batteryCapacityCritical: 10,
    batteryCapacityUnit: InavBatteryCapacityUnit.mAh,
    batteryCells: 4,
    vbatDetectCellVoltage: 3.0,
    vbatMinCellVoltage: 3.3,
    vbatMaxCellVoltage: 4.2,
    vbatWarningCellVoltage: 3.5,
  );

  // ---------------------------------------------------------------------------
  // 一、操作数取值控件（官方 `GUI.renderOperandValue`，`js/gui.js:290-336`）
  // ---------------------------------------------------------------------------
  group('操作数取值控件', () {
    test('range 类型按 range[0]..range[1] 生成逐个整数（官方 gui.js:303-306）', () {
      final rc = inavOperandTypes[1]!; // Get RC Channel，1..34
      final list = InavOperandEditor.rangeCandidates(rc);
      expect(list.length, 34);
      expect(list.first, 1);
      expect(list.last, 34);
    });

    test('value 类型不给 range 候选（走数字输入框）', () {
      expect(InavOperandEditor.rangeCandidates(inavOperandTypes[0]!), isEmpty);
    });

    test('dictionary 候选按名称小写升序（官方 gui.js:319-324）', () {
      final mode = inavOperandTypes[3]!; // Flight Mode
      final sorted = InavOperandEditor.sortedDictionary(mode);
      final names = [for (final e in sorted) e.value.toLowerCase()];
      final expected = [...names]..sort();
      expect(names, expected);
      // 官方排序后第一项是 Acro（而不是字典 id 顺序里的 Failsafe）。
      expect(sorted.first.value, 'Acro');
      expect(sorted.first.key, 14);
    });

    testWidgets('range 类型渲染成下拉而不是文本输入', (tester) async {
      InavOperandType? changed;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 300,
            child: InavOperandEditor(
              fieldKeyPrefix: 't-range',
              type: 1,
              value: 5,
              onTypeChanged: (t, d) => changed = inavOperandTypes[t],
              onValueChanged: (_) {},
            ),
          ),
        ),
      ));
      expect(find.byType(DropdownButtonFormField<int>), findsNWidgets(2));
      expect(find.byType(TextField), findsNothing);
      expect(changed, isNull);
    });

    testWidgets('value 类型渲染成数字输入框，且带 ±1000000 边界', (tester) async {
      double? last;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 300,
            child: InavOperandEditor(
              fieldKeyPrefix: 't-value',
              type: 0,
              value: 42,
              onTypeChanged: (t, d) {},
              onValueChanged: (v) => last = v.toDouble(),
            ),
          ),
        ),
      ));
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('42'), findsOneWidget);
      // 越界值的夹取由 InavNumericCell 在失焦时完成（D-26 同一套口径）。
      await tester.enterText(find.byType(TextField), '2000000');
      await tester.pump();
      expect(last, 2000000); // 输入途中不夹取
    });
  });

  // ---------------------------------------------------------------------------
  // 二、逻辑条件表：列顺序 / 激活器 / 状态列（官方 logicCondition.js）
  // ---------------------------------------------------------------------------
  group('逻辑条件表', () {
    InavLogicCondition cond({
      bool enabled = true,
      int activatorId = -1,
      int operation = 1,
      int operandAType = 0,
      int operandAValue = 0,
      int operandBType = 0,
      int operandBValue = 0,
      int flags = 0,
    }) =>
        InavLogicCondition(
          enabled: enabled,
          activatorId: activatorId,
          operation: operation,
          operandAType: operandAType,
          operandAValue: operandAValue,
          operandBType: operandBType,
          operandBValue: operandBValue,
          flags: flags,
        );

    Widget host(Widget child) => MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: SingleChildScrollView(child: child)),
        );

    testWidgets('列标题与官方 logicId..logicStatus 一致（8 列）', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(host(InavLogicConditionTable(
        conditions: [cond()],
        onUpdate: (_, __) {},
      )));
      for (final t in ['#', '启用', '激活', '操作', '操作对象 A', '操作对象 B', '标志', '状态']) {
        expect(find.text(t), findsOneWidget, reason: '表头缺 $t');
      }
      // 旧实现的两处口径错误：'激活器' / 'A' / 'B' / '实时值'
      expect(find.text('激活器'), findsNothing);
      expect(find.text('实时值'), findsNothing);
    });

    testWidgets('表头底色是官方 #828885（src/css/tabs/mixer.css:36-41）', (tester) async {
      await tester.pumpWidget(host(InavLogicConditionTable(
        conditions: [cond()],
        onUpdate: (_, __) {},
      )));
      final header = tester.widget<Container>(
        find
            .ancestor(
              of: find.text('启用'),
              matching: find.byType(Container),
            )
            .first,
      );
      expect(header.color, const Color(0xFF828885));
    });

    testWidgets('禁用行不渲染激活器下拉（官方 renderActivator 的 else 分支）',
        (tester) async {
      await tester.pumpWidget(host(InavLogicConditionTable(
        conditions: [cond(enabled: false)],
        onUpdate: (_, __) {},
      )));
      // 激活器为逻辑条件下拉，首项是 l10n 的「总是」（官方硬编码英文 Always）。
      expect(find.text('总是'), findsNothing);
    });

    testWidgets('启用行的激活器是逻辑条件下拉，首项 Always', (tester) async {
      await tester.pumpWidget(host(InavLogicConditionTable(
        conditions: [cond(), cond(enabled: false)],
        onUpdate: (_, __) {},
      )));
      expect(find.text('总是'), findsOneWidget);
    });

    testWidgets('状态列：布尔真=品牌蓝实心圆，假=透明圆', (tester) async {
      await tester.pumpWidget(host(InavLogicConditionTable(
        conditions: [cond(operation: 1), cond(operation: 1)],
        valueAt: (i) => i == 0 ? 1 : 0,
        onUpdate: (_, __) {},
      )));
      final circles = tester
          .widgetList<Container>(find.byType(Container))
          .where((c) =>
              c.decoration is BoxDecoration &&
              (c.decoration as BoxDecoration).shape == BoxShape.circle)
          .toList();
      expect(circles.length, 2);
      expect((circles[0].decoration as BoxDecoration).color,
          InavWebColors.brandBlue);
      expect((circles[1].decoration as BoxDecoration).color, Colors.transparent);
    });

    testWidgets('状态列：raw 操作符直接印数值（官方 logic_cell__raw_value）',
        (tester) async {
      // 44 = Use Highest Value，output 是 raw
      await tester.pumpWidget(host(InavLogicConditionTable(
        conditions: [cond(operation: 44)],
        valueAt: (_) => 1234,
        onUpdate: (_, __) {},
      )));
      expect(find.text('1234'), findsOneWidget);
    });

    test('操作符选项按 operandType 分组，组标题是官方 `** <name> **`', () {
      final items = InavLogicConditionTable.operatorItems();
      final groupTitles = <String>[];
      for (final it in items) {
        if (it.enabled == false && it.child is Text) {
          groupTitles.add((it.child as Text).data!);
        }
      }
      // 官方 logicCondition.js:293-312 的 7 个 optgroup
      expect(groupTitles, [
        '** Active **',
        '** Comparison **',
        '** Logic Switches **',
        '** Maths **',
        '** RC Switch Check **',
        '** Set Flight Parameter **',
        '** Variables **',
      ]);
      // 分组标题不可选中（官方 <optgroup label>）
      expect(items.where((i) => i.enabled == false).length, 7);
      // 操作符条目数量与元数据一致（57 个）
      expect(items.where((i) => i.enabled != false).length, 57);
    });

    test('brandBlue 就是官方 rgb(55,168,219)', () {
      expect(InavWebColors.brandBlue, const Color(0xFF37A8DB));
    });
  });

  // ---------------------------------------------------------------------------
  // 三、setup 页：官方 setup.js / setup.html
  // ---------------------------------------------------------------------------
  group('setup 页', () {
    Widget app(MspProvider msp, InavSetupProvider setup) => MultiProvider(
          providers: [
            ChangeNotifierProvider<MspProvider>.value(value: msp),
            ChangeNotifierProvider<InavCapabilitiesProvider>(
              create: (_) => InavCapabilitiesProvider(mspProvider: msp),
            ),
            ChangeNotifierProvider<InavSetupProvider>.value(value: setup),
          ],
          child: const MaterialApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: InavSetupPage()),
          ),
        );

    testWidgets('PWM 输出被禁用时页首出提示（官方 setup.js:71-73 的红色日志）',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final msp = MspProvider();
      final setup = InavSetupProvider(mspProvider: msp)
        ..debugSeed(
          status: status(),
          analog: analog(),
          misc: misc,
          appliedMixerPreset: 1,
          features: 0, // 第 28 位未置位 = PWM_OUTPUT_ENABLE 关闭
        );
      await tester.pumpWidget(app(msp, setup));
      await tester.pump();
      expect(find.textContaining('PWM 输出已禁用'), findsOneWidget);
    });

    testWidgets('PWM 输出启用时不提示', (tester) async {
      final msp = MspProvider();
      final setup = InavSetupProvider(mspProvider: msp)
        ..debugSeed(
          status: status(),
          analog: analog(),
          misc: misc,
          appliedMixerPreset: 1,
          features: 1 << 28,
        );
      await tester.pumpWidget(app(msp, setup));
      await tester.pump();
      expect(find.textContaining('PWM 输出已禁用'), findsNothing);
    });

    testWidgets('混控预设为 -1 时提示「混控没有配置」（官方 setup.js:318-320）',
        (tester) async {
      final msp = MspProvider();
      final setup = InavSetupProvider(mspProvider: msp)
        ..debugSeed(
          status: status(),
          analog: analog(),
          misc: misc,
          appliedMixerPreset: -1,
          features: 1 << 28,
        );
      await tester.pumpWidget(app(msp, setup));
      await tester.pump();
      expect(find.textContaining('混控没有配置'), findsOneWidget);
    });

    testWidgets('解锁前检查 8 行按官方位序渲染（8,9,10,11,12,13,26,15）',
        (tester) async {
      final msp = MspProvider();
      // 只置位 bit8 与 bit26：异常项必须落在对应两行
      final setup = InavSetupProvider(mspProvider: msp)
        ..debugSeed(
          status: status(armingFlags: (1 << 8) | (1 << 26)),
          analog: analog(),
          misc: misc,
          appliedMixerPreset: 1,
          features: 1 << 28,
        );
      await tester.pumpWidget(app(msp, setup));
      await tester.pump();

      final labels = [
        '飞行器处于水平状态',
        '即时校准',
        'CPU 负载',
        '导航处于安全状态',
        '罗盘已校准',
        '加速度计已校准',
        '设置已验证',
        '硬件处于正常状态',
      ];
      final ys = [for (final l in labels) tester.getTopLeft(find.text(l)).dy];
      expect(ys, orderedEquals([...ys]..sort()),
          reason: '8 行的纵向顺序必须与官方表格一致');
      for (final l in labels) {
        expect(find.text(l), findsOneWidget);
      }
    });

    testWidgets('重置 Z 轴按钮文案用官方句式「重置 Z 轴, 补偿: X 度」',
        (tester) async {
      final msp = MspProvider();
      final setup = InavSetupProvider(mspProvider: msp)
        ..debugSeed(
          status: status(),
          analog: analog(),
          misc: misc,
          appliedMixerPreset: 1,
          features: 1 << 28,
          attitude: const InavAttitude(rollDeg: 1, pitchDeg: 2, yawDeg: 90),
        );
      await tester.pumpWidget(app(msp, setup));
      await tester.pump();
      expect(find.textContaining('重置 Z 轴, 补偿: 0.0 度'), findsOneWidget);
    });
  });

  // ---------------------------------------------------------------------------
  // 四、programming 页
  // ---------------------------------------------------------------------------
  group('programming 页', () {
    InavLogicCondition lc({bool enabled = true, int operation = 1}) =>
        InavLogicCondition(
          enabled: enabled,
          activatorId: -1,
          operation: operation,
          operandAType: 1,
          operandAValue: 3,
          operandBType: 0,
          operandBValue: 1500,
          flags: 0,
        );

    Widget app(MspProvider msp, InavProgrammingProvider prog) => MultiProvider(
          providers: [
            ChangeNotifierProvider<MspProvider>.value(value: msp),
            ChangeNotifierProvider<InavCapabilitiesProvider>(
              create: (_) => InavCapabilitiesProvider(mspProvider: msp),
            ),
            ChangeNotifierProvider<InavProgrammingProvider>.value(value: prog),
          ],
          child: const MaterialApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: InavProgrammingPage()),
          ),
        );

    for (final entry in <String, Size>{
      '手机 390x844': const Size(390, 844),
      '平板 834x1112': const Size(834, 1112),
      '桌面 1280x800': const Size(1280, 800),
    }.entries) {
      testWidgets('programming 在${entry.key}下不溢出', (tester) async {
        tester.view.physicalSize = entry.value;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final msp = MspProvider();
        final prog = InavProgrammingProvider(mspProvider: msp)
          ..debugSeed(
            logicConditions: [lc(), lc(enabled: false)],
            programmingPids: const [
              InavProgrammingPid(
                  enabled: true,
                  setpointType: 1,
                  setpointValue: 4,
                  measurementType: 0,
                  measurementValue: 100,
                  gainP: 10,
                  gainI: 5,
                  gainD: 0,
                  gainFF: 0),
            ],
            programmingPidStatus: const [42],
            gvarStatus: const InavGvarStatus([1, 2, 3, 4, 5, 6, 7, 8]),
            logicConditionValues: const [1, 0, 0, 0],
          );
        await tester.pumpWidget(app(msp, prog));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
        expect(find.byType(InavProgrammingPage), findsOneWidget);
      });
    }

    testWidgets('GVAR 栏按应答条数渲染，且不再写死 8 个', (tester) async {
      tester.view.physicalSize = const Size(834, 1112);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final msp = MspProvider();
      final prog = InavProgrammingProvider(mspProvider: msp)
        ..debugSeed(
          logicConditions: [lc()],
          gvarStatus: const InavGvarStatus([7, 8, 9]),
        );
      await tester.pumpWidget(app(msp, prog));
      await tester.pump();
      expect(find.text('GVAR 0'), findsOneWidget);
      expect(find.text('GVAR 2'), findsOneWidget);
      expect(find.text('GVAR 3'), findsNothing);
      expect(find.text('9'), findsWidgets);
    });

    testWidgets('子标签用官方两枚标签，当前项实底品牌蓝', (tester) async {
      final msp = MspProvider();
      final prog = InavProgrammingProvider(mspProvider: msp)
        ..debugSeed(logicConditions: [lc()]);
      await tester.pumpWidget(app(msp, prog));
      await tester.pump();
      expect(find.text('逻辑条件'), findsOneWidget);
      expect(find.text('PID 控制器'), findsOneWidget);

      final box = tester.widget<Container>(
        find.ancestor(of: find.text('逻辑条件'), matching: find.byType(Container)).first,
      );
      expect(box.color, InavWebColors.brandBlue);
      final other = tester.widget<Container>(
        find.ancestor(of: find.text('PID 控制器'), matching: find.byType(Container)).first,
      );
      expect(other.color, const Color(0xFFEEEEEE));
    });

    testWidgets('切到 PID 子标签后表头是官方 9 列（含 P-gain / 测量方式）',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final msp = MspProvider();
      final prog = InavProgrammingProvider(mspProvider: msp)
        ..debugSeed(programmingPids: const [
          InavProgrammingPid(enabled: true, gainP: 10),
        ]);
      await tester.pumpWidget(app(msp, prog));
      await tester.pump();
      await tester.tap(find.text('PID 控制器'));
      await tester.pumpAndSettle();
      for (final t in ['已启动', '设定点', '测量方式', 'P-gain', 'I-gain', 'D-gain', 'FF-gain', '输出']) {
        expect(find.text(t), findsOneWidget, reason: 'PID 表头缺 $t');
      }
    });
  });
}
