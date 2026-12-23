import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_mission_models.dart';
import 'package:agc_flutter/providers/inav/mission_provider.dart';
import 'package:agc_flutter/providers/inav_capabilities_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/mission_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// 官方左栏第 9 块 `#MPeditPoint`（`tabs/mission_control.html:420-604`）
/// 的结构、显隐规则与三端布局回归。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  InavWaypoint wp(int no, double lat, double lon,
          {int action = InavWpType.waypoint,
          int alt = 5000,
          int p1 = 0,
          int p2 = 0,
          int p3 = 0}) =>
      InavWaypoint(
        number: no,
        action: action,
        latE7: (lat * 10000000).round(),
        lonE7: (lon * 10000000).round(),
        altCm: alt,
        p1: p1,
        p2: p2,
        p3: p3,
        endMission: 0,
      );

  Future<InavMissionProvider> pumpPage(WidgetTester tester, Size size) async {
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
    // initState 的 load() 在无串口环境必然失败，等它落定再注入，避免被覆盖。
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
    testWidgets('航点编辑区块在${entry.key}下不溢出', (tester) async {
      final p = await pumpPage(tester, entry.value);
      p.debugSeed(
        info: const InavMissionInfo(
            maxWaypoints: 120, validMission: 1, busyPoints: 0),
        waypoints: [wp(1, 30.0, 120.0), wp(2, 30.01, 120.0)],
      );
      p.selectWaypoint(1);
      await tester.pump();

      expect(tester.takeException(), isNull);
      // 官方标题 `Edit point <n>`
      expect(find.text('编辑航点 1'), findsOneWidget);
      // 「类型」两处：编辑块的类型下拉 + 航点选项表的表头
      // （官方 `WaypointOptionAction` 的中文就是「类型」）。
      expect(find.text('类型'), findsNWidgets(2));
      // 纬度/经度在底部 Safehome 区块也有同名标签，这里只要求至少一处
      expect(find.text('纬度'), findsWidgets);
      expect(find.text('经度'), findsWidgets);
      expect(find.text('高度（cm）'), findsOneWidget);
      // 官方 `#altitudeInMeters`：5000cm → 50.0m
      expect(find.text('50.0m'), findsOneWidget);
    });
  }

  testWidgets('未选中航点时整块不渲染（官方 #MPeditPoint 默认 display:none）',
      (tester) async {
    final p = await pumpPage(tester, const Size(1280, 800));
    p.debugSeed(
      info: const InavMissionInfo(
          maxWaypoints: 120, validMission: 1, busyPoints: 0),
      waypoints: [wp(1, 30.0, 120.0)],
    );
    await tester.pump();
    expect(find.textContaining('编辑航点'), findsNothing);
  });

  testWidgets('WAYPOINT 的 P1 标签是「速度」，LAND 没有 P1/P2 但有 FW 降落段',
      (tester) async {
    final p = await pumpPage(tester, const Size(1280, 800));
    p.debugSeed(
      info: const InavMissionInfo(
          maxWaypoints: 120, validMission: 1, busyPoints: 0),
      waypoints: [wp(1, 30.0, 120.0), wp(2, 30.01, 120.0, action: InavWpType.land)],
    );
    p.selectWaypoint(1);
    await tester.pump();
    // 官方 dictOfLabelParameterPoint[1].parameter1 = 'Speed (cm/s)'
    expect(find.text('速度（cm/s）'), findsOneWidget);
    expect(find.text('固定翼降落参数'), findsNothing);

    p.selectWaypoint(2);
    await tester.pump();
    expect(find.text('速度（cm/s）'), findsNothing);
    expect(find.text('固定翼降落参数'), findsOneWidget);
    // 槽位 8 还没读到（无串口），给提示而不是空白
    expect(find.text('未读到槽位 8 的进场剖面'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('海拔基准 = P3 bit0（官方 MWNP.P3.ALT_TYPE）', (tester) async {
    final p = await pumpPage(tester, const Size(1280, 800));
    p.debugSeed(
      info: const InavMissionInfo(
          maxWaypoints: 120, validMission: 1, busyPoints: 0),
      waypoints: [wp(1, 30.0, 120.0)],
    );
    p.selectWaypoint(1);
    await tester.pump();
    expect(p.selectedWaypoint!.p3Has(InavWpP3.altType), isFalse);

    p.setSelectedP3Bit(InavWpP3.altType, true);
    await tester.pump();
    expect(p.selectedWaypoint!.p3, 1);

    // 用户动作 1~4 落在 bit1~bit4
    p.setSelectedP3Bit(InavWpP3.userAction2, true);
    await tester.pump();
    expect(p.selectedWaypoint!.p3, 1 | (1 << 2));
    expect(p.isDirty, isTrue);
  });

  test('切换类型：POI/PH_TIME/LAND 清空 P1、P2；且全局只能一个 LAND', () {
    final msp = MspProvider();
    final p = InavMissionProvider(mspProvider: msp);
    p.debugSeed(
      info: const InavMissionInfo(
          maxWaypoints: 120, validMission: 1, busyPoints: 0),
      waypoints: [
        wp(1, 30.0, 120.0, p1: 800, p2: 12),
        wp(2, 30.01, 120.0),
      ],
    );

    p.selectWaypoint(1);
    // 官方 mission_control.js:3078-3081
    expect(p.setSelectedAction(InavWpType.posHoldTime), isTrue);
    expect(p.selectedWaypoint!.p1, 0);
    expect(p.selectedWaypoint!.p2, 0);

    // 第一个落点允许
    expect(p.setSelectedAction(InavWpType.land), isTrue);
    expect(p.landWaypointNumber, 1);

    // 第二个点再设 LAND 必须被拦下（MissionPlannerOnlyOneLandWp）
    p.selectWaypoint(2);
    expect(p.setSelectedAction(InavWpType.land), isFalse);
    expect(p.selectedWaypoint!.action, InavWpType.waypoint);

    // 自己已经是 LAND 时重复设置不算冲突
    p.selectWaypoint(1);
    expect(p.setSelectedAction(InavWpType.land), isTrue);
  });

  test('JUMP 目标点不能删除（官方 MissionPlannerJumpTargetRemoval）', () {
    final p = InavMissionProvider(mspProvider: MspProvider());
    p.debugSeed(
      info: const InavMissionInfo(
          maxWaypoints: 120, validMission: 1, busyPoints: 0),
      waypoints: [
        wp(1, 30.0, 120.0),
        wp(2, 30.01, 120.0),
        // action 6 = JUMP，p1 = 1 表示回跳到 1 号点
        wp(3, 30.02, 120.0, action: InavWpType.jump, p1: 1, p2: 0),
      ],
    );
    p.selectWaypoint(1);
    expect(p.removeSelectedWaypoint(), 'jumpTarget');
    expect(p.waypoints.length, 3);

    // JUMP 点自己可以删
    p.selectWaypoint(3);
    expect(p.removeSelectedWaypoint(), isNull);
    expect(p.waypoints.length, 2);
    expect(p.selectedNumber, isNull);
  });

  testWidgets('列表里 LAND 显示为「降落」而不是 RTH（mwnp.js 口径）',
      (tester) async {
    final p = await pumpPage(tester, const Size(1280, 800));
    p.debugSeed(
      info: const InavMissionInfo(
          maxWaypoints: 120, validMission: 1, busyPoints: 0),
      waypoints: [wp(1, 30.0, 120.0, action: InavWpType.land)],
    );
    await tester.pump();
    expect(find.textContaining('动作=LAND'), findsOneWidget);
  });
}
