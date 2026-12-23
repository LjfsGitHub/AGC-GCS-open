import 'package:agc_flutter/models/mission_item.dart';
import 'package:agc_flutter/utils/mavlink_mission_param_ui.dart';
import 'package:agc_flutter/utils/mission_loiter_preview_geometry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MissionItem.loiterToAlt', () {
    test('高度只写 z，param1 为对准、param2 为半径', () {
      final item = MissionItem.loiterToAlt(
        seq: 2,
        latitude: 31.4,
        longitude: 120.7,
        altitudeM: 50,
        headingRequired: 1,
        radiusM: 80,
        xtrack: 0,
      );

      expect(item.command, 31);
      expect(item.altitude, 50);
      expect(item.param1, 1);
      expect(item.param2, 80);
      expect(item.param3, 0);
    });
  });

  group('normalizeLegacyLoiterParams LOITER_TO_ALT', () {
    test('旧布局 p1=高度 p2=对准 p3=半径 迁到 MAVLink 槽位', () {
      final legacy = MissionItem(
        seq: 2,
        command: 31,
        param1: 50,
        param2: 1,
        param3: 80,
        x: 314000000,
        y: 1207000000,
        z: 50,
      ).normalizeLegacyLoiterParams();

      expect(legacy.altitude, 50);
      expect(legacy.param1, 1);
      expect(legacy.param2, 80);
      expect(legacy.param3, 0);
    });

    test('仅「目标高度」与 z 重复时清掉 param1 高度', () {
      final item = MissionItem(
        seq: 2,
        command: 31,
        param1: 50,
        param2: 0,
        param3: 0,
        x: 1,
        y: 1,
        z: 50,
      ).normalizeLegacyLoiterParams();

      expect(item.altitude, 50);
      expect(item.param1, 0);
      expect(item.param2, 0);
    });

    test('z=0 且 param1 像高度时收回 z', () {
      final item = MissionItem(
        seq: 2,
        command: 31,
        param1: 50,
        param2: 0,
        param3: 0,
        x: 1,
        y: 1,
        z: 0,
      ).normalizeLegacyLoiterParams();

      expect(item.altitude, 50);
      expect(item.param1, 0);
    });

    test('已是 MAVLink 布局则不改', () {
      final item = MissionItem.loiterToAlt(
        seq: 2,
        latitude: 31,
        longitude: 120,
        altitudeM: 60,
        headingRequired: 1,
        radiusM: 90,
      ).normalizeLegacyLoiterParams();

      expect(item.altitude, 60);
      expect(item.param1, 1);
      expect(item.param2, 90);
      expect(item.param3, 0);
    });
  });

  group('LOITER_TO_ALT 预览半径', () {
    test('读 param2 半径', () {
      final item = MissionItem.loiterToAlt(
        seq: 1,
        latitude: 0,
        longitude: 0,
        altitudeM: 40,
        radiusM: 75,
      );
      expect(MissionLoiterPreviewGeometry.radiusMeters(item), 75);
    });
  });

  group('LOITER_TO_ALT 参数标签', () {
    test('不再把 param1 标成目标高度', () {
      final spec = MavlinkMissionParamUi.specFor(31, 'zh');
      expect(spec.label1, contains('离场对准'));
      expect(spec.label1, isNot(contains('目标高度')));
      expect(spec.label2, contains('盘旋半径'));
      expect(spec.show3, isFalse);
    });
  });
}
