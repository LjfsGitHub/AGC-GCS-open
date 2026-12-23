import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_js_examples.dart';
import 'package:agc_flutter/models/inav/inav_sitl_models.dart';
import 'package:agc_flutter/providers/inav/programming_provider.dart';
import 'package:agc_flutter/providers/inav/sitl_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/firmware_flasher_page.dart';
import 'package:agc_flutter/screens/inav/pages/javascript_programming_page.dart';
import 'package:agc_flutter/screens/inav/pages/landing_page.dart';
import 'package:agc_flutter/screens/inav/pages/options_page.dart';
import 'package:agc_flutter/screens/inav/pages/sitl_page.dart';
import 'package:agc_flutter/services/inav/inav_local_options.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 整页缺失补全（landing / options / sitl / javascript_programming /
/// firmware_flasher）的三端布局回归 + 关键模型单测。
///
/// 硬约束：这三个尺寸必须无溢出 —— 390×844（手机）、834×1112（平板）、
/// 1280×800（桌面）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  const sizes = <String, Size>{
    '手机 390x844': Size(390, 844),
    '平板 834x1112': Size(834, 1112),
    '桌面 1280x800': Size(1280, 800),
  };

  Future<void> pumpPage(WidgetTester tester, Size size, Widget page) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: page),
    ));
    // 两帧：postFrameCallback 里的偏好同步会触发一次重建。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  group('landing 页三端布局', () {
    for (final e in sizes.entries) {
      testWidgets('欢迎页在${e.key}下不溢出', (tester) async {
        await pumpPage(tester, e.value, const InavLandingPage());
        expect(tester.takeException(), isNull);
        expect(find.text('INAV'), findsOneWidget);
      });
    }

    testWidgets('社区链接与两栏文案齐全', (tester) async {
      await pumpPage(tester, const Size(1280, 800), const InavLandingPage());
      expect(find.text('Discord 服务器'), findsOneWidget);
      expect(find.text('Facebook 群组'), findsOneWidget);
      expect(find.text('固件与驱动'), findsOneWidget);
      expect(find.text('参与贡献'), findsOneWidget);
    });
  });

  group('options 页三端布局', () {
    Widget build() => ChangeNotifierProvider<InavLocalOptions>(
          create: (_) => InavLocalOptions()..load(),
          child: const InavOptionsPage(),
        );

    for (final e in sizes.entries) {
      testWidgets('选项页在${e.key}下不溢出', (tester) async {
        await pumpPage(tester, e.value, build());
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('四个有标题区块 + 两个无标题区块的控件都在', (tester) async {
      await pumpPage(tester, const Size(1280, 800), build());
      // 官方 4 个 titlebar
      expect(find.text('界面渲染选项'), findsOneWidget);
      expect(find.text('演示模式'), findsOneWidget);
      expect(find.text('维护'), findsOneWidget);
      expect(find.text('GPS 选项'), findsOneWidget);
      // 无标题区块里的控件
      expect(find.text('语言'), findsOneWidget);
      expect(find.text('地图源'), findsOneWidget);
      expect(find.text('MapProxy 地址'), findsOneWidget);
    });

    testWidgets('偏好写入后内存态同步', (tester) async {
      final o = InavLocalOptions();
      await o.load();
      await o.setMapProvider('mapproxy');
      await o.setUnitType('metric');
      expect(o.mapProvider, 'mapproxy');
      expect(o.unitType, 'metric');
      // 非法值不写入
      await o.setUnitType('bogus');
      expect(o.unitType, 'metric');
      await o.resetAll();
      expect(o.mapProvider, 'osm');
      expect(o.unitType, 'none');
    });
  });

  group('sitl 页三端布局', () {
    Widget build() => ChangeNotifierProvider<InavSitlProvider>(
          create: (_) => InavSitlProvider()..load(),
          child: const InavSitlPage(),
        );

    for (final e in sizes.entries) {
      testWidgets('SITL 页在${e.key}下不溢出', (tester) async {
        await pumpPage(tester, e.value, build());
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('五个区块齐全', (tester) async {
      await pumpPage(tester, const Size(1280, 800), build());
      expect(find.text('SITL 档案'), findsOneWidget);
      expect(find.text('SITL 选项'), findsOneWidget);
      expect(find.text('日志'), findsOneWidget);
      expect(find.text('通道映射'), findsOneWidget);
      expect(find.text('串口接收机'), findsOneWidget);
    });
  });

  group('javascript_programming 页三端布局', () {
    Widget build() => ChangeNotifierProvider(
          create: (_) => InavProgrammingProvider(mspProvider: MspProvider()),
          child: const InavJsProgrammingPage(),
        );

    for (final e in sizes.entries) {
      testWidgets('JS 编程页在${e.key}下不溢出', (tester) async {
        await pumpPage(tester, e.value, build());
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('四个区块齐全且保存按钮置灰', (tester) async {
      await pumpPage(tester, const Size(1280, 800), build());
      expect(find.text('JavaScript编程'), findsWidgets);
      expect(find.text('JavaScript编辑器'), findsOneWidget);
      expect(find.text('INAV逻辑条件输出'), findsOneWidget);
      expect(find.text('API参考和示例'), findsOneWidget);
      expect(find.text('0/64 LCs'), findsOneWidget);

      final save = tester.widget<OutlinedButton>(
        find.ancestor(
          of: find.text('保存到FC'),
          matching: find.byType(OutlinedButton),
        ),
      );
      expect(save.onPressed, isNull, reason: '转译器未移植，不允许写飞控');
    });

    testWidgets('转译做结构检查：花括号不配对被判错', (tester) async {
      await pumpPage(tester, const Size(1280, 800), build());
      await tester.enterText(
        find.byType(TextField).first,
        'if (inav.flight.homeDistance > 100) {',
      );
      await tester.tap(find.text('转译为INAV'));
      await tester.pump();
      expect(find.textContaining('花括号不配对'), findsOneWidget);
    });

    testWidgets('转译统计 if 块数量并给出结构预览', (tester) async {
      await pumpPage(tester, const Size(1280, 800), build());
      await tester.enterText(
        find.byType(TextField).first,
        'if (a > 1) { x = 1; }\nif (b < 2) { y = 2; }',
      );
      await tester.tap(find.text('转译为INAV'));
      await tester.pump();
      expect(find.text('2/64 LCs'), findsOneWidget);
      expect(find.textContaining('识别到 2 个条件块'), findsOneWidget);
    });
  });

  group('firmware_flasher 页三端布局', () {
    for (final e in sizes.entries) {
      testWidgets('固件页在${e.key}下不溢出', (tester) async {
        await pumpPage(tester, e.value, const InavFirmwareFlasherPage());
        expect(tester.takeException(), isNull);
        expect(find.textContaining('刷写会清除'), findsOneWidget);
      });
    }
  });

  group('SITL 模型', () {
    test('chanmap 参数格式与官方一致', () {
      // 官方 [1,15,13,16] → M01-01,M03-02,S01-03,M04-04（>12 走 S 前缀）
      // 官方 `sitl.js:212`：ch > 12 走 S 前缀（S03 = 通道 15）
      expect(inavSitlChannelMapArg(const [1, 15, 13, 16]),
          'M01-01,S03-02,S01-03,S04-04');
      // 0 表示未映射，直接跳过
      expect(inavSitlChannelMapArg(const [1, 0, 14]), 'M01-01,S02-03');
      expect(inavSitlChannelMapArg(const []), '');
    });

    test('内置三个标准档案不可删且通道数正确', () {
      expect(inavSitlStdProfiles.length, 3);
      expect(inavSitlStdProfiles.every((p) => p.isStdProfile), isTrue);
      expect(inavSitlStdProfiles[2].channelMap.length, 12);
      expect(inavSitlStdProfiles[0].channelMap, [1, 15, 13, 16]);
    });

    test('profile JSON 往返不丢字段', () {
      const p = InavSitlProfile(
        name: 'mine',
        sim: 'RealFlight',
        eepromFileName: 'mine.bin',
        simEnabled: true,
        port: 18083,
        useImu: true,
        channelMap: [1, 2, 3],
        serialUart: 5,
        serialProtocol: 'Crossfire/Ghost',
      );
      final back = InavSitlProfile.fromJson(p.toJson());
      expect(back.name, p.name);
      expect(back.sim, p.sim);
      expect(back.port, p.port);
      expect(back.useImu, isTrue);
      expect(back.channelMap, p.channelMap);
      expect(back.serialUart, 5);
      expect(back.serialProtocol, 'Crossfire/Ghost');
    });

    test('六组串口预设与官方一致', () {
      expect(inavSitlSerialProtocols.length, 6);
      final sbus = inavSitlSerialProtocols.firstWhere((p) => p.name == 'SBus');
      expect(sbus.baudRate, 100000);
      expect(sbus.stopBits, 'Two');
      expect(sbus.parity, 'Even');
    });
  });

  group('JS 示例常量', () {
    test('22 个示例，字段非空', () {
      expect(inavJsExamples.length, 22);
      for (final e in inavJsExamples) {
        expect(e.id, isNotEmpty);
        expect(e.name, isNotEmpty);
        expect(e.code, isNotEmpty);
      }
    });

    test('含官方 VTX 与电池保护示例', () {
      expect(inavJsExamples.any((e) => e.id == 'vtx-distance'), isTrue);
      expect(inavJsExamples.any((e) => e.id == 'battery-protection'), isTrue);
      final vtx = inavJsExamples.firstWhere((e) => e.id == 'vtx-distance');
      expect(vtx.code, contains('inav.override.vtx.power'));
    });
  });
}
