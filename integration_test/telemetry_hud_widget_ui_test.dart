import 'package:agc_flutter/models/mission.dart';
import 'package:agc_flutter/models/mission_item.dart';
import 'package:agc_flutter/providers/telemetry_provider.dart';
import 'package:agc_flutter/widgets/telemetry_hud/telemetry_hud_top_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';

/// 真实 Widget 树：HUD 顶栏显示下一航点距离为 --（无 NAV 距离时）。
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('HUD 顶栏下一航点距离无数据时显示 --', (tester) async {
    final tp = TelemetryProvider();
    tp.telemetryData.navWpDist = 0;
    tp.telemetryData.missionCurrent = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: ChangeNotifierProvider<TelemetryProvider>.value(
          value: tp,
          child: const Scaffold(
            body: TelemetryHudTopBar(
              showBack: false,
              onBack: _noop,
              onFlightModeTap: _noop,
              onLockTap: _noop,
              onAlertHistoryTap: _noop,
              onSettingsTap: _noop,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(seconds: 5));

    expect(find.textContaining('--'), findsWidgets);
  });

  testWidgets('HUD 地理回退时显示米制距离', (tester) async {
    final tp = TelemetryProvider();
    tp.telemetryData.navWpDist = 0;
    tp.telemetryData.missionCurrent = 1;
    tp.telemetryData.latitude = 31.0;
    tp.telemetryData.longitude = 120.0;
    tp.setMissionFromFc(
      Mission(
        items: [
          MissionItem.waypoint(
            seq: 1,
            latitude: 31.001,
            longitude: 120.0,
            altitude: 50,
          ),
        ],
      ),
      notify: false,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ChangeNotifierProvider<TelemetryProvider>.value(
          value: tp,
          child: Builder(
            builder: (context) {
              final label = telemetryHudNextWaypointDistanceLabel(
                context.read<TelemetryProvider>(),
              );
              return Scaffold(body: Center(child: Text(label)));
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('m'), findsOneWidget);
  });
}

void _noop() {}
