/// 飞行日志单条记录
/// 包含完整的遥测数据，特别包含3轴姿态数据
class FlightLogEntry {
  // 时间戳（毫秒）
  final int timestamp;

  // ========== 3轴姿态数据 ==========
  // 欧拉角（弧度）
  final double roll;
  final double pitch;
  final double yaw;

  // 四元数（用于3D渲染，避免万向锁）
  final double quaternionW;
  final double quaternionX;
  final double quaternionY;
  final double quaternionZ;

  // ========== GPS位置数据 ==========
  final double latitude;
  final double longitude;
  final double altitude;
  final double relativeAltitude;

  // ========== 速度数据 ==========
  final double groundSpeed; // m/s
  final double airSpeed; // m/s
  final double vx; // m/s
  final double vy; // m/s
  final double vz; // m/s

  // ========== GPS状态 ==========
  final int gpsFixType;
  final int satellitesVisible;
  final double gpsEph;
  final double gpsEpv;
  final double courseOverGround;

  // ========== 电池数据 ==========
  final int voltageBattery; // mV
  final int currentBattery; // cA
  final int batteryRemaining; // %
  final int load; // %

  // ========== 系统状态 ==========
  final int systemId;
  final int componentId;
  final int systemStatus;
  final int baseMode;
  final int customMode;
  final String flightMode;
  final int autopilotType;
  final int mavType;

  // ========== 其他数据 ==========
  final int rssi;
  final int heading; // cdeg
  final double rollSpeed;
  final double pitchSpeed;
  final double yawSpeed;

  // 本地位置NED
  final double localX;
  final double localY;
  final double localZ;
  final double localVx;
  final double localVy;
  final double localVz;

  // ========== IMU数据 ==========
  final double accX; // 加速度计X轴 (m/s²)
  final double accY; // 加速度计Y轴 (m/s²)
  final double accZ; // 加速度计Z轴 (m/s²)
  final double gyrX; // 陀螺仪X轴 (rad/s)
  final double gyrY; // 陀螺仪Y轴 (rad/s)
  final double gyrZ; // 陀螺仪Z轴 (rad/s)

  // ========== 罗盘数据 ==========
  final double magX; // 磁力计X轴 (gauss)
  final double magY; // 磁力计Y轴 (gauss)
  final double magZ; // 磁力计Z轴 (gauss)

  // ========== 控制调参数据 (CTUN) ==========
  final double navRoll; // 期望Roll角 (度)
  final double navPitch; // 期望Pitch角 (度)
  final double throttleOut; // 输出油门 (0-100)
  final double throttleIn; // 输入油门 (0-100)
  final double baroAlt; // 气压高度 (m)
  final double sonarAlt; // 声纳高度 (m，如果有测距仪)

  // ========== 导航调参数据 (NTUN/PSC) ==========
  final double navDistance; // 到航点距离 (m)
  final double navBearing; // 导航航向 (度)
  final double targetBearing; // 目标航向 (度)
  final double altitudeError; // 高度误差 (m)
  final double crosstrackError; // 横向误差 (m)
  final double airspeedError; // 空速误差 (m/s)
  final double targetLatitude; // 目标纬度
  final double targetLongitude; // 目标经度
  final double targetAltitude; // 目标高度 (m)
  final double targetAirspeed; // 目标空速 (m/s)

  // ========== 遥控输入/输出 (RCIN/RCOU) ==========
  final List<int> rcInputChannels; // 遥控输入通道值 (PWM, 16通道)
  final List<int> rcOutputChannels; // 遥控输出通道值 (PWM, 16通道)

  // ========== 功率数据 (POWR) ==========
  final double power; // 功率 (W)
  final double energy; // 能量 (Wh)

  // ========== 气压数据 (BAR/BARO) ==========
  final double pressure; // 气压 (Pa)
  final double temperature; // 温度 (°C)

  FlightLogEntry({
    required this.timestamp,
    required this.roll,
    required this.pitch,
    required this.yaw,
    required this.quaternionW,
    required this.quaternionX,
    required this.quaternionY,
    required this.quaternionZ,
    required this.latitude,
    required this.longitude,
    required this.altitude,
    required this.relativeAltitude,
    required this.groundSpeed,
    required this.airSpeed,
    required this.vx,
    required this.vy,
    required this.vz,
    required this.gpsFixType,
    required this.satellitesVisible,
    required this.gpsEph,
    required this.gpsEpv,
    required this.courseOverGround,
    required this.voltageBattery,
    required this.currentBattery,
    required this.batteryRemaining,
    required this.load,
    required this.systemId,
    required this.componentId,
    required this.systemStatus,
    required this.baseMode,
    required this.customMode,
    required this.flightMode,
    required this.autopilotType,
    required this.mavType,
    required this.rssi,
    required this.heading,
    required this.rollSpeed,
    required this.pitchSpeed,
    required this.yawSpeed,
    required this.localX,
    required this.localY,
    required this.localZ,
    required this.localVx,
    required this.localVy,
    required this.localVz,
    // IMU数据（默认值为0，表示数据不可用）
    this.accX = 0.0,
    this.accY = 0.0,
    this.accZ = 0.0,
    this.gyrX = 0.0,
    this.gyrY = 0.0,
    this.gyrZ = 0.0,
    // 罗盘数据（默认值为0，表示数据不可用）
    this.magX = 0.0,
    this.magY = 0.0,
    this.magZ = 0.0,
    // 控制调参数据（默认值为0，表示数据不可用）
    this.navRoll = 0.0,
    this.navPitch = 0.0,
    this.throttleOut = 0.0,
    this.throttleIn = 0.0,
    this.baroAlt = 0.0,
    this.sonarAlt = 0.0,
    // 导航调参数据（默认值为0，表示数据不可用）
    this.navDistance = 0.0,
    this.navBearing = 0.0,
    this.targetBearing = 0.0,
    this.altitudeError = 0.0,
    this.crosstrackError = 0.0,
    this.airspeedError = 0.0,
    this.targetLatitude = 0.0,
    this.targetLongitude = 0.0,
    this.targetAltitude = 0.0,
    this.targetAirspeed = 0.0,
    // 遥控输入/输出（默认值为空列表）
    this.rcInputChannels = const [],
    this.rcOutputChannels = const [],
    // 功率数据（默认值为0，表示数据不可用）
    this.power = 0.0,
    this.energy = 0.0,
    // 气压数据（默认值为0，表示数据不可用）
    this.pressure = 0.0,
    this.temperature = 0.0,
  });

  /// 从JSON创建
  factory FlightLogEntry.fromJson(Map<String, dynamic> json) {
    return FlightLogEntry(
      timestamp: json['timestamp'] as int,
      roll: (json['roll'] as num).toDouble(),
      pitch: (json['pitch'] as num).toDouble(),
      yaw: (json['yaw'] as num).toDouble(),
      quaternionW: (json['quaternionW'] as num).toDouble(),
      quaternionX: (json['quaternionX'] as num).toDouble(),
      quaternionY: (json['quaternionY'] as num).toDouble(),
      quaternionZ: (json['quaternionZ'] as num).toDouble(),
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      altitude: (json['altitude'] as num).toDouble(),
      relativeAltitude: (json['relativeAltitude'] as num).toDouble(),
      groundSpeed: (json['groundSpeed'] as num).toDouble(),
      airSpeed: (json['airSpeed'] as num).toDouble(),
      vx: (json['vx'] as num).toDouble(),
      vy: (json['vy'] as num).toDouble(),
      vz: (json['vz'] as num).toDouble(),
      gpsFixType: json['gpsFixType'] as int,
      satellitesVisible: json['satellitesVisible'] as int,
      gpsEph: (json['gpsEph'] as num).toDouble(),
      gpsEpv: (json['gpsEpv'] as num).toDouble(),
      courseOverGround: (json['courseOverGround'] as num).toDouble(),
      voltageBattery: json['voltageBattery'] as int,
      currentBattery: json['currentBattery'] as int,
      batteryRemaining: json['batteryRemaining'] as int,
      load: json['load'] as int,
      systemId: json['systemId'] as int,
      componentId: json['componentId'] as int,
      systemStatus: json['systemStatus'] as int,
      baseMode: json['baseMode'] as int,
      customMode: json['customMode'] as int,
      flightMode: json['flightMode'] as String,
      autopilotType: json['autopilotType'] as int,
      mavType: json['mavType'] as int,
      rssi: json['rssi'] as int,
      heading: json['heading'] as int,
      rollSpeed: (json['rollSpeed'] as num).toDouble(),
      pitchSpeed: (json['pitchSpeed'] as num).toDouble(),
      yawSpeed: (json['yawSpeed'] as num).toDouble(),
      localX: (json['localX'] as num).toDouble(),
      localY: (json['localY'] as num).toDouble(),
      localZ: (json['localZ'] as num).toDouble(),
      localVx: (json['localVx'] as num).toDouble(),
      localVy: (json['localVy'] as num).toDouble(),
      localVz: (json['localVz'] as num).toDouble(),
      // IMU数据（可选，如果不存在则默认为0）
      accX: (json['accX'] as num?)?.toDouble() ?? 0.0,
      accY: (json['accY'] as num?)?.toDouble() ?? 0.0,
      accZ: (json['accZ'] as num?)?.toDouble() ?? 0.0,
      gyrX: (json['gyrX'] as num?)?.toDouble() ?? 0.0,
      gyrY: (json['gyrY'] as num?)?.toDouble() ?? 0.0,
      gyrZ: (json['gyrZ'] as num?)?.toDouble() ?? 0.0,
      // 罗盘数据（可选，如果不存在则默认为0）
      magX: (json['magX'] as num?)?.toDouble() ?? 0.0,
      magY: (json['magY'] as num?)?.toDouble() ?? 0.0,
      magZ: (json['magZ'] as num?)?.toDouble() ?? 0.0,
      // 控制调参数据（可选）
      navRoll: (json['navRoll'] as num?)?.toDouble() ?? 0.0,
      navPitch: (json['navPitch'] as num?)?.toDouble() ?? 0.0,
      throttleOut: (json['throttleOut'] as num?)?.toDouble() ?? 0.0,
      throttleIn: (json['throttleIn'] as num?)?.toDouble() ?? 0.0,
      baroAlt: (json['baroAlt'] as num?)?.toDouble() ?? 0.0,
      sonarAlt: (json['sonarAlt'] as num?)?.toDouble() ?? 0.0,
      // 导航调参数据（可选）
      navDistance: (json['navDistance'] as num?)?.toDouble() ?? 0.0,
      navBearing: (json['navBearing'] as num?)?.toDouble() ?? 0.0,
      targetBearing: (json['targetBearing'] as num?)?.toDouble() ?? 0.0,
      altitudeError: (json['altitudeError'] as num?)?.toDouble() ?? 0.0,
      crosstrackError: (json['crosstrackError'] as num?)?.toDouble() ?? 0.0,
      airspeedError: (json['airspeedError'] as num?)?.toDouble() ?? 0.0,
      targetLatitude: (json['targetLatitude'] as num?)?.toDouble() ?? 0.0,
      targetLongitude: (json['targetLongitude'] as num?)?.toDouble() ?? 0.0,
      targetAltitude: (json['targetAltitude'] as num?)?.toDouble() ?? 0.0,
      targetAirspeed: (json['targetAirspeed'] as num?)?.toDouble() ?? 0.0,
      // 遥控输入/输出（可选）
      rcInputChannels: json['rcInputChannels'] != null
          ? List<int>.from(json['rcInputChannels'] as List)
          : const [],
      rcOutputChannels: json['rcOutputChannels'] != null
          ? List<int>.from(json['rcOutputChannels'] as List)
          : const [],
      // 功率数据（可选）
      power: (json['power'] as num?)?.toDouble() ?? 0.0,
      energy: (json['energy'] as num?)?.toDouble() ?? 0.0,
      // 气压数据（可选）
      pressure: (json['pressure'] as num?)?.toDouble() ?? 0.0,
      temperature: (json['temperature'] as num?)?.toDouble() ?? 0.0,
    );
  }

  /// 转换为JSON
  Map<String, dynamic> toJson() {
    return {
      'timestamp': timestamp,
      'roll': roll,
      'pitch': pitch,
      'yaw': yaw,
      'quaternionW': quaternionW,
      'quaternionX': quaternionX,
      'quaternionY': quaternionY,
      'quaternionZ': quaternionZ,
      'latitude': latitude,
      'longitude': longitude,
      'altitude': altitude,
      'relativeAltitude': relativeAltitude,
      'groundSpeed': groundSpeed,
      'airSpeed': airSpeed,
      'vx': vx,
      'vy': vy,
      'vz': vz,
      'gpsFixType': gpsFixType,
      'satellitesVisible': satellitesVisible,
      'gpsEph': gpsEph,
      'gpsEpv': gpsEpv,
      'courseOverGround': courseOverGround,
      'voltageBattery': voltageBattery,
      'currentBattery': currentBattery,
      'batteryRemaining': batteryRemaining,
      'load': load,
      'systemId': systemId,
      'componentId': componentId,
      'systemStatus': systemStatus,
      'baseMode': baseMode,
      'customMode': customMode,
      'flightMode': flightMode,
      'autopilotType': autopilotType,
      'mavType': mavType,
      'rssi': rssi,
      'heading': heading,
      'rollSpeed': rollSpeed,
      'pitchSpeed': pitchSpeed,
      'yawSpeed': yawSpeed,
      'localX': localX,
      'localY': localY,
      'localZ': localZ,
      'localVx': localVx,
      'localVy': localVy,
      'localVz': localVz,
      // IMU数据
      'accX': accX,
      'accY': accY,
      'accZ': accZ,
      'gyrX': gyrX,
      'gyrY': gyrY,
      'gyrZ': gyrZ,
      // 罗盘数据
      'magX': magX,
      'magY': magY,
      'magZ': magZ,
      // 控制调参数据
      'navRoll': navRoll,
      'navPitch': navPitch,
      'throttleOut': throttleOut,
      'throttleIn': throttleIn,
      'baroAlt': baroAlt,
      'sonarAlt': sonarAlt,
      // 导航调参数据
      'navDistance': navDistance,
      'navBearing': navBearing,
      'targetBearing': targetBearing,
      'altitudeError': altitudeError,
      'crosstrackError': crosstrackError,
      'airspeedError': airspeedError,
      'targetLatitude': targetLatitude,
      'targetLongitude': targetLongitude,
      'targetAltitude': targetAltitude,
      'targetAirspeed': targetAirspeed,
      // 遥控输入/输出
      'rcInputChannels': rcInputChannels,
      'rcOutputChannels': rcOutputChannels,
      // 功率数据
      'power': power,
      'energy': energy,
      // 气压数据
      'pressure': pressure,
      'temperature': temperature,
    };
  }

  /// 从TelemetryData创建
  factory FlightLogEntry.fromTelemetryData(
    dynamic telemetryData,
    int timestamp,
  ) {
    return FlightLogEntry(
      timestamp: timestamp,
      roll: telemetryData.roll,
      pitch: telemetryData.pitch,
      yaw: telemetryData.yaw,
      quaternionW: telemetryData.quaternionW,
      quaternionX: telemetryData.quaternionX,
      quaternionY: telemetryData.quaternionY,
      quaternionZ: telemetryData.quaternionZ,
      latitude: telemetryData.latitude,
      longitude: telemetryData.longitude,
      altitude: telemetryData.altitude,
      relativeAltitude: telemetryData.relativeAltitude,
      groundSpeed: telemetryData.groundSpeed,
      airSpeed: telemetryData.airSpeed,
      vx: telemetryData.vx,
      vy: telemetryData.vy,
      vz: telemetryData.vz,
      gpsFixType: telemetryData.gpsFixType,
      satellitesVisible: telemetryData.satellitesVisible,
      gpsEph: telemetryData.gpsEph,
      gpsEpv: telemetryData.gpsEpv,
      courseOverGround: telemetryData.courseOverGround,
      voltageBattery: telemetryData.voltageBattery,
      currentBattery: telemetryData.currentBattery,
      batteryRemaining: telemetryData.batteryRemaining,
      load: telemetryData.load,
      systemId: telemetryData.systemId,
      componentId: telemetryData.componentId,
      systemStatus: telemetryData.systemStatus,
      baseMode: telemetryData.baseMode,
      customMode: telemetryData.customMode,
      flightMode: telemetryData.flightMode,
      autopilotType: telemetryData.autopilotType,
      mavType: telemetryData.mavType,
      rssi: telemetryData.rssi,
      heading: telemetryData.heading,
      rollSpeed: telemetryData.rollSpeed,
      pitchSpeed: telemetryData.pitchSpeed,
      yawSpeed: telemetryData.yawSpeed,
      localX: telemetryData.localX,
      localY: telemetryData.localY,
      localZ: telemetryData.localZ,
      localVx: telemetryData.localVx,
      localVy: telemetryData.localVy,
      localVz: telemetryData.localVz,
      // IMU数据（从TelemetryData获取，如果不存在则默认为0）
      accX: telemetryData.imuXacc ?? 0.0,
      accY: telemetryData.imuYacc ?? 0.0,
      accZ: telemetryData.imuZacc ?? 0.0,
      gyrX: telemetryData.imuXgyro ?? 0.0,
      gyrY: telemetryData.imuYgyro ?? 0.0,
      gyrZ: telemetryData.imuZgyro ?? 0.0,
      // 罗盘数据（从TelemetryData获取，如果不存在则默认为0）
      magX: telemetryData.imuXmag ?? 0.0,
      magY: telemetryData.imuYmag ?? 0.0,
      magZ: telemetryData.imuZmag ?? 0.0,
      // 控制调参数据（从TelemetryData获取，如果不存在则默认为0）
      navRoll: 0.0, // TODO: 从TelemetryData获取
      navPitch: 0.0, // TODO: 从TelemetryData获取
      throttleOut: 0.0, // TODO: 从TelemetryData获取
      throttleIn: 0.0, // TODO: 从TelemetryData获取
      baroAlt: 0.0, // TODO: 从TelemetryData获取
      sonarAlt: 0.0, // TODO: 从TelemetryData获取
      // 导航调参数据（从TelemetryData获取，如果不存在则默认为0）
      navDistance: 0.0, // TODO: 从TelemetryData获取
      navBearing: 0.0, // TODO: 从TelemetryData获取
      targetBearing: 0.0, // TODO: 从TelemetryData获取
      altitudeError: 0.0, // TODO: 从TelemetryData获取
      crosstrackError: 0.0, // TODO: 从TelemetryData获取
      airspeedError: 0.0, // TODO: 从TelemetryData获取
      targetLatitude: 0.0, // TODO: 从TelemetryData获取
      targetLongitude: 0.0, // TODO: 从TelemetryData获取
      targetAltitude: 0.0, // TODO: 从TelemetryData获取
      targetAirspeed: 0.0, // TODO: 从TelemetryData获取
      // 遥控输入/输出（从TelemetryData获取，如果不存在则为空列表）
      rcInputChannels: const [],
      rcOutputChannels: const [],
      // 功率数据（从TelemetryData获取，如果不存在则默认为0）
      power: 0.0, // TODO: 从TelemetryData获取
      energy: 0.0, // TODO: 从TelemetryData获取
      // 气压数据（从TelemetryData获取，如果不存在则默认为0）
      pressure: 0.0, // TODO: 从TelemetryData获取
      temperature: 0.0, // TODO: 从TelemetryData获取
    );
  }
}
