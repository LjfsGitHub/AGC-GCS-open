import 'dart:io';

import 'package:agc_flutter/l10n/app_localizations.dart';import 'package:agc_flutter/models/inav/inav_mission_models.dart';
import 'package:agc_flutter/providers/inav/mission_provider.dart';
import 'package:agc_flutter/providers/inav_capabilities_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/mission_page.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_mission_safehome_geozone.dart';
import 'package:agc_flutter/services/inav/inav_mission_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_mission_settings_section.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';

/// 测试用：把应用支持目录指到系统临时目录，让图层 JSON 的读写可以真实落盘
/// （不装这个的话 `getApplicationSupportDirectory()` 会走 MethodChannel 卡住）。
class _TestPathProvider extends PathProviderPlatform {
  _TestPathProvider(this._path);
  final String _path;

  @override
  Future<String?> getApplicationSupportPath() async => _path;

  @override
  Future<String?> getTemporaryPath() async => _path;
}

/// 任务页「动作菜单 + 总览信息」两块（对齐官方 `tabs/mission_control.html`
/// 第 8-89 行）的布局回归与数值口径测试。
///
/// 三端尺寸必须同时成立：手机 390×844、平板 834×1112、桌面 1280×800。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory _supportDir;
  setUp(() {
    _supportDir = Directory.systemTemp.createTempSync('inav_mission_support');
    PathProviderPlatform.instance = _TestPathProvider(_supportDir.path);
  });
  tearDown(() {
    if (_supportDir.existsSync()) {
      _supportDir.deleteSync(recursive: true);
    }
  });

  InavWaypoint wp(int no, double lat, double lon,
          {int action = 1, int p1 = 0, int p2 = 0}) =>
      InavWaypoint(
        number: no,
        action: action,
        latE7: (lat * 10000000).round(),
        lonE7: (lon * 10000000).round(),
        altCm: 5000,
        p1: p1,
        p2: p2,
        p3: 0,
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
    // initState 里的 load() 在无串口环境必然失败，等它跑完再注入数据。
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
    testWidgets('任务页两块在${entry.key}下不溢出', (tester) async {
      final p = await pumpPage(tester, entry.value);
      p.debugSeed(
        info: const InavMissionInfo(
            maxWaypoints: 120, validMission: 1, busyPoints: 0),
        waypoints: [wp(1, 30.0, 120.0), wp(2, 30.01, 120.0)],
        filename: 'demo.mission',
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      // 官方第 1、2 块标题（missionActionMenuHead / missionTotalInformationHead）。
      expect(find.text('任务动作'), findsOneWidget);
      expect(find.text('任务总览'), findsOneWidget);
      // 总览四行固定出现
      expect(find.text('已载入文件名：'), findsOneWidget);
      expect(find.text('距离（米）：'), findsOneWidget);
      expect(find.text('可用航点：'), findsOneWidget);
      expect(find.text('任务有效：'), findsOneWidget);
      expect(find.text('demo.mission'), findsOneWidget);
      // 官方第 3 块：图层管理（mission_control.html:91-110）。
      expect(find.text('地图图层'), findsOneWidget);
      expect(find.text('载入 GEO 文件'), findsOneWidget);
      expect(find.text('未载入图层'), findsOneWidget);
      expect(find.text('也可以把 GEO 文件拖到地图上'), findsOneWidget);
    });
  }

  testWidgets('总览数值按官方口径：可用航点 n/m + 距离 1 位小数', (tester) async {
    final p = await pumpPage(tester, const Size(1280, 800));
    p.debugSeed(
      info: const InavMissionInfo(
          maxWaypoints: 120, validMission: 0, busyPoints: 0),
      waypoints: [wp(1, 0, 0), wp(2, 0, 0.01)],
    );
    await tester.pump();

    // 官方 `updateTotalInfo()`：max - length / max
    expect(p.availablePointsText, '118/120');
    expect(find.text('118/120'), findsOneWidget);
    expect(p.missionValid, isFalse);

    // 赤道 0.01° 经度 ≈ 1111.95m（R = 6371008.8，与 ol/sphere 同半径），
    // 官方取 1 位小数 → 1112.0
    expect(p.missionDistanceText, '1112.0');
  });

  testWidgets('未连接时距离显示 N/A、有效态为空（官方 disableMarkerEdit）',
      (tester) async {
    final p = await pumpPage(tester, const Size(1280, 800));
    // 不注入 info，模拟没有 MSP 会话
    expect(p.missionDistanceText, 'N/A');
    expect(p.missionValid, isNull);
    expect(p.availablePointsText, '0/0');
    expect(tester.takeException(), isNull);
  });

  testWidgets('无限循环 JUMP 按官方显示 -1.0', (tester) async {
    final p = await pumpPage(tester, const Size(1280, 800));
    p.debugSeed(
      info: const InavMissionInfo(
          maxWaypoints: 120, validMission: 1, busyPoints: 0),
      waypoints: [
        wp(1, 30.0, 120.0),
        wp(2, 30.01, 120.0),
        // action 6 = JUMP，p1 = 1（回跳到 1 号），p2 = -1（无限）
        wp(3, 30.02, 120.0, action: 6, p1: 1, p2: -1),
      ],
    );
    await tester.pump();
    expect(p.missionDistanceText, '-1.0');
  });

  testWidgets('围栏非法原因按官方三条给出（非逆时针/自交/高度）', (tester) async {
    final p = await pumpPage(tester, const Size(1280, 800));
    p.debugSeed(
      info: const InavMissionInfo(
          maxWaypoints: 120, validMission: 1, busyPoints: 0),
      waypoints: [wp(1, 30.0, 120.0)],
      geozones: const [
        // 面积为正 → 官方 `isCounterClockwise()` 判为非逆时针。
        // 顶点顺序影响符号：官方用 shoelace 求和 (lat_i*lon_j - lon_i*lat_j) 判 area < 0。
        InavGeozone(
          index: 0,
          type: InavGeozoneType.inclusive,
          shape: InavGeozoneShape.polygon,
          minAltitude: 100,
          maxAltitude: 50,
          seaLevelRef: 0,
          fenceAction: InavGeozoneFenceAction.none,
          vertices: [
            InavGeozoneVertex(number: 0, latE7: 300000000, lonE7: 1200000000),
            InavGeozoneVertex(number: 1, latE7: 320000000, lonE7: 1200000000),
            InavGeozoneVertex(number: 2, latE7: 310000000, lonE7: 1210000000),
          ],
          radius: 0,
        ),
      ],
    );
    await tester.pump();

    final issues = p.geozoneIssues;
    expect(issues.length, 1);
    expect(issues.first.zoneNumber, 1);
    expect(issues.first.reasons, contains('notCounterClockwise'));
    expect(issues.first.reasons, contains('minMaxAltitude'));
    // 告警两行都要出现（官方 geozoneWarning 的 infoGeozoneMissionWarning /
    // infoGeozoneInvalid 两行）
    expect(find.textContaining('检测到非法围栏', findRichText: true), findsOneWidget);
    expect(find.textContaining('已同时配置任务与围栏', findRichText: true), findsOneWidget);
  });

  testWidgets('围栏编辑块有海平面基准开关，切到 provider 的 byte 11', (tester) async {
    final p = await pumpPage(tester, const Size(1280, 800));
    p.debugSeed(
      geozones: [
        InavGeozone(
          index: 0,
          type: InavGeozoneType.exclusive,
          shape: InavGeozoneShape.circular,
          minAltitude: 0,
          maxAltitude: 0,
          seaLevelRef: 0,
          fenceAction: InavGeozoneFenceAction.none,
          vertices: [
            InavGeozoneVertex(number: 0, latE7: 300000000, lonE7: 1200000000),
          ],
          radius: 5000,
        ),
      ],
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<InavMissionProvider>.value(
        value: p,
        child: MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: InavMissionGeozoneSection(provider: p, readOnly: false),
          ),
        ),
      ),
    );
    await tester.pump();

    final toggle = find.byKey(const ValueKey('gz-sealevel-0'));
    expect(toggle, findsOneWidget);
    expect(find.text('海拔基准'), findsOneWidget);
    expect(tester.widget<Checkbox>(toggle).value, isFalse);

    await tester.tap(toggle);
    await tester.pump();
    expect(p.geozones.single.seaLevelRef, 1);
    expect(p.hasGeozoneChanges, isTrue);
  });

  group('.mission 文件（官方 mwp XML）', () {
    const service = InavMissionFileService();

    test('写出官方 XML 结构', () {
      final xml = service.build(InavMissionDocument(
        waypoints: [
          InavWaypoint(
              number: 1,
              action: 1,
              latE7: 300000000,
              lonE7: 1200000000,
              altCm: 5000,
              p1: 0,
              p2: 0,
              p3: 0,
              endMission: 0),
        ],
      ));
      expect(xml, contains('<missionitem no="1" action="WAYPOINT"'));
      expect(xml, contains('lat="30"'));
      expect(xml, contains('lon="120"'));
      // 官方 alt 单位是米（内部 cm / 100）
      expect(xml, contains('alt="50"'));
      expect(xml, contains('flag="0"'));
    });

    test('JUMP 的 parameter1 写出时 +1（官方 getP1()+1）', () {
      final xml = service.build(InavMissionDocument(
        waypoints: [
          InavWaypoint(
              number: 3,
              action: 6,
              latE7: 0,
              lonE7: 0,
              altCm: 0,
              p1: 0,
              p2: -1,
              p3: 0,
              endMission: 0),
        ],
      ));
      expect(xml, contains('action="JUMP"'));
      expect(xml, contains('parameter1="1"'));
      expect(xml, contains('parameter2="-1"'));
    });

    test('往返读写保持航点不变', () {
      const src = '''
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<mission>
\t<version value="2.3-pre8"/>
\t<mwp cx="120" cy="30" home-x="120" home-y="30" zoom="14"/>
\t<missionitem no="1" action="WAYPOINT" lat="30.1234567" lon="120.7654321" alt="50.5" parameter1="0" parameter2="0" parameter3="1" flag="0"/>
\t<missionitem no="2" action="LAND" lat="30.2" lon="120.8" alt="0" parameter1="0" parameter2="0" parameter3="0" flag="0"/>
</mission>
''';
      final doc = service.parse(src, sourceName: 'src.mission');
      expect(doc, isNotNull);
      expect(doc!.waypoints.length, 2);
      expect(doc.waypoints[0].action, 1);
      expect(doc.waypoints[0].latE7, 301234567);
      expect(doc.waypoints[0].altCm, 5050);
      expect(doc.waypoints[0].p3, 1);
      expect(doc.waypoints[1].action, 8);
      expect(doc.centerLat, 30);
      expect(doc.zoom, 14);
      expect(doc.sourceName, 'src.mission');

      final round = service.parse(service.build(doc));
      expect(round!.waypoints.length, 2);
      expect(round.waypoints[0].latE7, doc.waypoints[0].latE7);
      expect(round.waypoints[0].lonE7, doc.waypoints[0].lonE7);
      expect(round.waypoints[0].altCm, doc.waypoints[0].altCm);
    });
  });

  group('地图图层', () {
    testWidgets('导入 KML 后列表出现文件名，勾选框可切显隐、可删除', (tester) async {
      final p = await pumpPage(tester, const Size(1280, 800));

      // 真实写一个 KML 再走 importGeoLayer，验证「读文件 → 解析 → 入列」整链。
      final tmp = Directory.systemTemp.createTempSync('inav_layer_test');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final kml = File('${tmp.path}${Platform.pathSeparator}route.kml')
        ..writeAsStringSync('<kml><Placemark><LineString><coordinates>'
            '116.40,39.90 116.41,39.91</coordinates></LineString>'
            '</Placemark></kml>');

      final err = await p.importGeoLayer(kml);
      expect(err, isNull);
      expect(p.geoLayers.length, 1);
      expect(p.geoLayers.single.name, 'route.kml');
      expect(p.geoLayers.single.visible, isTrue);
      await tester.pump();

      expect(find.text('route.kml'), findsOneWidget);
      expect(find.text('未载入图层'), findsNothing);
      expect(tester.takeException(), isNull);

      p.toggleGeoLayer('route.kml');
      expect(p.geoLayers.single.visible, isFalse);
      p.removeGeoLayer('route.kml');
      expect(p.geoLayers, isEmpty);
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.text('未载入图层'), findsOneWidget);
    });

    testWidgets('解析失败返回 parseError，不污染已有图层', (tester) async {
      final p = await pumpPage(tester, const Size(390, 844));
      final tmp = Directory.systemTemp.createTempSync('inav_layer_bad');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final bad = File('${tmp.path}${Platform.pathSeparator}bad.kml')
        ..writeAsStringSync('<kml><not-geometry/></kml>');

      final err = await p.importGeoLayer(bad);
      expect(err, 'parseError');
      expect(p.geoLayers, isEmpty);
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });
  testWidgets('地图底图跟随「地图设置」的源，不再直连 OSM', (tester) async {
    final p = await pumpPage(tester, const Size(1280, 800));
    p.debugSeed(
      info: const InavMissionInfo(
          maxWaypoints: 120, validMission: 1, busyPoints: 0),
      waypoints: [wp(1, 30.0, 120.0), wp(2, 30.01, 120.0)],
      filename: 'demo.mission',
    );
    await tester.pump();
    final layers = find.byType(TileLayer);
    expect(layers, findsWidgets, reason: '任务页必须渲染底图瓦片层');
    for (var i = 0; i < layers.evaluate().length; i++) {
      final layer = tester.widget<TileLayer>(layers.at(i));
      expect(layer.urlTemplate, isNot(contains('tile.openstreetmap.org')),
          reason: '国内直连 OSM 会返回 400/超时，底图全白');
      expect(
        layer.urlTemplate,
        anyOf(contains('tianditu.gov.cn'), contains('google.com'),
            contains('autonavi.com')),
        reason: '应使用用户在地图设置里选的源',
      );
    }
  });

  testWidgets('默认设置区块在 420~491 的窄两列区间不再溢出', (tester) async {
    final p = await pumpPage(tester, const Size(1280, 800));
    for (final width in <double>[420, 460, 490, 500, 520]) {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SizedBox(
              width: width,
              child: InavMissionSettingsSection(provider: p),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull, reason: '$width 宽出现溢出');
    }
  });

}
