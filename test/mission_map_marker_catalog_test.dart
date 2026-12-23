import 'package:agc_flutter/utils/mavlink_mission_command_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('DO_LAND_START 带坐标时在任务地图显示 marker', () {
    expect(
      MavlinkMissionCommandCatalog.showsWaypointMarkerOnMissionMap(
        seq: 2,
        command: 189,
        x: 310000000,
        y: 1200000000,
      ),
      isTrue,
    );
  });

  test('DO_LAND_START 零坐标不显示 marker', () {
    expect(
      MavlinkMissionCommandCatalog.showsWaypointMarkerOnMissionMap(
        seq: 2,
        command: 189,
        x: 0,
        y: 0,
      ),
      isFalse,
    );
  });
}
