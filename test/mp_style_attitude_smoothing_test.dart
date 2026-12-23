import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/telemetry_data.dart';
import 'package:agc_flutter/providers/telemetry_speed_unit_provider.dart';
import 'package:agc_flutter/widgets/mp_style_attitude_display.dart';
import 'package:agc_flutter/widgets/telemetry_hud/telemetry_hud_top_bar_config.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// MP 风格 HUD 姿态平滑回归。
///
/// 背景：该 HUD 曾经把原始 pitch/roll 直接交给 painter，数据一变就整帧跳值。
/// BLE 链路 ATTITUDE 为 20Hz 时肉眼可见「一跳一跳」，明显比 3D 姿态（JS 侧
/// rAF + 指数逼近）和地图姿态球（缓动插值）更顿。
///
/// 修复后要求：
/// 1. 两次数据之间产生**数值连续**的中间态（不是一步跳到目标）；
/// 2. 姿态静止后停止刷帧，不常驻耗电；
/// 3. 姿态值未变化时不启动平滑（避免遥测其它字段更新带来无谓重建）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const deg2rad = 3.1415926535897932 / 180.0;

  /// 姿态主体画笔（`_MpAttitudePainter`）——私有类型，按 runtimeType 名筛选。
  CustomPaint findAttitudePaint(WidgetTester tester) {
    final matches = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .where((c) => c.painter?.runtimeType.toString() == '_MpAttitudePainter')
        .toList();
    expect(matches, isNotEmpty, reason: '未找到姿态主体 CustomPaint');
    return matches.first;
  }

  /// 从 painter 的 toString 读取当前实际绘制的俯仰角（弧度）。
  double painterPitch(WidgetTester tester) {
    final text = findAttitudePaint(tester).painter!.toString();
    final m = RegExp(r'pitch:\s*(-?[\d.]+)').firstMatch(text);
    expect(m, isNotNull, reason: 'painter 未暴露 pitch: $text');
    return double.parse(m!.group(1)!);
  }

  Widget buildHud(TelemetryData t) => MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => TelemetrySpeedUnitProvider()),
          ChangeNotifierProvider(create: (_) => TelemetryHudTopBarConfig()),
        ],
        child: MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Center(
              child: MpStyleAttitudeDisplayWidget(
                telemetry: t,
                isArmed: false,
                showFlightStats: false,
              ),
            ),
          ),
        ),
      );

  /// 推帧到平滑动画收敛并自行停掉 Ticker（静默阈值 0.3s）。
  Future<void> settleTicker(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  testWidgets('姿态变化后逐帧铺开中间态，最终收敛到目标', (tester) async {
    final t0 = TelemetryData();
    t0.pitch = 0;
    t0.roll = 0;
    await tester.pumpWidget(buildHud(t0));
    await tester.pump();
    expect(painterPitch(tester), 0.0);

    // 新一帧遥测：俯仰 17°、横滚 12°（模拟 ATTITUDE 报文更新）。
    const targetPitch = 17 * deg2rad;
    final t1 = TelemetryData();
    t1.pitch = targetPitch;
    t1.roll = 12 * deg2rad;
    await tester.pumpWidget(buildHud(t1));

    // 逐个 16ms 帧采样，记录实际绘制的角度。
    final samples = <double>[];
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      samples.add(painterPitch(tester));
    }

    // 必须出现严格位于两端之间的中间态（一步跳值会全部等于目标值）。
    final hasIntermediate =
        samples.any((v) => v > 0.005 && v < targetPitch - 0.005);
    expect(
      hasIntermediate,
      isTrue,
      reason: '未出现姿态中间态，平滑失效。采样: $samples',
    );

    // 单调逼近，不允许回跳。
    for (var i = 1; i < samples.length; i++) {
      expect(
        samples[i],
        greaterThanOrEqualTo(samples[i - 1] - 1e-9),
        reason: '姿态中间态出现回跳。采样: $samples',
      );
    }

    // 收敛到目标值（误差 0.2° 内）。
    await settleTicker(tester);
    expect(painterPitch(tester), closeTo(targetPitch, 0.0035));
  });

  testWidgets('姿态静止后停止刷帧，不常驻耗电', (tester) async {
    final t0 = TelemetryData();
    t0.pitch = 0;
    t0.roll = 0;
    await tester.pumpWidget(buildHud(t0));
    await tester.pump();

    final t1 = TelemetryData();
    t1.pitch = 10 * deg2rad;
    t1.roll = 5 * deg2rad;
    await tester.pumpWidget(buildHud(t1));

    // 跑完一次平滑并进入静默，Ticker 应自行停止。
    await settleTicker(tester);
    final settledPainter = findAttitudePaint(tester).painter;

    // 之后即使继续推帧，也不应再产生新 painter（无 tick）。
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      identical(findAttitudePaint(tester).painter, settledPainter),
      isTrue,
      reason: '姿态静止后仍在逐帧重建画笔，Ticker 没有停止',
    );
  });

  testWidgets('姿态值未变化（仅其它遥测更新）不启动平滑', (tester) async {
    final t0 = TelemetryData();
    t0.pitch = 0.2;
    t0.roll = -0.1;
    await tester.pumpWidget(buildHud(t0));
    await tester.pump();

    // 同样的姿态、不同的电池电压：不应触发姿态平滑。
    final same = TelemetryData();
    same.pitch = 0.2;
    same.roll = -0.1;
    same.voltageBattery = 15800;
    await tester.pumpWidget(buildHud(same));
    final afterRebuild = findAttitudePaint(tester).painter;

    await tester.pump(const Duration(milliseconds: 16));
    expect(
      identical(findAttitudePaint(tester).painter, afterRebuild),
      isTrue,
      reason: '姿态未变化却启动了平滑动画',
    );
    expect(painterPitch(tester), closeTo(0.2, 1e-6));
  });
}
