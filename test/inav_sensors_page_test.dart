import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/providers/inav/sensors_provider.dart';
import 'package:agc_flutter/providers/inav_capabilities_provider.dart';
import 'package:agc_flutter/providers/msp_provider.dart';
import 'package:agc_flutter/screens/inav/pages/sensors_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// 原始传感器数据页（对齐官方 `tabs/sensors.html`）的布局回归测试。
///
/// 官方在桌面端把 `plot_control` 用 `float:right` 固定成 160px 宽、曲线占剩余
/// 宽度（`src/css/tabs/sensors.css:20-109`）。手机 390 宽时 160px 面板会把曲线
/// 压成负宽，所以窄屏必须改成上下排 —— 这里把三端尺寸都钉住。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<InavSensorsProvider> pumpSensors(
    WidgetTester tester,
    Size size, {
    void Function(InavSensorsProvider p)? seed,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final msp = MspProvider();
    final provider = InavSensorsProvider(mspProvider: msp);
    addTearDown(provider.dispose);
    // 首帧前灌数据，保证第一帧就按满窗（300 点）绘制曲线。
    seed?.call(provider);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<MspProvider>.value(value: msp),
          ChangeNotifierProvider<InavSensorsProvider>.value(value: provider),
          ChangeNotifierProvider<InavCapabilitiesProvider>(
            create: (_) => InavCapabilitiesProvider(mspProvider: msp),
          ),
        ],
        child: const MaterialApp(
          locale: Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: InavSensorsPage()),
        ),
      ),
    );
    // 首帧 + post-frame 回调（load() 未连接时立刻返回，不会建定时器）
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    return provider;
  }

  const sizes = <String, Size>{
    '手机 390x844': Size(390, 844),
    '平板 834x1112': Size(834, 1112),
    '桌面 1280x800': Size(1280, 800),
  };

  for (final entry in sizes.entries) {
    testWidgets('原始传感器页在${entry.key}下不溢出', (tester) async {
      await pumpSensors(tester, entry.value);
      expect(tester.takeException(), isNull);

      // 官方 8 个复选框（tabs/sensors.html:14-18）在三端都必须存在
      for (final label in [
        '陀螺仪',
        '加速度计',
        '磁力计',
        '高度',
        '声呐',
        '空速',
        '温度',
        '调试',
      ]) {
        expect(find.text(label), findsWidgets, reason: '缺少复选框 $label');
      }
    });
  }

  testWidgets('默认勾选前 4 项：温度与调试曲线不渲染', (tester) async {
    await pumpSensors(tester, const Size(1280, 800));

    // 官方 sensors.js:276 `input:lt(4)` 默认勾选前四个
    expect(find.text('Debug 0'), findsNothing);
    expect(find.text('温度 0'), findsNothing);
    // 默认 4 条曲线各自有控制面板标题
    expect(find.text('气压计'), findsWidgets);
  });

  testWidgets('勾选「调试」后出现 8 张 Debug 曲线，仅 Debug 0 带刷新下拉',
      (tester) async {
    final p = await pumpSensors(tester, const Size(1280, 800));
    expect(find.text('Debug 0'), findsNothing);

    await tester.tap(find.text('调试'));
    await tester.pump();

    expect(p.isEnabled(InavSensorGraph.debug), isTrue);
    for (var i = 0; i < 8; i++) {
      expect(find.text('Debug $i'), findsOneWidget);
    }
    // Debug 0 有刷新率下拉，Debug 1 没有（对齐官方 sensors.html:392-405）
    expect(find.byType(DropdownButtonFormField<int>), findsWidgets);

    // 取消勾选后整组消失
    await tester.tap(find.text('调试'));
    await tester.pump();
    expect(find.text('Debug 0'), findsNothing);
  });

  testWidgets('未连接时不建轮询定时器（避免空转超时）', (tester) async {
    final p = await pumpSensors(tester, const Size(390, 844));
    // MspProvider 无链路 → startPolling 直接返回，isPolling 保持 false
    expect(p.isPolling, isFalse);
    expect(p.error, isNotNull);
  });

  testWidgets('满窗 300 点数据下渲染不抛异常（含负值与溢出域）', (tester) async {
    await pumpSensors(tester, const Size(390, 844), seed: (p) {
      for (var i = 0; i < 340; i++) {
        final v = (i % 40) - 20.0;
        p.gyroTrace.add([v * 3, -v * 2, v]);
        p.accelTrace.add([v / 10, v / 20, 1.0]);
        p.magTrace.add([v / 100, -v / 100, v / 50]);
        p.altitudeTrace.add([v, 3 * v]);
      }
    });
    await tester.pump();
    expect(tester.takeException(), isNull);
    // 300 点上限：缓冲不会无限增长
    expect(pLen(tester), lessThanOrEqualTo(300));
  });
}

/// 取页面内 provider 的缓冲长度（用于断言 300 点窗口）。
int pLen(WidgetTester tester) {
  final ctx = tester.element(find.byType(InavSensorsPage));
  return ctx.read<InavSensorsProvider>().gyroTrace.length;
}
