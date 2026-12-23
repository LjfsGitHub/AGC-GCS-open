import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:agc_flutter/models/mission.dart';
import 'package:agc_flutter/models/mission_item.dart';
import 'package:agc_flutter/utils/mission_map_render_policy.dart';
import 'package:agc_flutter/widgets/mission_map_embedded_layers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('renders a 200-waypoint mission with bounded map layers',
      (tester) async {
    final mission = Mission(
      items: [
        MissionItem(seq: 0, command: 16, x: 399042000, y: 1164074000, z: 0),
        for (var i = 1; i <= 200; i++)
          MissionItem.waypoint(
            seq: i,
            latitude: 39.9042 + i * 0.00005,
            longitude: 116.4074 + i * 0.00005,
            altitude: 50,
          ),
      ],
    );
    final controller = MapController();

    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox(
          width: 800,
          height: 600,
          child: FlutterMap(
            mapController: controller,
            options: const MapOptions(
              initialCenter: LatLng(39.91, 116.41),
              initialZoom: 15,
            ),
            children: [
              MissionMapEmbeddedLayers(
                mapController: controller,
                mission: mission,
                homePosition: const LatLng(39.9042, 116.4074),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(CircleLayer), findsOneWidget);
    expect(find.byType(MarkerLayer), findsOneWidget);
    final markerLayer = tester.widget<MarkerLayer>(find.byType(MarkerLayer));
    expect(
      markerLayer.markers.length,
      lessThanOrEqualTo(MissionMapRenderPolicy.maxWaypointMarkerWidgets + 1),
    );
  });
}
