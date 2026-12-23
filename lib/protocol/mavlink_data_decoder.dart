import 'package:flutter/foundation.dart';
import 'package:dart_mavlink/dialects/common.dart' as common;
import '../firmware/px4/px4_flight_mode_codec.dart';
import '../utils/coordinate_converter.dart'; // 坐标转换工具

/// 数据解码器监听器接口（完全移植自Android DataDecoder.Listener）
/// 扩展：添加所有新消息类型的回调方法
abstract class DataDecoderListener {
  // 原有回调方法
  void onConnectionFailed();
  void onConnected();
  void onDisconnected();
  void onFuelData(int fuel);
  void onGPSData(double latitude, double longitude);
  void onVBATData(double voltage);
  void onCurrentData(double current);
  void onHeadingData(double heading);
  // yaw（单位：度），用于地平仪/姿态。默认空实现，避免破坏旧实现类。
  void onYawData(double yawDeg) {}
  void onRSSIData(int rssi);
  void onLQData(int lq); // 链路质量 (Link Quality) 百分比
  void onGPSState(int satellites, bool gpsFix,
      [int?
          fixType]); // fixType可选参数：GPS定位类型（0=NoGPS, 1=NoFix, 2=2D, 3=3D, 4=DGPS, 5=RTK）
  void onGPSAccuracy(double eph, double epv); // GPS精度数据（水平精度和垂直精度）
  void onVSpeedData(double vspeed);
  void onAltitudeData(double altitude);
  void onGPSAltitudeData(double altitude);
  void onRelativeAltitudeData(double relativeAltitude);
  void onDistanceData(int distance);
  void onRollData(double rollAngle);
  void onPitchData(double pitchAngle);
  void onGSpeedData(double speed);

  /// 地面航向/对地航向（度，0–360），来自 GPS COG 或速度矢量，用于 HUD 显示预测飞行轨迹方向
  void onCourseOverGround(double courseDeg) {}
  void onFlyModeData(bool armed, bool heading, FlyMode? firstFlightMode);
  void onFlyModeData2(bool armed, bool heading, FlyMode? firstFlightMode,
      FlyMode? secondFlightMode);
  void onAirSpeed(double speed);
  void onSuccessDecode();
  void onMissionRequestInt(int seq);
  void onMissionItemtInt(List<int> rawData);
  void onCapacityData(double data);
  void onLoadData(int rawLoad) {}
  void onMissionAccepted(List<int> rawData);
  void onParamValueData(List<int> data);
  void onStatusText(int severity, String text, int id, int chunkSeq);
  void onThrottle(int data);

  // 高优先级新增回调方法
  void onCommandAck(List<int> rawData) {} // 命令确认
  void onCommandLong(List<int> rawData) {} // COMMAND_LONG消息
  void onCommandInt(List<int> rawData) {} // COMMAND_INT消息
  void onParamSet(List<int> rawData) {} // 参数设置
  void onParamRequestRead(List<int> rawData) {} // 参数请求读取

  // 任务管理新增回调方法
  void onMissionCount(int count) {} // 任务数量
  void onMissionCurrent(int seq) {} // 当前任务序号
  void onMissionSetCurrent(List<int> rawData) {} // 设置当前任务
  void onMissionItem(List<int> rawData) {} // 任务项
  void onMissionRequestList(List<int> rawData) {} // 请求任务列表
  void onMissionClearAll(List<int> rawData) {} // 清除所有任务
  void onMissionItemReached(int seq) {} // 任务项到达

  // GPS相关新增回调方法
  void onGpsStatus(List<int> rawData) {} // GPS状态
  void onGps2Raw(List<int> rawData) {} // GPS2原始数据

  // 姿态相关新增回调方法
  void onAttitudeQuaternion(List<int> rawData) {} // 四元数姿态
  void onLocalPositionNed(List<int> rawData) {} // 本地位置NED
  void onAttitudeTarget(List<int> rawData) {} // 姿态目标

  // 控制相关新增回调方法
  void onManualControl(List<int> rawData) {} // 手动控制
  void onRcChannelsOverride(List<int> rawData) {} // RC通道覆盖
  void onRcChannelsScaled(List<int> rawData) {} // RC通道缩放

  // 数据流控制
  void onRequestDataStream(List<int> rawData) {} // 请求数据流
  void onDataStream(List<int> rawData) {} // 数据流

  // 导航相关
  void onNavControllerOutput(List<int> rawData) {} // 导航控制器输出
  void onPositionTargetLocalNed(List<int> rawData) {} // 位置目标本地NED
  void onPositionTargetGlobalInt(List<int> rawData) {} // 位置目标全局INT

  // 电池相关
  void onPowerStatus(List<int> rawData) {} // 电源状态
  void onBatteryStatus(List<int> rawData) {} // 电池状态（包含battery_remaining百分比）

  // 系统相关
  void onSystemTime(List<int> rawData) {} // 系统时间
  void onSetMode(List<int> rawData) {} // 设置模式

  // IMU相关
  void onScaledImu(List<int> rawData) {} // 缩放IMU
  void onRawImu(List<int> rawData) {} // 原始IMU
  void onHighresImu(List<int> rawData) {} // 高分辨率IMU

  // 其他
  void onServoOutputRaw(List<int> rawData) {} // 舵机输出原始
  void onDistanceSensor(List<int> rawData) {} // 距离传感器
  void onAutopilotVersion(List<int> rawData) {} // 自动驾驶版本
  void onHomePosition(double latitude, double longitude, double altitude,
      List<int> rawData) {} // HOME_POSITION消息

  // 日志相关新增回调方法
  void onLogEntry(int id, int numLogs, int lastLogNum, int timeUtc,
      int size) {} // LOG_ENTRY消息
  void onLogData(int id, int ofs, int count, List<int> data) {} // LOG_DATA消息

  // FTP相关新增回调方法
  void onFileTransferProtocol(Uint8List payload) {} // FILE_TRANSFER_PROTOCOL消息

}

/// 飞行模式枚举（完全移植自Android DataDecoder.FlyMode）
enum FlyMode {
  MANUAL,
  CIRCLE,
  STABILIZE,
  TRAINING,
  ACRO,
  FBWA,
  FBWB,
  CRUISE,
  AUTOTUNE,
  AUTONOMOUS,
  MISSION,
  RTH,
  LOITER,
  GUIDED,
  INITIALIZING,
  QSTABILIZE,
  QHOVER,
  QLOITER,
  QLAND,
  QRTL,
  QAUTOTUNE,
  QACRO,
  THERMAL,
  loiterAltQland,
  autoland,
  ANGLE,
  HORIZON,
  ALTHOLD,
  HOLD,
  TAKEOFF,
  LAND,
  FAILSAFE,
}

/// 遥测数据类型（完全移植自Android Protocol）
/// 扩展：添加所有新消息类型的数据类型
class TelemetryDataType {
  // 原有数据类型
  static const int VBAT = 1;
  static const int CURRENT = 2;
  static const int GPS_LONGITUDE = 3;
  static const int GPS_LATITUDE = 4;
  static const int GPS_SATELLITES = 5;
  static const int GPS_STATE = 6;
  static const int ALTITUDE = 7;
  static const int GPS_ALTITUDE = 8;
  static const int GSPEED = 9;
  static const int GPS_GLOBAL_LATITUDE = 10;
  static const int GPS_GLOBAL_LONGITUDE = 11;
  static const int FUEL = 12;
  static const int FLYMODE = 13;
  static const int ATTITUDE = 14;
  static const int GPS_ORIGIN_LONGITUDE = 15;
  static const int HEADING = 16;
  static const int GPS_ORIGIN_LATITUDE = 17;
  static const int RSSI = 18;
  static const int LQ = 63; // 链路质量 (Link Quality) 百分比
  static const int MISSION_REQUEST_INT = 19;
  static const int MISSION_ITEM_INT = 20;
  static const int MAV_MISSION_ACCEPTED = 21;
  static const int CAPACITY = 22;
  static const int PARAM_VALUE = 23;
  static const int THROTTLE = 24;
  static const int STATUSTEXT = 25;
  static const int VSPEED = 26;

  // 高优先级新增数据类型
  static const int COMMAND_ACK = 27;
  static const int COMMAND_LONG = 28;
  static const int COMMAND_INT = 29;
  static const int PARAM_SET = 30;
  static const int PARAM_REQUEST_READ = 31;

  // 任务管理新增数据类型
  static const int MISSION_COUNT = 32;
  static const int MISSION_CURRENT = 33;
  static const int MISSION_SET_CURRENT = 34;
  static const int MISSION_ITEM = 35;
  static const int MISSION_REQUEST_LIST = 36;
  static const int MISSION_CLEAR_ALL = 37;
  static const int MISSION_ITEM_REACHED = 38;

  // GPS相关新增数据类型
  static const int GPS_STATUS = 39;
  static const int GPS2_RAW = 40;
  static const int GPS_EPH = 61; // GPS水平精度
  static const int GPS_EPV = 62; // GPS垂直精度

  // 姿态相关新增数据类型
  static const int ATTITUDE_QUATERNION = 41;
  static const int LOCAL_POSITION_NED = 42;
  static const int ATTITUDE_TARGET = 43;

  // 控制相关新增数据类型
  static const int MANUAL_CONTROL = 44;
  static const int RC_CHANNELS_OVERRIDE = 45;
  static const int RC_CHANNELS_SCALED = 46;

  // 数据流控制
  static const int REQUEST_DATA_STREAM = 47;
  static const int DATA_STREAM = 48;

  // 导航相关
  static const int NAV_CONTROLLER_OUTPUT = 49;
  static const int POSITION_TARGET_LOCAL_NED = 50;
  static const int POSITION_TARGET_GLOBAL_INT = 51;

  // 电池相关
  static const int BATTERY_STATUS = 200; // 电池状态（包含battery_remaining百分比）
  static const int LOAD = 201; // SYS_STATUS.load 主循环 CPU 占用（0-1000）
  static const int POWER_STATUS = 52;

  // 系统相关
  static const int SYSTEM_TIME = 53;
  static const int SET_MODE = 54;

  // IMU相关
  static const int SCALED_IMU = 55;
  static const int RAW_IMU = 56;
  static const int HIGHRES_IMU = 57;

  // 其他
  static const int SERVO_OUTPUT_RAW = 58;
  static const int DISTANCE_SENSOR = 59;
  static const int AUTOPILOT_VERSION = 60;

}

/// 遥测数据（完全移植自Android Protocol.TelemetryData）
class TelemetryData {
  final int telemetryType;
  final int data;
  final List<int> rawData;

  TelemetryData(this.telemetryType, this.data, [List<int>? rawData])
      : rawData = rawData ?? [];

  int getTelemetryType() => telemetryType;
  int getData() => data;
  List<int> getRawData() => rawData;
}

/// MAVLink数据解码器（完全移植自Android MAVLinkDataDecoder.java）
class MAVLinkDataDecoder {
  final DataDecoderListener listener;

  // GPS相关状态（完全移植自Android）
  bool newLatitude = false;
  bool newLongitude = false;
  double latitude = 0.0;
  double longitude = 0.0;
  double originLatitude = 0.0;
  double originLongitude = 0.0;
  bool fix = false;
  int satellites = 0;
  int fixType = 0; // GPS定位类型（0=NoGPS, 1=NoFix, 2=2D, 3=3D, 4=DGPS, 5=RTK）
  double eph = 0.0; // GPS水平精度（米）
  double epv = 0.0; // GPS垂直精度（米）

  // 保存HEARTBEAT消息中的原始值（完全移植自Android）
  int lastHeartbeatCustomMode = 0;
  int lastHeartbeatBaseMode = 0;
  int lastHeartbeatSystemId = 0;
  int lastHeartbeatComponentId = 0;
  // 初始值：使用合理的默认值，但会在HEARTBEAT消息解析时更新
  // 注意：如果HEARTBEAT消息没有被正确解析，这些值会保持初始值
  int lastHeartbeatType = 0; // 初始值改为0，表示未收到HEARTBEAT消息
  int lastHeartbeatAutopilot = 0; // 初始值改为0，表示未收到HEARTBEAT消息
  int lastHeartbeatSystemStatus = 0; // 初始值改为0，表示未收到HEARTBEAT消息

  // MAVLink常量（完全移植自Android）
  static const int MAV_MODE_FLAG_STABILIZE_ENABLED = 16;
  static const int MAV_MODE_FLAG_GUIDED_ENABLED = 8;
  static const int MAV_MODE_FLAG_SAFETY_ARMED = 128;
  static const int MAV_MODE_FLAG_CUSTOM_MODE_ENABLED = 1;

  /// MAV_AUTOPILOT_PX4（与 [MavlinkCommandBuilder.MAV_AUTOPILOT_PX4] 一致）
  static const int MAV_AUTOPILOT_PX4 = 12;

  static const int MAV_TYPE_FIXED_WING = 1;
  static const int MAV_TYPE_GROUND_ROVER = 10;
  static const int MAV_TYPE_SURFACE_BOAT = 11;
  static const int MAV_TYPE_ROVER = 5;
  static const int MAV_TYPE_COAXIAL = 3;
  static const int MAV_TYPE_HELICOPTER = 4;

  // 固定翼模式（完全移植自Android）
  static const int PLANE_MODE_MANUAL = 0;
  static const int PLANE_MODE_CIRCLE = 1;
  static const int PLANE_MODE_STABILIZE = 2;
  static const int PLANE_MODE_TRAINING = 3;
  static const int PLANE_MODE_ACRO = 4;
  static const int PLANE_MODE_FLY_BY_WIRE_A = 5;
  static const int PLANE_MODE_FLY_BY_WIRE_B = 6;
  static const int PLANE_MODE_CRUISE = 7;
  static const int PLANE_MODE_AUTOTUNE = 8;
  static const int PLANE_MODE_AUTO = 10;
  static const int PLANE_MODE_RTL = 11;
  static const int PLANE_MODE_LOITER = 12;
  static const int PLANE_MODE_TAKEOFF = 13;
  static const int PLANE_MODE_AVOID_ADSB = 14;
  static const int PLANE_MODE_GUIDED = 15;
  static const int PLANE_MODE_INITIALIZING = 16;
  static const int PLANE_MODE_QSTABILIZE = 17;
  static const int PLANE_MODE_QHOVER = 18;
  static const int PLANE_MODE_QLOITER = 19;
  static const int PLANE_MODE_QLAND = 20;
  static const int PLANE_MODE_QRTL = 21;
  static const int PLANE_MODE_QAUTOTUNE = 22;
  static const int PLANE_MODE_QACRO = 23;
  static const int PLANE_MODE_THERMAL = 24;
  static const int PLANE_MODE_LOITER_ALT_QLAND = 25;
  static const int PLANE_MODE_AUTOLAND = 26;

  // 多旋翼模式（完全移植自Android）
  static const int COPTER_MODE_STABILIZE = 0;
  static const int COPTER_MODE_ACRO = 1;
  static const int COPTER_MODE_ALT_HOLD = 2;
  static const int COPTER_MODE_AUTO = 3;
  static const int COPTER_MODE_GUIDED = 4;
  static const int COPTER_MODE_LOITER = 5;
  static const int COPTER_MODE_RTL = 6;
  static const int COPTER_MODE_CIRCLE = 7;
  static const int COPTER_MODE_LAND = 9;
  static const int COPTER_MODE_DRIFT = 11;
  static const int COPTER_MODE_SPORT = 13;
  static const int COPTER_MODE_FLIP = 14;
  static const int COPTER_MODE_AUTOTUNE = 15;
  static const int COPTER_MODE_POSHOLD = 16;
  static const int COPTER_MODE_BRAKE = 17;
  static const int COPTER_MODE_THROW = 18;
  static const int COPTER_MODE_AVOID_ADSB = 19;
  static const int COPTER_MODE_GUIDED_NOGPS = 20;
  static const int COPTER_MODE_SMART_RTL = 21;

  // ROVER模式（ArduPilot Rover/Boat固件使用相同的模式）
  static const int ROVER_MODE_MANUAL = 0;
  static const int ROVER_MODE_ACRO = 1;
  static const int ROVER_MODE_STEERING = 2;
  static const int ROVER_MODE_HOLD = 3;
  static const int ROVER_MODE_LOITER = 5;
  static const int ROVER_MODE_FOLLOW = 6;
  static const int ROVER_MODE_SIMPLE = 7;
  static const int ROVER_MODE_DOCK = 8;
  static const int ROVER_MODE_CIRCLE = 9;
  static const int ROVER_MODE_AUTO = 10;
  static const int ROVER_MODE_RTL = 11;
  static const int ROVER_MODE_SMART_RTL = 12;
  static const int ROVER_MODE_GUIDED = 15;
  static const int ROVER_MODE_INITIALIZING = 16;

  // 直升机模式常量（已在上面定义，这里仅作说明）
  // HELI_MODE_* 常量已在上面定义

  // 直升机模式（ArduPilot Helicopter固件使用与Copter类似的模式）
  static const int HELI_MODE_STABILIZE = 0;
  static const int HELI_MODE_ACRO = 1;
  static const int HELI_MODE_ALT_HOLD = 2;
  static const int HELI_MODE_AUTO = 3;
  static const int HELI_MODE_GUIDED = 4;
  static const int HELI_MODE_LOITER = 5;
  static const int HELI_MODE_RTL = 6;
  static const int HELI_MODE_CIRCLE = 7;
  static const int HELI_MODE_LAND = 9;
  static const int HELI_MODE_AUTOTUNE = 15;
  static const int HELI_MODE_POSHOLD = 16;
  static const int HELI_MODE_BRAKE = 17;
  static const int HELI_MODE_THROW = 18;
  static const int HELI_MODE_AVOID_ADSB = 19;
  static const int HELI_MODE_GUIDED_NOGPS = 20;
  static const int HELI_MODE_SMART_RTL = 21;

  static const int MAV_STATE_ACTIVE = 4;
  static const int MAV_STATE_CRITICAL = 5;

  MAVLinkDataDecoder(this.listener);

  /// 设置HEARTBEAT消息中的systemId和componentId（完全移植自Android）
  void setHeartbeatSystemInfo(int systemId, int componentId) {
    lastHeartbeatSystemId = systemId;
    lastHeartbeatComponentId = componentId;
  }

  /// 获取最后的心跳消息数据（完全移植自Android）
  int getLastHeartbeatCustomMode() => lastHeartbeatCustomMode;
  int getLastHeartbeatBaseMode() => lastHeartbeatBaseMode;
  int getLastHeartbeatSystemId() => lastHeartbeatSystemId;
  int getLastHeartbeatComponentId() => lastHeartbeatComponentId;
  int getLastHeartbeatType() => lastHeartbeatType;
  int getLastHeartbeatAutopilot() => lastHeartbeatAutopilot;
  int getLastHeartbeatSystemStatus() => lastHeartbeatSystemStatus;

  /// 解码数据（完全移植自Android decodeData方法）
  void decodeData(TelemetryData data) {
    bool decoded = true;

    switch (data.getTelemetryType()) {
      case TelemetryDataType.VBAT:
        double vbatValue = data.getData() / 1000.0;
        // debugPrint('🔋 [DataDecoder] 收到VBAT数据: raw=${data.getData()}mV, converted=$vbatValue V');
        // debugPrint('🔋 [DataDecoder] 准备调用listener.onVBATData($vbatValue)');
        listener.onVBATData(vbatValue);
        // debugPrint('🔋 [DataDecoder] listener.onVBATData()调用完成');
        break;

      case TelemetryDataType.CURRENT:
        double currentValue = data.getData() / 100.0;
        listener.onCurrentData(currentValue);
        break;

      case TelemetryDataType.GPS_LONGITUDE:
        originLongitude = data.getData() / 10000000.0;
        newLongitude = true;
        break;

      case TelemetryDataType.GPS_LATITUDE:
        originLatitude = data.getData() / 10000000.0;
        newLatitude = true;
        break;

      case TelemetryDataType.GPS_SATELLITES:
        satellites = data.getData();
        listener.onGPSState(satellites, fix, fixType);
        break;

      case TelemetryDataType.GPS_STATE:
        fixType = data.getData();
        fix = fixType > 2;
        listener.onGPSState(satellites, fix, fixType);
        break;

      case TelemetryDataType.GPS_EPH:
        eph = data.getData() / 100.0; // 转换为米（eph是厘米单位）
        listener.onGPSAccuracy(eph, epv);
        break;

      case TelemetryDataType.GPS_EPV:
        epv = data.getData() / 100.0; // 转换为米（epv是厘米单位）
        listener.onGPSAccuracy(eph, epv);
        break;

      case TelemetryDataType.ALTITUDE:
        double altitude = data.getData() / 1000.0;
        listener.onAltitudeData(altitude);
        break;

      case TelemetryDataType.GPS_ALTITUDE:
        double gpsAltitude = data.getData().toDouble();
        listener.onGPSAltitudeData(gpsAltitude);
        break;

      case TelemetryDataType.GSPEED:
        listener.onGSpeedData(data.getData() * 3.6);
        break;

      case TelemetryDataType.GPS_GLOBAL_LATITUDE:
        latitude = data.getData() / 10000000.0;
        newLatitude = true;
        break;

      case TelemetryDataType.GPS_GLOBAL_LONGITUDE:
        longitude = data.getData() / 10000000.0;
        newLongitude = true;
        break;

      case TelemetryDataType.FUEL:
        listener.onFuelData(data.getData());
        break;

      case TelemetryDataType.FLYMODE:
        // ⚠️ 已废弃：FLYMODE类型数据应该通过 _decodeFlyModeFromHeartbeat() 方法处理
        // 此分支保留用于兼容性，但不再处理（因为NUS版本已经通过Heartbeat消息处理）
        debugPrint(
            '⚠️ [decodeData] FLYMODE类型数据已废弃，应使用 _decodeFlyModeFromHeartbeat() 方法');
        break;

      case TelemetryDataType.ATTITUDE:
        _decodeAttitude(data.getRawData());
        break;

      case TelemetryDataType.HEADING:
        int heading = data.getData();
        listener.onHeadingData(heading.toDouble());
        break;

      case TelemetryDataType.RSSI:
        int rssi = data.getData();
        // 255=无效/未知，未接遥控时按无信号处理，避免概况页误显示绿点
        listener.onRSSIData(rssi == 255 ? 0 : (rssi * 100 ~/ 254));
        break;

      case TelemetryDataType.LQ:
        int lq = data.getData();
        listener.onLQData(lq.clamp(0, 100)); // 确保LQ在0-100范围内
        break;

      case TelemetryDataType.MISSION_REQUEST_INT:
        listener.onMissionRequestInt(data.getData());
        break;

      case TelemetryDataType.MISSION_ITEM_INT:
        listener.onMissionItemtInt(data.getRawData());
        break;

      case TelemetryDataType.MAV_MISSION_ACCEPTED:
        listener.onMissionAccepted(data.getRawData());
        break;

      case TelemetryDataType.CAPACITY:
        listener.onCapacityData(data.getData().toDouble());
        break;

      case TelemetryDataType.LOAD:
        listener.onLoadData(data.getData());
        break;

      case TelemetryDataType.PARAM_VALUE:
        // debugPrint('📦 [数据解码器] ⚡⚡⚡ 收到PARAM_VALUE类型数据 ⚡⚡⚡，长度=${data.getRawData().length}字节');
        listener.onParamValueData(data.getRawData());
        // debugPrint('✅ [数据解码器] onParamValueData调用完成');
        break;

      case TelemetryDataType.THROTTLE:
        listener.onThrottle(data.getData());
        break;

      case TelemetryDataType.STATUSTEXT:
        // debugPrint('📦 [数据解码器] ⚡⚡⚡ 收到STATUSTEXT类型数据 ⚡⚡⚡，长度=${data.getRawData().length}字节');
        _decodeStatusText(data.getRawData());
        // debugPrint('✅ [数据解码器] _decodeStatusText调用完成');
        break;

      // 高优先级新增数据类型处理
      case TelemetryDataType.COMMAND_ACK:
        listener.onCommandAck(data.getRawData());
        break;
      case TelemetryDataType.COMMAND_LONG:
        listener.onCommandLong(data.getRawData());
        break;
      case TelemetryDataType.COMMAND_INT:
        listener.onCommandInt(data.getRawData());
        break;
      case TelemetryDataType.PARAM_SET:
        listener.onParamSet(data.getRawData());
        break;
      case TelemetryDataType.PARAM_REQUEST_READ:
        listener.onParamRequestRead(data.getRawData());
        break;

      // 任务管理新增数据类型处理
      case TelemetryDataType.MISSION_COUNT:
        listener.onMissionCount(data.getData());
        break;
      case TelemetryDataType.MISSION_CURRENT:
        listener.onMissionCurrent(data.getData());
        break;
      case TelemetryDataType.MISSION_SET_CURRENT:
        listener.onMissionSetCurrent(data.getRawData());
        break;
      case TelemetryDataType.MISSION_ITEM:
        listener.onMissionItem(data.getRawData());
        break;
      case TelemetryDataType.MISSION_REQUEST_LIST:
        listener.onMissionRequestList(data.getRawData());
        break;
      case TelemetryDataType.MISSION_CLEAR_ALL:
        listener.onMissionClearAll(data.getRawData());
        break;
      case TelemetryDataType.MISSION_ITEM_REACHED:
        listener.onMissionItemReached(data.getData());
        break;

      // GPS相关新增数据类型处理
      case TelemetryDataType.GPS_STATUS:
        listener.onGpsStatus(data.getRawData());
        break;
      case TelemetryDataType.GPS2_RAW:
        listener.onGps2Raw(data.getRawData());
        break;

      // 姿态相关新增数据类型处理
      case TelemetryDataType.ATTITUDE_QUATERNION:
        listener.onAttitudeQuaternion(data.getRawData());
        break;
      case TelemetryDataType.LOCAL_POSITION_NED:
        listener.onLocalPositionNed(data.getRawData());
        break;
      case TelemetryDataType.ATTITUDE_TARGET:
        listener.onAttitudeTarget(data.getRawData());
        break;

      // 控制相关新增数据类型处理
      case TelemetryDataType.MANUAL_CONTROL:
        listener.onManualControl(data.getRawData());
        break;
      case TelemetryDataType.RC_CHANNELS_OVERRIDE:
        listener.onRcChannelsOverride(data.getRawData());
        break;
      case TelemetryDataType.RC_CHANNELS_SCALED:
        listener.onRcChannelsScaled(data.getRawData());
        break;

      // 数据流控制
      case TelemetryDataType.REQUEST_DATA_STREAM:
        listener.onRequestDataStream(data.getRawData());
        break;
      case TelemetryDataType.DATA_STREAM:
        listener.onDataStream(data.getRawData());
        break;

      // 导航相关
      case TelemetryDataType.NAV_CONTROLLER_OUTPUT:
        listener.onNavControllerOutput(data.getRawData());
        break;
      case TelemetryDataType.POSITION_TARGET_LOCAL_NED:
        listener.onPositionTargetLocalNed(data.getRawData());
        break;
      case TelemetryDataType.POSITION_TARGET_GLOBAL_INT:
        listener.onPositionTargetGlobalInt(data.getRawData());
        break;

      // 电池相关
      case TelemetryDataType.POWER_STATUS:
        listener.onPowerStatus(data.getRawData());
        break;
      case TelemetryDataType.BATTERY_STATUS:
        listener.onBatteryStatus(data.getRawData());
        break;

      // 系统相关
      case TelemetryDataType.SYSTEM_TIME:
        listener.onSystemTime(data.getRawData());
        break;
      case TelemetryDataType.SET_MODE:
        listener.onSetMode(data.getRawData());
        break;

      // IMU相关
      case TelemetryDataType.SCALED_IMU:
        listener.onScaledImu(data.getRawData());
        break;
      case TelemetryDataType.RAW_IMU:
        listener.onRawImu(data.getRawData());
        break;
      case TelemetryDataType.HIGHRES_IMU:
        listener.onHighresImu(data.getRawData());
        break;

      // 其他
      case TelemetryDataType.SERVO_OUTPUT_RAW:
        listener.onServoOutputRaw(data.getRawData());
        break;
      case TelemetryDataType.DISTANCE_SENSOR:
        listener.onDistanceSensor(data.getRawData());
        break;
      case TelemetryDataType.AUTOPILOT_VERSION:
        listener.onAutopilotVersion(data.getRawData());
        break;

        break;

      default:
        decoded = false;
        break;
    }

    // 如果经纬度都更新了，触发GPS回调（完全移植自Android）
    if (newLatitude && newLongitude) {
      double finalLat, finalLng;
      if (latitude < 0 || longitude < 0) {
        finalLat = originLatitude;
        finalLng = originLongitude;
      } else {
        finalLat = latitude;
        finalLng = longitude;
      }

      // TODO: 暂时注释掉坐标转换代码，因为定位偏差太大
      // // GPS数据是WGS84坐标系，需要转换为GCJ-02（天地图、高德地图使用）
      // final converted = CoordinateConverter.wgs84ToGcj02(finalLng, finalLat);
      // listener.onGPSData(converted.latitude, converted.longitude);

      // 暂时直接使用原始坐标，不进行转换
      listener.onGPSData(finalLat, finalLng);

      newLatitude = false;
      newLongitude = false;
    }

    if (decoded) {
      listener.onSuccessDecode();
    }
  }

  /// 解码飞行模式（使用官方库解析的Heartbeat对象）
  /// 这是推荐的方式，使用MavlinkParser.parse()解析后的结果
  void decodeFlyModeFromHeartbeat(common.Heartbeat heartbeat) {
    final type = heartbeat.type;
    final autopilot = heartbeat.autopilot;
    final rawMode = heartbeat.baseMode;
    final customMode = heartbeat.customMode;
    final state = heartbeat.systemStatus;

    _processFlyMode(type, autopilot, rawMode, customMode, state);
  }

  /// HIGH_LATENCY2 (235) — 对齐 Mission Planner CurrentState / MAVLinkInterface.SetupMavConnect
  void decodeHighLatency2(dynamic hl,
      {required int systemId, required int componentId}) {
    setHeartbeatSystemInfo(systemId, componentId);
    final int mavType = hl.type as int;
    final int autopilot = hl.autopilot as int;
    lastHeartbeatType = mavType;
    lastHeartbeatAutopilot = autopilot;
    lastHeartbeatCustomMode = hl.customMode as int;
    // HL2 无 base_mode，不解锁状态；仅更新飞行模式枚举
    decodeFlyModeFromCustomMode(hl.customMode as int);

    final lat = (hl.latitude as num) / 1e7;
    final lon = (hl.longitude as num) / 1e7;
    if (lat.abs() >= 1e-5 || lon.abs() >= 1e-5) {
      listener.onGPSData(lat, lon);
      listener.onGPSState(0, true, 3);
    }

    listener.onGPSAltitudeData((hl.altitude as num).toDouble());
    listener.onHeadingData((hl.heading as int) * 2.0);
    listener.onGSpeedData((hl.groundspeed as int) / 5.0);
    listener.onAirSpeed((hl.airspeed as int) / 5.0);
    // climb_rate: dm/s → m/s
    listener.onVSpeedData((hl.climbRate as int) / 10.0);
    listener.onGPSAccuracy(
      (hl.eph as int) / 10.0,
      (hl.epv as int) / 10.0,
    );

    final battery = hl.battery as int;
    if (battery >= 0) {
      listener.onFuelData(battery);
    }
    listener.onThrottle(hl.throttle as int);
    listener.onMissionCurrent(hl.wpNum as int);
    listener.onDistanceData((hl.targetDistance as int) * 10);

    final flags = hl.failureFlags as int;
    if (flags != 0) {
      final err = _formatHlFailureFlags(flags);
      if (err.isNotEmpty) {
        listener.onStatusText(4, 'HL: $err', 0, 0);
      }
    }

    listener.onSuccessDecode();
  }

  /// HIGH_LATENCY (234, deprecated) — 含 base_mode，可解析解锁/模式与姿态
  void decodeHighLatency(dynamic hl,
      {required int systemId, required int componentId}) {
    setHeartbeatSystemInfo(systemId, componentId);
    final int type = lastHeartbeatType != 0 ? lastHeartbeatType : 2;
    final int autopilot =
        lastHeartbeatAutopilot != 0 ? lastHeartbeatAutopilot : 3;
    _processFlyMode(
      type,
      autopilot,
      hl.baseMode as int,
      hl.customMode as int,
      hl.failsafe > 0 ? MAV_STATE_CRITICAL : MAV_STATE_ACTIVE,
    );

    final lat = (hl.latitude as num) / 1e7;
    final lon = (hl.longitude as num) / 1e7;
    if (lat.abs() >= 1e-5 || lon.abs() >= 1e-5) {
      listener.onGPSData(lat, lon);
    }
    listener.onGPSState(hl.gpsNsat as int, (hl.gpsFixType as int) > 2,
        hl.gpsFixType as int);

    listener.onRollData((hl.roll as int) / 100.0);
    listener.onPitchData((hl.pitch as int) / 100.0);
    listener.onHeadingData((hl.heading as int) / 100.0);
    listener.onGPSAltitudeData((hl.altitudeAmsl as num).toDouble());
    listener.onGSpeedData((hl.groundspeed as num).toDouble());
    listener.onAirSpeed((hl.airspeed as num).toDouble());
    listener.onVSpeedData((hl.climbRate as num).toDouble());

    final battery = hl.batteryRemaining as int;
    if (battery >= 0 && battery <= 100) {
      listener.onFuelData(battery);
    }
    listener.onThrottle(hl.throttle as int);
    listener.onMissionCurrent(hl.wpNum as int);
    listener.onDistanceData(hl.wpDistance as int);

    listener.onSuccessDecode();
  }

  static String _formatHlFailureFlags(int flags) {
    const names = <int, String>{
      1: 'GPS',
      2: 'DIFF_PRESS',
      4: 'ABS_PRESS',
      8: '3D_ACCEL',
      16: '3D_GYRO',
      32: '3D_MAG',
      64: 'TERRAIN',
      128: 'BATTERY',
      256: 'RC',
      512: 'OFFBOARD',
      1024: 'ENGINE',
      2048: 'GEOFENCE',
      4096: 'ESTIMATOR',
      8192: 'MISSION',
    };
    final parts = <String>[];
    for (final e in names.entries) {
      if (flags & e.key != 0) parts.add(e.value);
    }
    return parts.join(' ');
  }

  /// 从 customMode 更新飞行模式（用于 HIGH_LATENCY2 等无 base_mode 的消息）
  /// [customMode] ArduPilot customMode（如 0=MANUAL, 2=STABILIZE, 5=LOITER）
  /// 使用上次 HEARTBEAT 的 type；若从未收过 HEARTBEAT 则按多旋翼(type=2)解析
  void decodeFlyModeFromCustomMode(int customMode) {
    const int mavAutopilotArduPilot = 3;
    const int mavStateActive = 4;
    // 仅 custom_mode 有效位，不包含 armed，避免覆盖解锁状态
    const int baseModeCustomEnabled = MAV_MODE_FLAG_CUSTOM_MODE_ENABLED;
    final int type = lastHeartbeatType != 0 ? lastHeartbeatType : 2; // 2 = quad
    _processFlyMode(type, mavAutopilotArduPilot, baseModeCustomEnabled,
        customMode, mavStateActive);
  }

  /// 处理飞行模式解析的核心逻辑
  void _processFlyMode(
      int type, int autopilot, int rawMode, int customMode, int state) {
    // 保存HEARTBEAT消息中的原始值（完全移植自Android）
    lastHeartbeatCustomMode = customMode;
    lastHeartbeatBaseMode = rawMode;
    lastHeartbeatType = type;
    lastHeartbeatAutopilot = autopilot;
    lastHeartbeatSystemStatus = state;

    bool isStabilized = (rawMode & MAV_MODE_FLAG_STABILIZE_ENABLED) != 0;
    bool isGuided = (rawMode & MAV_MODE_FLAG_GUIDED_ENABLED) != 0;
    bool armed = (rawMode & MAV_MODE_FLAG_SAFETY_ARMED) != 0;
    bool isFailsafe = state == MAV_STATE_CRITICAL;
    bool hasCustomMode = (rawMode & MAV_MODE_FLAG_CUSTOM_MODE_ENABLED) != 0;

    // 修复：某些飞控（如PX4）可能不使用MAV_MODE_FLAG_CUSTOM_MODE_ENABLED标志
    // 如果customMode有值（非0），也应该尝试解析
    // 注意：MANUAL模式的customMode=0，所以需要特殊处理
    // 即使baseMode=0，如果customMode有值，也应该尝试解析（某些飞控的特殊行为）
    bool shouldParseCustomMode = hasCustomMode || customMode != 0;

    FlyMode? flyMode;

    // 优先尝试解析customMode（如果应该解析的话）
    if (shouldParseCustomMode) {
      if (autopilot == MAV_AUTOPILOT_PX4) {
        flyMode = isFailsafe
            ? FlyMode.FAILSAFE
            : Px4FlightModeCodec.flyModeFromCustomMode(customMode);
        listener.onFlyModeData(armed, false, flyMode);
        return;
      }
      flyMode = null;
      if (type == MAV_TYPE_FIXED_WING) {
        // 固定翼模式（使用低16位匹配，完全移植自Android）
        final modeValue = customMode & 0xFFFF;
        switch (modeValue) {
          case PLANE_MODE_MANUAL:
            flyMode = FlyMode.MANUAL;
            break;
          case PLANE_MODE_CIRCLE:
            flyMode = FlyMode.CIRCLE;
            break;
          case PLANE_MODE_ACRO:
            flyMode = FlyMode.ACRO;
            break;
          case PLANE_MODE_FLY_BY_WIRE_A:
            // 修复：固定翼 FBWA 不应映射为多旋翼 ANGLE
            flyMode = FlyMode.FBWA;
            break;
          case PLANE_MODE_STABILIZE:
            // 修复：固定翼 STABILIZE 不应映射为多旋翼 HORIZON
            flyMode = FlyMode.STABILIZE;
            break;
          case PLANE_MODE_FLY_BY_WIRE_B:
            // 修复：固定翼 FBWB 不应映射为多旋翼 ALTHOLD
            flyMode = FlyMode.FBWB;
            break;
          case PLANE_MODE_LOITER:
            flyMode = FlyMode.LOITER;
            break;
          case PLANE_MODE_RTL:
            flyMode = FlyMode.RTH;
            break;
          case PLANE_MODE_AUTO:
            if (!isFailsafe) {
              flyMode = FlyMode.MISSION;
            }
            break;
          case PLANE_MODE_CRUISE:
            flyMode = FlyMode.CRUISE;
            break;
          case PLANE_MODE_TAKEOFF:
            flyMode = FlyMode.TAKEOFF;
            break;
          case PLANE_MODE_AVOID_ADSB:
            // AVOID_ADSB模式，通常映射到AUTONOMOUS或保持当前模式
            if (!isFailsafe) {
              flyMode = FlyMode.AUTONOMOUS;
            }
            break;
          case PLANE_MODE_GUIDED:
            flyMode = FlyMode.GUIDED;
            break;
          case PLANE_MODE_INITIALIZING:
            flyMode = FlyMode.INITIALIZING;
            break;
          case PLANE_MODE_QSTABILIZE:
            flyMode = FlyMode.QSTABILIZE;
            break;
          case PLANE_MODE_QHOVER:
            flyMode = FlyMode.QHOVER;
            break;
          case PLANE_MODE_QLOITER:
            flyMode = FlyMode.QLOITER;
            break;
          case PLANE_MODE_QLAND:
            flyMode = FlyMode.QLAND;
            break;
          case PLANE_MODE_QRTL:
            flyMode = FlyMode.QRTL;
            break;
          case PLANE_MODE_QAUTOTUNE:
            flyMode = FlyMode.QAUTOTUNE;
            break;
          case PLANE_MODE_TRAINING:
            flyMode = FlyMode.TRAINING;
            break;
          case PLANE_MODE_AUTOTUNE:
            flyMode = FlyMode.AUTOTUNE;
            break;
          case PLANE_MODE_QACRO:
            flyMode = FlyMode.QACRO;
            break;
          case PLANE_MODE_THERMAL:
            flyMode = FlyMode.THERMAL;
            break;
          case PLANE_MODE_LOITER_ALT_QLAND:
            flyMode = FlyMode.loiterAltQland;
            break;
          case PLANE_MODE_AUTOLAND:
            flyMode = FlyMode.autoland;
            break;
          default:
            debugPrint('⚠️ [飞行模式解析] 未识别的固定翼模式: $modeValue');
            break;
        }
      } else if (type == 2) {
        // 多旋翼模式（使用低16位匹配，完全移植自Android）
        final modeValue = customMode & 0xFFFF;
        switch (modeValue) {
          case COPTER_MODE_ACRO:
            flyMode = FlyMode.ACRO;
            break;
          case COPTER_MODE_STABILIZE:
            flyMode = FlyMode.STABILIZE;
            break;
          case COPTER_MODE_ALT_HOLD:
            flyMode = FlyMode.ALTHOLD;
            break;
          case COPTER_MODE_POSHOLD:
            flyMode = FlyMode.HOLD;
            break;
          case COPTER_MODE_RTL:
            flyMode = FlyMode.RTH;
            break;
          case COPTER_MODE_AUTO:
            if (!isFailsafe) {
              flyMode = FlyMode.MISSION;
            }
            break;
          case COPTER_MODE_THROW:
            flyMode = FlyMode.TAKEOFF;
            break;
          case COPTER_MODE_GUIDED:
            flyMode = FlyMode.GUIDED;
            break;
          case COPTER_MODE_LOITER:
            flyMode = FlyMode.LOITER;
            break;
          case COPTER_MODE_CIRCLE:
            flyMode = FlyMode.CIRCLE;
            break;
          case COPTER_MODE_LAND:
            // 修复：LAND 不应映射为 TAKEOFF
            flyMode = FlyMode.LAND;
            break;
          case COPTER_MODE_DRIFT:
            flyMode = FlyMode.ACRO; // DRIFT模式映射到ACRO
            break;
          case COPTER_MODE_SPORT:
            flyMode = FlyMode.ACRO; // SPORT模式映射到ACRO
            break;
          case COPTER_MODE_FLIP:
            flyMode = FlyMode.ACRO; // FLIP模式映射到ACRO
            break;
          case COPTER_MODE_AUTOTUNE:
            flyMode = FlyMode.AUTOTUNE;
            break;
          case COPTER_MODE_BRAKE:
            flyMode = FlyMode.STABILIZE; // BRAKE模式映射到STABILIZE
            break;
          case COPTER_MODE_AVOID_ADSB:
            flyMode = FlyMode.AUTONOMOUS; // AVOID_ADSB模式映射到AUTONOMOUS
            break;
          case COPTER_MODE_GUIDED_NOGPS:
            flyMode = FlyMode.GUIDED; // GUIDED_NOGPS模式映射到GUIDED
            break;
          case COPTER_MODE_SMART_RTL:
            flyMode = FlyMode.RTH; // SMART_RTL模式映射到RTH
            break;
          default:
            debugPrint('⚠️ [飞行模式解析] 未识别的多旋翼模式: $modeValue');
            break;
        }
      } else if (type == MAV_TYPE_ROVER ||
          type == MAV_TYPE_GROUND_ROVER ||
          type == MAV_TYPE_SURFACE_BOAT) {
        // ROVER模式（地面车辆和水面船只都使用ROVER模式，因为ArduPilot的船只使用Rover固件）
        // 使用低16位匹配
        final modeValue = customMode & 0xFFFF;
        switch (modeValue) {
          case ROVER_MODE_MANUAL:
            flyMode = FlyMode.MANUAL;
            break;
          case ROVER_MODE_ACRO:
            flyMode = FlyMode.ACRO;
            break;
          case ROVER_MODE_STEERING:
            flyMode = FlyMode.STABILIZE; // STEERING模式映射到STABILIZE
            break;
          case ROVER_MODE_HOLD:
            flyMode = FlyMode.HOLD;
            break;
          case ROVER_MODE_LOITER:
            flyMode = FlyMode.LOITER;
            break;
          case ROVER_MODE_FOLLOW:
            flyMode = FlyMode.GUIDED;
            break;
          case ROVER_MODE_SIMPLE:
            flyMode = FlyMode.STABILIZE;
            break;
          case ROVER_MODE_DOCK:
            flyMode = FlyMode.HOLD;
            break;
          case ROVER_MODE_CIRCLE:
            flyMode = FlyMode.CIRCLE;
            break;
          case ROVER_MODE_AUTO:
            if (!isFailsafe) {
              flyMode = FlyMode.MISSION;
            }
            break;
          case ROVER_MODE_RTL:
            flyMode = FlyMode.RTH;
            break;
          case ROVER_MODE_SMART_RTL:
            flyMode = FlyMode.RTH; // SMART_RTL模式映射到RTH
            break;
          case ROVER_MODE_GUIDED:
            flyMode = FlyMode.GUIDED;
            break;
          case ROVER_MODE_INITIALIZING:
            flyMode = FlyMode.STABILIZE; // INITIALIZING模式映射到STABILIZE
            break;
          default:
            debugPrint('⚠️ [飞行模式解析] 未识别的ROVER模式: $modeValue');
            break;
        }
      } else if (type == MAV_TYPE_COAXIAL || type == MAV_TYPE_HELICOPTER) {
        // 直升机模式（使用低16位匹配，与多旋翼模式类似）
        final modeValue = customMode & 0xFFFF;
        switch (modeValue) {
          case HELI_MODE_STABILIZE:
            flyMode = FlyMode.STABILIZE;
            break;
          case HELI_MODE_ACRO:
            flyMode = FlyMode.ACRO;
            break;
          case HELI_MODE_ALT_HOLD:
            flyMode = FlyMode.ALTHOLD;
            break;
          case HELI_MODE_POSHOLD:
            flyMode = FlyMode.HOLD;
            break;
          case HELI_MODE_RTL:
            flyMode = FlyMode.RTH;
            break;
          case HELI_MODE_AUTO:
            if (!isFailsafe) {
              flyMode = FlyMode.MISSION;
            }
            break;
          case HELI_MODE_THROW:
            flyMode = FlyMode.TAKEOFF;
            break;
          case HELI_MODE_GUIDED:
            flyMode = FlyMode.GUIDED;
            break;
          case HELI_MODE_LOITER:
            flyMode = FlyMode.LOITER;
            break;
          case HELI_MODE_CIRCLE:
            flyMode = FlyMode.CIRCLE;
            break;
          case HELI_MODE_LAND:
            // 修复：LAND 不应映射为 TAKEOFF
            flyMode = FlyMode.LAND;
            break;
          case HELI_MODE_AUTOTUNE:
            flyMode = FlyMode.AUTOTUNE;
            break;
          case HELI_MODE_BRAKE:
            flyMode = FlyMode.STABILIZE; // BRAKE模式映射到STABILIZE
            break;
          case HELI_MODE_AVOID_ADSB:
            flyMode = FlyMode.AUTONOMOUS; // AVOID_ADSB模式映射到AUTONOMOUS
            break;
          case HELI_MODE_GUIDED_NOGPS:
            flyMode = FlyMode.GUIDED; // GUIDED_NOGPS模式映射到GUIDED
            break;
          case HELI_MODE_SMART_RTL:
            flyMode = FlyMode.RTH; // SMART_RTL模式映射到RTH
            break;
          default:
            debugPrint('⚠️ [飞行模式解析] 未识别的直升机模式: $modeValue');
            break;
        }
      } else {
        // 其他类型（如mavType=6），尝试使用通用模式解析
        final modeValue = customMode & 0xFFFF;
        // 对于未知类型，先尝试多旋翼模式匹配
        switch (modeValue) {
          case COPTER_MODE_STABILIZE:
            flyMode = FlyMode.STABILIZE;
            break;
          case COPTER_MODE_ACRO:
            flyMode = FlyMode.ACRO;
            break;
          case COPTER_MODE_ALT_HOLD:
            flyMode = FlyMode.ALTHOLD;
            break;
          case COPTER_MODE_POSHOLD:
            flyMode = FlyMode.HOLD;
            break;
          case COPTER_MODE_RTL:
            flyMode = FlyMode.RTH;
            break;
          case COPTER_MODE_AUTO:
            if (!isFailsafe) {
              flyMode = FlyMode.MISSION;
            }
            break;
          case COPTER_MODE_GUIDED:
            flyMode = FlyMode.GUIDED;
            break;
          case COPTER_MODE_LOITER:
            flyMode = FlyMode.LOITER;
            break;
          case COPTER_MODE_CIRCLE:
            flyMode = FlyMode.CIRCLE;
            break;
          case COPTER_MODE_LAND:
            flyMode = FlyMode.LAND;
            break;
          case COPTER_MODE_AUTOTUNE:
            flyMode = FlyMode.AUTOTUNE;
            break;
          case COPTER_MODE_BRAKE:
            flyMode = FlyMode.STABILIZE;
            break;
          case COPTER_MODE_AVOID_ADSB:
            flyMode = FlyMode.AUTONOMOUS;
            break;
          case COPTER_MODE_GUIDED_NOGPS:
            flyMode = FlyMode.GUIDED;
            break;
          case COPTER_MODE_SMART_RTL:
            flyMode = FlyMode.RTH;
            break;
          default:
            debugPrint('⚠️ [飞行模式解析] 未识别的通用模式: $modeValue');
            break;
        }
      }
    }

    // 如果customMode解析失败，使用baseMode标志位作为后备（完全移植自Android）
    // 修复：如果无法识别模式，不要强制设置为MANUAL，保持null让UI显示UNKNOWN
    if (flyMode == null) {
      // 只有在baseMode有明确标志时才使用后备逻辑
      if (isGuided) {
        // 修复：GUIDED 标志应回退到 GUIDED（而非 AUTONOMOUS）
        flyMode = FlyMode.GUIDED;
      } else if (isStabilized) {
        // 修复：STABILIZE 标志应回退到 STABILIZE（而非 ACRO）
        flyMode = FlyMode.STABILIZE;
      } else {
        // 如果baseMode也没有明确标志，保持null，让UI显示UNKNOWN
        // 不要强制设置为MANUAL，避免在正确模式和MANUAL之间跳动
        debugPrint(
            '⚠️ [飞行模式解析] 无法识别飞行模式: baseMode=0x${rawMode.toRadixString(16)}, customMode=$customMode, type=$type, autopilot=$autopilot');
        debugPrint('⚠️ [飞行模式解析] 保持flyMode=null，UI将显示UNKNOWN');
        // flyMode保持为null，不设置
      }
    }

    listener.onFlyModeData(armed, false, flyMode);
  }

  /// 解码姿态数据（完全移植自Android decodeData中的ATTITUDE处理）
  void _decodeAttitude(List<int> rawData) {
    if (rawData.length < 28) {
      // debugPrint('ATTITUDE payload长度不足: ${rawData.length}，需要28字节');
      return;
    }

    // 根据MAVLink规范，ATTITUDE消息格式：
    // time_boot_ms (uint32_t, 偏移0-3)
    // roll (float, 偏移4-7)
    // pitch (float, 偏移8-11)
    // yaw (float, 偏移12-15)
    // rollspeed (float, 偏移16-19)
    // pitchspeed (float, 偏移20-23)
    // yawspeed (float, 偏移24-27)
    // 关键修复：roll从偏移4读取（不是0），pitch从偏移8读取（不是4），yaw从偏移12读取（不是8）
    double roll = _readFloat(rawData, 4); // 修复：从偏移4读取（跳过time_boot_ms）
    double pitch = -_readFloat(rawData, 8); // 修复：从偏移8读取，俯仰角取反（完全移植自Android）
    double yaw = _readFloat(rawData, 12); // 修复：从偏移12读取

    // 转换为度数并回调（完全移植自Android）
    const double radToDeg = 180.0 / 3.141592653589793;
    double rollDeg = roll * radToDeg;
    double pitchDeg = pitch * radToDeg;
    double yawDeg = yaw * radToDeg;
    // debugPrint('🎯 [ATTITUDE解码] roll=${rollDeg.toStringAsFixed(2)}°, pitch=${pitchDeg.toStringAsFixed(2)}°, yaw=${yawDeg.toStringAsFixed(2)}°');
    listener.onRollData(rollDeg);
    listener.onPitchData(pitchDeg);
    // yaw：用于姿态（地平仪）。不要复用 heading 回调，避免与罗盘来源混淆/互相覆盖。
    listener.onYawData(yawDeg);
  }

  /// 解码状态文本（使用官方MAVLink库解析）
  /// 优先使用官方库解析，如果失败则使用手动解析作为后备
  void _decodeStatusText(List<int> rawData) {
    try {
      // 优先使用官方MAVLink库解析（更可靠）
      // 注意：当前MavlinkUtil.deserializePayload返回null，所以这里暂时注释掉
      // final statustext = MavlinkUtil.deserializePayload<common.Statustext>(rawData, () => common.Statustext());
      // if (statustext != null) {
      //   final severity = statustext.severity;
      //   // text字段是List<int>，需要转换为String（去除null字符）
      //   final textBytes = statustext.text;
      //   final text = String.fromCharCodes(textBytes.where((b) => b != 0)).trim();
      //
      //   if (text.isNotEmpty) {
      //     debugPrint('✅ [STATUSTEXT] 使用官方库解析: severity=$severity, text="$text"');
      //     // 关键修复：传递实际的severity值，而不是硬编码
      //     // 参考：原Android工程虽然硬编码severity=4，但实际应该使用STATUSTEXT消息中的severity
      //     listener.onStatusText(severity, text);
      //   } else {
      //     debugPrint('⚠️ [STATUSTEXT] 文本为空，跳过');
      //   }
      // } else {
      //   debugPrint('⚠️ [STATUSTEXT] 官方库解析返回null，尝试手动解析');
      //   // 如果官方库解析失败，使用手动解析作为后备
      //   _decodeStatusTextManual(rawData);
      // }
      // 暂时禁用官方库解析，直接使用手动解析
      _decodeStatusTextManual(rawData);
    } catch (e) {
      // debugPrint('⚠️ [STATUSTEXT] 解析失败: $e，使用手动解析');
      // 如果解析失败，使用手动解析作为后备
      _decodeStatusTextManual(rawData);
    }
  }

  /// 手动解析状态文本（后备方法）
  /// STATUSTEXT消息格式：severity(uint8_t, 偏移0) + text(char[50], 偏移1)
  void _decodeStatusTextManual(List<int> rawData) {
    // debugPrint('🔍 [STATUSTEXT] 开始手动解析，rawData长度=${rawData.length}字节');
    if (rawData.length < 51) {
      // debugPrint('⚠️ [STATUSTEXT] payload长度不足: ${rawData.length}，需要51字节');
      // 尝试解析较短的消息（可能是不完整的消息）
      if (rawData.isNotEmpty) {
        int severity = rawData[0] & 0xFF;
        String text = rawData.length > 1
            ? String.fromCharCodes(rawData.sublist(1).where((b) => b != 0))
            : '';
        if (text.trim().isNotEmpty) {
          // debugPrint('📢 [STATUSTEXT] 手动解析成功（短消息）: severity=$severity, text="$text"');
          listener.onStatusText(severity, text, 0, 0); // id和chunkSeq在旧代码路径中为0
        }
      }
      return;
    }

    // 读取severity（第一个字节）
    int severity = rawData[0] & 0xFF;

    // 读取文本（50字节，偏移1，以null结尾）
    String text =
        String.fromCharCodes(rawData.sublist(1, 51).where((b) => b != 0));
    if (text.trim().isNotEmpty) {
      // debugPrint('📢 [STATUSTEXT] ⚡⚡⚡ 手动解析成功 ⚡⚡⚡: severity=$severity, text="$text"');
      // debugPrint('📢 [STATUSTEXT] 准备调用listener.onStatusText(severity=$severity, text="$text")');
      listener.onStatusText(severity, text, 0, 0); // id和chunkSeq在旧代码路径中为0
      // debugPrint('✅ [STATUSTEXT] listener.onStatusText调用完成');
    } else {
      // debugPrint('⚠️ [STATUSTEXT] 文本为空，跳过');
    }
  }

  double _readFloat(List<int> data, int offset) {
    if (offset + 4 > data.length) {
      return 0.0;
    }
    final bytes = Uint8List.fromList(data.sublist(offset, offset + 4));
    final byteData = ByteData.sublistView(bytes);
    return byteData.getFloat32(0, Endian.little);
  }
}
