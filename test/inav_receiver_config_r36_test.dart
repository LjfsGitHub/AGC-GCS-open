import 'dart:typed_data';

import 'package:agc_flutter/models/inav/inav_configuration_models.dart';
import 'package:agc_flutter/providers/inav/receiver_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/receiver_page.dart';
import 'package:agc_flutter/screens/inav/widgets/inav_web_widgets.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/providers/inav/configuration_provider.dart';
import 'package:agc_flutter/providers/inav_capabilities_provider.dart';
import 'package:agc_flutter/screens/inav/pages/configuration_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// R36：`receiver` / `configuration` 两页的核对回归。
///
/// 依据全部来自官方镜像（只读）：
/// - `tabs/receiver.js`（359 行）/ `tabs/receiver.html`（156 行）
/// - `tabs/configuration.js`（309 行）/ `tabs/configuration.html`（385 行）
/// - `js/vtx.js`、`src/css/main.css:2362-2388`
void main() {
  // ---------------------------------------------------------------------------
  // 一、SERIAL 判定：官方按**选项文本**，不是索引
  // ---------------------------------------------------------------------------
  group('串口接收机判定', () {
    test('SERIAL 在索引 3 时正确识别（真机常见的固件 lookup 顺序）', () {
      final p = InavReceiverProvider(mspProvider: MspProvider())
        ..debugSeed(
          receiverTypeLookup: const [
            'NONE',
            'PWM',
            'PPM',
            'SERIAL',
            'MSP',
            'SIM',
            'SPI',
          ],
          receiverTypeIndex: 3,
        );
      // 官方 receiver.js:86 用 `option:selected` 的文本比对。
      // 旧实现按 `receiverType == 1` 判断 → 这里会误判成 PPM。
      expect(p.isSerialReceiver, isTrue);
      p.dispose();
    });

    test('索引 1（PWM）不算串口接收机', () {
      final p = InavReceiverProvider(mspProvider: MspProvider())
        ..debugSeed(
          receiverTypeLookup: const ['NONE', 'PWM', 'PPM', 'SERIAL', 'MSP'],
          receiverTypeIndex: 1,
        );
      expect(p.isSerialReceiver, isFalse);
      p.dispose();
    });

    test('文本大小写/空白不影响判定', () {
      final p = InavReceiverProvider(mspProvider: MspProvider())
        ..debugSeed(
          receiverTypeLookup: const ['pwm', ' serial '],
          receiverTypeIndex: 1,
        );
      expect(p.isSerialReceiver, isTrue);
      p.dispose();
    });

    test('既没有 lookup 也没有 RX_CONFIG 时不显示串口组', () {
      final p = InavReceiverProvider(mspProvider: MspProvider());
      expect(p.isSerialReceiver, isFalse);
      p.dispose();
    });
  });

  // ---------------------------------------------------------------------------
  // 二、串口协议按文本字母序：排序不能把索引弄丢
  // ---------------------------------------------------------------------------
  group('串口协议排序', () {
    test('按文本升序排列，且 index 仍指向原始 lookup 下标', () {
      final p = InavReceiverProvider(mspProvider: MspProvider())
        ..debugSeed(
          serialRxProviderLookup: const ['CRSF', 'SBUS', 'FPORT', 'IBUS'],
          serialRxProviderIndex: 1,
        );

      // 官方 receiver.js:63-73 对 `<option>` 集合按 text 排序后再 append，
      // 选中值（value）保持不变。
      expect(
        p.serialRxProviderOptionsSorted.map((e) => e.label).toList(),
        ['CRSF', 'FPORT', 'IBUS', 'SBUS'],
      );
      expect(
        p.serialRxProviderOptionsSorted.map((e) => e.index).toList(),
        [0, 2, 3, 1],
      );
      // 回写用原始下标 → 仍然是 SBUS（原索引 1）。
      expect(p.serialRxProviderIndex, 1);
      expect(p.serialRxProviderLookup![p.serialRxProviderIndex!], 'SBUS');
      p.dispose();
    });

    test('FPORT 与 FPORT2 不会互相吞掉（排序稳定）', () {
      final p = InavReceiverProvider(mspProvider: MspProvider())
        ..debugSeed(
          serialRxProviderLookup: const ['FPORT2', 'FPORT', 'SBUS'],
          serialRxProviderIndex: 0,
        );
      final sorted = p.serialRxProviderOptionsSorted;
      expect(sorted.map((e) => e.label).toList(), ['FPORT', 'FPORT2', 'SBUS']);
      expect(sorted.map((e) => e.index).toList(), [1, 0, 2]);
      p.dispose();
    });

    test('空 lookup 给出空列表（页面退回纯文本）', () {
      final p = InavReceiverProvider(mspProvider: MspProvider());
      expect(p.serialRxProviderOptionsSorted, isEmpty);
      p.dispose();
    });
  });

  // ---------------------------------------------------------------------------
  // 三、油门曲线：canvas 坐标只能翻一次
  // ---------------------------------------------------------------------------
  group('油门曲线控制点', () {
    test('起点在左下、终点在右上', () {
      final pt = inavThrottleCurvePoints(mid: 0.5, expo: 0);
      expect(pt.start, const Offset(0, 117));
      expect(pt.end, const Offset(200, 0));
    });

    test('mid = 0.5 时中点落在画布正中', () {
      final pt = inavThrottleCurvePoints(mid: 0.5, expo: 0);
      expect(pt.mid.dx, closeTo(100, 1e-9));
      expect(pt.mid.dy, closeTo(58.5, 1e-9));
    });

    test('mid = 0.3 时中点在正中**下方**（y 更大）', () {
      // 官方 midy = 117 - (60 * 117/200) = 81.9 —— canvas y 向下，
      // 所以低中位曲线要先平后陡，中点落在中线下方。
      // 修 bug 之前这里会变成 117 - 81.9 = 35.1，整体上下翻转。
      final pt = inavThrottleCurvePoints(mid: 0.3, expo: 0);
      expect(pt.mid.dy, closeTo(81.9, 1e-9));
      expect(pt.mid.dy, greaterThan(58.5));
    });

    test('mid = 0.7 时中点在正中上方（y 更小）', () {
      final pt = inavThrottleCurvePoints(mid: 0.7, expo: 0);
      expect(pt.mid.dy, closeTo(117 - (140 * 117 / 200), 1e-9));
      expect(pt.mid.dy, lessThan(58.5));
    });

    test('expo 只影响两个控制点，不动端点', () {
      final flat = inavThrottleCurvePoints(mid: 0.5, expo: 0);
      final curved = inavThrottleCurvePoints(mid: 0.5, expo: 0.6);
      expect(curved.start, flat.start);
      expect(curved.end, flat.end);
      expect(curved.mid, flat.mid);
      expect(curved.c1.dy, isNot(closeTo(flat.c1.dy, 1e-9)));
      expect(curved.c2.dy, isNot(closeTo(flat.c2.dy, 1e-9)));
    });
  });

  // ---------------------------------------------------------------------------
  // 四、官方三色实心提示盒（main.css:2362-2388）
  // ---------------------------------------------------------------------------
  group('官方提示盒配色', () {
    Future<Color> boxColor(WidgetTester tester, InavWebBoxKind kind) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: InavWebColorBox(text: 'x', kind: kind),
        ),
      ));
      final c = tester.widget<Container>(find.byType(Container).first);
      return c.color!;
    }

    testWidgets('info-box = #37a8db，白字加粗', (tester) async {
      expect(await boxColor(tester, InavWebBoxKind.info),
          const Color(0xFF37A8DB));
      final t = tester.widget<Text>(find.text('x'));
      expect(t.style!.color, Colors.white);
      expect(t.style!.fontWeight, FontWeight.bold);
    });

    testWidgets('ok-box = green（receiver 的串口提示就是这个）', (tester) async {
      expect(await boxColor(tester, InavWebBoxKind.ok),
          const Color(0xFF008000));
    });

    testWidgets('warning-box = red', (tester) async {
      expect(await boxColor(tester, InavWebBoxKind.warning),
          const Color(0xFFFF0000));
    });
  });

  // ---------------------------------------------------------------------------
  // 五、VTX：官方四项都是下拉，功率等级来自固件尾部
  // ---------------------------------------------------------------------------
  group('VTX 配置', () {
    test('固件返回 powerCount / minPowerIndex 时才有功率下拉', () {
      // 布局：…[10] powerCount、[11] minPowerIndex（fc_msp.c）
      final payload = List<int>.filled(12, 0)
        ..[1] = 4 // band 4 = Fatshark
        ..[2] = 3 // channel 3
        ..[3] = 2 // power
        ..[6] = 2 // lowPowerDisarm
        ..[10] = 5 // powerCount
        ..[11] = 1; // powerMin

      final v = InavVtxConfig.decode(Uint8List.fromList(payload));
      expect(v.band, 4);
      expect(v.channel, 3);
      expect(v.powerCount, 5);
      expect(v.powerMin, 1);
      expect(v.hasPowerTable, isTrue);
    });

    test('老固件不返回尾部字节时退回数字框（不崩）', () {
      final payload = List<int>.filled(8, 0)
        ..[1] = 1
        ..[2] = 1;
      final v = InavVtxConfig.decode(Uint8List.fromList(payload));
      expect(v.powerCount, 0);
      expect(v.powerMin, 0);
      expect(v.hasPowerTable, isFalse);
    });

    test('copyWith 保留功率等级范围（否则一改 band 下拉就退化成数字框）', () {
      const v = InavVtxConfig(
        band: 1,
        channel: 1,
        power: 1,
        lowPowerDisarm: 0,
        powerMin: 1,
        powerCount: 5,
      );
      final next = InavVtxConfig(
        band: 2,
        channel: v.channel,
        power: v.power,
        lowPowerDisarm: v.lowPowerDisarm,
        powerMin: v.powerMin,
        powerCount: v.powerCount,
      );
      expect(next.hasPowerTable, isTrue);
    });
  });

  // ---------------------------------------------------------------------------
  // 六、页级三端冒烟：未连接飞控时两页仍要能建树且不溢出
  //     （receiver 页此前在 390 下靠 Dropdown 的固有宽度排版，容易被挤爆）
  // ---------------------------------------------------------------------------
  group('页级三端', () {
    Widget app(MspProvider msp, Widget child) => MultiProvider(
          providers: [
            ChangeNotifierProvider<MspProvider>.value(value: msp),
            ChangeNotifierProvider<InavCapabilitiesProvider>(
              create: (_) => InavCapabilitiesProvider(mspProvider: msp),
            ),
            ChangeNotifierProvider<InavReceiverProvider>(
              create: (_) => InavReceiverProvider(mspProvider: msp),
            ),
            ChangeNotifierProvider<InavConfigurationProvider>(
              create: (_) =>
                  InavConfigurationProvider(mspProvider: msp),
            ),
          ],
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
      testWidgets('receiver 在${entry.key}下不溢出', (tester) async {
        tester.view.physicalSize = entry.value;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final msp = MspProvider();
        await tester.pumpWidget(app(msp, const InavReceiverPage()));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
        expect(find.byType(InavReceiverPage), findsOneWidget);
      });

      testWidgets('configuration 在${entry.key}下不溢出', (tester) async {
        tester.view.physicalSize = entry.value;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final msp = MspProvider();
        await tester.pumpWidget(app(msp, const InavConfigurationPage()));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
        expect(find.byType(InavConfigurationPage), findsOneWidget);
      });
    }
  });
}
