import 'package:agc_flutter/models/mission_item.dart';
import 'package:agc_flutter/utils/mission_geometric_transform.dart';
import 'package:flutter_test/flutter_test.dart';

MissionItem _nav({
  required int seq,
  required int command,
  int x = 300000000,
  int y = 1200000000,
}) {
  return MissionItem(
    seq: seq,
    command: command,
    x: x,
    y: y,
    z: 50,
    param1: 0,
    param2: 0,
    param3: 80,
    param4: 0,
    autocontinue: 1,
    missionType: 0,
    frame: 3,
  );
}

void main() {
  group('missionPathSegmentShouldAnchorToHome', () {
    test('RTL 后的降落盘旋段应从 HOME 接入', () {
      final items = [
        _nav(seq: 1, command: 22),
        _nav(seq: 2, command: 18),
        _nav(seq: 3, command: 16),
        MissionItem(
          seq: 4,
          command: 20,
          x: 0,
          y: 0,
          z: 0,
          param1: 0,
          param2: 0,
          param3: 0,
          param4: 0,
          autocontinue: 1,
          missionType: 0,
          frame: 3,
        ),
        _nav(seq: 5, command: 18, x: 301000000, y: 1201000000),
        _nav(seq: 6, command: 21, x: 300000000, y: 1200000000),
      ];
      final landingLoiterIndex = 4;
      expect(
        missionMapPathSegmentStartIndex(items, landingLoiterIndex),
        4,
      );
      expect(
        missionPathSegmentShouldAnchorToHome(items, landingLoiterIndex),
        isTrue,
      );
    });

    test('任务开头的起飞盘旋段不从 HOME 拉辅助线', () {
      final items = [
        _nav(seq: 1, command: 22),
        _nav(seq: 2, command: 18),
        _nav(seq: 3, command: 16),
      ];
      expect(missionPathSegmentShouldAnchorToHome(items, 0), isFalse);
    });
  });
}
