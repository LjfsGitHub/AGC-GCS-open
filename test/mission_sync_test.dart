import 'package:agc_flutter/models/mission.dart';
import 'package:agc_flutter/models/mission_execution_policy.dart';
import 'package:agc_flutter/models/mission_item.dart';
import 'package:agc_flutter/utils/mission_sync.dart';
import 'package:agc_flutter/utils/vehicle_type_detector.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('MissionSync.mergeDownloaded 保留本地名称与闭合航线', () {
    final downloaded = Mission(
      items: [
        MissionItem.waypoint(
          seq: 1,
          latitude: 31.0,
          longitude: 120.0,
          altitude: 30,
        ),
        MissionItem.waypoint(
          seq: 2,
          latitude: 31.001,
          longitude: 120.001,
          altitude: 30,
        ),
      ],
    );
    final prev = MissionMetadata(
      name: '本地任务名',
      executionPolicy: MissionExecutionPolicy.defaults().copyWith(
        closedRoute: true,
      ),
    );
    final merged = MissionSync.mergeDownloaded(
      downloaded,
      previousMetadata: prev,
      vehicleType: VehicleType.plane,
    );
    expect(merged.metadata.name, '本地任务名');
    expect(merged.metadata.executionPolicy.closedRoute, isTrue);
    expect(merged.items.length, 2);
  });
}
