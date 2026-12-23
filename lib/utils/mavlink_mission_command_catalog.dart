// ignore_for_file: constant_identifier_names
//
// Mission Planner（ArduPilot）风格任务命令目录：与 MP 下拉及 MAVLink MAV_CMD 对齐。
// ArduPilot 扩展命令 ID 参考 MissionPlanner ExtLibs/Mavlink/Mavlink.cs（如 ALTITUDE_WAIT=83）。

import 'package:dart_mavlink/dialects/common.dart' as m;

import 'mavlink_mission_vehicle_support.dart';
import 'mission_i18n.dart';
import 'vehicle_type_detector.dart';
import '../utils/app_text.dart';

/// 单条任务命令元数据（用于下拉与「是否编辑经纬高」）。
class MavlinkMissionCommandEntry {
  const MavlinkMissionCommandEntry({
    required this.id,
    required this.mavName,
    required this.labelZh,
    this.labelEn,
    required this.needsCoordinateInputs,
  });

  /// [MISSION_ITEM_INT.command]
  final int id;

  /// MAV_CMD 英文名（与 MP / MAVLink 一致，便于对照日志）。
  final String mavName;

  /// 中文简短说明（界面展示）。
  final String labelZh;

  /// 英文简短说明；未填时由 [mavName] 推导。
  final String? labelEn;

  /// 是否在航点编辑器中显示经纬度与高度（与 MP「位置」列逻辑相近）。
  final bool needsCoordinateInputs;

  String localizedLabel(String localeName) {
    if (missionLocaleIsZh(localeName)) return labelZh;
    if (labelEn != null && labelEn!.isNotEmpty) return labelEn!;
    return humanizeMavCommandName(mavName);
  }

  String localizedDropdownLabel(String localeName) =>
      '${localizedLabel(localeName)}  ($mavName)';

  @Deprecated('Use localizedDropdownLabel(localeName)')
  String get dropdownLabel => localizedDropdownLabel('zh');
}

/// 与 Mission Planner 航点类型下拉对齐的常用/完整集合（含 ArduPilot 扩展）。
const List<MavlinkMissionCommandEntry> mavlinkMissionPlannerStyleCommands = [
  // --- 占位 / 未知 ---
  MavlinkMissionCommandEntry(
    id: 0,
    mavName: 'UNKNOWN',
    labelZh: '未知 / 占位',
    needsCoordinateInputs: false,
  ),
  // --- 主导航（MAV_CMD_NAV_*）---
  MavlinkMissionCommandEntry(
    id: m.mavCmdNavWaypoint,
    mavName: 'WAYPOINT',
    labelZh: '航点',
    needsCoordinateInputs: true,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdNavLoiterUnlim,
    mavName: 'LOITER_UNLIM',
    labelZh: '无限盘旋',
    needsCoordinateInputs: true,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdNavLoiterTurns,
    mavName: 'LOITER_TURNS',
    labelZh: '盘旋圈数',
    needsCoordinateInputs: true,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdNavLoiterTime,
    mavName: 'LOITER_TIME',
    labelZh: '定时盘旋',
    needsCoordinateInputs: true,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdNavLoiterToAlt,
    mavName: 'LOITER_TO_ALT',
    labelZh: '盘旋至高度',
    needsCoordinateInputs: true,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdNavReturnToLaunch,
    mavName: 'RETURN_TO_LAUNCH',
    labelZh: '返航 (RTL)',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdNavLand,
    mavName: 'LAND',
    labelZh: '降落',
    needsCoordinateInputs: true,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdNavTakeoff,
    mavName: 'TAKEOFF',
    labelZh: '起飞',
    needsCoordinateInputs: true,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdNavLandLocal,
    mavName: 'LAND_LOCAL',
    labelZh: '本地降落',
    needsCoordinateInputs: true,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdNavTakeoffLocal,
    mavName: 'TAKEOFF_LOCAL',
    labelZh: '本地起飞',
    needsCoordinateInputs: true,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdNavFollow,
    mavName: 'NAV_FOLLOW',
    labelZh: '跟随',
    needsCoordinateInputs: true,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdNavContinueAndChangeAlt,
    mavName: 'CONTINUE_AND_CHANGE_ALT',
    labelZh: '继续并改变高度',
    needsCoordinateInputs: true,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoFollow,
    mavName: 'DO_FOLLOW',
    labelZh: '执行跟随',
    needsCoordinateInputs: true,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoFollowReposition,
    mavName: 'DO_FOLLOW_REPOSITION',
    labelZh: '跟随重定位',
    needsCoordinateInputs: true,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoOrbit,
    mavName: 'DO_ORBIT',
    labelZh: '轨道盘旋',
    needsCoordinateInputs: true,
  ),
  MavlinkMissionCommandEntry(
    id: 80, // mavCmdNavRoi (deprecated in MAVLink, MP 仍列出)
    mavName: 'NAV_ROI',
    labelZh: 'ROI 区域 (旧)',
    needsCoordinateInputs: true,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdNavPathplanning,
    mavName: 'NAV_PATHPLANNING',
    labelZh: '路径规划',
    needsCoordinateInputs: true,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdNavSplineWaypoint,
    mavName: 'SPLINE_WAYPOINT',
    labelZh: '样条航点',
    needsCoordinateInputs: true,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdNavVtolTakeoff,
    mavName: 'VTOL_TAKEOFF',
    labelZh: '垂起起飞',
    needsCoordinateInputs: true,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdNavVtolLand,
    mavName: 'VTOL_LAND',
    labelZh: '垂起降落',
    needsCoordinateInputs: true,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdNavGuidedEnable,
    mavName: 'NAV_GUIDED_ENABLE',
    labelZh: '引导模式航点',
    needsCoordinateInputs: true,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdNavDelay,
    mavName: 'DELAY',
    labelZh: '航点延时',
    needsCoordinateInputs: true,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdNavPayloadPlace,
    mavName: 'PAYLOAD_PLACE',
    labelZh: '载荷投放',
    needsCoordinateInputs: true,
  ),
  // ArduPilot: MAV_CMD_NAV_ALTITUDE_WAIT
  MavlinkMissionCommandEntry(
    id: 83,
    mavName: 'ALTITUDE_WAIT',
    labelZh: '高度等待 (AP)',
    needsCoordinateInputs: true,
  ),
  // --- 条件项 ---
  MavlinkMissionCommandEntry(
    id: m.mavCmdConditionDelay,
    mavName: 'CONDITION_DELAY',
    labelZh: '条件延时',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdConditionChangeAlt,
    mavName: 'CONDITION_CHANGE_ALT',
    labelZh: '条件变高',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdConditionDistance,
    mavName: 'CONDITION_DISTANCE',
    labelZh: '条件距离',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdConditionYaw,
    mavName: 'CONDITION_YAW',
    labelZh: '条件偏航',
    needsCoordinateInputs: false,
  ),
  // --- DO_* 常用 ---
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoSetMode,
    mavName: 'DO_SET_MODE',
    labelZh: '设置模式',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoJump,
    mavName: 'DO_JUMP',
    labelZh: '跳转',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoChangeSpeed,
    mavName: 'DO_CHANGE_SPEED',
    labelZh: '改变速度',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoSetHome,
    mavName: 'DO_SET_HOME',
    labelZh: '设置家点',
    needsCoordinateInputs: true,
  ),
  MavlinkMissionCommandEntry(
    id: 180, // mavCmdDoSetParameter (deprecated)
    mavName: 'DO_SET_PARAMETER',
    labelZh: '设置参数',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoSetRelay,
    mavName: 'DO_SET_RELAY',
    labelZh: '继电器',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoRepeatRelay,
    mavName: 'DO_REPEAT_RELAY',
    labelZh: '重复继电器',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoSetServo,
    mavName: 'DO_SET_SERVO',
    labelZh: '设置舵机',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoRepeatServo,
    mavName: 'DO_REPEAT_SERVO',
    labelZh: '重复舵机',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoFlighttermination,
    mavName: 'DO_FLIGHTTERMINATION',
    labelZh: '终止飞行',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoChangeAltitude,
    mavName: 'DO_CHANGE_ALTITUDE',
    labelZh: '改变高度',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoSetActuator,
    mavName: 'DO_SET_ACTUATOR',
    labelZh: '设置执行器',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoReturnPathStart,
    mavName: 'DO_RETURN_PATH_START',
    labelZh: '返航路径起点',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoLandStart,
    mavName: 'DO_LAND_START',
    labelZh: '着陆序列起点',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoRallyLand,
    mavName: 'DO_RALLY_LAND',
    labelZh: '集结点着陆',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoGoAround,
    mavName: 'DO_GO_AROUND',
    labelZh: '复飞',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoReposition,
    mavName: 'DO_REPOSITION',
    labelZh: '重定位',
    needsCoordinateInputs: true,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoPauseContinue,
    mavName: 'DO_PAUSE_CONTINUE',
    labelZh: '暂停/继续',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoSetReverse,
    mavName: 'DO_SET_REVERSE',
    labelZh: '设置倒车',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoSetRoiLocation,
    mavName: 'DO_SET_ROI_LOCATION',
    labelZh: '设置 ROI 位置',
    needsCoordinateInputs: true,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoSetRoiWpnextOffset,
    mavName: 'DO_SET_ROI_WPNEXT_OFFSET',
    labelZh: 'ROI 相对下一点',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoSetRoiNone,
    mavName: 'DO_SET_ROI_NONE',
    labelZh: '清除 ROI',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoSetRoiSysid,
    mavName: 'DO_SET_ROI_SYSID',
    labelZh: 'ROI 跟随目标',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoControlVideo,
    mavName: 'DO_CONTROL_VIDEO',
    labelZh: '视频控制',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: 201, // mavCmdDoSetRoi (deprecated)
    mavName: 'DO_SET_ROI',
    labelZh: '设置 ROI',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoDigicamConfigure,
    mavName: 'DO_DIGICAM_CONFIGURE',
    labelZh: '相机配置',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoDigicamControl,
    mavName: 'DO_DIGICAM_CONTROL',
    labelZh: '相机控制',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: 204, // mavCmdDoMountConfigure (deprecated)
    mavName: 'DO_MOUNT_CONFIGURE',
    labelZh: '云台配置',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: 205, // mavCmdDoMountControl (deprecated)
    mavName: 'DO_MOUNT_CONTROL',
    labelZh: '云台控制',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoSetCamTriggDist,
    mavName: 'DO_SET_CAM_TRIGG_DIST',
    labelZh: '定距拍照',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoFenceEnable,
    mavName: 'DO_FENCE_ENABLE',
    labelZh: '围栏开关',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoParachute,
    mavName: 'DO_PARACHUTE',
    labelZh: '降落伞',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoMotorTest,
    mavName: 'DO_MOTOR_TEST',
    labelZh: '电机测试',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoInvertedFlight,
    mavName: 'DO_INVERTED_FLIGHT',
    labelZh: '倒飞',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoGripper,
    mavName: 'DO_GRIPPER',
    labelZh: '机械爪',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoAutotuneEnable,
    mavName: 'DO_AUTOTUNE_ENABLE',
    labelZh: '自动调参',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdNavSetYawSpeed,
    mavName: 'NAV_SET_YAW_SPEED',
    labelZh: '偏航与速度',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoSetCamTriggInterval,
    mavName: 'DO_SET_CAM_TRIGG_INTERVAL',
    labelZh: '定时间隔拍照',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: 220, // mavCmdDoMountControlQuat (deprecated)
    mavName: 'DO_MOUNT_CONTROL_QUAT',
    labelZh: '云台四元数 (旧)',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoGuidedMaster,
    mavName: 'DO_GUIDED_MASTER',
    labelZh: '引导主控',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoGuidedLimits,
    mavName: 'DO_GUIDED_LIMITS',
    labelZh: '引导限制',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoEngineControl,
    mavName: 'DO_ENGINE_CONTROL',
    labelZh: '发动机控制',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoSetMissionCurrent,
    mavName: 'DO_SET_MISSION_CURRENT',
    labelZh: '设置当前任务项',
    needsCoordinateInputs: false,
  ),
  // ArduPilot 扩展 DO_*
  MavlinkMissionCommandEntry(
    id: 215,
    mavName: 'DO_SET_RESUME_REPEAT_DIST',
    labelZh: '恢复重复距离 (AP)',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: 216,
    mavName: 'DO_SPRAYER',
    labelZh: '喷洒 (AP)',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: 217,
    mavName: 'DO_SEND_SCRIPT_MESSAGE',
    labelZh: '脚本消息 (AP)',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: 218,
    mavName: 'DO_AUX_FUNCTION',
    labelZh: '辅助功能 (AP)',
    needsCoordinateInputs: false,
  ),
  // --- 跳转标签 ---
  MavlinkMissionCommandEntry(
    id: m.mavCmdJumpTag,
    mavName: 'JUMP_TAG',
    labelZh: '跳转标签',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoJumpTag,
    mavName: 'DO_JUMP_TAG',
    labelZh: '按标签跳转',
    needsCoordinateInputs: false,
  ),
  // --- 云台管理器 ---
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoGimbalManagerPitchyaw,
    mavName: 'DO_GIMBAL_MANAGER_PITCHYAW',
    labelZh: '云台俯仰偏航',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoGimbalManagerConfigure,
    mavName: 'DO_GIMBAL_MANAGER_CONFIGURE',
    labelZh: '云台管理器配置',
    needsCoordinateInputs: false,
  ),
  // --- 相机 / 媒体 ---
  MavlinkMissionCommandEntry(
    id: m.mavCmdSetCameraMode,
    mavName: 'SET_CAMERA_MODE',
    labelZh: '相机模式',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdSetCameraZoom,
    mavName: 'SET_CAMERA_ZOOM',
    labelZh: '相机变焦',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdSetCameraFocus,
    mavName: 'SET_CAMERA_FOCUS',
    labelZh: '相机对焦',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdSetStorageUsage,
    mavName: 'SET_STORAGE_USAGE',
    labelZh: '存储用途',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdSetCameraSource,
    mavName: 'SET_CAMERA_SOURCE',
    labelZh: '相机源',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdImageStartCapture,
    mavName: 'IMAGE_START_CAPTURE',
    labelZh: '开始拍照',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdImageStopCapture,
    mavName: 'IMAGE_STOP_CAPTURE',
    labelZh: '停止拍照',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoTriggerControl,
    mavName: 'DO_TRIGGER_CONTROL',
    labelZh: '触发控制',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdCameraStopTracking,
    mavName: 'CAMERA_STOP_TRACKING',
    labelZh: '停止跟踪',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdVideoStartCapture,
    mavName: 'VIDEO_START_CAPTURE',
    labelZh: '开始录像',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdVideoStopCapture,
    mavName: 'VIDEO_STOP_CAPTURE',
    labelZh: '停止录像',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdVideoStartStreaming,
    mavName: 'VIDEO_START_STREAMING',
    labelZh: '开始推流',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdVideoStopStreaming,
    mavName: 'VIDEO_STOP_STREAMING',
    labelZh: '停止推流',
    needsCoordinateInputs: false,
  ),
  MavlinkMissionCommandEntry(
    id: m.mavCmdObliqueSurvey,
    mavName: 'OBLIQUE_SURVEY',
    labelZh: '倾斜摄影',
    needsCoordinateInputs: false,
  ),
  // --- VTOL ---
  MavlinkMissionCommandEntry(
    id: m.mavCmdDoVtolTransition,
    mavName: 'DO_VTOL_TRANSITION',
    labelZh: '垂起模式转换',
    needsCoordinateInputs: false,
  ),
  // ArduPilot: MAV_CMD_NAV_SCRIPT_TIME
  MavlinkMissionCommandEntry(
    id: 42702,
    mavName: 'SCRIPT_TIME',
    labelZh: '脚本时间 (AP)',
    needsCoordinateInputs: false,
  ),
];

/// 查询与推断工具。
abstract final class MavlinkMissionCommandCatalog {
  MavlinkMissionCommandCatalog._();

  static final Map<int, MavlinkMissionCommandEntry> _byId = () {
    final m = <int, MavlinkMissionCommandEntry>{};
    for (final e in mavlinkMissionPlannerStyleCommands) {
      m[e.id] = e;
    }
    return m;
  }();

  /// 下拉用：按命令号排序，并把当前选中但不在表中的命令插到最前。
  static List<MavlinkMissionCommandEntry> dropdownEntriesFor(
    int selectedCommand, {
    VehicleType vehicleType = VehicleType.unknown,
  }) {
    final out = List<MavlinkMissionCommandEntry>.from(
      mavlinkMissionPlannerStyleCommands.where(
        (e) =>
            (selectedCommand == 0 || e.id != 0) &&
            MavlinkMissionVehicleSupport.supportsCommand(e.id, vehicleType),
      ),
    );
    if (_byId[selectedCommand] == null) {
      out.insert(
        0,
        MavlinkMissionCommandEntry(
          id: selectedCommand,
          mavName: 'RAW',
          labelZh: '未列出命令',
          labelEn: 'Unlisted command',
          needsCoordinateInputs: inferNeedsCoordinateInputs(selectedCommand),
        ),
      );
    }
    out.sort((a, b) => a.id.compareTo(b.id));
    return out;
  }

  /// 中文标签；未知命令返回「未列出命令 (id)」。
  static String labelZhFor(int command) {
    final e = _byId[command];
    if (e != null) return e.labelZh;
    return '${AppText.ui('未列出命令 (')}${command}${')'}';
  }

  /// 按 locale 返回命令标签。
  static String labelFor(int command, String localeName) {
    final e = _byId[command];
    if (e != null) return e.localizedLabel(localeName);
    return missionL(
        '${AppText.ui('未列出命令 (')}${command}${')'}', 'Unlisted command ($command)', localeName);
  }

  /// 是否显示经纬高编辑区。
  static bool needsCoordinateInputs(int command) {
    return _byId[command]?.needsCoordinateInputs ??
        inferNeedsCoordinateInputs(command);
  }

  /// 起飞类 NAV 命令：带坐标时按 MP 口径可作为地图航线顶点。
  static bool isTakeoffProcedureCommand(int command) {
    return command == m.mavCmdNavTakeoff ||
        command == m.mavCmdNavTakeoffLocal ||
        command == m.mavCmdNavVtolTakeoff;
  }

  /// 降落类 NAV 命令：带坐标时按 MP 口径可作为地图航线顶点。
  static bool isLandingProcedureCommand(int command) {
    return command == m.mavCmdNavLand ||
        command == m.mavCmdNavLandLocal ||
        command == m.mavCmdNavVtolLand;
  }

  /// 起飞/降落 NAV 命令集合；用于判断 HOME 辅助线和航线切段策略。
  static bool isTakeoffOrLandingProcedureCommand(int command) {
    return isTakeoffProcedureCommand(command) ||
        isLandingProcedureCommand(command);
  }

  /// MP `WPOverlay` 的例外：`DO_LAND_START` 带坐标时会接入并切分航线。
  static bool isLandStartCommand(int command) {
    return command == m.mavCmdDoLandStart;
  }

  /// MP 在 LAND/VTOL_LAND 带坐标后立即结束当前航线段。
  static bool isMapPathTerminalLandingCommand(int command) {
    return command == m.mavCmdNavLand || command == m.mavCmdNavVtolLand;
  }

  /// 飞控会实际导航到达的任务命令（与 Mission Planner [WPOverlay]「navigatable points」一致）。
  ///
  /// 默认不含 `DO_*`（≥95）：如 `DO_SET_ROI`、`DO_CHANGE_SPEED` 等只在上一导航点执行，
  /// 飞机不会飞到其坐标。`DO_LAND_START` 是 MP `WPOverlay` 的单独例外，由上层特判。
  static bool isNavFlyToCommand(int command) {
    const int mavCmdNavLast = 95;
    if (command == 0) return false;
    if (command >= mavCmdNavLast) return false;
    if (command == m.mavCmdNavReturnToLaunch ||
        command == m.mavCmdNavContinueAndChangeAlt ||
        command == m.mavCmdNavDelay ||
        command == m.mavCmdNavGuidedEnable) {
      return false;
    }
    return true;
  }

  /// 是否在任务规划地图上绘制带序号的航点标记。
  ///
  /// 仅 [isNavFlyToCommand] 且坐标有效时显示；`DO_*`、ROI、着陆序列标记等不在此绘制
  /// （与 MP 对 `DO_PARACHUTE`、`DO_CHANGE_SPEED` 等不在地图加圆圈序号的行为一致）。
  /// [x]/[y] 为任务项 `x`/`y`（int32，度×1e7），与 MP 的 `lat/lng` 是否为零判定一致。
  static bool showsWaypointMarkerOnMissionMap({
    required int seq,
    required int command,
    required int x,
    required int y,
  }) {
    if (seq == 0) return false;

    final hasPos = x != 0 || y != 0;

    // DO_LAND_START 带坐标时在列表中为独立行，需与序号对齐并支持拖动。
    if (command == m.mavCmdDoLandStart) {
      return hasPos;
    }

    if (!isNavFlyToCommand(command)) return false;

    if ((command == m.mavCmdNavLand || command == m.mavCmdNavVtolLand) &&
        !hasPos) {
      return false;
    }

    if (command == m.mavCmdNavLoiterUnlim ||
        command == m.mavCmdNavLoiterTurns ||
        command == m.mavCmdNavLoiterTime ||
        command == m.mavCmdNavLoiterToAlt) {
      if (!hasPos) return false;
    }

    if (command == m.mavCmdNavWaypoint && !hasPos) {
      return false;
    }

    return hasPos;
  }

  /// 表外命令的启发式（与 MP 常见 NAV/DO 行为一致）。
  static bool inferNeedsCoordinateInputs(int command) {
    if (command == m.mavCmdNavReturnToLaunch) return false;
    if (command >= 16 && command <= 19) return true;
    if (command == 21 || command == 22) return true;
    if (command == 25 ||
        command == 30 ||
        command == 31 ||
        command == 34 ||
        (command >= 80 && command <= 85) ||
        (command >= 92 && command <= 94) ||
        command == 83) {
      return true;
    }
    if (command == m.mavCmdDoSetHome ||
        command == m.mavCmdDoSetRoiLocation ||
        command == m.mavCmdDoReposition) {
      return true;
    }
    return false;
  }
}
