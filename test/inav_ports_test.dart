import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/inav/inav_serial_port.dart';
import 'package:agc_flutter/models/inav/inav_serial_port_helper.dart';
import 'package:agc_flutter/providers/inav/ports_provider.dart';
import 'package:agc_flutter/providers/inav_capabilities_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/ports_page.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_web_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Ports 页（官方 `tabs/ports.html`，**0 个 `gui_box_titlebar`**）的对账测试。
///
/// 事实来源：
/// - 列集合与列名 `tabs/ports.html:12-20` + `locale/en|zh_CN/messages.json`
///   （portsIdentifier / portsConfiguration="Data" / portsTelemetryOut /
///   portsSerialRx / portColumnSensors / portsPeripherals）
/// - 表格样式 `src/css/tabs/ports.css:25-91`
/// - 功能位枚举 `js/serialPortHelper.js:16-165`（rules + functionIDs）
/// - 行内唯一性互斥 `tabs/ports.js:193-213`
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  InavSerialPort port(int identifier, int mask) => InavSerialPort(
        identifier: identifier,
        functionMask: mask,
        mspBaud: 115200,
        sensorsBaud: 115200,
        telemetryBaud: 0,
        peripheralsBaud: 115200,
      );

  group('serialPortHelper 功能位与官方一致', () {
    test('25 条 rule，顺序与 groups 逐条对齐 serialPortHelper.js:16-135', () {
      expect(inavSerialPortRules.length, 25);
      expect(inavSerialPortRules.first.name, 'MSP');
      expect(inavSerialPortRules.first.groups, ['data']);
      expect(inavSerialPortRules.last.name, 'HEADTRACKER');

      final byName = {for (final r in inavSerialPortRules) r.name: r.groups};
      expect(byName['GPS'], ['sensors']);
      expect(byName['RX_SERIAL'], ['rx']);
      expect(byName['TELEMETRY_MAVLINK'], ['telemetry']);
      expect(byName['BLACKBOX'], ['peripherals']);
    });

    test('isUnique 集合与官方一致（GPS/RX_SERIAL/RANGEFINDER/OPFLOW/外设若干）', () {
      final uniques = inavSerialPortRules
          .where((r) => r.isUnique)
          .map((r) => r.name)
          .toList();
      expect(
        uniques,
        containsAll(<String>[
          'GPS',
          'RX_SERIAL',
          'RANGEFINDER',
          'OPFLOW',
          'ESC',
          'TBS_SMARTAUDIO',
          'IRC_TRAMP',
          'VTX_FFPV',
          'FRSKY_OSD',
          'DJI_FPV',
          'MSP_DISPLAYPORT',
        ]),
      );
      expect(uniques, isNot(contains('MSP')));
      expect(uniques, isNot(contains('TELEMETRY_FRSKY')));
      // 官方共 11 个 isUnique rule（serialPortHelper.js 里数一遍）。
      expect(uniques.length, 11);
    });

    test('功能位顺序对 io/serial.h（MAVLink=1<<8、LOG=1<<15）', () {
      expect(inavSerialFunctionBit['TELEMETRY_MAVLINK'], 8);
      expect(inavSerialFunctionBit['LOG'], 15);
      expect(inavSerialFunctionBit['HEADTRACKER'], 27);
      expect(inavMaskHas(0x100, 'TELEMETRY_MAVLINK'), isTrue);
    });
  });

  group('行内唯一性互斥（ports.js:193-213）', () {
    test('选 GPS 会清掉本行的 MSP / 遥测 / 外设', () {
      // MSP(0) + GPS(1) + FRSKY(2) + BLACKBOX(7)
      final mask = (1 << 0) | (1 << 1) | (1 << 2) | (1 << 7);
      final next = inavMaskWithOnlyUnique(mask, 'GPS');
      expect(inavFunctionsFromMask(next), ['GPS']);
    });

    test('勾 RX_SERIAL（1<<6）同样清空其它功能', () {
      final mask = (1 << 0) | (1 << 1) | (1 << 6);
      final next = inavMaskWithOnlyUnique(mask, 'RX_SERIAL');
      expect(inavFunctionsFromMask(next), ['RX_SERIAL']);
    });

    test('非唯一功能不清别人（TELEMETRY_FRSKY 可与 MSP 共存）', () {
      const mask = (1 << 0) | (1 << 1);
      var next = inavMaskSet(mask, 'TELEMETRY_FRSKY', true);
      expect(inavSerialFunctionIsUnique('TELEMETRY_FRSKY'), isFalse);
      expect(inavFunctionsFromMask(next), ['MSP', 'GPS', 'TELEMETRY_FRSKY']);
    });

    // 已知差异：官方保存时是按 DOM 里存在的 checkbox 重建 functions 数组
    // （`ports.js:259-261`），LOG(1<<15) 没有对应 rule/DOM 元素，会在保存时被
    // 顺手丢掉；我方保留原 mask 的未知位，避免误删固件里的老配置。
    test('没有 rule 的遗留位（LOG 1<<15）不被互斥清掉', () {
      final mask = (1 << 15) | (1 << 1);
      final next = inavMaskWithOnlyUnique(mask, 'GPS');
      expect(inavMaskHas(next, 'LOG'), isTrue);
      expect(inavFunctionsFromMask(next), ['GPS', 'LOG']);
    });
  });

  group('功能名下显示官方文案（portsFunction_*）', () {
    test('不再裸露枚举名', () {
      expect(inavSerialFunctionLabel('TELEMETRY_MAVLINK'), 'MAVLink');
      expect(inavSerialFunctionLabel('OPFLOW'), '光流计');
      expect(inavSerialFunctionLabel('RANGEFINDER'), '测距仪');
      expect(inavSerialFunctionLabel('RX_SERIAL'), '串行数字接收机');
      expect(inavSerialFunctionLabel('BLACKBOX'), '黑匣子');
      expect(inavSerialFunctionLabel('MSP_DISPLAYPORT'), 'MSP DisplayPort');
    });

    test('未知功能位回落原名，不出现空白选项', () {
      expect(inavSerialFunctionLabel('SOMETHING_NEW'), 'SOMETHING_NEW');
    });
  });

  group('页面结构', () {
    Future<InavPortsProvider> pumpPage(WidgetTester tester, Size size,
        {List<InavSerialPort> ports = const []}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final msp = MspProvider();
      final provider = InavPortsProvider(mspProvider: msp);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<MspProvider>.value(value: msp),
            ChangeNotifierProvider<InavPortsProvider>.value(value: provider),
            ChangeNotifierProvider<InavCapabilitiesProvider>(
              create: (_) => InavCapabilitiesProvider(mspProvider: msp),
            ),
          ],
          child: const MaterialApp(
            locale: Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: InavPortsPage()),
          ),
        ),
      );
      // initState 里的 ensureLoaded() 在无串口环境会很快失败，等它跑完再注入。
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      if (ports.isNotEmpty) {
        provider.debugSetPorts(ports);
        await tester.pump();
      }
      return provider;
    }

    testWidgets('无标题条（官方 0 个 titlebar）', (tester) async {
      await pumpPage(tester, const Size(1280, 800),
          ports: [port(0, 1 << 0), port(1, 1 << 1)]);
      // 官方 `tab_title` 保留（页面标题），但下面没有任何 gui_box_titlebar。
      expect(find.byType(InavWebSection), findsNothing);
      expect(find.text('端口'), findsOneWidget);
    });

    testWidgets('表头 6 列按官方列名与顺序', (tester) async {
      await pumpPage(tester, const Size(1280, 800),
          ports: [port(0, 1 << 0), port(1, 1 << 1)]);
      for (final label in ['标识符', '数据', '遥测输出', '串行数字接收机', '传感器', '外设']) {
        expect(find.text(label), findsWidgets, reason: '缺少列 $label');
      }
      // 官方 portsConfiguration = "Data"，不是 "Configuration"
      expect(find.text('配置'), findsNothing);
    });

    testWidgets('功能下拉显示 MAVLink 而非 TELEMETRY_MAVLINK', (tester) async {
      await pumpPage(tester, const Size(1280, 800),
          ports: [port(0, 1 << 8)]);
      expect(find.text('TELEMETRY_MAVLINK'), findsNothing);
      // 下拉当前值 + 菜单项都算；只要出现即说明文案替换生效
      expect(find.text('MAVLink'), findsWidgets);
    });

    for (final size in const [Size(390, 844), Size(834, 1112), Size(1280, 800)]) {
      testWidgets('三端布局不溢出 ${size.width.toInt()}x${size.height.toInt()}',
          (tester) async {
        await pumpPage(tester, size, ports: [
          port(0, 1 << 0),
          port(1, 1 << 1),
          port(30, 1 << 6),
        ]);
        expect(tester.takeException(), isNull);
      });
    }


    // 截图问题：725/390 宽下 860px 表格被裁到只剩前 3 列，右侧列看不见也点不到。
    testWidgets('窄屏改卡片布局：字段标签齐全、没有横向裁切', (tester) async {
      for (final size in const [Size(390, 844), Size(725, 900), Size(834, 1112)]) {
        await pumpPage(tester, size, ports: [
          port(0, 1 << 0),
          port(1, 1 << 1),
          port(30, 1 << 6),
        ]);
        expect(find.byType(Table), findsNothing,
            reason: '${size.width} 宽不应再渲染固定 860px 的表格');
        // 每个端口一份完整的字段标签（官方列名逐字保留）
        for (final label in ['数据', '遥测输出', '串行数字接收机', '传感器', '外设']) {
          // 串行接收机那一格官方就是「复选 + 功能名」，卡片里只出现一次。
          expect(find.text(label), findsNWidgets(3),
              reason: '${size.width} 宽缺少字段 $label');
        }
        expect(find.text('标识符'), findsNothing, reason: '卡片模式不需要列头');
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('宽屏仍然用 6 列表格', (tester) async {
      await pumpPage(tester, const Size(1280, 800),
          ports: [port(0, 1 << 0)]);
      expect(find.byType(Table), findsOneWidget);
      expect(find.text('标识符'), findsOneWidget);
    });

    // R51：官方 `<select>` 没有可见 label（`ports.html:48-60`），语义全在列头。
    // 原来每格都套 `outlined(labelText: '功能'/'MSP 波特率'/'波特率')`，浮动标签
    // 既是重复信息又把控件顶到 44px（A4 要求 28~32）。
    testWidgets('单元格内不再出现浮动 label（功能/MSP 波特率/波特率）', (tester) async {
      await pumpPage(tester, const Size(1280, 800),
          ports: [port(0, 1 << 0)]);
      for (final label in ['功能', 'MSP 波特率', '遥测波特率', '波特率']) {
        expect(find.text(label), findsNothing,
            reason: '单元格里仍有浮动 label $label');
      }
      // 无障碍语义仍在（Semantics.label），只是不画出来。
      expect(
        find.byWidgetPredicate((w) =>
            w is Semantics && w.properties.label == 'MSP 波特率'),
        findsWidgets,
        reason: '去掉可见 label 后波特率下拉仍应可被读屏识别',
      );
    });

    testWidgets('提示条换成官方 portsHelp 文案（注意 + 红字括注）', (tester) async {
      await pumpPage(tester, const Size(1280, 800),
          ports: [port(0, 1 << 0)]);
      // 官方 `locale/zh_CN/messages.json` 的 `portsHelp` 逐字
      expect(find.textContaining('并非所有组合功能都有效', findRichText: true),
          findsOneWidget);
      expect(find.textContaining('一个UART端口只能设置一个功能', findRichText: true),
          findsOneWidget);
      expect(find.textContaining('注意:', findRichText: true), findsWidgets);
    });

    testWidgets('已配置 3 个 MSP 端口时进页弹官方告警（ports.js:233-237）',
        (tester) async {
      await pumpPage(tester, const Size(1280, 800), ports: [
        port(0, 1 << 0),
        port(1, 1 << 0),
        port(2, 1 << 0),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('MSP 端口警告'), findsOneWidget);
      expect(find.textContaining('可能干扰 USB 通信', findRichText: true),
          findsOneWidget);
    });

    testWidgets('只有 2 个 MSP 端口时进页不弹告警', (tester) async {
      await pumpPage(tester, const Size(1280, 800),
          ports: [port(0, 1 << 0), port(1, 1 << 0), port(2, 0)]);
      await tester.pumpAndSettle();
      expect(find.text('MSP 端口警告'), findsNothing);
    });

    // R51：唯一性写回口径（`ports.js:193-213` + `:310-322` updateDefaultBaud）。
    testWidgets('选 GPS 后：本行其它功能被清、传感器波特率回官方默认 115200',
        (tester) async {
      final p = await pumpPage(tester, const Size(1280, 800),
          ports: [port(0, (1 << 0) | (1 << 2) | (1 << 7))]);
      expect(inavMaskHas(p.ports.first.functionMask, 'MSP'), isTrue);

      await tester.tap(find.byKey(const ValueKey('port-select-sensors-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('GPS').last);
      await tester.pumpAndSettle();

      final after = p.ports.first;
      // GPS 是 isUnique → 只留 GPS（MSP/FrSky/Blackbox 全清）
      expect(inavFunctionsFromMask(after.functionMask), ['GPS']);
      // 官方 updateDefaultBaud：有 defaultBaud 的 rule 覆盖该列波特率
      expect(after.sensorsBaud, 115200);
      expect(p.isDirty, isTrue);
    });
  });
}
