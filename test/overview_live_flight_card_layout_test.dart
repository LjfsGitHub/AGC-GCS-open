import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:agc_flutter/models/telemetry_data.dart';
import 'package:agc_flutter/providers/telemetry_speed_unit_provider.dart';
import 'package:agc_flutter/services/alert_service.dart';
import 'package:agc_flutter/widgets/alert_history_panel_widget.dart';
import 'package:agc_flutter/widgets/flight_control/overview_live_flight_card.dart';
import 'package:agc_flutter/widgets/mp_style_attitude_display.dart';
import 'package:agc_flutter/widgets/telemetry_hud/telemetry_hud_top_bar_config.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// 飞控概览页「实时飞行与告警」大卡的三端布局 / 语义回归。
///
/// 断点按卡片自身 LayoutBuilder.maxWidth 判定，桌面宽窗口但详情窄栏只有
/// 560px 时必须回退上下结构。HUD 的「总时间 / 总航程」在概览页没有来源，
/// 必须显示 `--` 而不是 00:00 / 0m。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final alertService = AlertService();

  TelemetryData makeTelemetry({bool withData = true}) {
    final t = TelemetryData();
    if (withData) {
      t.voltageBattery = 16000; // 16.0V
      t.currentBattery = 120; // 1.2A
      t.heading = 9000; // 90deg
      t.relativeAltitude = 46000; // 46m
      t.gpsFixType = 3;
      t.satellitesVisible = 12;
    }
    return t;
  }

  OverviewFlightFrame makeFrame({
    bool connected = true,
    bool isMsp = false,
    bool withData = true,
  }) =>
      OverviewFlightFrame(
        telemetry: makeTelemetry(withData: withData),
        connected: connected,
        armed: false,
        isMsp: isMsp,
        homeDistanceM: 123,
      );

  Future<void> pumpCard(
    WidgetTester tester, {
    required Size screen,
    required double contentWidth,
    OverviewFlightFrame Function()? frameBuilder,
    bool connected = true,
    bool isMsp = false,
    bool withData = true,
    List<(int, String, String)> alerts = const [],
  }) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    alertService.clearHistory();
    for (final a in alerts) {
      alertService.addAlert(a.$1, a.$2, a.$3);
    }

    final effectiveFrameBuilder =
        frameBuilder ?? (() => makeFrame(
              connected: connected,
              isMsp: isMsp,
              withData: withData,
            ));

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
              width: contentWidth,
              child: OverviewLiveFlightCard(
                frameBuilder: effectiveFrameBuilder,
                alertService: alertService,
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
  }

  /// 卸载卡片，让独立采样 Timer 在 dispose 里被取消，避免 pending timer。
  Future<void> unmountCard(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  }

  double hudSize(WidgetTester tester) =>
      tester.widget<SizedBox>(find.byKey(kOverviewHudBoxKey)).width!;

  double alertHeight(WidgetTester tester) =>
      tester.widget<SizedBox>(find.byKey(kOverviewAlertBoxKey)).height!;

  testWidgets('桌面 ≥800：左右分栏，HUD 300×300，报警高 300',
      (tester) async {
    await pumpCard(
      tester,
      screen: const Size(1400, 900),
      contentWidth: 1000,
    );

    expect(find.byKey(kOverviewLiveSplitRowKey), findsOneWidget);
    expect(find.byKey(kOverviewLiveStackColumnKey), findsNothing);
    expect(hudSize(tester), 300);
    expect(alertHeight(tester), 300);
    expect(find.byType(MpStyleAttitudeDisplayWidget), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmountCard(tester);
  });

  testWidgets('派生统计：总时间 / 总航程显示 --，离家距离仍是真实值',
      (tester) async {
    await pumpCard(
      tester,
      screen: const Size(1400, 900),
      contentWidth: 1000,
    );

    final hud = tester.widget<MpStyleAttitudeDisplayWidget>(
        find.byType(MpStyleAttitudeDisplayWidget));
    expect(hud.showFlightStats, isFalse);
    expect(find.textContaining('总时间 --'), findsOneWidget);
    expect(find.textContaining('总航程 --'), findsOneWidget);
    expect(find.textContaining('离家距离 123m'), findsOneWidget);
    // 地面站默认行为不受影响（构造默认值仍为真实统计值）。
    final defaultHud = MpStyleAttitudeDisplayWidget(
      telemetry: makeTelemetry(),
      isArmed: false,
    );
    expect(defaultHud.showFlightStats, isTrue);
    await unmountCard(tester);
  });

  testWidgets('Pad 720–799：上下堆叠，HUD 300，报警 280', (tester) async {
    await pumpCard(
      tester,
      screen: const Size(800, 1280),
      contentWidth: 760,
    );

    expect(find.byKey(kOverviewLiveSplitRowKey), findsNothing);
    expect(find.byKey(kOverviewLiveStackColumnKey), findsOneWidget);
    expect(hudSize(tester), 300);
    expect(alertHeight(tester), 280);
    expect(tester.takeException(), isNull);
    await unmountCard(tester);
  });

  testWidgets('窗口 1016 宽 / 卡片内容宽 840：姿态仪与历史报警左右分屏',
      (tester) async {
    await pumpCard(
      tester,
      screen: const Size(1016, 837),
      contentWidth: 840,
    );

    expect(find.byKey(kOverviewLiveSplitRowKey), findsOneWidget);
    expect(find.byKey(kOverviewLiveStackColumnKey), findsNothing);
    expect(hudSize(tester), 300);
    expect(alertHeight(tester), 300);
    expect(find.byType(MpStyleAttitudeDisplayWidget), findsOneWidget);
    expect(find.text('历史报警'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmountCard(tester);
  });

  testWidgets('手机 <480：上下堆叠，HUD 260，报警 220', (tester) async {
    await pumpCard(
      tester,
      screen: const Size(360, 800),
      contentWidth: 360,
    );

    expect(find.byKey(kOverviewLiveSplitRowKey), findsNothing);
    expect(hudSize(tester), 260);
    expect(alertHeight(tester), 220);
    expect(tester.takeException(), isNull);
    await unmountCard(tester);
  });

  testWidgets('桌面宽窗口但内容窄栏 560px：按内容宽回退上下结构',
      (tester) async {
    await pumpCard(
      tester,
      screen: const Size(1400, 900),
      contentWidth: 560,
    );

    expect(find.byKey(kOverviewLiveSplitRowKey), findsNothing,
        reason: '应按卡片内容宽 560 判定，而非全屏宽 1400');
    expect(find.byKey(kOverviewLiveStackColumnKey), findsOneWidget);
    expect(hudSize(tester), 280);
    expect(tester.takeException(), isNull);
    await unmountCard(tester);
  });

  testWidgets('横屏手机（短屏）760 宽：姿态仪与报警并排，HUD 240', (tester) async {
    await pumpCard(
      tester,
      screen: const Size(800, 420),
      contentWidth: 760,
    );

    expect(find.byKey(kOverviewLiveSplitRowKey), findsOneWidget,
        reason: '横屏手机纵向太矮，必须左右并排，别把报警挤到首屏外');
    expect(find.byKey(kOverviewLiveStackColumnKey), findsNothing);
    expect(hudSize(tester), 240);
    expect(alertHeight(tester), 180);
    expect(find.text('历史报警'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmountCard(tester);
  });

  testWidgets('横屏手机 640 宽：仍并排，HUD 按四成宽缩放', (tester) async {
    await pumpCard(
      tester,
      screen: const Size(640, 360),
      contentWidth: 640,
    );

    expect(find.byKey(kOverviewLiveSplitRowKey), findsOneWidget);
    expect(hudSize(tester), 240);
    expect(tester.takeException(), isNull);
    await unmountCard(tester);
  });

  testWidgets('横屏手机但内容宽 500（<520）：仍上下堆叠，避免并排过挤',
      (tester) async {
    await pumpCard(
      tester,
      screen: const Size(560, 360),
      contentWidth: 500,
    );

    expect(find.byKey(kOverviewLiveSplitRowKey), findsNothing);
    expect(find.byKey(kOverviewLiveStackColumnKey), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmountCard(tester);
  });

  testWidgets('未连接：不挂载 CustomPaint，显示连接占位', (tester) async {
    await pumpCard(
      tester,
      screen: const Size(360, 800),
      contentWidth: 360,
      connected: false,
    );

    expect(find.byType(MpStyleAttitudeDisplayWidget), findsNothing);
    expect(find.textContaining('连接设备后显示飞行仪表'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmountCard(tester);
  });

  testWidgets('INAV/MSP 链路：不伪造姿态，显示无姿态流占位', (tester) async {
    await pumpCard(
      tester,
      screen: const Size(1000, 900),
      contentWidth: 1000,
      isMsp: true,
    );

    expect(find.byType(MpStyleAttitudeDisplayWidget), findsNothing);
    expect(find.textContaining('INAV/MSP 链路暂无实时姿态流'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmountCard(tester);
  });

  testWidgets('已连接但零遥测：显示等待占位，不画空白仪表', (tester) async {
    await pumpCard(
      tester,
      screen: const Size(1000, 900),
      contentWidth: 1000,
      withData: false,
    );

    expect(find.byType(MpStyleAttitudeDisplayWidget), findsNothing);
    expect(find.textContaining('等待遥测数据'), findsOneWidget);
    await unmountCard(tester);
  });

  testWidgets('历史报警：surface 皮肤、只读、只显示 STATUSTEXT',
      (tester) async {
    await pumpCard(
      tester,
      screen: const Size(1400, 900),
      contentWidth: 1000,
      alerts: const [
        (3, 'AGC_STATUS_MARKER_001', 'STATUSTEXT'),
        (6, 'AGC_STATUS_MARKER_002', 'STATUSTEXT'),
        (6, 'AGC_SYSTEM_MARKER_003', 'SYSTEM'),
      ],
    );

    final panel = tester.widget<AlertHistoryPanelWidget>(
        find.byType(AlertHistoryPanelWidget));
    expect(panel.variant, AlertHistoryPanelVariant.surface);
    expect(panel.showClearButton, isFalse);
    expect(find.byIcon(Icons.delete), findsNothing,
        reason: '概览页只读，clearHistory() 会清掉全局单例历史');
    expect(find.text('历史报警'), findsOneWidget);
    expect(find.textContaining('AGC_STATUS_MARKER_001'), findsOneWidget);
    expect(find.textContaining('AGC_STATUS_MARKER_002'), findsOneWidget);
    expect(find.textContaining('AGC_SYSTEM_MARKER_003'), findsNothing);
    expect(tester.takeException(), isNull);
    await unmountCard(tester);
  });

  testWidgets('无告警：surface 皮肤仍显示标题与空态', (tester) async {
    await pumpCard(
      tester,
      screen: const Size(360, 800),
      contentWidth: 360,
    );

    expect(find.text('历史报警'), findsOneWidget);
    expect(find.text('暂无历史报警'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmountCard(tester);
  });

  testWidgets('静止零重建：换了 TelemetryData 对象但量化值相同不重建 HUD',
      (tester) async {
    var frame = makeFrame();
    await pumpCard(
      tester,
      screen: const Size(1400, 900),
      contentWidth: 1000,
      frameBuilder: () => frame,
    );

    final before = tester
        .widget<MpStyleAttitudeDisplayWidget>(
            find.byType(MpStyleAttitudeDisplayWidget))
        .telemetry;

    // 数值完全相同、对象引用不同：digest 相等 → 不 setState。
    frame = makeFrame();
    await tester.pump(const Duration(milliseconds: 350));

    final after = tester
        .widget<MpStyleAttitudeDisplayWidget>(
            find.byType(MpStyleAttitudeDisplayWidget))
        .telemetry;
    expect(identical(before, after), isTrue);

    // 数值真的变化时才会刷新。
    final changed = makeFrame();
    changed.telemetry.voltageBattery = 15000;
    frame = changed;
    await tester.pump(const Duration(milliseconds: 350));
    expect(
      tester
          .widget<MpStyleAttitudeDisplayWidget>(
              find.byType(MpStyleAttitudeDisplayWidget))
          .telemetry
          .voltageBattery,
      15000,
    );
    await unmountCard(tester);
  });
}
