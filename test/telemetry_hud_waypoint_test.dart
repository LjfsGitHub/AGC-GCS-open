import 'package:agc_flutter/models/mission.dart';
import 'package:agc_flutter/models/mission_item.dart';
import 'package:agc_flutter/models/telemetry_data.dart';
import 'package:agc_flutter/providers/telemetry_provider.dart';
import 'package:agc_flutter/widgets/telemetry_hud/telemetry_hud_top_bar.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('telemetryHudNextWaypointDistanceLabel 无 NAV 距离时显示 --', () {
    final tp = TelemetryProvider();
    tp.telemetryData.navWpDist = 0;
    tp.telemetryData.missionCurrent = 0;
    tp.telemetryData.missionCount = 0;
    expect(telemetryHudNextWaypointDistanceLabel(tp), '--');
  });

  test('telemetryHudNextWaypointDistanceLabel 优先 navWpDist', () {
    final tp = TelemetryProvider();
    tp.telemetryData.navWpDist = 42.5;
    expect(telemetryHudNextWaypointDistanceLabel(tp), '42.5 m');
  });

  test('telemetryHudNextWaypointDistanceLabel 地理回退', () {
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
    final label = telemetryHudNextWaypointDistanceLabel(tp);
    expect(label, isNot('--'));
    expect(label, contains('m'));
  });

  test('telemetryHudVideoQualityLabel 无 RSSI 为 --', () {
    final t = TelemetryData();
    t.videoRssi = 0;
    expect(telemetryHudVideoQualityLabel(t), '--');
  });
}
