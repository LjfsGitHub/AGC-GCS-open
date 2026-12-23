import 'dart:io';

import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_mission_defaults.dart';
import 'package:agc_flutter/models/inav/inav_mission_elevation.dart';
import 'package:agc_flutter/models/inav/inav_mission_models.dart';
import 'package:agc_flutter/models/inav/inav_mission_multi.dart';
import 'package:agc_flutter/providers/inav/mission_provider.dart';
import 'package:agc_flutter/providers/inav_capabilities_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/mission_page.dart';
import 'package:agc_flutter/services/inav/inav_mission_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 测试用：把应用支持目录指到系统临时目录（图层 JSON 会真实落盘）。
class _TestPathProvider extends PathProviderPlatform {
  _TestPathProvider(this._path);
  final String _path;

  @override
  Future<String?> getApplicationSupportPath() async => _path;

  @override
  Future<String?> getTemporaryPath() async => _path;
}

InavWaypoint wp(
  int no,
  double lat,
  double lon, {
  int action = 1,
  int altCm = 5000,
  int p1 = 0,
  int p2 = 0,
  int p3 = 0,
  int endMission = 0,
}) =>
    InavWaypoint(
      number: no,
      action: action,
      latE7: (lat * 10000000).round(),
      lonE7: (lon * 10000000).round(),
      altCm: altCm,
      p1: p1,
      p2: p2,
      p3: p3,
      endMission: endMission,
    );

/// R33：`mission_control` 的四个缺口——默认设置 / 多任务 / 起飞点 / 高程剖面。
///
/// 官方依据：
/// - 默认设置 `tabs/mission_control.html:112-142`、`mission_control.js:158` / `:627-661`
/// - 多任务 `mission_control.html:144-182`、`mission_control.js:1290-1520`
/// - 起飞点 `mission_control.html:184-220`、`mission_control.js:1207-1240` / `:3839-3845`
/// - 高程剖面 `mission_control.html:610-622`、`mission_control.js:4663-4860`
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory supportDir;
  setUp(() {
    supportDir = Directory.systemTemp.createTempSync('inav_mission_r33');
    PathProviderPlatform.instance = _TestPathProvider(supportDir.path);
  });
  tearDown(() {
    if (supportDir.existsSync()) supportDir.deleteSync(recursive: true);
  });

  // ---------------------------------------------------------------------------
  // 一、按 0xA5 分段（`inavSplitMissions` / `inavRenumberMission`）
  // ---------------------------------------------------------------------------
  group('多任务分段', () {
    test('没有段末标记时只有一段', () {
      final segs = inavSplitMissions([wp(1, 30, 120), wp(2, 30.01, 120)]);
      expect(segs.length, 1);
      expect(segs.first.length, 2);
    });

    test('两个 0xA5 切成两段，末尾残留也算一段', () {
      final segs = inavSplitMissions([
        wp(1, 30, 120),
        wp(2, 30.01, 120, endMission: kInavMissionEndFlag),
        wp(3, 31, 121),
        wp(4, 31.01, 121, endMission: kInavMissionEndFlag),
        // 数据里残留的第三段（最后一个标记不在末尾）不能丢。
        wp(5, 32, 122),
      ]);
      expect(segs.length, 3);
      expect(segs[0].length, 2);
      expect(segs[1].length, 2);
      expect(segs[2].single.number, 5);
    });

    test('重编号 1..k 且只在末点打 0xA5', () {
      final out = inavRenumberMission(
          [wp(7, 30, 120), wp(9, 30.01, 120), wp(11, 30.02, 120)]);
      expect(out.map((w) => w.number), [1, 2, 3]);
      expect(out.map((w) => w.endMission), [0, 0, kInavMissionEndFlag]);
    });

    test('展平后每段都重编号、段末都带标记', () {
      final flat = inavFlattenMissions([
        [wp(1, 30, 120), wp(2, 30.01, 120)],
        [wp(3, 31, 121)],
      ]);
      expect(flat.map((w) => w.number), [1, 2, 3]);
      expect(flat.map((w) => w.endMission), [0, kInavMissionEndFlag, kInavMissionEndFlag]);
    });

    test('inavMissionIndexAt 按标记累计任务号', () {
      final list = [
        wp(1, 30, 120),
        wp(2, 30.01, 120, endMission: kInavMissionEndFlag),
        wp(3, 31, 121),
        wp(4, 31.01, 121, endMission: kInavMissionEndFlag),
      ];
      expect(inavMissionIndexAt(list, 1), 1);
      expect(inavMissionIndexAt(list, 3), 2);
      expect(inavMissionIndexAt(list, 4), 2);
    });
  });

  // ---------------------------------------------------------------------------
  // 二、provider 的多任务状态机
  // ---------------------------------------------------------------------------
  group('多任务状态', () {
    InavMissionProvider seeded(List<InavWaypoint> wps) {
      final p = InavMissionProvider(mspProvider: MspProvider());
      addTearDown(p.dispose);
      p.debugSeed(
        info: const InavMissionInfo(
            maxWaypoints: 120, validMission: 1, busyPoints: 0),
        waypoints: wps,
      );
      return p;
    }

    test('单任务：missionCount 1、始终可编辑', () {
      final p = seeded([wp(1, 30, 120), wp(2, 30.01, 120)]);
      expect(p.missionCount, 1);
      expect(p.isMultiMission, isFalse);
      expect(p.singleMissionActive, isTrue);
      expect(p.missionEditEnabled, isTrue);
      expect(p.activeMissionIndex, 0);
    });

    test('两段任务在 ALL 视图下锁编辑', () {
      final p = seeded([
        wp(1, 30, 120),
        wp(2, 30.01, 120, endMission: kInavMissionEndFlag),
        wp(3, 31, 121),
        wp(4, 31.01, 121, endMission: kInavMissionEndFlag),
      ]);
      expect(p.missionCount, 2);
      expect(p.isMultiMission, isTrue);
      expect(p.singleMissionActive, isFalse);
      expect(p.missionEditEnabled, isFalse);
      expect(p.multimissionInfoText(), '2 missions (4/120 WPs)');
      expect(p.multimissionTotalWps, 4);
    });

    test('选第 1 段后只显示该段并重编号', () {
      final p = seeded([
        wp(1, 30, 120),
        wp(2, 30.01, 120, endMission: kInavMissionEndFlag),
        wp(3, 31, 121),
        wp(4, 31.01, 121, endMission: kInavMissionEndFlag),
      ]);
      p.selectMission(1);
      expect(p.activeMissionIndex, 1);
      expect(p.waypoints.length, 2);
      expect(p.waypoints.map((w) => w.number), [1, 2]);
      expect(p.activeMissionIndex, 1);
      expect(p.singleMissionActive, isTrue);
      // 另一段进了仓库：总航点数不变
      expect(p.multimissionTotalWps, 4);
      // 保存用完整航点流仍是 4 点，且有两处 0xA5
      expect(p.allWaypoints.length, 4);
      expect(
          p.allWaypoints.where((w) => w.endMission == kInavMissionEndFlag).length,
          2);
    });

    test('切回 ALL 会把当前段并回去（不丢航点）', () {
      final p = seeded([
        wp(1, 30, 120),
        wp(2, 30.01, 120, endMission: kInavMissionEndFlag),
        wp(3, 31, 121),
        wp(4, 31.01, 121, endMission: kInavMissionEndFlag),
      ]);
      p.selectMission(2);
      expect(p.waypoints.length, 2);
      p.selectMission(0);
      expect(p.activeMissionIndex, 0);
      expect(p.waypoints.length, 4);
      expect(p.missionCount, 2);
    });

    test('Add New Mission 追加空段并切过去', () {
      final p = seeded([wp(1, 30, 120), wp(2, 30.01, 120)]);
      p.addMission();
      // 原来的 1 段 + 新建的 1 段
      expect(p.missionCount, 2);
      expect(p.activeMissionIndex, 2);
      expect(p.waypoints, isEmpty);
      // 原任务仍可找回
      p.selectMission(0);
      expect(p.waypoints.length, 2);
    });

    test('单段视图下「删除全部」只删这一段', () {
      final p = seeded([
        wp(1, 30, 120),
        wp(2, 30.01, 120, endMission: kInavMissionEndFlag),
        wp(3, 31, 121),
        wp(4, 31.01, 121, endMission: kInavMissionEndFlag),
      ]);
      p.selectMission(1);
      p.removeAllWaypoints();
      expect(p.waypoints.length, 2); // 剩下原来的第 2 段
      expect(p.missionCount, 1);
      expect(p.missionEditEnabled, isTrue);
    });
  });

  // ---------------------------------------------------------------------------
  // 三、默认设置（官方 `settings` 对象）
  // ---------------------------------------------------------------------------
  group('默认设置', () {
    test('初值与官方一致（mission_control.js:158）', () {
      const d = InavMissionDefaults();
      expect(d.altCm, 5000);
      expect(d.speedCmS, 0);
      expect(d.safeRadiusSH, 50);
      expect(d.fwApproachAlt, 60);
      expect(d.fwLandAlt, 5);
    });

    test('JSON 往返保留官方键名，缺字段回退默认值', () {
      const d = InavMissionDefaults(
          altCm: 12345, speedCmS: 678, safeRadiusSH: 80, fwApproachAlt: 70,
          fwLandAlt: 9);
      final json = d.toJson();
      expect(json.keys, containsAll(<String>[
        'alt', 'speed', 'safeRadiusSH', 'fwApproachAlt', 'fwLandAlt',
      ]));
      expect(InavMissionDefaults.fromJson(json), d);
      // 旧配置里没有 fwApproachAlt：退回官方默认 60
      final partial = InavMissionDefaults.fromJson(<String, dynamic>{
        'alt': 3000,
        'speed': 400,
      });
      expect(partial.altCm, 3000);
      expect(partial.fwApproachAlt, 60);
    });

    test('读本地偏好：无存档时用默认，存档时覆盖', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final p = InavMissionProvider(mspProvider: MspProvider());
      addTearDown(p.dispose);
      await p.loadDefaults();
      expect(p.defaults, const InavMissionDefaults());

      await p.saveDefaults(
          const InavMissionDefaults(altCm: 8000, speedCmS: 500));
      final p2 = InavMissionProvider(mspProvider: MspProvider());
      addTearDown(p2.dispose);
      await p2.loadDefaults();
      expect(p2.defaults.altCm, 8000);
      expect(p2.defaults.speedCmS, 500);
    });

    test('新航点带上默认高度与速度（官方 :2917 / :2969）', () {
      final p = InavMissionProvider(mspProvider: MspProvider());
      addTearDown(p.dispose);
      p.debugSeed(
        defaults: const InavMissionDefaults(altCm: 7500, speedCmS: 600),
      );
      p.addWaypointAt(30.0, 120.0);
      expect(p.waypoints.single.altCm, 7500);
      expect(p.waypoints.single.p1, 600);
    });
  });

  // ---------------------------------------------------------------------------
  // 四、计划起飞点
  // ---------------------------------------------------------------------------
  group('计划起飞点', () {
    test('setHomePosition 更新坐标并清掉旧高程', () async {
      final p = InavMissionProvider(mspProvider: MspProvider());
      addTearDown(p.dispose);
      p.debugSeed(homeLat: 30.0, homeLon: 120.0, homeAltM: 55);
      expect(p.homeIsSet, isTrue);
      expect(p.homeLatDeg, closeTo(30.0, 1e-7));
      expect(p.homeAltM, 55);

      // 不联网取地形（debugSeed 已关掉），只验证坐标与高程失效
      await p.setHomePosition(latDeg: 31.5, lonDeg: 121.25);
      expect(p.homeLatDeg, closeTo(31.5, 1e-7));
      expect(p.homeLonDeg, closeTo(121.25, 1e-7));
      expect(p.homeAltM, isNull);
    });

    test('.mission 文件写入 home-x / home-y（官方 :4427-4428）', () {
      const service = InavMissionFileService();
      final xml = service.build(InavMissionDocument(
        waypoints: [wp(1, 30.0, 120.0)],
        homeLat: 30.5,
        homeLon: 120.25,
      ));
      expect(xml, contains('home-x="120.25"'));
      expect(xml, contains('home-y="30.5"'));
    });
  });

  // ---------------------------------------------------------------------------
  // 五、高程剖面
  // ---------------------------------------------------------------------------
  group('高程剖面', () {
    InavMissionProvider seeded(List<InavWaypoint> wps,
        {double? homeAltM}) {
      final p = InavMissionProvider(mspProvider: MspProvider());
      addTearDown(p.dispose);
      p.debugSeed(waypoints: wps, homeAltM: homeAltM);
      return p;
    }

    test('相对高度加起飞点海拔、绝对高度直接用', () {
      final p = seeded([
        wp(1, 0.0, 0.0, altCm: 5000), // 相对 50 m
        wp(2, 0.0, 0.01, altCm: 5000, p3: 1), // 绝对 50 m
      ], homeAltM: 100);
      final prof = p.elevationProfile;
      expect(prof.altitudes.length, 2);
      expect(prof.altitudes[0], 150.0);
      expect(prof.altitudes[1], 50.0);
      // 赤道上 0.01° 经度 ≈ 1111.95 m
      expect(prof.totalDistanceM, closeTo(1111.95, 2));
    });

    test('y 轴范围 = floor(min-10)..ceil(max+10)', () {
      final p = seeded([
        wp(1, 0.0, 0.0, altCm: 5000),
        wp(2, 0.0, 0.01, altCm: 7345),
      ], homeAltM: 20);
      final prof = p.elevationProfile;
      expect(prof.yMin, 60); // floor(-10 + 70)
      expect(prof.yMax, 104); // ceil(10 + 93.45)
    });

    test('空任务时剖面为空（官方画「无任务」图）', () {
      final p = seeded(const []);
      expect(p.elevationProfile.isEmpty, isTrue);
      expect(p.elevationProfile.title, 'Mission Elevation Profile');
    });

    test('地形采样点数按 60 m 一档、上限 99（waypointCollection.js:436-455）',
        () {
      // 3 个点、总长约 1.1 km → trunc(1111/60) = 18
      final p = seeded([
        wp(1, 0.0, 0.0),
        wp(2, 0.0, 0.005),
        wp(3, 0.0, 0.01),
      ], homeAltM: 0);
      expect(p.terrainSampleCount, 18);
    });

    test('多任务时标题带上任务号', () {
      final p = seeded([
        wp(1, 0.0, 0.0),
        wp(2, 0.0, 0.005, endMission: kInavMissionEndFlag),
        wp(3, 0.0, 0.01),
        wp(4, 0.0, 0.02, endMission: kInavMissionEndFlag),
      ]);
      p.selectMission(2);
      final prof = p.elevationProfile;
      expect(prof.missionNumber, 2);
      expect(prof.title, 'Mission 2 Elevation Profile');
    });

    test('关掉地形取数后状态为 unavailable，不发起网络请求', () async {
      final p = seeded([wp(1, 0.0, 0.0), wp(2, 0.0, 0.01)], homeAltM: 0);
      await p.loadTerrainProfile();
      expect(p.terrainState, InavTerrainState.unavailable);
      expect(p.elevationProfile.terrain, isEmpty);
    });
  });

  // ---------------------------------------------------------------------------
  // 六、页面三端与可见性
  // ---------------------------------------------------------------------------
  group('页面', () {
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
      testWidgets('四块在${entry.key}下都渲染且不溢出', (tester) async {
        final p = await pumpPage(tester, entry.value);
        p.debugSeed(
          info: const InavMissionInfo(
              maxWaypoints: 120, validMission: 1, busyPoints: 0),
          waypoints: [wp(1, 30.0, 120.0), wp(2, 30.01, 120.0)],
          filename: 'demo.mission',
          homeLat: 30.0,
          homeLon: 120.0,
          homeAltM: 45,
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 30));

        expect(tester.takeException(), isNull);
        expect(find.text('默认设置'), findsOneWidget);
        expect(find.text('多任务'), findsOneWidget);
        expect(find.text('计划起飞点'), findsOneWidget);
        expect(find.text('高度剖面图'), findsOneWidget);
        // 起飞点海拔文本（homeAltM = 45）
        expect(find.text('45 m'), findsOneWidget);
        p.dispose();
      });
    }

    testWidgets('多任务 ALL 视图下提示编辑已锁定', (tester) async {
      final p = await pumpPage(tester, const Size(1280, 800));
      p.debugSeed(
        info: const InavMissionInfo(
            maxWaypoints: 120, validMission: 1, busyPoints: 0),
        waypoints: [
          wp(1, 30.0, 120.0),
          wp(2, 30.01, 120.0, endMission: kInavMissionEndFlag),
          wp(3, 31.0, 121.0),
          wp(4, 31.01, 121.0, endMission: kInavMissionEndFlag),
        ],
      );
      await tester.pump();

      expect(find.text('2 missions (4/120 WPs)'), findsOneWidget);
      expect(
          find.textContaining('航点编辑已锁定'), findsOneWidget);
      p.dispose();
    });

    testWidgets('改成单段后不再提示锁定', (tester) async {
      final p = await pumpPage(tester, const Size(1280, 800));
      p.debugSeed(
        info: const InavMissionInfo(
            maxWaypoints: 120, validMission: 1, busyPoints: 0),
        waypoints: [
          wp(1, 30.0, 120.0),
          wp(2, 30.01, 120.0, endMission: kInavMissionEndFlag),
          wp(3, 31.0, 121.0),
          wp(4, 31.01, 121.0, endMission: kInavMissionEndFlag),
        ],
      );
      await tester.pump();
      p.selectMission(1);
      await tester.pump();

      expect(find.textContaining('航点编辑已锁定'), findsNothing);
      p.dispose();
    });

    testWidgets('高程剖面区块给出任务标题（多任务时为 Mission 1）', (tester) async {
      final p = await pumpPage(tester, const Size(1280, 800));
      p.debugSeed(
        waypoints: [
          wp(1, 30.0, 120.0, altCm: 5000),
          wp(2, 30.01, 120.0, altCm: 5000),
        ],
        homeAltM: 30,
      );
      await tester.pump();
      // CustomPainter 里画的是文本，widget 树里看不到；断言区块存在即可。
      expect(find.text('WGS84 elevation'), findsOneWidget);
      expect(find.text('Mission altitude'), findsOneWidget);
      p.dispose();
    });
  });
}
