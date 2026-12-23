/// 任务项数据模型
/// 对应 MAVLink **MISSION_ITEM_INT**（仅含 param1–4 与 x/y/z；无独立 param5–7 载荷，
/// 经纬高即命令的 param5/6/7）。相机等命令若定义超过 4 个标量参数，超出部分无法经该消息下发。
class MissionItem {
  /// 序号
  final int seq;

  /// MAVLink命令类型
  /// 常见导航命令：
  /// - 16: MAV_CMD_NAV_WAYPOINT (航点)
  /// - 17: MAV_CMD_NAV_LOITER_UNLIM (无限盘旋)
  /// - 18: MAV_CMD_NAV_LOITER_TURNS (盘旋圈数)
  /// - 19: MAV_CMD_NAV_LOITER_TIME (定时盘旋)
  /// - 31: MAV_CMD_NAV_LOITER_TO_ALT (盘旋至高度后前进)
  /// - 20: MAV_CMD_NAV_RETURN_TO_LAUNCH (返航)
  /// - 21: MAV_CMD_NAV_LAND (降落)
  /// - 22: MAV_CMD_NAV_TAKEOFF (起飞)
  /// - 82: MAV_CMD_NAV_SPLINE_WAYPOINT (样条航点)
  /// 常见DO命令（动作命令）：
  /// - 189: MAV_CMD_DO_LAND_START (标记降落段起点，固定翼着陆序列)
  /// - 177: MAV_CMD_DO_JUMP (跳转)
  /// - 178: MAV_CMD_DO_CHANGE_SPEED (改变速度)
  /// - 183: MAV_CMD_DO_SET_SERVO (设置舵机)
  /// - 203: MAV_CMD_DO_DIGICAM_CONTROL (相机控制)
  /// - 2000: MAV_CMD_IMAGE_START_CAPTURE (开始拍照)
  /// - 2001: MAV_CMD_IMAGE_STOP_CAPTURE (停止拍照)
  /// - 2500: MAV_CMD_VIDEO_START_CAPTURE (开始录像)
  /// - 2501: MAV_CMD_VIDEO_STOP_CAPTURE (停止录像)
  final int command;

  /// 命令参数1-7
  final double param1;
  final double param2;
  final double param3;
  final double param4;
  final double param5;
  final double param6;
  final double param7;

  /// 坐标系
  /// 常见值：
  /// - 0: MAV_FRAME_GLOBAL (AMSL，HOME seq=0)
  /// - 3: MAV_FRAME_GLOBAL_RELATIVE_ALT (相对 HOME)
  /// - 6: MAV_FRAME_GLOBAL_RELATIVE_ALT_INT (相对 HOME，INT 坐标系)
  /// - 10: MAV_FRAME_GLOBAL_TERRAIN_ALT (相对地形 AGL)
  final int frame;

  /// 自动继续标志 (0=否, 1=是)
  final int autocontinue;

  /// 任务类型
  /// 0: MAV_MISSION_TYPE_MISSION (主任务)
  final int missionType;

  /// X坐标（纬度，单位：度 * 1e7）
  /// 注意：在MAVLink MISSION_ITEM_INT中，x是纬度，y是经度（与标准地理坐标相反）
  final int x;

  /// Y坐标（经度，单位：度 * 1e7）
  /// 注意：在MAVLink MISSION_ITEM_INT中，x是纬度，y是经度（与标准地理坐标相反）
  final int y;

  /// Z坐标（高度，单位：米）
  final double z;

  MissionItem({
    required this.seq,
    required this.command,
    this.param1 = 0.0,
    this.param2 = 0.0,
    this.param3 = 0.0,
    this.param4 = 0.0,
    this.param5 = 0.0,
    this.param6 = 0.0,
    this.param7 = 0.0,
    this.frame = 3, // MAV_FRAME_GLOBAL_RELATIVE_ALT
    this.autocontinue = 1,
    this.missionType = 0, // MAV_MISSION_TYPE_MISSION
    required this.x,
    required this.y,
    required this.z,
  });

  /// 从经纬度创建航点任务项
  factory MissionItem.waypoint({
    required int seq,
    required double latitude,
    required double longitude,
    required double altitude,
    double param1 = 0.0, // 停留时间（秒）
    double param2 = 3.0, // 接受半径（米），默认3米（某些飞控要求必须设置）
    double param3 = 0.0, // 通过半径（米）
    double param4 = 0.0, // 偏航角（度）
  }) {
    return MissionItem(
      seq: seq,
      command: 16, // MAV_CMD_NAV_WAYPOINT
      param1: param1,
      param2: param2,
      param3: param3,
      param4: param4,
      x: (latitude * 1e7).round(), // x是纬度
      y: (longitude * 1e7).round(), // y是经度
      z: altitude,
    );
  }

  /// 从起飞点创建任务项
  factory MissionItem.takeoff({
    required int seq,
    required double latitude,
    required double longitude,
    required double altitude,
    double param1 = 0.0, // 最小俯仰角（度，固定翼等）
    double param4 = 0.0, // MAVLink: 偏航角（度）
  }) {
    return MissionItem(
      seq: seq,
      command: 22, // MAV_CMD_NAV_TAKEOFF
      param1: param1,
      param4: param4,
      x: (latitude * 1e7).round(), // x是纬度
      y: (longitude * 1e7).round(), // y是经度
      z: altitude,
    );
  }

  /// 从降落点创建任务项
  factory MissionItem.land({
    required int seq,
    required double latitude,
    required double longitude,
    double param1 = 0.0, // 中止高度（米）
    double param2 = 0.0, // Precision land mode（0=普通 1=机会式 2=强制；MAVLink 规范，勿填偏航）
    double param4 = 0.0, // 偏航角（度）
  }) {
    return MissionItem(
      seq: seq,
      command: 21, // MAV_CMD_NAV_LAND
      param1: param1,
      param2: param2,
      param4: param4,
      x: (latitude * 1e7).round(), // x是纬度
      y: (longitude * 1e7).round(), // y是经度
      z: 0.0,
    );
  }

  /// 创建返航任务项
  factory MissionItem.returnToLaunch({
    required int seq,
  }) {
    return MissionItem(
      seq: seq,
      command: 20, // MAV_CMD_NAV_RETURN_TO_LAUNCH
      x: 0,
      y: 0,
      z: 0.0,
    );
  }

  /// 创建无限盘旋任务项（对齐 MAVLink NAV_LOITER_UNLIM：param1–2 保留 0；**param3=半径 m**；param4=偏航 °）
  factory MissionItem.loiterUnlimited({
    required int seq,
    required double latitude,
    required double longitude,
    required double altitude,
    double radiusM = 0.0, // param3，正顺时针、负逆时针
    double yawDeg = 0.0, // param4
  }) {
    return MissionItem(
      seq: seq,
      command: 17, // MAV_CMD_NAV_LOITER_UNLIM
      param1: 0,
      param2: 0,
      param3: radiusM,
      param4: yawDeg,
      x: (latitude * 1e7).round(),
      y: (longitude * 1e7).round(),
      z: altitude,
    );
  }

  /// 创建定时盘旋任务项（对齐 MAVLink NAV_LOITER_TIME）
  factory MissionItem.loiterTime({
    required int seq,
    required double latitude,
    required double longitude,
    required double altitude,
    required double duration, // param1 盘旋时间（秒）
    double headingRequired = 0.0, // param2 离场前对准下一航向 0/1
    double radiusM = 0.0, // param3 半径 m（固定翼盘旋；多轴常忽略半径）
    double xtrack = 0.0, // param4 xtrack / 出口行为
  }) {
    return MissionItem(
      seq: seq,
      command: 19, // MAV_CMD_NAV_LOITER_TIME
      param1: duration,
      param2: headingRequired,
      param3: radiusM,
      param4: xtrack,
      x: (latitude * 1e7).round(),
      y: (longitude * 1e7).round(),
      z: altitude,
    );
  }

  /// 创建盘旋圈数任务项（对齐 MAVLink NAV_LOITER_TURNS）
  factory MissionItem.loiterTurns({
    required int seq,
    required double latitude,
    required double longitude,
    required double altitude,
    required double turns, // param1 圈数
    double headingRequired = 0.0, // param2
    double radiusM = 0.0, // param3 半径 m
    double xtrack = 0.0, // param4
  }) {
    return MissionItem(
      seq: seq,
      command: 18, // MAV_CMD_NAV_LOITER_TURNS
      param1: turns,
      param2: headingRequired,
      param3: radiusM,
      param4: xtrack,
      x: (latitude * 1e7).round(),
      y: (longitude * 1e7).round(),
      z: altitude,
    );
  }

  /// 盘旋至高度（MAV_CMD_NAV_LOITER_TO_ALT，31）。
  ///
  /// 对齐 MAVLink / Mission Planner：**z** 为到达高度（m），**param1** 离场前是否对准下一航点（0/1），
  /// **param2** 盘旋半径 m（正顺时针、负逆时针），**param3** 空，**param4** 为 XTrack/出口。
  factory MissionItem.loiterToAlt({
    required int seq,
    required double latitude,
    required double longitude,
    required double altitudeM,
    double headingRequired = 1.0,
    double radiusM = 80.0,
    double xtrack = 0.0,
  }) {
    return MissionItem(
      seq: seq,
      command: 31,
      param1: headingRequired,
      param2: radiusM,
      param3: 0,
      param4: xtrack,
      x: (latitude * 1e7).round(),
      y: (longitude * 1e7).round(),
      z: altitudeM,
    );
  }

  /// 降落段起点（MAV_CMD_DO_LAND_START，189）。经纬高全 0 表示由飞控按任务语义解析。
  factory MissionItem.doLandStart({
    required int seq,
    double latitude = 0.0,
    double longitude = 0.0,
    double altitude = 0.0,
  }) {
    final hasPos = latitude.abs() > 1e-9 || longitude.abs() > 1e-9;
    return MissionItem(
      seq: seq,
      command: 189,
      x: hasPos ? (latitude * 1e7).round() : 0,
      y: hasPos ? (longitude * 1e7).round() : 0,
      z: altitude,
    );
  }

  /// 创建样条航点任务项（平滑航线）
  factory MissionItem.splineWaypoint({
    required int seq,
    required double latitude,
    required double longitude,
    required double altitude,
    double param1 = 0.0, // 停留时间（秒）
    double param2 = 0.0, // 接受半径（米）
    double param4 = 0.0, // 偏航角（度）；Copter 上传时会转 CONDITION_YAW
  }) {
    return MissionItem(
      seq: seq,
      command: 82, // MAV_CMD_NAV_SPLINE_WAYPOINT
      param1: param1,
      param2: param2,
      param4: param4,
      x: (latitude * 1e7).round(),
      y: (longitude * 1e7).round(),
      z: altitude,
    );
  }

  /// Copter 任务偏航：MAV_CMD_CONDITION_YAW（115）。
  ///
  /// ArduCopter 忽略 NAV_WAYPOINT/SPLINE 的 param4，必须用本命令才能到点转向。
  factory MissionItem.conditionYaw({
    required int seq,
    required double yawDeg,
    double yawRateDps = 0.0,
    double direction = 0.0,
    double relative = 0.0,
  }) {
    return MissionItem(
      seq: seq,
      command: 115, // MAV_CMD_CONDITION_YAW
      param1: yawDeg,
      param2: yawRateDps,
      param3: direction,
      param4: relative,
      x: 0,
      y: 0,
      z: 0.0,
    );
  }

  /// 创建改变速度任务项（DO命令，不需要坐标）
  factory MissionItem.changeSpeed({
    required int seq,
    required double speed, // 速度（m/s，-1=不改变，-2=使用默认）
    required int speedType, // 速度类型：0=空速，1=地速
    double throttle = -1.0, // 油门百分比（-1=不改变）
    double absolute = 0.0, // 0=相对，1=绝对速度
  }) {
    return MissionItem(
      seq: seq,
      command: 178, // MAV_CMD_DO_CHANGE_SPEED
      param1: speedType.toDouble(),
      param2: speed,
      param3: throttle,
      param4: absolute,
      x: 0,
      y: 0,
      z: 0.0,
    );
  }

  /// 创建跳转任务项（跳转到指定序号）
  factory MissionItem.jump({
    required int seq,
    required int targetSeq, // 目标序号（要跳转到的任务项序号）
    required int repeat, // 重复次数（-1=无限，0=不重复，>0=重复N次）
  }) {
    return MissionItem(
      seq: seq,
      command: 177, // MAV_CMD_DO_JUMP
      param1: targetSeq.toDouble(),
      param2: repeat.toDouble(),
      x: 0,
      y: 0,
      z: 0.0,
    );
  }

  /// 创建设置舵机任务项
  factory MissionItem.setServo({
    required int seq,
    required int servoNumber, // 舵机编号（1-8）
    required double pwmValue, // PWM值（1000-2000）
  }) {
    return MissionItem(
      seq: seq,
      command: 183, // MAV_CMD_DO_SET_SERVO
      param1: servoNumber.toDouble(),
      param2: pwmValue,
      x: 0,
      y: 0,
      z: 0.0,
    );
  }

  /// 创建相机控制任务项（仅 param1–4 随 MISSION_ITEM_INT 下发；[command] 等对应 param5+ 无法上送飞控）
  factory MissionItem.digicamControl({
    required int seq,
    double session = 0.0, // 会话控制：0=忽略，1=开始/继续拍摄，2=停止拍摄
    double zoom = 0.0, // 变焦：0=不改变，1=变焦进，-1=变焦出
    double focus = 0.0, // 对焦：0=锁定，1=无限远
    double shot = 0.0, // 快门：0=忽略，1=拍摄一张照片
    double command = 0.0, // 命令ID（存本地/JSON；MISSION_ITEM_INT 无此槽位）
    double param6 = 0.0, // 空
    double param7 = 0.0, // 空
  }) {
    return MissionItem(
      seq: seq,
      command: 203, // MAV_CMD_DO_DIGICAM_CONTROL
      param1: session,
      param2: zoom,
      param3: focus,
      param4: shot,
      param5: command,
      param6: param6,
      param7: param7,
      x: 0,
      y: 0,
      z: 0.0,
    );
  }

  /// 创建开始拍照任务项（MAVLink 2扩展命令）
  factory MissionItem.imageStartCapture({
    required int seq,
    int interval = 0, // 拍照间隔（秒，0=单次拍照）
    int count = 1, // 拍照数量（0=无限）
  }) {
    return MissionItem(
      seq: seq,
      command: 2000, // MAV_CMD_IMAGE_START_CAPTURE
      param1: 0.0, // 保留
      param2: interval.toDouble(),
      param3: count.toDouble(),
      x: 0,
      y: 0,
      z: 0.0,
    );
  }

  /// 创建停止拍照任务项（MAVLink 2扩展命令）
  factory MissionItem.imageStopCapture({
    required int seq,
  }) {
    return MissionItem(
      seq: seq,
      command: 2001, // MAV_CMD_IMAGE_STOP_CAPTURE
      x: 0,
      y: 0,
      z: 0.0,
    );
  }

  /// 创建开始录像任务项（MAVLink 2扩展命令）
  factory MissionItem.videoStartCapture({
    required int seq,
    double streamId = 0.0, // 视频流ID（通常为0）
    double statusFrequency = 0.0, // 状态报告频率（Hz，0=不报告）
  }) {
    return MissionItem(
      seq: seq,
      command: 2500, // MAV_CMD_VIDEO_START_CAPTURE
      param1: streamId,
      param2: statusFrequency,
      x: 0,
      y: 0,
      z: 0.0,
    );
  }

  /// 创建停止录像任务项（MAVLink 2扩展命令）
  factory MissionItem.videoStopCapture({
    required int seq,
    double streamId = 0.0, // 视频流ID（通常为0）
  }) {
    return MissionItem(
      seq: seq,
      command: 2501, // MAV_CMD_VIDEO_STOP_CAPTURE
      param1: streamId,
      x: 0,
      y: 0,
      z: 0.0,
    );
  }

  /// 获取纬度（度）
  /// 注意：在MAVLink MISSION_ITEM_INT中，x是纬度
  double get latitude => x / 1e7;

  /// 获取经度（度）
  /// 注意：在MAVLink MISSION_ITEM_INT中，y是经度
  double get longitude => y / 1e7;

  /// 获取高度（米）
  double get altitude => z;

  /// 转换为JSON
  Map<String, dynamic> toJson() {
    return {
      'seq': seq,
      'command': command,
      'param1': param1,
      'param2': param2,
      'param3': param3,
      'param4': param4,
      'param5': param5,
      'param6': param6,
      'param7': param7,
      'frame': frame,
      'autocontinue': autocontinue,
      'missionType': missionType,
      'x': x,
      'y': y,
      'z': z,
    };
  }

  /// 从JSON创建
  factory MissionItem.fromJson(Map<String, dynamic> json) {
    final raw = MissionItem(
      seq: json['seq'] as int,
      command: json['command'] as int,
      param1: (json['param1'] as num?)?.toDouble() ?? 0.0,
      param2: (json['param2'] as num?)?.toDouble() ?? 0.0,
      param3: (json['param3'] as num?)?.toDouble() ?? 0.0,
      param4: (json['param4'] as num?)?.toDouble() ?? 0.0,
      param5: (json['param5'] as num?)?.toDouble() ?? 0.0,
      param6: (json['param6'] as num?)?.toDouble() ?? 0.0,
      param7: (json['param7'] as num?)?.toDouble() ?? 0.0,
      frame: json['frame'] as int? ?? 3,
      autocontinue: json['autocontinue'] as int? ?? 1,
      missionType: json['missionType'] as int? ?? 0,
      x: json['x'] as int,
      y: json['y'] as int,
      z: (json['z'] as num?)?.toDouble() ?? 0.0,
    );
    return raw.normalizeLegacyLoiterParams();
  }

  /// 将旧版地面站布局迁到当前 MAVLink 槽位（17/18/19 半径；31 的高度/对准/半径）。
  MissionItem normalizeLegacyLoiterParams() {
    switch (command) {
      case 17:
        if (param3.abs() < 1 && param1.abs() >= 1) {
          return copyWith(param1: 0, param2: 0, param3: param1);
        }
        return this;
      case 18:
      case 19:
        final legacyRadiusInP2 =
            param3.abs() < 1 && (param2 > 1 || param2 < -1);
        if (legacyRadiusInP2) {
          return copyWith(param2: 0, param3: param2);
        }
        return this;
      case 31:
        return _normalizeLegacyLoiterToAltParams();
      default:
        return this;
    }
  }

  /// 旧 AGC 把高度写进 param1、对准写进 param2、半径写进 param3；MAVLink 则是
  /// param1=对准、param2=半径、param3=空、**z=高度**。
  MissionItem _normalizeLegacyLoiterToAltParams() {
    final headingLike = param2.abs() <= 1.0 + 1e-6;
    if (param3.abs() > 1.0 && headingLike) {
      return copyWith(param1: param2, param2: param3, param3: 0);
    }
    if (param1.abs() > 1.0 && headingLike && param3.abs() < 1.0) {
      if ((z - param1).abs() < 0.51) {
        return copyWith(param1: param2, param2: 0, param3: 0);
      }
      if (z.abs() < 1e-6) {
        return copyWith(z: param1, param1: param2, param2: 0, param3: 0);
      }
    }
    return this;
  }

  /// 复制并更新
  MissionItem copyWith({
    int? seq,
    int? command,
    double? param1,
    double? param2,
    double? param3,
    double? param4,
    double? param5,
    double? param6,
    double? param7,
    int? frame,
    int? autocontinue,
    int? missionType,
    int? x,
    int? y,
    double? z,
  }) {
    return MissionItem(
      seq: seq ?? this.seq,
      command: command ?? this.command,
      param1: param1 ?? this.param1,
      param2: param2 ?? this.param2,
      param3: param3 ?? this.param3,
      param4: param4 ?? this.param4,
      param5: param5 ?? this.param5,
      param6: param6 ?? this.param6,
      param7: param7 ?? this.param7,
      frame: frame ?? this.frame,
      autocontinue: autocontinue ?? this.autocontinue,
      missionType: missionType ?? this.missionType,
      x: x ?? this.x,
      y: y ?? this.y,
      z: z ?? this.z,
    );
  }

  @override
  String toString() {
    return 'MissionItem(seq: $seq, command: $command, lat: ${latitude.toStringAsFixed(6)}, lon: ${longitude.toStringAsFixed(6)}, alt: ${altitude.toStringAsFixed(1)}m)';
  }
}
