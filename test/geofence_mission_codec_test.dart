import 'package:agc_flutter/models/geofence_plan.dart';
import 'package:agc_flutter/models/mission_item.dart';
import 'package:agc_flutter/utils/geofence_mission_codec.dart';
import 'package:agc_flutter/utils/mavlink_common_cmd_constants.dart' as m;
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  test('围栏编解码往返', () {
    const pts = [
      LatLng(31.0, 120.0),
      LatLng(31.01, 120.0),
      LatLng(31.01, 120.01),
      LatLng(31.0, 120.01),
    ];
    final plan = GeofencePlan.fromPoints(pts);
    final items = geofencePlanToMissionItems(plan);
    expect(items.length, 4);
    expect(items.first.command, m.mavCmdNavFencePolygonVertexInclusion);
    expect(items.first.param1, 4);
    expect(items.first.missionType, m.mavMissionTypeFence);

    final decoded = geofencePlanFromMissionItems(items);
    expect(decoded.polygons.length, 1);
    expect(decoded.primaryInclusionPoints.length, 4);
  });

  test('矩形对角生成四顶点', () {
    final corners = rectangleCornersFromDiagonal(
      const LatLng(31.0, 120.0),
      const LatLng(31.02, 120.03),
    );
    expect(corners.length, 4);
    expect(corners.first.latitude, closeTo(31.0, 1e-9));
    expect(corners[2].latitude, closeTo(31.02, 1e-9));
  });
}
