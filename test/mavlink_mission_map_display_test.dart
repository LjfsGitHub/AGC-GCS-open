import 'package:agc_flutter/models/mission_item.dart';
import 'package:agc_flutter/utils/mavlink_mission_command_catalog.dart';
import 'package:agc_flutter/utils/mission_geometric_transform.dart';
import 'package:flutter_test/flutter_test.dart';

MissionItem _item({
  required int command,
  int x = 300000000,
  int y = 1200000000,
  int seq = 1,
}) {
  return MissionItem(
    seq: seq,
    command: command,
    x: x,
    y: y,
    z: 50,
    param1: 0,
    param2: 0,
    param3: 0,
    param4: 0,
    autocontinue: 1,
    missionType: 0,
    frame: 3,
  );
}

void main() {
  group('isNavFlyToCommand', () {
    test('NAV 航点类为 true', () {
      expect(MavlinkMissionCommandCatalog.isNavFlyToCommand(16), isTrue);
      expect(MavlinkMissionCommandCatalog.isNavFlyToCommand(31), isTrue);
      expect(MavlinkMissionCommandCatalog.isNavFlyToCommand(21), isTrue);
    });

    test('DO 与特殊 NAV 为 false', () {
      expect(MavlinkMissionCommandCatalog.isNavFlyToCommand(189), isFalse);
      expect(MavlinkMissionCommandCatalog.isNavFlyToCommand(201), isFalse);
      expect(MavlinkMissionCommandCatalog.isNavFlyToCommand(178), isFalse);
      expect(MavlinkMissionCommandCatalog.isNavFlyToCommand(20), isFalse);
      expect(MavlinkMissionCommandCatalog.isNavFlyToCommand(93), isFalse);
    });
  });

  group('showsWaypointMarkerOnMissionMap', () {
    test('有坐标的 NAV 航点显示', () {
      expect(
        MavlinkMissionCommandCatalog.showsWaypointMarkerOnMissionMap(
          seq: 1,
          command: 16,
          x: 300000000,
          y: 1200000000,
        ),
        isTrue,
      );
    });

    test('多数 DO 不显示；带坐标的 DO_LAND_START 显示', () {
      for (final cmd in [178, 201, 208]) {
        expect(
          MavlinkMissionCommandCatalog.showsWaypointMarkerOnMissionMap(
            seq: 1,
            command: cmd,
            x: 300000000,
            y: 1200000000,
          ),
          isFalse,
          reason: 'command $cmd',
        );
      }
      expect(
        MavlinkMissionCommandCatalog.showsWaypointMarkerOnMissionMap(
          seq: 1,
          command: 189,
          x: 300000000,
          y: 1200000000,
        ),
        isTrue,
      );
    });
  });

  group('missionItemContributesToMapPathPolyline', () {
    test('巡航航点参与折线', () {
      expect(
        missionItemContributesToMapPathPolyline(_item(command: 16)),
        isTrue,
      );
      expect(
        missionItemContributesToMapPathPolyline(_item(command: 31)),
        isTrue,
      );
    });

    test('带坐标的起飞/降落过程点参与折线', () {
      expect(
        missionItemContributesToMapPathPolyline(_item(command: 22)),
        isTrue,
      );
      expect(
        missionItemContributesToMapPathPolyline(_item(command: 84)),
        isTrue,
      );
      expect(
        missionItemContributesToMapPathPolyline(_item(command: 21)),
        isTrue,
      );
      expect(
        missionItemContributesToMapPathPolyline(_item(command: 85)),
        isTrue,
      );
    });

    test('DO_SET_ROI 与 RTL 不连线；带坐标的 DO_LAND_START 参与', () {
      expect(
        missionItemContributesToMapPathPolyline(_item(command: 201)),
        isFalse,
      );
      expect(
        missionItemContributesToMapPathPolyline(_item(command: 20)),
        isFalse,
      );
      expect(
        missionItemContributesToMapPathPolyline(_item(command: 189)),
        isTrue,
      );
    });
  });
}
