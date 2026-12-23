import 'package:agc_flutter/utils/mission_current_display.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('userWaypointIndex matches map seq for first user wp', () {
    expect(MissionCurrentDisplay.userWaypointIndex(1), 1);
    expect(MissionCurrentDisplay.userWaypointIndex(0), isNull);
  });

  test('userWaypointTotal excludes HOME', () {
    expect(MissionCurrentDisplay.userWaypointTotal(4), 3);
    expect(MissionCurrentDisplay.userWaypointTotal(1), 0);
  });

  test('formatProgress no extra +1', () {
    expect(MissionCurrentDisplay.formatProgress(1, 4), '1 / 3');
    expect(MissionCurrentDisplay.formatProgress(0, 4), '--');
  });

  test('hudWaypointLabel', () {
    expect(MissionCurrentDisplay.hudWaypointLabel(1), 'WP1');
    expect(MissionCurrentDisplay.hudWaypointLabel(0), 'HOME');
  });
}
