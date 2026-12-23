import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_mission_models.dart';
import 'package:agc_flutter/providers/inav/mission_provider.dart';
import 'package:agc_flutter/providers/inav_capabilities_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/mission_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// 官方「航点选项表」`table.waypointOptionsTable`
/// （`tabs/mission_control.html:493-517` / `mission_control.js:2121-2233`）。
///
/// 附加点（JUMP / SET_HEAD / RTH）不在 MSP 载荷里，官方是 `update()` 按顺序
/// 推导的（`js/waypointCollection.js:170-200`）。本文件覆盖三件事：
/// 1. 派生规则（哪些点算「选中点的附加点」、序号怎么算）；
/// 2. 增删后的整链重编号（含 JUMP 目标平移）；
/// 3. P1/P2 的 5 条校验（官方 `MissionPlanner*SettingsCheck`）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  InavWaypoint wp(int no, double lat, double lon,
          {int action = InavWpType.waypoint,
          int alt = 5000,
          int p1 = 0,
          int p2 = 0}) =>
      InavWaypoint(
        number: no,
        action: action,
        latE7: (lat * 10000000).round(),
        lonE7: (lon * 10000000).round(),
        altCm: alt,
        p1: p1,
        p2: p2,
        p3: 0,
        endMission: 0,
      );

  InavMissionProvider seeded(List<InavWaypoint> list) {
    final p = InavMissionProvider(mspProvider: MspProvider());
    p.debugSeed(
      info: const InavMissionInfo(
          maxWaypoints: 120, validMission: 1, busyPoints: 0),
      waypoints: list,
    );
    return p;
  }

  group('附加点派生', () {
    test('只把紧跟父点的 JUMP/SET_HEAD/RTH 算作选项，序号 0 基递增', () {
      final p = seeded([
        wp(1, 30.0, 120.0),
        wp(2, 0, 0, action: InavWpType.jump, p1: 1),
        wp(3, 0, 0, action: InavWpType.setHead, p1: 90),
        wp(4, 30.01, 120.0),
        // 4 号点后面还有一个 RTH，属于 4 而不是 1
        wp(5, 0, 0, action: InavWpType.rth, p1: 1),
      ]);
      p.selectWaypoint(1);
      final opts = p.selectedOptions;
      expect(opts.map((o) => o.waypoint.number), [2, 3]);
      expect(opts.map((o) => o.index), [0, 1]);

      p.selectWaypoint(4);
      expect(p.selectedOptions.map((o) => o.waypoint.number), [5]);
    });

    test('选中附加点本身时没有选项子表（官方 selectedMarker 只会是普通点）', () {
      final p = seeded([
        wp(1, 30.0, 120.0),
        wp(2, 0, 0, action: InavWpType.jump, p1: 1),
        wp(3, 0, 0, action: InavWpType.setHead, p1: 90),
      ]);
      p.selectWaypoint(2);
      expect(p.selectedOptions, isEmpty);
    });

    test('JUMP 的 P1 存绝对编号，界面显示「第几个非附加点」', () {
      final p = seeded([
        wp(1, 30.0, 120.0),
        wp(2, 0, 0, action: InavWpType.jump, p1: 4),
        wp(3, 0, 0, action: InavWpType.rth, p1: 1),
        wp(4, 30.02, 120.0),
      ]);
      final jump = p.waypoints[1];
      // 非附加点 = [1, 4]，4 号是第 2 个 → 显示 2
      expect(p.optionP1Display(jump), 2);
      expect(p.jumpIndexFor(4), 1);
      expect(p.jumpTargetNumber(1), 4);
    });
  });

  group('增删附加点的整链重编号', () {
    test('addOptionPoint 插在父点（及其已有附加点）之后，后续编号与 JUMP 目标一起平移',
        () {
      final p = seeded([
        wp(1, 30.0, 120.0),
        wp(2, 0, 0, action: InavWpType.jump, p1: 3),
        wp(3, 30.01, 120.0),
      ]);
      p.selectWaypoint(1);
      // 父点 1 已有 1 个附加点 → 新点编号 = 1 + 1 + 1 = 3
      expect(p.addOptionPoint(), 3);

      expect(p.waypoints.map((w) => w.number), [1, 2, 3, 4]);
      // 原 3 号点变 4 号；原 JUMP 的目标从 3 跟着挪到 4，仍指向同一个物理点
      expect(p.waypoints[2].action, InavWpType.jump);
      expect(p.waypoints[3].action, InavWpType.waypoint);
      expect(p.waypoints[1].p1, 4);
      expect(p.isDirty, isTrue);

      // 新点归到父点下，序号排在已有附加点之后
      expect(p.selectedOptions.map((o) => o.index), [0, 1]);
      expect(p.selectedOptions.last.waypoint.number, 3);
    });

    test('removeOptionPoint 把编号与 JUMP 目标一起收回', () {
      final p = seeded([
        wp(1, 30.0, 120.0),
        wp(2, 0, 0, action: InavWpType.jump, p1: 4),
        wp(3, 0, 0, action: InavWpType.jump, p1: 1),
        wp(4, 30.02, 120.0),
      ]);
      p.selectWaypoint(1);
      p.removeOptionPoint(3);

      expect(p.waypoints.map((w) => w.number), [1, 2, 3]);
      expect(p.waypoints[2].action, InavWpType.waypoint);
      // 原 p1 = 4 指向被删点之后的点，收到 3
      expect(p.waypoints[1].p1, 3);
      expect(p.selectedOptions.length, 1);
    });

    test('普通点不能被 removeOptionPoint 删掉（只处理附加点）', () {
      final p = seeded([wp(1, 30.0, 120.0), wp(2, 30.01, 120.0)]);
      p.removeOptionPoint(2);
      expect(p.waypoints.length, 2);
    });
  });

  group('P1 / P2 校验（mission_control.js:2179-2223）', () {
    test('SET_HEAD：>=360 或 <-1 强制 -1', () {
      final p = seeded([
        wp(1, 30.0, 120.0),
        wp(2, 0, 0, action: InavWpType.setHead, p1: 90),
      ]);
      expect(p.setOptionP1(2, 400), 'head');
      expect(p.waypoints[1].p1, -1);
      // -1 本身合法（表示不使用朝向）
      expect(p.setOptionP1(2, -1), isNull);
      expect(p.waypoints[1].p1, -1);
      expect(p.setOptionP1(2, 180), isNull);
      expect(p.waypoints[1].p1, 180);
    });

    test('RTH：只允许 0/1，其余强制 0', () {
      final p = seeded([
        wp(1, 30.0, 120.0),
        wp(2, 0, 0, action: InavWpType.rth, p1: 1),
      ]);
      expect(p.setOptionP1(2, 5), 'rth');
      expect(p.waypoints[1].p1, 0);
      expect(p.setOptionP1(2, 1), isNull);
      expect(p.waypoints[1].p1, 1);
    });

    test('JUMP：目标越界强制第 1 个航点', () {
      final p = seeded([
        wp(1, 30.0, 120.0),
        wp(2, 0, 0, action: InavWpType.jump, p1: 1),
        wp(3, 30.01, 120.0),
      ]);
      // 非附加点只有 2 个，填 9 越界
      expect(p.setOptionP1(2, 9), 'jump');
      expect(p.waypoints[1].p1, 1);
      // 合法值：第 2 个非附加点 = 3 号
      expect(p.setOptionP1(2, 2), isNull);
      expect(p.waypoints[1].p1, 3);
    });

    test('JUMP：不能跳到 POI', () {
      final p = seeded([
        wp(1, 30.0, 120.0),
        wp(2, 0, 0, action: InavWpType.jump, p1: 1),
        wp(3, 30.01, 120.0),
        wp(4, 30.02, 120.0, action: InavWpType.setPoi),
      ]);
      // 第 3 个非附加点是 POI（官方 MissionPlannerJump3SettingsCheck）
      expect(p.setOptionP1(2, 3), 'jumpPoi');
      expect(p.waypoints[1].p1, 1);
    });

    test('JUMP 的 P2：重复次数 >10 或 <-1 强制 0，-1 保留（无限循环）', () {
      final p = seeded([
        wp(1, 30.0, 120.0),
        wp(2, 0, 0, action: InavWpType.jump, p1: 1, p2: 3),
      ]);
      expect(p.setOptionP2(2, 11), 'jump2');
      expect(p.waypoints[1].p2, 0);
      expect(p.setOptionP2(2, -1), isNull);
      expect(p.waypoints[1].p2, -1);
      expect(p.setOptionP2(2, 5), isNull);
      expect(p.waypoints[1].p2, 5);
    });

    test('改类型时 P1 被覆盖：JUMP → 1，其余 → 0（mission_control.js:2151-2175）',
        () {
      final p = seeded([
        wp(1, 30.0, 120.0),
        wp(2, 0, 0, action: InavWpType.setHead, p1: 270),
      ]);
      p.setOptionAction(2, InavWpType.jump);
      expect(p.waypoints[1].action, InavWpType.jump);
      expect(p.waypoints[1].p1, 1);

      p.setOptionAction(2, InavWpType.rth);
      expect(p.waypoints[1].p1, 0);
    });
  });

  group('三端布局', () {
    Future<InavMissionProvider> pumpPage(
        WidgetTester tester, Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final msp = MspProvider();
      final provider = InavMissionProvider(mspProvider: msp);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<MspProvider>.value(value: msp),
            ChangeNotifierProvider<InavMissionProvider>.value(value: provider),
            ChangeNotifierProvider<InavCapabilitiesProvider>(
              create: (_) => InavCapabilitiesProvider(mspProvider: msp),
            ),
          ],
          child: const MaterialApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: InavMissionPage()),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      return provider;
    }

    const sizes = <String, Size>{
      '手机 390x844': Size(390, 844),
      '平板 834x1112': Size(834, 1112),
      '桌面 1280x800': Size(1280, 800),
    };

    for (final entry in sizes.entries) {
      testWidgets('航点选项表在${entry.key}下不溢出', (tester) async {
        final p = await pumpPage(tester, entry.value);
        p.debugSeed(
          info: const InavMissionInfo(
              maxWaypoints: 120, validMission: 1, busyPoints: 0),
          waypoints: [
            wp(1, 30.0, 120.0),
            wp(2, 0, 0, action: InavWpType.jump, p1: 1, p2: 2),
            wp(3, 0, 0, action: InavWpType.setHead, p1: 90),
            wp(4, 30.01, 120.0),
          ],
        );
        p.selectWaypoint(1);
        await tester.pump();

        expect(tester.takeException(), isNull);
        // 官方 thead：`#` / `类型` / `P1` / `P2`
        expect(find.text('#'), findsOneWidget);
        expect(find.text('P1'), findsOneWidget);
        expect(find.text('P2'), findsOneWidget);
        // 两行选项：序号 1、2
        expect(find.text('1'), findsWidgets);
        expect(find.text('2'), findsWidgets);
        expect(find.byTooltip('添加选项'), findsOneWidget);
        expect(find.byTooltip('删除选项'), findsNWidgets(2));
      });
    }

    testWidgets('点「添加选项」在父点后追加一个 JUMP', (tester) async {
      final p = await pumpPage(tester, const Size(1280, 800));
      p.debugSeed(
        info: const InavMissionInfo(
            maxWaypoints: 120, validMission: 1, busyPoints: 0),
        waypoints: [wp(1, 30.0, 120.0), wp(2, 30.01, 120.0)],
      );
      p.selectWaypoint(1);
      await tester.pump();

      // 左栏在 1280×800 下已超过一屏（动作菜单 + 总览 + 图层 + 编辑块），
      // 先把按钮滚进视口再点，否则 tap 会落在视口外。
      await tester.ensureVisible(find.byTooltip('添加选项'));
      await tester.pump();
      await tester.tap(find.byTooltip('添加选项'));
      await tester.pump();
      await tester.pump();

      expect(p.waypoints.length, 3);
      expect(p.waypoints[1].action, InavWpType.jump);
      expect(p.waypoints[2].action, InavWpType.waypoint);
      expect(p.selectedOptions.length, 1);
      expect(tester.takeException(), isNull);
    });
  });
}
