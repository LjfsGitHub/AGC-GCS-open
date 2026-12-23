import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../screens/map_settings_screen.dart';
import 'mission_planning/mission_planning_embedded.dart';

/// 主界面 Stack 内「任务规划」占位：将 [MissionPlanningEmbedded] 从 [GroundStationScreen] 拆出以缩小单文件体积。
class GroundStationMissionPlanningSlot extends StatelessWidget {
  const GroundStationMissionPlanningSlot({
    super.key,
    required this.missionPlanningKey,
    required this.mapController,
    required this.mapSource,
    required this.mapLayerType,
    required this.showPlanningChrome,
    required this.topOverlayInset,
    this.useTelemetryHudChrome = false,
    required this.onBack,
    required this.onWaypointSidePanelVisibilityChanged,
    required this.onMainMapDisplayChanged,
    required this.onMapLayersInvalidated,
    required this.onMapGesturesLockChanged,
    required this.mapFollowAircraft,
  });

  final GlobalKey<MissionPlanningEmbeddedState> missionPlanningKey;
  final MapController mapController;
  final MapSourceType mapSource;
  final int mapLayerType;
  final bool showPlanningChrome;
  final double topOverlayInset;
  final bool useTelemetryHudChrome;
  final VoidCallback onBack;
  final ValueChanged<bool> onWaypointSidePanelVisibilityChanged;
  final void Function(MapSourceType source, int layerType)
      onMainMapDisplayChanged;
  final VoidCallback onMapLayersInvalidated;
  final ValueChanged<bool> onMapGesturesLockChanged;
  final bool mapFollowAircraft;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: MissionPlanningEmbedded(
        key: missionPlanningKey,
        mapController: mapController,
        mapSource: mapSource,
        mapLayerType: mapLayerType,
        showPlanningChrome: showPlanningChrome,
        topOverlayInset: topOverlayInset,
        useTelemetryHudChrome: useTelemetryHudChrome,
        mapFollowAircraft: mapFollowAircraft,
        onBack: onBack,
        onWaypointSidePanelVisibilityChanged:
            onWaypointSidePanelVisibilityChanged,
        onMainMapDisplayChanged: onMainMapDisplayChanged,
        onMapLayersInvalidated: onMapLayersInvalidated,
        onMapGesturesLockChanged: onMapGesturesLockChanged,
        lockGroundStationLandscape: true,
      ),
    );
  }
}
