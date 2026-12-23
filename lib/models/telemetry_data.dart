import '../firmware/px4/px4_flight_mode_codec.dart';
import '../protocol/mavlink_command_builder.dart';
import '../protocol/mavlink_data_decoder.dart';

/// HEARTBEAT.type 为六轴/八轴/三轴等时仍使用 ArduCopter 的 custom_mode 编号；[TelemetryData.flightMode] 后备映射须与之一致。
bool _usesArduCopterCustomModeFallback(int mavType, int autopilotType) {
  const int mavAutopilotArdupilotmega = 3;
  if (mavType == 2 || // QUADROTOR
      mavType == 13 || // HEXAROTOR
      mavType == 14 || // OCTOROTOR
      mavType == 15 || // TRICOPTER
      mavType == 29 || // DODECAROTOR
      mavType == 35 || // DECAROTOR
      mavType == 43) {
    // GENERIC_MULTIROTOR
    return true;
  }
  // 少数设备上报 MAV_TYPE_GENERIC(0)，固件仍为 ArduCopter 旋翼 custom_mode
  if (mavType == 0 && autopilotType == mavAutopilotArdupilotmega) {
    return true;
  }
  return false;
}

class TelemetryData {
  // 系统状态
  int systemId = 0;
  int componentId = 0;
  int systemStatus = 0;
  int baseMode = 0;
  int customMode = 0;
  int autopilotType = 0; // MAV_AUTOPILOT类型（3=ArduPilot, 12=PX4等）
  int mavType = 0; // MAV_TYPE类型

  // 飞行模式（完全移植自Android，由_decodeFlyMode解析后设置）
  FlyMode? currentFlyMode; // 当前飞行模式枚举值（由MAVLinkDataDecoder._decodeFlyMode解析）

  // GPS数据
  double latitude = 0.0;
  double longitude = 0.0;
  double altitude = 0.0;
  double relativeAltitude = 0.0;
  int gpsFixType = 0;
  int satellitesVisible = 0;
  double gpsEph = 0.0;
  double gpsEpv = 0.0;
  double groundSpeed = 0.0;
  double airSpeed = 0.0; // 空速 (m/s)
  double courseOverGround = 0.0;

  // 姿态数据
  double roll = 0.0;
  double pitch = 0.0;
  double yaw = 0.0;
  double rollSpeed = 0.0;
  double pitchSpeed = 0.0;
  double yawSpeed = 0.0;

  // 电池数据
  int voltageBattery = 0; // mV
  int currentBattery = 0; // cA
  int batteryRemaining = 0; // %
  int load = 0; // %
  /// VFR_HUD 油门，0–100。
  int throttle = 0;
  /// BATTERY_STATUS.current_consumed，单位 mAh；-1 表示未知。
  int currentConsumedMah = -1;
  /// 飞控 HOME_POSITION（WGS84）。
  double homeLatitude = 0.0;
  double homeLongitude = 0.0;

  // RC通道数据
  int rssi = 0;
  int lq = 0; // 链路质量 (Link Quality) 百分比
  /// 与 Mission Planner 一致的 GCS 链路质量（基于 MAVLink 收包/丢包统计，0–100）
  /// 由解析器根据 sequence 统计 packetsnotlost/(packetsnotlost+packetslost)*100 写入
  int linkQualityGcs = 0;

  /// 图传 RSSI（0–100）；无图传时为 0
  int videoRssi = 0;
  // RC通道数量（来自 MAVLink RC_CHANNELS.chancount）
  // - 0：没有RC通道可用（通常表示未连接接收机/无遥控输入）
  // - >0：有RC输入通道（不代表一定有RSSI）
  int rcChannelCount = 0;
  List<int> rcChannels = List.filled(18, 0);

  /// 是否存在 800–2200µs 范围内的有效 PWM 通道（与 Mission Planner / 概况页一致）。
  bool get hasValidRcInput =>
      rcChannelCount > 0 &&
      rcChannels.isNotEmpty &&
      rcChannels.any((ch) => ch >= 800 && ch <= 2200);

  /// GPS 是否已有 2D 及以上定位（比 SYS_STATUS 健康位更稳定）。
  bool get hasGpsFix => gpsFixType >= 2;

  // ===== CRSF链路统计（CRSF_FRAMETYPE_LINK_STATISTICS = 0x14）=====
  // RSSI: dBm（负数），SNR: dB
  int? crsfUplinkRssi1Dbm;
  int? crsfUplinkRssi2Dbm;
  int? crsfUplinkSnrDb;
  int? crsfDownlinkRssiDbm;
  int? crsfDownlinkSnrDb;
  int? crsfRfMode;
  int? crsfTxPower;

  /// 最近一次由 CRSF Link Statistics 更新 LQ 的时间；用于区分“真实 LQ”与 MAVLink 的 RSSI 百分比
  DateTime? lastCrsfLqUpdate;

  /// CRSF 0x21 飞行模式（已规范化为 UI 模式名，如 STABILIZE / ALT_HOLD）。
  String crsfFlightMode = '';

  // 速度数据
  double vx = 0.0; // m/s
  double vy = 0.0; // m/s
  double vz = 0.0; // m/s

  // 航向
  int heading = 0; // cdeg

  // 时间戳
  DateTime lastUpdate = DateTime.now();

  // ========== 新增数据字段 ==========

  // 命令确认相关
  int? lastCommandResult; // 最后命令结果 (MAV_RESULT)
  int? lastCommandId; // 最后命令ID

  // 任务管理相关
  int missionCount = 0; // 任务总数
  int missionCurrent = -1; // 当前任务序号
  bool missionItemReached = false; // 任务项是否到达

  // GPS2相关
  double gps2Latitude = 0.0;
  double gps2Longitude = 0.0;
  double gps2Altitude = 0.0;
  int gps2FixType = 0;
  int gps2Satellites = 0;

  // 四元数姿态
  double quaternionW = 1.0;
  double quaternionX = 0.0;
  double quaternionY = 0.0;
  double quaternionZ = 0.0;

  // 本地位置NED
  double localX = 0.0; // m
  double localY = 0.0; // m
  double localZ = 0.0; // m
  double localVx = 0.0; // m/s
  double localVy = 0.0; // m/s
  double localVz = 0.0; // m/s

  // 飞控型号信息（从STATUSTEXT消息中提取）
  String? flightControllerName; // 如 "AET-H743-Basic"
  String? flightControllerId; // 如 "C030002D 3433510F 32363337"

  // 固件信息（通常从STATUSTEXT消息中提取）
  // 例如：ArduPlane V4.6.3 (57d82d0e)
  String? firmwareName; // 如 "ArduPlane"
  String? firmwareVersion; // 如 "V4.6.3"
  String? firmwareBuild; // 如 "57d82d0e"（括号内hash/构建号）

  // OpenDroneID ARM 状态（OPEN_DRONE_ID_ARM_STATUS 消息，msg id 12918）
  // status: 0=GOOD_TO_ARM, 1=PRE_ARM_FAIL_GENERIC 等
  int? openDroneIdArmStatus;
  String? openDroneIdArmError; // 错误描述，空表示可解锁

  /// MAVLink GPS_RTK (127) 简要字段，供顶栏等展示
  int? rtkGps1Nsats;
  int? rtkGps1Health;
  int? rtkGps1AccuracyMm;
  DateTime? rtkGps1LastUpdate;

  /// MAVLink GPS2_RTK (128)
  int? rtkGps2Nsats;
  int? rtkGps2Health;
  int? rtkGps2AccuracyMm;
  DateTime? rtkGps2LastUpdate;

  /// 固件信息展示文本（用于UI）
  String? get firmwareDisplay {
    final parts = <String>[];
    if (firmwareName != null && firmwareName!.trim().isNotEmpty) {
      parts.add(firmwareName!.trim());
    }
    if (firmwareVersion != null && firmwareVersion!.trim().isNotEmpty) {
      parts.add(firmwareVersion!.trim());
    }
    if (firmwareBuild != null && firmwareBuild!.trim().isNotEmpty) {
      parts.add('(${firmwareBuild!.trim()})');
    }
    if (parts.isEmpty) return null;
    return parts.join(' ');
  }

  /// 车型检测用：ArduPilot 在 STATUSTEXT 等处把 **固件名**（ArduRover）与 **版本号**（V4.x）拆开存储，
  /// 仅传 [firmwareVersion] 无法匹配「ardurover」关键字，须与 [firmwareName] 一并参与 VehicleTypeDetector 的字符串匹配。
  String? get firmwareVehicleDetectionHint {
    final d = firmwareDisplay?.trim();
    if (d != null && d.isNotEmpty) return d;
    final n = firmwareName?.trim();
    final v = firmwareVersion?.trim();
    if ((n == null || n.isEmpty) && (v == null || v.isEmpty)) return null;
    return [
      if (n != null && n.isNotEmpty) n,
      if (v != null && v.isNotEmpty) v,
    ].join(' ');
  }

  // 导航控制器输出
  double navRoll = 0.0; // deg
  double navPitch = 0.0; // deg
  double navBearing = 0.0; // deg
  double navTargetBearing = 0.0; // deg
  double navWpDist = 0.0; // m
  double navAltError = 0.0; // m
  double navAspdError = 0.0; // m/s
  double navXtrackError = 0.0; // m

  // 电源状态
  int powerFlags = 0; // 电源标志位
  int vcc = 0; // Vcc电压 (mV)
  int vservo = 0; // 舵机电压 (mV)
  int flags = 0; // 标志位

  // 系统时间
  int systemTimeUnix = 0; // Unix时间戳 (秒)
  int systemTimeBootMs = 0; // 启动时间 (毫秒)

  // IMU数据
  double imuXacc = 0.0; // m/s²
  double imuYacc = 0.0; // m/s²
  double imuZacc = 0.0; // m/s²
  double imuXgyro = 0.0; // rad/s
  double imuYgyro = 0.0; // rad/s
  double imuZgyro = 0.0; // rad/s
  double imuXmag = 0.0; // gauss
  double imuYmag = 0.0; // gauss
  double imuZmag = 0.0; // gauss

  // 距离传感器
  double distanceSensorDistance = 0.0; // m
  int distanceSensorType = 0;
  int distanceSensorId = 0;
  int distanceSensorOrientation = 0;

  // 传感器状态（来自SYS_STATUS消息）
  int sensorsPresent = 0; // 传感器存在标志位
  int sensorsEnabled = 0; // 传感器启用标志位
  int sensorsHealth = 0; // 传感器健康标志位

  // 舵机输出
  List<int> servoOutputs = List.filled(16, 0); // 16个舵机输出值

  // 计算属性
  double get voltage {
    return voltageBattery / 1000.0; // 转换为V
  }

  double get current {
    return currentBattery / 100.0; // 转换为A
  }

  double get speed {
    return groundSpeed; // m/s
  }

  double get speedKmh {
    return groundSpeed * 3.6; // km/h
  }

  double get airSpeedKmh {
    return airSpeed * 3.6; // km/h
  }

  /// 贴地且无明显爬升/下降，地速低于典型滑跑阈值（SITL 停稳后 EKF 仍可能残留数 m/s）。
  bool get isLikelyOnGroundIdle {
    const idleCapMs = 5.0;
    return relativeAltitudeM.abs() < 1.2 &&
        vz.abs() < 0.6 &&
        groundSpeed < idleCapMs;
  }

  /// 是否仍视为在地面。
  ///
  /// 覆盖 EKF/气压假高度（相对高度偏高但地速与垂速接近静止）。
  bool get isActuallyOnGround {
    const groundAltM = 2.5;
    if (relativeAltitudeM <= groundAltM) return true;
    if (isLikelyOnGroundIdle) return true;
    if (groundSpeed < 1.0 && vz.abs() < 1.2) return true;
    return false;
  }

  /// 界面显示用地速（m/s）；贴地静止或极小噪声归零，不影响日志/统计用的 [groundSpeed]。
  double get displayGroundSpeedMs {
    if (isLikelyOnGroundIdle) return 0.0;
    if (groundSpeed < 0.3) return 0.0;
    return groundSpeed;
  }

  /// 界面显示用空速（m/s）。
  /// 与 Mission Planner 的 HUD 口径一致：空速直接显示飞控上报值。
  /// 地面风扇吹空速管时，地速/高度仍接近静止，不能因此把空速清零。
  double get displayAirSpeedMs {
    if (airSpeed < 0.3) return 0.0;
    return airSpeed;
  }

  double get displaySpeedKmh => displayGroundSpeedMs * 3.6;

  double get altitudeM {
    return altitude / 1000.0; // 转换为m
  }

  double get relativeAltitudeM {
    return relativeAltitude / 1000.0; // 转换为m
  }

  /// UOM 报送使用的推荐航迹角（优先 COG，其次 heading）。
  double get uomTrackCourseDeg {
    if (courseOverGround.isFinite && courseOverGround > 0) {
      return courseOverGround;
    }
    return heading / 100.0;
  }

  /// UOM 报送使用的飞行时刻（ms）。优先 SYSTEM_TIME，其次 lastUpdate。
  int get uomFlightTimestampMs {
    if (systemTimeUnix > 0) {
      return systemTimeUnix * 1000;
    }
    return lastUpdate.millisecondsSinceEpoch;
  }

  String get flightMode {
    if (crsfFlightMode.isNotEmpty) {
      return crsfFlightMode;
    }

    // 完全移植自Android：优先使用_decodeFlyMode解析后的FlyMode枚举值
    // 参考：aet-groundstation MAVLinkDataDecoder.java 第144-238行
    if (currentFlyMode != null) {
      // 使用解析后的FlyMode枚举值转换为字符串（完全移植自Android）
      switch (currentFlyMode!) {
        case FlyMode.MANUAL:
          return 'MANUAL';
        case FlyMode.CIRCLE:
          return 'CIRCLE';
        case FlyMode.STABILIZE:
          return 'STABILIZE';
        case FlyMode.TRAINING:
          return 'TRAINING'; // 注意：参考工程中没有这个case，但枚举中有定义
        case FlyMode.ACRO:
          return 'ACRO';
        case FlyMode.FBWA:
          return 'FBWA';
        case FlyMode.FBWB:
          return 'FBWB';
        case FlyMode.CRUISE:
          return 'CRUISE';
        case FlyMode.AUTOTUNE:
          return 'AUTOTUNE';
        case FlyMode.AUTONOMOUS:
          return 'AUTONOMOUS';
        case FlyMode.MISSION:
          return 'MISSION';
        case FlyMode.RTH:
          return 'RTH';
        case FlyMode.LOITER:
          return 'LOITER';
        case FlyMode.GUIDED:
          return 'GUIDED';
        case FlyMode.INITIALIZING:
          return 'INITIALIZING';
        case FlyMode.QSTABILIZE:
          return 'QSTABILIZE';
        case FlyMode.QHOVER:
          return 'QHOVER';
        case FlyMode.QLOITER:
          return 'QLOITER';
        case FlyMode.QLAND:
          return 'QLAND';
        case FlyMode.QRTL:
          return 'QRTL';
        case FlyMode.QAUTOTUNE:
          return 'QAUTOTUNE';
        case FlyMode.QACRO:
          return 'QACRO';
        case FlyMode.THERMAL:
          return 'THERMAL';
        case FlyMode.loiterAltQland:
          return 'LOITER_ALT_QLAND';
        case FlyMode.autoland:
          return 'AUTOLAND';
        case FlyMode.ANGLE:
          return 'ANGLE';
        case FlyMode.HORIZON:
          return 'HORIZON';
        case FlyMode.ALTHOLD:
          return 'ALTHOLD';
        case FlyMode.HOLD:
          return 'HOLD'; // COPTER_MODE_POSHOLD -> FlyMode.HOLD
        case FlyMode.TAKEOFF:
          return 'TAKEOFF';
        case FlyMode.LAND:
          return 'LAND';
        case FlyMode.FAILSAFE:
          return 'FAILSAFE';
      }
    }

    // 如果currentFlyMode为null，使用customMode和mavType作为后备（兼容旧代码）
    if (autopilotType == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
      final px4Label = Px4FlightModeCodec.labelForCustomMode(customMode);
      if (px4Label != null && px4Label.isNotEmpty) {
        return px4Label;
      }
      return 'UNKNOWN';
    }

    int mode = customMode;
    if (mode > 0xFFFF) {
      mode = customMode & 0xFFFF;
    }

    // 固定翼模式（完全移植自Android，switch语句中没有PLANE_MODE_TRAINING的case）
    const int mavTypeFixedWing = 1;
    const int mavTypeRover = 5;
    const int mavTypeGroundRover = 10;
    const int mavTypeSurfaceBoat = 11;
    const int mavTypeVtolQuad = 21;
    const int mavTypeVtolTilt = 23;

    final usesPlaneModes = mavType == mavTypeFixedWing ||
        mavType == mavTypeVtolQuad ||
        mavType == 22 ||
        mavType == mavTypeVtolTilt;

    if (usesPlaneModes) {
      // 固定翼模式
      switch (mode) {
        case 0:
          return 'MANUAL';
        case 1:
          return 'CIRCLE';
        case 2:
          return 'STABILIZE';
        case 3:
          return 'MANUAL'; // 注意：参考工程中没有PLANE_MODE_TRAINING的case，返回MANUAL
        case 4:
          return 'ACRO';
        case 5:
          return 'FBWA'; // PLANE_MODE_FLY_BY_WIRE_A
        case 6:
          return 'FBWB';
        case 7:
          return 'CRUISE';
        case 8:
          return 'AUTOTUNE';
        case 10:
          return 'AUTO';
        case 11:
          return 'RTL';
        case 12:
          return 'LOITER';
        case 13:
          return 'TAKEOFF';
        case 14:
          return 'AVOID_ADSB';
        case 15:
          return 'GUIDED';
        case 16:
          return 'INITIALIZING';
        case 17:
          return 'QSTABILIZE';
        case 18:
          return 'QHOVER';
        case 19:
          return 'QLOITER';
        case 20:
          return 'QLAND';
        case 21:
          return 'QRTL';
        case 22:
          return 'QAUTOTUNE';
        case 23:
          return 'QACRO';
        case 24:
          return 'THERMAL';
        case 25:
          return 'LOITER_ALT_QLAND';
        case 26:
          return 'AUTOLAND';
        default:
          return 'UNKNOWN'; // 修复：无法识别时返回UNKNOWN而不是MANUAL
      }
    } else if (mavType == mavTypeRover ||
        mavType == mavTypeGroundRover ||
        mavType == mavTypeSurfaceBoat) {
      // ROVER模式（地面车辆和水面船只都使用ROVER模式，因为ArduPilot的船只使用Rover固件）
      switch (mode) {
        case 0:
          return 'MANUAL';
        case 1:
          return 'ACRO';
        case 2:
          return 'STEERING';
        case 3:
          return 'HOLD';
        case 10:
          return 'AUTO';
        case 11:
          return 'RTL';
        case 12:
          return 'SMART_RTL';
        case 15:
          return 'GUIDED';
        case 16:
          return 'INITIALIZING';
        default:
          return 'UNKNOWN';
      }
    } else if (_usesArduCopterCustomModeFallback(mavType, autopilotType)) {
      // 多旋翼模式（含四/六/八/三轴等，不仅 mavType==2）
      switch (mode) {
        case 0:
          return 'STABILIZE';
        case 1:
          return 'ACRO';
        case 2:
          return 'ALT_HOLD';
        case 3:
          return 'AUTO';
        case 4:
          return 'GUIDED';
        case 5:
          return 'LOITER';
        case 6:
          return 'RTL';
        case 7:
          return 'CIRCLE';
        case 9:
          return 'LAND';
        case 15:
          return 'AUTOTUNE';
        case 16:
          return 'POSHOLD';
        case 17:
          return 'BRAKE';
        case 18:
          return 'THROW';
        case 19:
          return 'AVOID_ADSB';
        case 20:
          return 'GUIDED_NOGPS';
        case 21:
          return 'SMART_RTL';
        default:
          return 'UNKNOWN'; // 修复：无法识别时返回UNKNOWN而不是STABILIZE
      }
    }

    // 直升机模式（同轴直升机或常规直升机）
    const int mavTypeCoaxial = 3;
    const int mavTypeHelicopter = 4;

    if (mavType == mavTypeCoaxial || mavType == mavTypeHelicopter) {
      // 直升机模式（与多旋翼模式类似）
      switch (mode) {
        case 0:
          return 'STABILIZE';
        case 1:
          return 'ACRO';
        case 2:
          return 'ALT_HOLD';
        case 3:
          return 'AUTO';
        case 4:
          return 'GUIDED';
        case 5:
          return 'LOITER';
        case 6:
          return 'RTL';
        case 7:
          return 'CIRCLE';
        case 9:
          return 'LAND';
        case 15:
          return 'AUTOTUNE';
        case 16:
          return 'POSHOLD';
        case 17:
          return 'BRAKE';
        case 18:
          return 'THROW';
        case 19:
          return 'AVOID_ADSB';
        case 20:
          return 'GUIDED_NOGPS';
        case 21:
          return 'SMART_RTL';
        default:
          return 'UNKNOWN';
      }
    }

    // 修复：如果所有后备逻辑都无法识别，返回UNKNOWN而不是MANUAL
    return 'UNKNOWN';
  }

  bool get isArmed {
    return (baseMode & 0x80) != 0;
  }

  /// 预检是否通过（与 MP 一致：sensors_health.prearm || !sensors_enabled.prearm）。
  /// MAV_SYS_STATUS_PREARM_CHECK = 0x10000000。
  bool get prearmOk =>
      (sensorsHealth & 0x10000000) != 0 || (sensorsEnabled & 0x10000000) == 0;

  bool get isConnected {
    return DateTime.now().difference(lastUpdate).inSeconds < 3;
  }

  /// 从另一份遥测数据复制 HUD/顶栏/地图飞机标记所需字段（整机快照替换，避免多 SYS 字段残留混刷）。
  void copyFrom(TelemetryData other) {
    systemId = other.systemId;
    componentId = other.componentId;
    systemStatus = other.systemStatus;
    latitude = other.latitude;
    longitude = other.longitude;
    altitude = other.altitude;
    relativeAltitude = other.relativeAltitude;
    gpsFixType = other.gpsFixType;
    satellitesVisible = other.satellitesVisible;
    gpsEph = other.gpsEph;
    gpsEpv = other.gpsEpv;
    groundSpeed = other.groundSpeed;
    airSpeed = other.airSpeed;
    courseOverGround = other.courseOverGround;
    roll = other.roll;
    pitch = other.pitch;
    yaw = other.yaw;
    rollSpeed = other.rollSpeed;
    pitchSpeed = other.pitchSpeed;
    yawSpeed = other.yawSpeed;
    voltageBattery = other.voltageBattery;
    currentBattery = other.currentBattery;
    batteryRemaining = other.batteryRemaining;
    load = other.load;
    throttle = other.throttle;
    currentConsumedMah = other.currentConsumedMah;
    baseMode = other.baseMode;
    customMode = other.customMode;
    currentFlyMode = other.currentFlyMode;
    crsfFlightMode = other.crsfFlightMode;
    mavType = other.mavType;
    autopilotType = other.autopilotType;
    lastUpdate = other.lastUpdate;
    rssi = other.rssi;
    lq = other.lq;
    linkQualityGcs = other.linkQualityGcs;
    rcChannelCount = other.rcChannelCount;
    rcChannels = List<int>.from(other.rcChannels);
    servoOutputs = List<int>.from(other.servoOutputs);
    vx = other.vx;
    vy = other.vy;
    vz = other.vz;
    heading = other.heading;
    homeLatitude = other.homeLatitude;
    homeLongitude = other.homeLongitude;
    sensorsPresent = other.sensorsPresent;
    sensorsEnabled = other.sensorsEnabled;
    sensorsHealth = other.sensorsHealth;
  }
}
