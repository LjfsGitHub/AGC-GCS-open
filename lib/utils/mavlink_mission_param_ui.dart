// ignore_for_file: constant_identifier_names
//
// 航点编辑器：各 MAV_CMD 的 param1–4 标签与新建时的建议默认值（对齐 MAVLink / ArduPilot / MP 常见用法）。

import 'package:dart_mavlink/dialects/common.dart' as m;

import 'mavlink_mission_vehicle_support.dart';
import 'mission_i18n.dart';
import 'vehicle_type_detector.dart';

/// 四个参数输入框的标签与是否显示。
class MavlinkMissionParamUiSpec {
  const MavlinkMissionParamUiSpec({
    required this.label1,
    required this.label2,
    required this.label3,
    required this.label4,
    this.show1 = true,
    this.show2 = true,
    this.show3 = true,
    this.show4 = true,
  });

  final String label1;
  final String label2;
  final String label3;
  final String label4;
  final bool show1;
  final bool show2;
  final bool show3;
  final bool show4;
}

/// 参数 UI 与默认值。
abstract final class MavlinkMissionParamUi {
  MavlinkMissionParamUi._();

  static String _l(String zh, String en, String loc) => missionL(zh, en, loc);

  static MavlinkMissionParamUiSpec genericFor(String localeName) =>
      MavlinkMissionParamUiSpec(
        label1: _l('参数1', 'Parameter 1', localeName),
        label2: _l('参数2', 'Parameter 2', localeName),
        label3: _l('参数3', 'Parameter 3', localeName),
        label4: _l('参数4', 'Parameter 4', localeName),
      );

  /// 新建航点时的建议 param1–4（编辑已有项时不应调用覆盖）。
  static List<double> defaultParamsFor(
    int command, {
    VehicleType vehicleType = VehicleType.unknown,
  }) {
    final loiterR =
        MavlinkMissionVehicleSupport.defaultLoiterRadiusM(vehicleType);
    final acceptR =
        MavlinkMissionVehicleSupport.defaultAcceptRadiusM(vehicleType);
    final fwXTrack =
        MavlinkMissionVehicleSupport.isFixedWingLike(vehicleType) ? 1.0 : 0.0;
    switch (command) {
      case 16:
        return [0, acceptR, 0, 0];
      case 17:
        return [0, 0, loiterR, 0];
      case 18:
        return [1, 0, loiterR, fwXTrack];
      case 19:
        return [30, 0, loiterR, fwXTrack];
      case 31: // LOITER_TO_ALT：p1=对准下一航向，p2=半径，p3=空，高度在 z
        return [1, loiterR, 0, fwXTrack];
      case 178:
        return [0, 10, -1, 0];
      case 177:
        return [1, 1, 0, 0];
      case 183:
        return [1, 1500, 0, 0];
      case 208: // DO_PARACHUTE：常见为释放=2
        return [2, 0, 0, 0];
      case 3000: // DO_VTOL_TRANSITION：4=固定翼
        return [4, 0, 0, 0];
      case 600: // JUMP_TAG
        return [1, 0, 0, 0];
      case 601: // DO_JUMP_TAG
        return [1, 1, 0, 0];
      case 531: // SET_CAMERA_ZOOM
      case 532: // SET_CAMERA_FOCUS
        return [0, 0, 0, 0];
      case 2000:
        return [0, 0, 1, 0];
      case 2500:
        return [0, 0, 0, 0];
      case 2501:
        return [0, 0, 0, 0];
      case 2001:
      case 197: // ROI_NONE
        return [0, 0, 0, 0];
      case 176: // DO_SET_MODE
        return [1, 0, 0, 0]; // 常配合 custom_mode，仅作占位
      case 218: // DO_AUX_FUNCTION
        return [0, 0, 0, 0]; // 由用户填 aux 通道与档位
      case 22:
        if (MavlinkMissionVehicleSupport.isFixedWingLike(vehicleType)) {
          return [15, 0, 0, 0];
        }
        return [0, 0, 0, 0];
      case 112:
        return [10, 0, 0, 0];
      case 113:
        return [0, 3, 0, 0];
      case 114:
        return [100, 0, 0, 0];
      case 115:
        return [0, 20, 1, 0];
      case 181:
      case 182:
        return [0, 0, 0, 0];
      case 184:
        return [1, 1500, 1, 1];
      case 189:
      case 188:
      case 190:
      case 191:
        return [0, 0, 0, 0];
      case 192:
        return [0, 0, 0, 0];
      case 193:
        return [0, 0, 0, 0];
      case 194:
        return [0, 0, 0, 0];
      case 207:
        return [0, 0, 0, 0];
      case 211:
        return [0, 0, 0, 0];
      case 212:
        return [1, 0, 0, 0];
      case 215:
        return [0, 0, 0, 0];
      case 216:
        return [1, 0, 0, 0];
      case 217:
        return [0, 0, 0, 0];
      case 223:
        return [0, 0, 0, 0];
      case 224:
        return [0, 0, 0, 0];
      case 1000:
        return [0, 0, 0, 0];
      case 1001:
        return [0, 0, 0, 0];
      case 530:
        return [0, 0, 0, 0];
      case 534:
        return [0, 0, 0, 0];
      case 2003:
        return [0, 0, 0, 0];
      case 42702:
        return [0, 0, 0, 0];
      default:
        return [0, 0, 0, 0];
    }
  }

  /// 参数标签与显隐。
  static MavlinkMissionParamUiSpec specFor(
    int command,
    String localeName, {
    VehicleType vehicleType = VehicleType.unknown,
  }) {
    final isFw = MavlinkMissionVehicleSupport.isFixedWingLike(vehicleType);
    final isMc = MavlinkMissionVehicleSupport.isMulticopterLike(vehicleType);
    final showFwXTrack =
        isFw || vehicleType == VehicleType.unknown;
    switch (command) {
      case 16:
        return MavlinkMissionParamUiSpec(
          label1: _l('停留时间 (秒，0=立即通过)', 'Hold time (s, 0=pass through immediately)', localeName),
          label2: isFw
              ? _l('接受半径 (米，固定翼)', 'Accept radius (m, fixed-wing)', localeName)
              : _l('接受半径 (米)', 'Accept radius (m)', localeName),
          label3: isMc
              ? _l('通过半径 (米，多轴建议 0)', 'Pass radius (m, multicopter often 0)', localeName)
              : _l('通过半径 (米，0=全向)', 'Pass radius (m, 0=omni)', localeName),
          label4: isMc
              ? _l('偏航角 (度，0=不指定；到点后转向)',
                  'Yaw (deg, 0=unspecified; turns after arriving)', localeName)
              : _l('偏航角 (度，0=不指定)', 'Yaw (deg, 0=unspecified)', localeName),
        );
      case 82:
        return MavlinkMissionParamUiSpec(
          label1: _l('停留时间 (秒)', 'Hold time (s)', localeName),
          label2: _l('接受半径 (米)', 'Accept radius (m)', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show3: false,
          show4: false,
        );
      case 22:
        return MavlinkMissionParamUiSpec(
          label1: isFw
              ? _l('最小俯仰角 (度)', 'Min pitch (deg)', localeName)
              : _l('最小俯仰角 (度，多轴常 0)', 'Min pitch (deg, multicopter often 0)', localeName),
          label2: _l('未使用', 'Unused', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('偏航角 (度)', 'Yaw (deg)', localeName),
          show2: false,
          show3: false,
        );
      case 21:
        return MavlinkMissionParamUiSpec(
          label1: _l('中止高度 (米)', 'Abort altitude (m)', localeName),
          label2: _l('降落方向 (度)', 'Landing direction (deg)', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('偏航角 (度)', 'Yaw (deg)', localeName),
          show3: false,
        );
      case 20:
        return MavlinkMissionParamUiSpec(
          label1: _l('未使用', 'Unused', localeName),
          label2: _l('未使用', 'Unused', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show1: false,
          show2: false,
          show3: false,
          show4: false,
        );
      case 17:
        return MavlinkMissionParamUiSpec(
          label1: _l('保留 (0)', 'Reserved (0)', localeName),
          label2: _l('保留 (0)', 'Reserved (0)', localeName),
          label3: _l('盘旋半径 (米，正=顺时针)', 'Loiter radius (m, positive=clockwise)', localeName),
          label4: _l('偏航角 (度)', 'Yaw (deg)', localeName),
          show1: false,
          show2: false,
        );
      case 19:
        return MavlinkMissionParamUiSpec(
          label1: _l('盘旋时间 (秒)', 'Loiter time (s)', localeName),
          label2: _l('离场对准下一航向 (0=否, 1=是)', 'Exit aligned to next WP (0=no, 1=yes)', localeName),
          label3: _l('盘旋半径 (米，正=顺时针；AP 回读可能为±1 表方向)', 'Loiter radius (m, positive=clockwise; AP may read ±1 for direction)', localeName),
          label4: showFwXTrack
              ? _l('XTrack/出口 (0/1，固定翼)', 'XTrack/exit (0/1, fixed-wing)', localeName)
              : _l('偏航角 (度，0=不指定)', 'Yaw (deg, 0=unspecified)', localeName),
        );
      case 18:
        return MavlinkMissionParamUiSpec(
          label1: _l('盘旋圈数', 'Number of turns', localeName),
          label2: _l('离场对准下一航向 (0=否, 1=是)', 'Exit aligned to next WP (0=no, 1=yes)', localeName),
          label3: _l('盘旋半径 (米)', 'Loiter radius (m)', localeName),
          label4: showFwXTrack
              ? _l('XTrack/出口 (0/1)', 'XTrack/exit (0/1)', localeName)
              : _l('偏航角 (度，0=不指定)', 'Yaw (deg, 0=unspecified)', localeName),
        );
      case 31: // LOITER_TO_ALT：高度只在「高度(m)」/ z，不在 param1
        return MavlinkMissionParamUiSpec(
          label1: _l('离场对准下一航向 (0=否, 1=是)', 'Exit aligned to next WP (0=no, 1=yes)', localeName),
          label2: _l('盘旋半径 (米，正=顺时针)', 'Loiter radius (m, positive=clockwise)', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: showFwXTrack
              ? _l('XTrack/出口 (0/1)', 'XTrack/exit (0/1)', localeName)
              : _l('偏航角 (度，0=不指定)', 'Yaw (deg, 0=unspecified)', localeName),
          show3: false,
        );
      case 30: // CONTINUE_AND_CHANGE_ALT
        return MavlinkMissionParamUiSpec(
          label1: _l('爬升率 (m/s，正负表升降)', 'Climb rate (m/s, sign indicates up/down)', localeName),
          label2: _l('目标高度 (米)', 'Target altitude (m)', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show3: false,
          show4: false,
        );
      case 83: // ALTITUDE_WAIT (AP)
        return MavlinkMissionParamUiSpec(
          label1: _l('目标高度 (米)', 'Target altitude (m)', localeName),
          label2: _l('爬升率 (m/s)', 'Climb rate (m/s)', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show3: false,
          show4: false,
        );
      case 84: // VTOL_TAKEOFF
        return MavlinkMissionParamUiSpec(
          label1: _l('过渡模式/标志 (视固件)', 'Transition mode/flags (firmware-specific)', localeName),
          label2: _l('未使用', 'Unused', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('偏航角 (度)', 'Yaw (deg)', localeName),
          show2: false,
          show3: false,
        );
      case 85: // VTOL_LAND
        return MavlinkMissionParamUiSpec(
          label1: _l('未使用', 'Unused', localeName),
          label2: _l('未使用', 'Unused', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('偏航角 (度)', 'Yaw (deg)', localeName),
          show1: false,
          show2: false,
          show3: false,
        );
      case 92: // NAV_GUIDED_ENABLE
        return MavlinkMissionParamUiSpec(
          label1: _l('使能 (1=进入引导, 0=退出)', 'Enable (1=enter guided, 0=exit)', localeName),
          label2: _l('未使用', 'Unused', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show2: false,
          show3: false,
          show4: false,
        );
      case 93: // NAV_DELAY
        return MavlinkMissionParamUiSpec(
          label1: _l('时 (小时，可 0)', 'Hours (may be 0)', localeName),
          label2: _l('分', 'Minutes', localeName),
          label3: _l('秒', 'Seconds', localeName),
          label4: _l('毫秒×10 (通常 0)', 'Milliseconds ×10 (usually 0)', localeName),
        );
      case 94: // PAYLOAD_PLACE
        return MavlinkMissionParamUiSpec(
          label1: _l('最大下降速度 (m/s)', 'Max descent speed (m/s)', localeName),
          label2: _l('未使用', 'Unused', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show2: false,
          show3: false,
          show4: false,
        );
      case 23:
      case 24:
        return MavlinkMissionParamUiSpec(
          label1: _l('参数1 (视 frame/固件)', 'Param 1 (per frame/firmware)', localeName),
          label2: _l('参数2', 'Parameter 2', localeName),
          label3: _l('参数3', 'Parameter 3', localeName),
          label4: _l('偏航角 (度)', 'Yaw (deg)', localeName),
        );
      case 25:
      case 32:
      case 33:
        return genericFor(localeName);
      case 34: // DO_ORBIT
        return MavlinkMissionParamUiSpec(
          label1: _l('半径 (米，负=顺时针)', 'Radius (m, negative=clockwise)', localeName),
          label2: _l('速度 (m/s)', 'Speed (m/s)', localeName),
          label3: _l('朝向 (度，0=朝圆心)', 'Heading (deg, 0=toward center)', localeName),
          label4: _l('绕圈数 (0=无限)', 'Number of orbits (0=infinite)', localeName),
        );
      case 80:
        return MavlinkMissionParamUiSpec(
          label1: _l('ROI 类型/模式 (旧协议)', 'ROI type/mode (legacy)', localeName),
          label2: _l('未使用', 'Unused', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show2: false,
          show3: false,
          show4: false,
        );
      case 81:
        return genericFor(localeName);
      case 112:
        return MavlinkMissionParamUiSpec(
          label1: _l('延时 (秒)', 'Delay (s)', localeName),
          label2: _l('未使用', 'Unused', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show2: false,
          show3: false,
          show4: false,
        );
      case 113:
        return MavlinkMissionParamUiSpec(
          label1: _l('爬升率 (m/s)', 'Climb rate (m/s)', localeName),
          label2: _l('目标高度 frame (常用 3=相对)', 'Target altitude frame (commonly 3=relative)', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show3: false,
          show4: false,
        );
      case 114:
        return MavlinkMissionParamUiSpec(
          label1: _l('距离 (米，相对上一航点)', 'Distance (m, from previous WP)', localeName),
          label2: _l('未使用', 'Unused', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show2: false,
          show3: false,
          show4: false,
        );
      case 115:
        return MavlinkMissionParamUiSpec(
          label1: _l('目标偏航角 (度)', 'Target yaw (deg)', localeName),
          label2: _l('偏航速率 (度/秒)', 'Yaw rate (deg/s)', localeName),
          label3: _l('方向 (-1=逆时针, 1=顺时针)', 'Direction (-1=CCW, 1=CW)', localeName),
          label4: _l('相对 (0=绝对, 1=相对当前)', 'Relative (0=absolute, 1=relative to current)', localeName),
        );
      case 176:
        return MavlinkMissionParamUiSpec(
          label1: _l('custom_mode (视飞控)', 'custom_mode (autopilot-specific)', localeName),
          label2: _l('custom_submode (可选)', 'custom_submode (optional)', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show3: false,
          show4: false,
        );
      case 177:
        return MavlinkMissionParamUiSpec(
          label1: _l('目标序号 seq (跳转到的航点)', 'Target seq (WP index to jump to)', localeName),
          label2: _l('重复次数 (-1=无限, 0=不跳)', 'Repeat count (-1=infinite, 0=no jump)', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show3: false,
          show4: false,
        );
      case 178:
        return MavlinkMissionParamUiSpec(
          label1: _l('速度类型 (0=空速, 1=地速)', 'Speed type (0=airspeed, 1=ground speed)', localeName),
          label2: _l('速度 (m/s, -1=不变)', 'Speed (m/s, -1=unchanged)', localeName),
          label3: _l('油门 (%, -1=不变)', 'Throttle (%, -1=unchanged)', localeName),
          label4: _l('绝对/相对 (0=相对, 1=绝对)', 'Absolute/relative (0=relative, 1=absolute)', localeName),
        );
      case 179:
        return MavlinkMissionParamUiSpec(
          label1: _l('是否使用当前位置 (1=当前机位为家)', 'Use current position (1=set current location as home)', localeName),
          label2: _l('未使用', 'Unused', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show2: false,
          show3: false,
          show4: false,
        );
      case 180:
        return MavlinkMissionParamUiSpec(
          label1: _l('参数 ID (索引或编号)', 'Parameter ID (index or number)', localeName),
          label2: _l('参数值', 'Parameter value', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show3: false,
          show4: false,
        );
      case 181:
        return MavlinkMissionParamUiSpec(
          label1: _l('继电器号', 'Relay number', localeName),
          label2: _l('状态 (0=关, 1=开)', 'State (0=off, 1=on)', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show3: false,
          show4: false,
        );
      case 182:
        return MavlinkMissionParamUiSpec(
          label1: _l('继电器号', 'Relay number', localeName),
          label2: _l('循环次数', 'Cycle count', localeName),
          label3: _l('接通时间 (秒)', 'On time (s)', localeName),
          label4: _l('断开时间 (秒)', 'Off time (s)', localeName),
        );
      case 183:
        return MavlinkMissionParamUiSpec(
          label1: _l('舵机通道 (1–16)', 'Servo channel (1–16)', localeName),
          label2: _l('PWM (µs, 如 1000–2000)', 'PWM (µs, e.g. 1000–2000)', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show3: false,
          show4: false,
        );
      case 184:
        return MavlinkMissionParamUiSpec(
          label1: _l('舵机通道', 'Servo channel', localeName),
          label2: _l('PWM (µs)', 'PWM (µs)', localeName),
          label3: _l('循环次数', 'Cycle count', localeName),
          label4: _l('周期 (秒)', 'Period (s)', localeName),
        );
      case 185:
        return MavlinkMissionParamUiSpec(
          label1: _l('终止 (0=解除, 1=立即终止)', 'Terminate (0=disarm, 1=terminate immediately)', localeName),
          label2: _l('未使用', 'Unused', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show2: false,
          show3: false,
          show4: false,
        );
      case 186:
        return MavlinkMissionParamUiSpec(
          label1: _l('高度变化率 (m/s)', 'Altitude change rate (m/s)', localeName),
          label2: _l('目标高度 (米)', 'Target altitude (m)', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show3: false,
          show4: false,
        );
      case 187:
        return MavlinkMissionParamUiSpec(
          label1: _l('执行器索引', 'Actuator index', localeName),
          label2: _l('值 (归一化或 PWM，视固件)', 'Value (normalized or PWM, firmware-specific)', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show3: false,
          show4: false,
        );
      case 188:
      case 189:
      case 190:
      case 191:
        return MavlinkMissionParamUiSpec(
          label1: _l('未使用', 'Unused', localeName),
          label2: _l('未使用', 'Unused', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show1: false,
          show2: false,
          show3: false,
          show4: false,
        );
      case 192:
        return MavlinkMissionParamUiSpec(
          label1: _l('地面速度 (m/s)', 'Ground speed (m/s)', localeName),
          label2: _l('标志位 (视固件)', 'Flags (firmware-specific)', localeName),
          label3: _l('半径 (米，可选)', 'Radius (m, optional)', localeName),
          label4: _l('偏航角 (度)', 'Yaw (deg)', localeName),
        );
      case 193:
        return MavlinkMissionParamUiSpec(
          label1: _l('0=暂停, 1=继续', '0=pause, 1=continue', localeName),
          label2: _l('未使用', 'Unused', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show2: false,
          show3: false,
          show4: false,
        );
      case 194:
        return MavlinkMissionParamUiSpec(
          label1: _l('倒车 (0=否, 1=是)', 'Reverse (0=no, 1=yes)', localeName),
          label2: _l('未使用', 'Unused', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show2: false,
          show3: false,
          show4: false,
        );
      case 195:
        return MavlinkMissionParamUiSpec(
          label1: _l('未使用 (经纬在下方坐标)', 'Unused (lat/lon in coordinates below)', localeName),
          label2: _l('未使用', 'Unused', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show1: false,
          show2: false,
          show3: false,
          show4: false,
        );
      case 196:
        return MavlinkMissionParamUiSpec(
          label1: _l('东向偏移 (米)', 'East offset (m)', localeName),
          label2: _l('北向偏移 (米)', 'North offset (m)', localeName),
          label3: _l('上向偏移 (米)', 'Up offset (m)', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show4: false,
        );
      case 197:
        return MavlinkMissionParamUiSpec(
          label1: _l('未使用', 'Unused', localeName),
          label2: _l('未使用', 'Unused', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show1: false,
          show2: false,
          show3: false,
          show4: false,
        );
      case 198:
        return MavlinkMissionParamUiSpec(
          label1: _l('目标 system id', 'Target system ID', localeName),
          label2: _l('未使用', 'Unused', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show2: false,
          show3: false,
          show4: false,
        );
      case 200:
      case 201:
        return genericFor(localeName);
      case 202:
        return MavlinkMissionParamUiSpec(
          label1: _l('模式/配置字段1', 'Mode/config field 1', localeName),
          label2: _l('快门速度', 'Shutter speed', localeName),
          label3: _l('光圈', 'Aperture', localeName),
          label4: _l('ISO', 'ISO', localeName),
        );
      case 203:
        return MavlinkMissionParamUiSpec(
          label1: _l('会话 (0=忽略, 1=开始, 2=停止)', 'Session (0=ignore, 1=start, 2=stop)', localeName),
          label2: _l('变焦 (0=不变, 1=进, -1=出)', 'Zoom (0=unchanged, 1=in, -1=out)', localeName),
          label3: _l('对焦 (0=锁定, 1=无穷远)', 'Focus (0=lock, 1=infinity)', localeName),
          label4: _l('快门 (0=忽略, 1=拍照)', 'Shutter (0=ignore, 1=trigger)', localeName),
        );
      case 204:
        return MavlinkMissionParamUiSpec(
          label1: _l('稳定模式 (0–3)', 'Stabilization mode (0–3)', localeName),
          label2: _l('安装朝向 (0–7)', 'Mount orientation (0–7)', localeName),
          label3: _l('滚转安装角 (度)', 'Roll mount angle (deg)', localeName),
          label4: _l('俯仰安装角 (度)', 'Pitch mount angle (deg)', localeName),
        );
      case 205:
        return MavlinkMissionParamUiSpec(
          label1: _l('俯仰角 (度)', 'Pitch (deg)', localeName),
          label2: _l('滚转角 (度)', 'Roll (deg)', localeName),
          label3: _l('偏航角 (度)', 'Yaw (deg)', localeName),
          label4: _l('保存位置 (0=否, 1=是)', 'Save position (0=no, 1=yes)', localeName),
        );
      case 206:
        return MavlinkMissionParamUiSpec(
          label1: _l('拍照间距 (米，0=禁用)', 'Camera trigger distance (m, 0=disabled)', localeName),
          label2: _l('快门积分时间 (ms，0=自动)', 'Shutter integration time (ms, 0=auto)', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show3: false,
          show4: false,
        );
      case 207:
        return MavlinkMissionParamUiSpec(
          label1: _l('围栏动作 (0=全部, 1=仅测距)', 'Fence action (0=all, 1=ranging only)', localeName),
          label2: _l('使能 (0=禁用, 1=启用)', 'Enable (0=disabled, 1=enabled)', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show3: false,
          show4: false,
        );
      case 208:
        return MavlinkMissionParamUiSpec(
          label1: _l('动作 (0=禁用伞控, 1=启用, 2=释放/开伞)', 'Action (0=disable parachute, 1=enable, 2=release/deploy)', localeName),
          label2: _l('未使用', 'Unused', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show2: false,
          show3: false,
          show4: false,
        );
      case 209:
        return MavlinkMissionParamUiSpec(
          label1: _l('电机序号', 'Motor number', localeName),
          label2: _l('油门 (%)', 'Throttle (%)', localeName),
          label3: _l('持续时间 (秒)', 'Duration (s)', localeName),
          label4: _l('电机数量 (同时测时)', 'Motor count (when testing simultaneously)', localeName),
        );
      case 210:
        return MavlinkMissionParamUiSpec(
          label1: _l('倒飞 (0=正常, 1=倒飞)', 'Inverted flight (0=normal, 1=inverted)', localeName),
          label2: _l('未使用', 'Unused', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show2: false,
          show3: false,
          show4: false,
        );
      case 211:
        return MavlinkMissionParamUiSpec(
          label1: _l('实例 ID', 'Instance ID', localeName),
          label2: _l('动作 (0=释放, 1=抓取)', 'Action (0=release, 1=grab)', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show3: false,
          show4: false,
        );
      case 212:
        return MavlinkMissionParamUiSpec(
          label1: _l('自动调参 (0=禁用, 1=启用)', 'Auto tune (0=disabled, 1=enabled)', localeName),
          label2: _l('未使用', 'Unused', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show2: false,
          show3: false,
          show4: false,
        );
      case m.mavCmdNavSetYawSpeed:
        return MavlinkMissionParamUiSpec(
          label1: _l('偏航角 (度)', 'Yaw (deg)', localeName),
          label2: _l('速度 (m/s)', 'Speed (m/s)', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show3: false,
          show4: false,
        );
      case 214:
        return MavlinkMissionParamUiSpec(
          label1: _l('间隔 (秒)', 'Interval (s)', localeName),
          label2: _l('快门时间 (ms)', 'Shutter time (ms)', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show3: false,
          show4: false,
        );
      case 220:
        return MavlinkMissionParamUiSpec(
          label1: _l('q1 (四元数)', 'q1 (quaternion)', localeName),
          label2: _l('q2', 'q2', localeName),
          label3: _l('q3', 'q3', localeName),
          label4: _l('q4', 'q4', localeName),
        );
      case 221:
      case 222:
        return genericFor(localeName);
      case 223:
        return MavlinkMissionParamUiSpec(
          label1: _l('启动/停止 (0=关, 1=开)', 'Start/stop (0=off, 1=on)', localeName),
          label2: _l('怠速油门 (%)', 'Idle throttle (%)', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show3: false,
          show4: false,
        );
      case 224:
        return MavlinkMissionParamUiSpec(
          label1: _l('任务序号 seq', 'Mission item seq', localeName),
          label2: _l('重置跳转计数 (0=否, 1=是)', 'Reset jump counter (0=no, 1=yes)', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show3: false,
          show4: false,
        );
      case 215:
        return MavlinkMissionParamUiSpec(
          label1: _l('重复距离 (米)', 'Repeat distance (m)', localeName),
          label2: _l('未使用', 'Unused', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show2: false,
          show3: false,
          show4: false,
        );
      case 216:
        return MavlinkMissionParamUiSpec(
          label1: _l('喷洒 (0=关, 1=开)', 'Sprayer (0=off, 1=on)', localeName),
          label2: _l('未使用', 'Unused', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show2: false,
          show3: false,
          show4: false,
        );
      case 217:
        return MavlinkMissionParamUiSpec(
          label1: _l('消息 ID', 'Message ID', localeName),
          label2: _l('数值 (视脚本)', 'Value (script-specific)', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show3: false,
          show4: false,
        );
      case 218:
        return MavlinkMissionParamUiSpec(
          label1: _l('Aux 功能编号 (同 RC 选项)', 'Aux function number (same as RC option)', localeName),
          label2: _l('开关档位 (低/中/高 对应值)', 'Switch position (low/mid/high value)', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show3: false,
          show4: false,
        );
      case 600:
        return MavlinkMissionParamUiSpec(
          label1: _l('标签 ID (唯一)', 'Tag ID (unique)', localeName),
          label2: _l('未使用', 'Unused', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show2: false,
          show3: false,
          show4: false,
        );
      case 601:
        return MavlinkMissionParamUiSpec(
          label1: _l('标签 ID (跳转到对应 JUMP_TAG)', 'Tag ID (jump to matching JUMP_TAG)', localeName),
          label2: _l('重复次数', 'Repeat count', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show3: false,
          show4: false,
        );
      case 1000:
        return MavlinkMissionParamUiSpec(
          label1: _l('设备标志 (位掩码)', 'Device flags (bitmask)', localeName),
          label2: _l('俯仰角 (度，NaN=忽略)', 'Pitch (deg, NaN=ignore)', localeName),
          label3: _l('偏航角 (度)', 'Yaw (deg)', localeName),
          label4: _l('俯仰速率 (度/s)', 'Pitch rate (deg/s)', localeName),
        );
      case 1001:
        return MavlinkMissionParamUiSpec(
          label1: _l('主控 sysid', 'Primary sysid', localeName),
          label2: _l('辅控 sysid', 'Secondary sysid', localeName),
          label3: _l('设备标志', 'Device flags', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show4: false,
        );
      case 530:
        return MavlinkMissionParamUiSpec(
          label1: _l('相机 ID (0=默认)', 'Camera ID (0=default)', localeName),
          label2: _l('模式 (视 CAMERA_MODE)', 'Mode (per CAMERA_MODE)', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show3: false,
          show4: false,
        );
      case 531:
        return MavlinkMissionParamUiSpec(
          label1: _l('相机 ID', 'Camera ID', localeName),
          label2: _l('变焦类型', 'Zoom type', localeName),
          label3: _l('变焦值', 'Zoom value', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show4: false,
        );
      case 532:
        return MavlinkMissionParamUiSpec(
          label1: _l('相机 ID', 'Camera ID', localeName),
          label2: _l('对焦类型', 'Focus type', localeName),
          label3: _l('对焦值', 'Focus value', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show4: false,
        );
      case 533:
        return MavlinkMissionParamUiSpec(
          label1: _l('存储 ID', 'Storage ID', localeName),
          label2: _l('用途标志', 'Purpose flags', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show3: false,
          show4: false,
        );
      case 534:
        return MavlinkMissionParamUiSpec(
          label1: _l('相机 ID', 'Camera ID', localeName),
          label2: _l('源 ID', 'Source ID', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show3: false,
          show4: false,
        );
      case 2000:
        return MavlinkMissionParamUiSpec(
          label1: _l('相机 ID (0=全部/自动)', 'Camera ID (0=all/auto)', localeName),
          label2: _l('间隔 (秒，0=单次)', 'Interval (s, 0=single shot)', localeName),
          label3: _l('张数 (0=无限)', 'Image count (0=infinite)', localeName),
          label4: _l('序列号 (通常 0)', 'Sequence number (usually 0)', localeName),
          show4: false,
        );
      case 2001:
        return MavlinkMissionParamUiSpec(
          label1: _l('相机 ID', 'Camera ID', localeName),
          label2: _l('未使用', 'Unused', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show2: false,
          show3: false,
          show4: false,
        );
      case 2003:
        return MavlinkMissionParamUiSpec(
          label1: _l('使能触发 (0=关, 1=开)', 'Enable trigger (0=off, 1=on)', localeName),
          label2: _l('未使用', 'Unused', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show2: false,
          show3: false,
          show4: false,
        );
      case 2500:
        return MavlinkMissionParamUiSpec(
          label1: _l('流 ID', 'Stream ID', localeName),
          label2: _l('状态频率 (Hz)', 'Status frequency (Hz)', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show3: false,
          show4: false,
        );
      case 2501:
        return MavlinkMissionParamUiSpec(
          label1: _l('流 ID', 'Stream ID', localeName),
          label2: _l('未使用', 'Unused', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show2: false,
          show3: false,
          show4: false,
        );
      case 2502:
      case 2503:
        return genericFor(localeName);
      case 260: // OBLIQUE_SURVEY
        return MavlinkMissionParamUiSpec(
          label1: _l('拍照间距 (米)', 'Camera trigger distance (m)', localeName),
          label2: _l('快门 (ms)', 'Shutter (ms)', localeName),
          label3: _l('最小间距 (米)', 'Minimum distance (m)', localeName),
          label4: _l('姿态角字段 (视固件)', 'Attitude angle field (firmware-specific)', localeName),
        );
      case 3000:
        return MavlinkMissionParamUiSpec(
          label1: _l('目标状态 (3=多旋翼, 4=固定翼)', 'Target state (3=MC, 4=FW)', localeName),
          label2: _l('未使用', 'Unused', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show2: false,
          show3: false,
          show4: false,
        );
      case 42702:
        return MavlinkMissionParamUiSpec(
          label1: _l('命令 ID (脚本用)', 'Command ID (for script)', localeName),
          label2: _l('超时 (秒)', 'Timeout (s)', localeName),
          label3: _l('参数1 (脚本)', 'Param 1 (script)', localeName),
          label4: _l('参数2 (脚本)', 'Param 2 (script)', localeName),
        );
      case 0:
        return MavlinkMissionParamUiSpec(
          label1: _l('未使用', 'Unused', localeName),
          label2: _l('未使用', 'Unused', localeName),
          label3: _l('未使用', 'Unused', localeName),
          label4: _l('未使用', 'Unused', localeName),
          show1: false,
          show2: false,
          show3: false,
          show4: false,
        );
      default:
        return genericFor(localeName);
    }
  }
}
