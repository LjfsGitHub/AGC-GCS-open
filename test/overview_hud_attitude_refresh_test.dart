import 'dart:math' as math;

import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/telemetry_data.dart';
import 'package:agc_flutter/providers/telemetry_speed_unit_provider.dart';
import 'package:agc_flutter/services/alert_service.dart';
import 'package:agc_flutter/widgets/flight_control/overview_live_flight_card.dart';
import 'package:agc_flutter/widgets/telemetry_hud/telemetry_hud_top_bar_config.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// 概览页 MP 风格 HUD 的**数据链路**回归（不是平滑层）。
///
/// 背景：该卡片为了「静止时不重建」，用 digest 量化后比较来决定是否 setState。
/// 但 `TelemetryData.roll/pitch` 是**弧度**，早期写成 `_q(t.roll, 0.5)`，
/// 0.5 被当成 0.5 rad ≈ 28.6°，姿态仪每转 28.6° 才收到一个新目标。
/// 叠加帧间插值后表现为「缓缓挪一下再卡住」，比不插值更难受，
/// 用户直接反馈「概况界面反而更卡」。
///
/// 同时采样周期原为 200ms / 100ms（5Hz / 10Hz），比 BLE 下 20Hz 的 ATTITUDE
/// 还慢，插值根本拿不到中间值。这里一并锁死两条约束。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// 姿态主体画笔（`_MpAttitudePainter`）——私有类型，按 runtimeType 名筛选。
  CustomPaint findAttitudePaint(WidgetTester tester) {
    final matches = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .where((c) => c.painter?.runtimeType.toString() == '_MpAttitudePainter')
        .toList();
    expect(matches, isNotEmpty, reason: '未找到姿态主体 CustomPaint');
    return matches.first;
  }

  /// 从 painter 的 toString 读取当前实际绘制的横滚角（弧度）。
  double painterRoll(WidgetTester tester) {
    final text = findAttitudePaint(tester).painter!.toString();
    final m = RegExp(r'roll:\s*(-?[\d.]+)').firstMatch(text);
    expect(m, isNotNull, reason: 'painter 未暴露 roll: $text');
    return double.parse(m!.group(1)!);
  }

  testWidgets('10° 横滚必须传到 HUD（防弧度当度量化）', (tester) async {
    final alertService = AlertService();
    final telemetry = TelemetryData()
      ..voltageBattery = 16000
      ..heading = 9000
      ..gpsFixType = 3
      ..satellitesVisible = 12;

    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => TelemetryHudTopBarConfig()),
        ChangeNotifierProvider(create: (_) => TelemetrySpeedUnitProvider()),
      ],
      child: MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(
              width: 1000,
              child: OverviewLiveFlightCard(
                frameBuilder: () => OverviewFlightFrame(
                  telemetry: telemetry,
                  connected: true,
                  armed: false,
                  isMsp: false,
                  homeDistanceM: 0,
                ),
                alertService: alertService,
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(painterRoll(tester), closeTo(0, 1e-6));

    // 横滚 10°：旧量化（0.5 rad ≈ 28.6°）下这个变化会被 digest 吞掉，HUD 一动不动。
    telemetry.roll = 10 * math.pi / 180;
    await tester.pump(kOverviewLiveSampleDesktop);
    await tester.pump(const Duration(milliseconds: 16));

    expect(
      painterRoll(tester),
      greaterThan(0.01),
      reason: '10° 横滚没有传到 HUD：摘要可能又把弧度当成度做量化了',
    );

    // 卸载卡片，让独立采样 Timer 在 dispose 里取消，避免 pending timer。
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  test('采样周期必须快于 20Hz 姿态流', () {
    // ATTITUDE 在 BLE 下 20Hz（50ms）。采样比数据源慢，插值就只是在补台阶。
    expect(kOverviewLiveSampleDesktop.inMilliseconds, lessThanOrEqualTo(50));
    expect(kOverviewLiveSamplePhone.inMilliseconds, lessThanOrEqualTo(60));
  });
}
