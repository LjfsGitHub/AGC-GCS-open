import 'mavlink_mission_command_catalog.dart';
import 'mission_i18n.dart';
import '../utils/app_text.dart';

/// ArduPilot 任务 STATUSTEXT 中的短命令名（AP_Mission::type()）→ 可读标签。
class MissionStatusTokenLocalizer {
  MissionStatusTokenLocalizer._();

  static final Map<String, MavlinkMissionCommandEntry> _byMavName = {
    for (final entry in mavlinkMissionPlannerStyleCommands)
      entry.mavName.toUpperCase(): entry,
  };

  /// 与 ArduPilot `AP_Mission::type()` 返回值对齐。
  static const Map<String, String> _apShortToMavName = {
    'WP': 'WAYPOINT',
    'SplineWP': 'SPLINE_WAYPOINT',
    'RTL': 'RETURN_TO_LAUNCH',
    'LoitUnlim': 'LOITER_UNLIM',
    'LoitTime': 'LOITER_TIME',
    'GuidedEnable': 'NAV_GUIDED_ENABLE',
    'LoitTurns': 'LOITER_TURNS',
    'LoitAltitude': 'LOITER_TO_ALT',
    'SetYawSpd': 'NAV_SET_YAW_SPEED',
    'CondDelay': 'CONDITION_DELAY',
    'CondDist': 'CONDITION_DISTANCE',
    'CondYaw': 'CONDITION_YAW',
    'ChangeSpeed': 'DO_CHANGE_SPEED',
    'SetHome': 'DO_SET_HOME',
    'SetServo': 'DO_SET_SERVO',
    'SetRelay': 'DO_SET_RELAY',
    'RepeatServo': 'DO_REPEAT_SERVO',
    'RepeatRelay': 'DO_REPEAT_RELAY',
    'DigiCamCfg': 'DO_DIGICAM_CONFIGURE',
    'DigiCamCtrl': 'DO_DIGICAM_CONTROL',
    'SetCamTrigDst': 'DO_SET_CAM_TRIGG_DIST',
    'SetROILocation': 'DO_SET_ROI_LOCATION',
    'SetROINone': 'DO_SET_ROI_NONE',
    'SetROI': 'DO_SET_ROI',
    'SetReverse': 'DO_SET_REVERSE',
    'SetRepeatDist': 'DO_SET_RESUME_REPEAT_DIST',
    'GuidedLimits': 'DO_GUIDED_LIMITS',
    'Takeoff': 'TAKEOFF',
    'Land': 'LAND',
    'ContinueAndChangeAlt': 'CONTINUE_AND_CHANGE_ALT',
    'AltitudeWait': 'ALTITUDE_WAIT',
    'VTOLTakeoff': 'VTOL_TAKEOFF',
    'VTOLLand': 'VTOL_LAND',
    'InvertedFlight': 'DO_INVERTED_FLIGHT',
    'FenceEnable': 'DO_FENCE_ENABLE',
    'AutoTuneEnable': 'DO_AUTOTUNE_ENABLE',
    'VTOLTransition': 'DO_VTOL_TRANSITION',
    'EngineControl': 'DO_ENGINE_CONTROL',
    'ReturnPathStart': 'DO_RETURN_PATH_START',
    'LandStart': 'DO_LAND_START',
    'Delay': 'DELAY',
    'Gripper': 'DO_GRIPPER',
    'PayloadPlace': 'PAYLOAD_PLACE',
    'Parachute': 'DO_PARACHUTE',
    'Sprayer': 'DO_SPRAYER',
    'AuxFunction': 'DO_AUX_FUNCTION',
    'MountControl': 'DO_MOUNT_CONTROL',
    'Jump': 'DO_JUMP',
    'JumpToTag': 'DO_JUMP_TAG',
    'Tag': 'JUMP_TAG',
    'Go Around': 'DO_GO_AROUND',
    'NavScriptTime': 'SCRIPT_TIME',
    'PauseContinue': 'DO_PAUSE_CONTINUE',
    'GimbalPitchYaw': 'DO_GIMBAL_MANAGER_PITCHYAW',
    'ImageStartCapture': 'IMAGE_START_CAPTURE',
    'ImageStopCapture': 'IMAGE_STOP_CAPTURE',
    'SetCameraZoom': 'SET_CAMERA_ZOOM',
    'SetCameraFocus': 'SET_CAMERA_FOCUS',
    'SetCameraSource': 'SET_CAMERA_SOURCE',
    'VideoStartCapture': 'VIDEO_START_CAPTURE',
    'VideoStopCapture': 'VIDEO_STOP_CAPTURE',
    'ROIWPNextOffset': 'DO_SET_ROI_WPNEXT_OFFSET',
  };

  static final Map<String, (String zh, String en)> _fallbackLabels = {
    'ArcWP': (AppText.ui('圆弧航点'), 'Arc waypoint'),
    'Winch': (AppText.ui('绞盘'), 'Winch'),
    'Scripting': (AppText.ui('脚本'), 'Scripting'),
    'NavAttitudeTime': (AppText.ui('姿态定时'), 'Nav attitude time'),
  };

  static String localize(String token, String localeName) {
    final trimmed = token.trim();
    if (trimmed.isEmpty) return token;

    final mappedMav = _apShortToMavName[trimmed] ??
        (_byMavName.containsKey(trimmed.toUpperCase())
            ? trimmed.toUpperCase()
            : null);
    if (mappedMav != null) {
      final entry = _byMavName[mappedMav];
      if (entry != null) {
        return entry.localizedLabel(localeName);
      }
    }

    final fallback = _fallbackLabels[trimmed];
    if (fallback != null) {
      return missionL(fallback.$1, fallback.$2, localeName);
    }

    return _humanizeApShortName(trimmed, localeName);
  }

  static String _humanizeApShortName(String name, String localeName) {
    if (!missionLocaleIsZh(localeName)) {
      return name.replaceAllMapped(
        RegExp(r'([a-z])([A-Z])'),
        (m) => '${m.group(1)} ${m.group(2)}',
      );
    }
    return name;
  }
}
