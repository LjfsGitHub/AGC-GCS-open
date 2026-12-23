import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_modes_constants.dart';
import 'package:agc_flutter/models/inav/inav_modes_models.dart';
import 'package:agc_flutter/providers/inav/modes_provider.dart';
import 'package:agc_flutter/providers/inav_capabilities_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/modes_page.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_aux_range_slider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 模式页（官方 `tabs/auxiliary.html`）逐控件对账。
///
/// 事实来源（只读镜像 `官方镜像/inav-configurator`）：
/// - `tabs/auxiliary.html:4-8`   → `div.note` 里的 `auxiliaryHelp` 全文；
/// - `tabs/auxiliary.html:9-14`  → `switch-toggle-unused` + `auxiliaryToggleUnused`；
/// - `tabs/auxiliary.html:32-42` → `tr.mode`：`td.info`（130×85）+ `td.ranges`；
/// - `tabs/auxiliary.html:43-62` → `div.range`：`select.channel` + Min/Max + 滑杆 + 删除；
/// - `tabs/auxiliary.html:25-27` → `div.acroEnabled`；
/// - `src/css/tabs/auxiliary.css:15-36` → 三态配色 `#37a8db` / `#104156` / `#828885`；
/// - `tabs/auxiliary.js:55-68`   → 12 个 `modeSections` 分组及其顺序；
/// - `tabs/auxiliary.js:171`     → Add Range 默认区间 `[1300, 1700]`。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  InavModeRange range(int slot, int id,
          {int aux = 0, int start = 1300, int end = 1700}) =>
      InavModeRange(
          slotIndex: slot, id: id, auxChannelIndex: aux, start: start, end: end);

  /// 8 个通道，AUX1（下标 4）= [aux1]。
  List<int> rc({int aux1 = 1000}) =>
      [1500, 1500, 1000, 1000, aux1, 1000, 1000, 1000];

  Future<InavModesProvider> pumpPage(
    WidgetTester tester,
    Size size, {
    List<InavModeRange>? ranges,
    List<int>? boxIds,
    List<int>? rcChannels,
    List<int>? boxWords,
    bool settle = true,
  }) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final msp = MspProvider();
    final provider = InavModesProvider(mspProvider: msp);
    if (ranges != null) provider.debugSeedRanges(ranges);
    provider.debugSeedLive(
        rc: rcChannels, boxWords: boxWords, boxIds: boxIds);

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<MspProvider>.value(value: msp),
        ChangeNotifierProvider<InavModesProvider>.value(value: provider),
        ChangeNotifierProvider<InavCapabilitiesProvider>(
          create: (_) => InavCapabilitiesProvider(mspProvider: msp),
        ),
      ],
      child: const MaterialApp(
        locale: Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: InavModesPage()),
      ),
    ));
    await tester.pump();
    if (settle) {
      await tester.pump(const Duration(milliseconds: 120));
    }
    // initState 里的 load() 在离线环境会失败并覆盖 _error，重新注入种子。
    if (ranges != null) provider.debugSeedRanges(ranges);
    provider.debugSeedLive(
        rc: rcChannels, boxWords: boxWords, boxIds: boxIds);
    await tester.pump();
    return provider;
  }

  Color? infoBg(WidgetTester tester, int modeId) {
    final c = tester.widget<Container>(find.byKey(ValueKey('modeinfo-$modeId')));
    final d = c.decoration;
    if (d is BoxDecoration) return d.color;
    return c.color;
  }

  group('常量与官方 flightModes.js / auxiliary.js 对齐', () {
    test('12 个模式分组，顺序与 auxiliary.js:55-68 一致', () {
      expect(modeSections.keys.toList(), <String>[
        'Arming',
        'Flight Modes',
        'Navigation Modes',
        'Flight Mode Modifiers',
        'Fixed Wing',
        'Multi-rotor',
        'OSD Modes',
        'FPV Camera Modes',
        'VTOL',
        'Beeper',
        'Gimbal',
        'Misc Modes',
      ]);
    });

    test('分组内容与官方 modeSections 逐条一致', () {
      expect(modeSections['Arming'], ['ARM', 'PREARM']);
      expect(modeSections['Flight Modes'],
          ['ANGLE', 'HORIZON', 'MANUAL', 'ANGLE HOLD']);
      expect(modeSections['Navigation Modes'], [
        'NAV COURSE HOLD',
        'NAV CRUISE',
        'NAV POSHOLD',
        'NAV RTH',
        'NAV WP',
        'GCS NAV',
      ]);
      // 官方 modeSections 里的 GIMBAL LEVEL PAN 在 flightModes.js 中不存在，
      // 排序时会被跳过，因此常量表里也不应有它。
      expect(modeSections['Gimbal'],
          ['GIMBAL LEVEL TILT', 'GIMBAL LEVEL ROLL', 'GIMBAL HEADTRACKER', 'GIMBAL CENTER']);
      expect(inavModeIdFromName('GIMBAL LEVEL PAN'), isNull);
    });

    test('模式总数 60；分组只列 59，MULTI FUNCTION 由运行时并入最后一组', () {
      final all = <String>{};
      final dup = <String>[];
      for (final names in modeSections.values) {
        for (final n in names) {
          if (!all.add(n)) dup.add(n);
        }
      }
      expect(dup, isEmpty, reason: '同一模式不应出现在两个分组');
      // 官方 modeSections 同样没有 MULTI FUNCTION（auxiliary.js:55-68），
      // 它会在 sort_modes_for_display 的收尾循环里被追加到末尾。
      expect(all.length, 59);
      expect(all.contains('MULTI FUNCTION'), isFalse);
      expect(inavModeIdFromName('MULTI FUNCTION'), 61);
      // permanentId 5 = HEADING HOLD（4 号不存在）
      expect(inavModeName(5), 'HEADING HOLD');
      expect(inavModeIdFromName('HEADING HOLD'), 5);
    });
  });

  group('页面结构', () {
    testWidgets('顶部 note 用官方 auxiliaryHelp 全文', (tester) async {
      await pumpPage(tester, const Size(1280, 900),
          ranges: [range(0, 0)], boxIds: [0, 1]);
      expect(
        find.textContaining('用范围来定义遥控器上的开关'),
        findsOneWidget,
      );
      expect(find.textContaining('记得用「保存」按钮保存设置'), findsOneWidget);
    });

    testWidgets('toolbox 复选框与文案', (tester) async {
      await pumpPage(tester, const Size(1280, 900),
          ranges: [range(0, 0)], boxIds: [0]);
      expect(find.text('隐藏未使用的模式'), findsOneWidget);
      expect(find.byType(Checkbox), findsOneWidget);
    });

    testWidgets('行由 MSP_BOXIDS 驱动：不支持的固件模式不出现', (tester) async {
      // 只报 ARM / ANGLE / PREARM 三个 box
      await pumpPage(tester, const Size(1280, 900),
          ranges: [range(0, 0)], boxIds: [0, 1, 51]);
      expect(find.text('ARM'), findsOneWidget);
      expect(find.text('ANGLE'), findsOneWidget);
      expect(find.text('PREARM'), findsOneWidget);
      // 固件没报的模式不应出现
      expect(find.text('HORIZON'), findsNothing);
      expect(find.text('NAV RTH'), findsNothing);
      // 分组标题只在有成员时出现
      expect(find.text('Arming'), findsOneWidget);
      expect(find.text('Flight Modes'), findsOneWidget);
      expect(find.text('Navigation Modes'), findsNothing);
    });

    testWidgets('range 行显示官方 Min/Max 与 CH 通道', (tester) async {
      await pumpPage(tester, const Size(1280, 900),
          ranges: [range(0, 0, start: 1300, end: 1700)],
          boxIds: [0],
          rcChannels: rc());
      expect(find.text('最小: 1300'), findsOneWidget);
      expect(find.text('最大: 1700'), findsOneWidget);
      expect(find.text('CH 5'), findsWidgets);
      expect(find.byType(InavAuxRangeSlider), findsOneWidget);
      // 官方滑杆的 9 个 pips 刻度由 painter 画，数值不进 widget 树，
      // 这里用常量断言保证与 auxiliary.js:191 一致。
      expect(InavAuxRangeSlider.pips,
          [900, 1000, 1200, 1400, 1500, 1600, 1800, 2000, 2100]);
    });

    testWidgets('未归类模式并入最后一组（官方 sort 收尾行为）', (tester) async {
      // MULTI FUNCTION(61) 不在任何 modeSections 分组里
      await pumpPage(tester, const Size(1280, 900),
          ranges: [range(0, 0)], boxIds: [0, 61]);
      expect(find.text('MULTI FUNCTION'), findsOneWidget);
      expect(find.text('Misc Modes'), findsOneWidget);
      expect(find.text('Arming'), findsOneWidget);
    });

    testWidgets('拖动右把手改变 Max（step 25）', (tester) async {
      final p = await pumpPage(tester, const Size(1280, 900),
          ranges: [range(0, 0, start: 1300, end: 1700)],
          boxIds: [0],
          rcChannels: rc());
      final rect = tester.getRect(find.byType(InavAuxRangeSlider));
      const trackLeftPad = 7.0; // handleW / 2
      final trackWidth = rect.width - 14;
      final xe = rect.left +
          trackLeftPad +
          (1700 - 900) / (2100 - 900) * trackWidth;
      await tester.dragFrom(
          Offset(xe, rect.top + 15), const Offset(40, 0));
      await tester.pump();
      expect(p.ranges.first.end, greaterThan(1700));
      // 起点不动
      expect(p.ranges.first.start, 1300);
      // 对齐到 25 的整数倍
      expect(p.ranges.first.end % 25, 0);
    });

    testWidgets('每个模式行都有 Add Range', (tester) async {
      await pumpPage(tester, const Size(1280, 900),
          ranges: [range(0, 0)], boxIds: [0, 1]);
      // ARM 有 range 仍可继续添加（官方不限条数，受空槽位限制）
      expect(find.text('添加范围'), findsNWidgets(2));
    });
  });

  group('三态配色（auxiliary.css:15-36）', () {
    testWidgets('飞控已激活 → #37a8db', (tester) async {
      await pumpPage(tester, const Size(1280, 900),
          ranges: [range(0, 0)],
          boxIds: [0],
          rcChannels: rc(aux1: 1500),
          boxWords: [1]); // ARM 的位索引 0
      expect(infoBg(tester, 0), const Color(0xFF37A8DB));
    });

    testWidgets('滑杆落在范围内但未激活 → #104156', (tester) async {
      await pumpPage(tester, const Size(1280, 900),
          ranges: [range(0, 0)],
          boxIds: [0],
          rcChannels: rc(aux1: 1500),
          boxWords: [0]);
      expect(infoBg(tester, 0), const Color(0xFF104156));
    });

    testWidgets('不在范围内 → #828885', (tester) async {
      await pumpPage(tester, const Size(1280, 900),
          ranges: [range(0, 0)],
          boxIds: [0],
          rcChannels: rc(aux1: 1000),
          boxWords: [0]);
      expect(infoBg(tester, 0), const Color(0xFF828885));
    });

    testWidgets('未配置 → #e4e4e4', (tester) async {
      await pumpPage(tester, const Size(1280, 900),
          ranges: [range(0, 0)], boxIds: [0, 1], boxWords: [1]);
      // ANGLE 没有 range → 无状态底色
      expect(infoBg(tester, 1), const Color(0xFFE4E4E4));
      // 有 range 的 ARM 即使激活也走三态
      expect(infoBg(tester, 0), const Color(0xFF37A8DB));
    });
  });

  group('ACRO 指示块（auxiliary.js:396-449）', () {
    testWidgets('没有互斥飞行模式时可用（蓝）', (tester) async {
      await pumpPage(tester, const Size(1280, 900),
          ranges: [range(0, 0)],
          boxIds: [0],
          rcChannels: rc(aux1: 1000),
          boxWords: [0]);
      expect(find.text('ACRO'), findsOneWidget);
      final c =
          tester.widget<Container>(find.byKey(const ValueKey('acro-badge')));
      expect(c.color, const Color(0xFF37A8DB));
    });

    testWidgets('ANGLE 落在范围内时不可用（灰）', (tester) async {
      await pumpPage(tester, const Size(1280, 900),
          ranges: [range(0, 0), range(1, 1)],
          boxIds: [0, 1],
          rcChannels: rc(aux1: 1500),
          boxWords: [0]);
      final c =
          tester.widget<Container>(find.byKey(const ValueKey('acro-badge')));
      expect(c.color, const Color(0xFF828885));
    });
  });

  group('隐藏未使用', () {
    testWidgets('勾选后未配置的模式行消失', (tester) async {
      final p = await pumpPage(tester, const Size(1280, 900),
          ranges: [range(0, 0)], boxIds: [0, 1, 51]);
      expect(find.text('ANGLE'), findsOneWidget);
      await tester.tap(find.byType(Checkbox));
      await tester.pump();
      expect(p.hideUnused, isTrue);
      expect(find.text('ANGLE'), findsNothing);
      expect(find.text('ARM'), findsOneWidget);
      // 只含未配置模式的分组标题一起隐藏
      expect(find.text('Flight Modes'), findsNothing);
    });

    testWidgets('没有任何已配置模式时隐藏不生效（官方 hasUsedMode 门控）',
        (tester) async {
      final p = await pumpPage(tester, const Size(1280, 900),
          ranges: const [], boxIds: [0, 1]);
      await tester.tap(find.byType(Checkbox));
      await tester.pump();
      expect(p.hideUnused, isTrue);
      expect(p.hasUsedMode, isFalse);
      expect(find.text('ARM'), findsOneWidget);
      expect(find.text('ANGLE'), findsOneWidget);
    });
  });

  group('三端适配', () {
    for (final size in const [
      Size(390, 844),
      Size(834, 1112),
      Size(1280, 800),
    ]) {
      testWidgets('${size.width.toInt()}×${size.height.toInt()} 不溢出',
          (tester) async {
        await pumpPage(tester, size,
            ranges: [range(0, 0), range(1, 1), range(2, 2)],
            boxIds: [0, 1, 2, 51],
            rcChannels: rc(aux1: 1500),
            boxWords: [1]);
        expect(tester.takeException(), isNull);
        expect(find.byType(InavAuxRangeSlider), findsNWidgets(3));
      });
    }
  });
}
