import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import '../firmware/px4/px4_custom_mode.dart';
import '../models/telemetry_data.dart';
import '../providers/telemetry_provider.dart';
import '../protocol/mavlink_command_builder.dart';
import '../protocol/mavlink_data_decoder.dart' as mavlink_decoder;
import '../services/connection_service.dart';
import '../models/mission_alt_mode.dart';
import '../services/srtm_elevation_service.dart';
import '../utils/guided_altitude_convert.dart';
import '../utils/vehicle_type_detector.dart';

/// GUIDED 模式值选择与引导飞行指令发送（地面站地图与语音控制共用）。
class GuidedMoveService {
  GuidedMoveService._();

  /// 两点间大地线距离（米）
  static double distanceMeters(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    return const Distance().as(
      LengthUnit.Meter,
      LatLng(lat1, lon1),
      LatLng(lat2, lon2),
    );
  }

  /// 从 [lat],[lon] 沿 [headingDeg]（正北为 0°，顺时针）前进 [distanceM] 米得到新坐标。
  static ({double lat, double lon}) offsetByHeadingM(
    double lat,
    double lon,
    double headingDeg,
    double distanceM,
  ) {
    const earthR = 6371000.0;
    final brg = headingDeg * math.pi / 180.0;
    final lat1 = lat * math.pi / 180.0;
    final lon1 = lon * math.pi / 180.0;
    final lat2 = math.asin(
      math.sin(lat1) * math.cos(distanceM / earthR) +
          math.cos(lat1) * math.sin(distanceM / earthR) * math.cos(brg),
    );
    final lon2 = lon1 +
        math.atan2(
          math.sin(brg) * math.sin(distanceM / earthR) * math.cos(lat1),
          math.cos(distanceM / earthR) - math.sin(lat1) * math.sin(lat2),
        );
    return (lat: lat2 * 180.0 / math.pi, lon: lon2 * 180.0 / math.pi);
  }

  /// 与 [GroundStationScreen._moveToPosition] 一致的 GUIDED `customMode`。
  static int resolveGuidedCustomMode(TelemetryProvider provider) {
    final telemetry = provider.telemetryData;
    if (telemetry.autopilotType == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
      return Px4CustomMode.posCtlPosctl;
    }
    final vehicleType = VehicleTypeDetector.detectVehicleType(
      provider.parameters,
      telemetry.mavType,
      firmwareVersion: telemetry.firmwareVersion,
      firmwareName: telemetry.firmwareName,
      autopilotType: telemetry.autopilotType,
    );
    if (vehicleType == VehicleType.plane || vehicleType == VehicleType.vtol) {
      return mavlink_decoder.MAVLinkDataDecoder.PLANE_MODE_GUIDED;
    }
    if (vehicleType == VehicleType.copter ||
        vehicleType == VehicleType.helicopter) {
      return mavlink_decoder.MAVLinkDataDecoder.COPTER_MODE_GUIDED;
    }
    if (vehicleType == VehicleType.rover || vehicleType == VehicleType.boat) {
      return mavlink_decoder.MAVLinkDataDecoder.ROVER_MODE_GUIDED;
    }
    return mavlink_decoder.MAVLinkDataDecoder.PLANE_MODE_GUIDED;
  }

  /// MAV_CMD_DO_REPOSITION param2：与 QGC 一致。
  static int resolveDoRepositionMode(TelemetryProvider provider) {
    final vehicleType = VehicleTypeDetector.detectVehicleType(
      provider.parameters,
      provider.telemetryData.mavType,
      firmwareVersion: provider.telemetryData.firmwareVersion,
      firmwareName: provider.telemetryData.firmwareName,
      autopilotType: provider.telemetryData.autopilotType,
    );
    if (vehicleType == VehicleType.plane || vehicleType == VehicleType.vtol) {
      return 2;
    }
    if (vehicleType == VehicleType.copter ||
        vehicleType == VehicleType.helicopter) {
      return 1;
    }
    return 0;
  }

  static bool _isPx4(TelemetryProvider provider) {
    return provider.telemetryData.autopilotType ==
        MavlinkCommandBuilder.MAV_AUTOPILOT_PX4;
  }

  static bool _isAlreadyGuided(TelemetryProvider provider) {
    return provider.telemetryData.customMode ==
        resolveGuidedCustomMode(provider);
  }

  /// 切入 GUIDED（或 PX4 POSCTL），供起飞/引导类指令前置。
  static Future<bool> ensureGuidedMode(
    ConnectionService connectionService,
    TelemetryProvider telemetryProvider, {
    VoidCallback? onCommandSent,
  }) async {
    if (_isAlreadyGuided(telemetryProvider)) return true;
    final fcT = telemetryProvider.resolveMavlinkAutopilotCommandTarget();
    final guidedMode = resolveGuidedCustomMode(telemetryProvider);
    final ok = await MavlinkCommandBuilder.sendSetModeCommand(
      connectionService,
      fcT.$1,
      fcT.$2,
      guidedMode,
      autopilotType: telemetryProvider.telemetryData.autopilotType,
      onCommandSent: onCommandSent,
    );
    if (ok) {
      await Future.delayed(const Duration(milliseconds: 500));
    }
    return ok;
  }

  /// 切入 GUIDED 并向指定 WGS84 点飞行。
  ///
  /// [targetAltM] 为用户输入高度（米），语义由 [altFrame] 决定（对标 MP AltInputBox）。
  /// 多旋翼实际下发相对 HOME；固定翼走 MISSION_ITEM 并保留 frame。
  static Future<bool> setGuidedAndFlyTo(
    ConnectionService connectionService,
    TelemetryProvider telemetryProvider,
    double targetLat,
    double targetLon,
    double targetAltM, {
    GuidedAltFrame altFrame = GuidedAltFrame.relative,
    double maxDistanceM = 5000,
    VoidCallback? onModeCommandSent,

    /// 目标航向（度，正北 0°）；null 表示不控制偏航。
    double? yawDeg,
  }) async {
    final telemetry = telemetryProvider.telemetryData;
    if (telemetry.latitude.abs() < 1e-6 && telemetry.longitude.abs() < 1e-6) {
      debugPrint('❌ [GuidedMove] 当前位置无效');
      return false;
    }
    final d = distanceMeters(
      telemetry.latitude,
      telemetry.longitude,
      targetLat,
      targetLon,
    );
    if (d > maxDistanceM) {
      debugPrint(
          '❌ [GuidedMove] 距离超限: ${d.toStringAsFixed(0)} m > $maxDistanceM');
      return false;
    }

    final fcT = telemetryProvider.resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fcT.$1;
    final targetComponent = fcT.$2;
    final guidedMode = resolveGuidedCustomMode(telemetryProvider);
    if (telemetry.customMode != guidedMode) {
      final modeOk = await MavlinkCommandBuilder.sendSetModeCommand(
        connectionService,
        targetSystem,
        targetComponent,
        guidedMode,
        autopilotType: telemetry.autopilotType,
        onCommandSent: onModeCommandSent,
      );
      if (!modeOk) return false;
      await Future.delayed(const Duration(milliseconds: 500));
    } else {
      debugPrint('ℹ️ [GuidedMove] 已在 GUIDED 模式，跳过重复切模式');
    }

    if (_isPx4(telemetryProvider)) {
      final relAlt = await _altitudeForCopterSend(
        telemetryProvider: telemetryProvider,
        targetLat: targetLat,
        targetLon: targetLon,
        altM: targetAltM,
        frame: altFrame,
      );
      debugPrint('📤 [GuidedMove] PX4 → SET_POSITION_TARGET_GLOBAL_INT');
      return MavlinkCommandBuilder.sendSetPositionTargetGlobalInt(
        connectionService,
        targetSystem,
        targetComponent,
        targetLat,
        targetLon,
        relAlt,
        yaw: yawDeg,
      );
    }

    final vehicleType = VehicleTypeDetector.detectVehicleType(
      telemetryProvider.parameters,
      telemetry.mavType,
      firmwareVersion: telemetry.firmwareVersion,
      firmwareName: telemetry.firmwareName,
      autopilotType: telemetry.autopilotType,
    );
    final isPlane =
        vehicleType == VehicleType.plane || vehicleType == VehicleType.vtol;

    if (isPlane) {
      debugPrint('📤 [GuidedMove] ArduPlane → GUIDED MISSION_ITEM (frame=${altFrame.mavlinkFrame})');
      return MavlinkCommandBuilder.sendGuidedModeWp(
        connectionService,
        targetSystem,
        targetComponent,
        targetLat,
        targetLon,
        targetAltM,
        altFrame.mavlinkFrame,
      );
    }

    final relAltForSend = await _altitudeForCopterSend(
      telemetryProvider: telemetryProvider,
      targetLat: targetLat,
      targetLon: targetLon,
      altM: targetAltM,
      frame: altFrame,
    );

    debugPrint(
      '📤 [GuidedMove] ArduPilot → MAV_CMD_DO_REPOSITION '
      '(WGS84 距离 ${d.toStringAsFixed(1)} m)',
    );
    return MavlinkCommandBuilder.sendDoRepositionGlobalInt(connectionService,
        targetSystem, targetComponent, targetLat, targetLon, relAltForSend,
        groundSpeedMps: -1.0,
        repositionMode: resolveDoRepositionMode(telemetryProvider));
  }

  static double _homeMslM(TelemetryProvider provider) {
    final mp = provider.missionPlanningHome;
    if (mp.$3 != null && mp.$3!.isFinite) return mp.$3!;
    final t = provider.telemetryData;
    return t.altitudeM - t.relativeAltitudeM;
  }

  static Future<double> _altitudeForCopterSend({
    required TelemetryProvider telemetryProvider,
    required double targetLat,
    required double targetLon,
    required double altM,
    required GuidedAltFrame frame,
  }) async {
    double? terrainMsl;
    if (frame == GuidedAltFrame.terrain) {
      terrainMsl =
          await SrtmElevationService().getAltitudeMsl(targetLat, targetLon);
    }
    return GuidedAltitudeConvert.toRelativeHomeM(
      altM: altM,
      frame: frame,
      homeMslM: _homeMslM(telemetryProvider),
      terrainMslAtTargetM: terrainMsl,
    );
  }

}
