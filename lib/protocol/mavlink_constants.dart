/// MAVLink常量 - 完全移植自Android工程 MAVLinkConstants.java
/// 参考：com.qgroundstationmobile.protocol.mavlink.MAVLinkConstants
/// 扩展：添加所有common.xml中的消息ID常量
class MAVLinkConstants {
  static const int PACKET_MARKER_V1 = 0xFE;
  static const int PACKET_MARKER_V2 = 0xFD;

  // 核心消息ID
  static const int MAV_PACKET_HEARTBEAT_ID = 0;
  static const int MAV_PACKET_STATUS_ID = 1;
  static const int SYSTEM_TIME_ID = 2;
  static const int PING_ID = 4;

  // 参数相关
  static const int PARAM_REQUEST_READ_ID = 20;
  static const int PARAM_REQUEST_LIST_ID = 21;
  static const int MAV_PACKET_PARAM_VALUE_ID = 22;
  static const int PARAM_SET_ID = 23;

  // GPS相关
  static const int MAV_PACKET_GPS_RAW_ID = 24;
  static const int GPS_STATUS_ID = 25;
  static const int GLOBAL_POSITION_INT_ID = 33;
  static const int MAV_PACKET_GPS_ORIGIN_ID = 49;
  static const int GPS_GLOBAL_ORIGIN_ID = 49;
  static const int GPS2_RAW_ID = 124;

  // IMU相关
  static const int SCALED_IMU_ID = 26;
  static const int RAW_IMU_ID = 27;
  static const int HIGHRES_IMU_ID = 105;

  // 姿态相关
  static const int MAV_PACKET_ATTITUDE_ID = 30;
  static const int ATTITUDE_QUATERNION_ID = 31;
  static const int LOCAL_POSITION_NED_ID = 32;

  /// LOCAL_POSITION_NED_COV（common / ardupilotmega，载荷 225 字节）
  static const int LOCAL_POSITION_NED_COV_ID = 64;
  static const int ATTITUDE_TARGET_ID = 83;

  // RC通道相关
  static const int RC_CHANNELS_SCALED_ID = 34;
  static const int MAV_PACKET_RC_CHANNEL_RAW_ID = 35; // RC_CHANNELS_RAW
  static const int MAV_PACKET_RC_CHANNEL_ID = 65; // RC_CHANNELS
  static const int RC_CHANNELS_OVERRIDE_ID = 70;

  // 任务相关
  static const int MISSION_REQUEST_PARTIAL_LIST_ID = 37;
  static const int MISSION_WRITE_PARTIAL_LIST_ID = 38;
  static const int MISSION_ITEM_ID = 39;
  static const int MISSION_REQUEST = 40;
  static const int MISSION_SET_CURRENT_ID = 41;
  static const int MISSION_CURRENT_ID = 42;
  static const int MISSION_REQUEST_LIST_ID = 43;
  static const int MISSION_COUNT_ID = 44;
  static const int MISSION_CLEAR_ALL_ID = 45;
  static const int MISSION_ITEM_REACHED_ID = 46;
  static const int MISSION_ACK_ID = 47;
  static const int MISSION_CHANGED_ID = 52;
  static const int MISSION_REQUEST_INT = 51;
  static const int MISSION_ITEM_INT = 73;

  // 控制相关
  static const int MANUAL_CONTROL_ID = 69;
  static const int SET_ATTITUDE_TARGET_ID = 82;
  static const int SET_POSITION_TARGET_LOCAL_NED_ID = 84;
  static const int POSITION_TARGET_LOCAL_NED_ID = 85;
  static const int SET_POSITION_TARGET_GLOBAL_INT_ID = 86;
  static const int POSITION_TARGET_GLOBAL_INT_ID = 87;

  // 命令相关
  static const int COMMAND_INT_ID = 75;
  static const int MAVLINK_MSG_ID_COMMAND_LONG = 76;
  static const int COMMAND_ACK_ID = 77;

  // 数据流相关
  static const int REQUEST_DATA_STREAM_ID = 66;
  static const int DATA_STREAM_ID = 67;

  // 导航相关
  static const int NAV_CONTROLLER_OUTPUT_ID = 62;

  // HUD相关
  static const int MAV_PACKET_VFR_HUD_ID = 74;

  // 电池相关
  static const int BATTERY_STATUS_ID = 147;
  static const int POWER_STATUS_ID = 125;

  // 系统相关
  static const int SET_MODE_ID = 11;
  static const int AUTOPILOT_VERSION = 148;
  static const int AUTOPILOT_VERSION_REQUEST_ID = 183;

  // 无线电相关
  static const int MAV_PACKET_RADIO_STATUS_ID = 109;

  // 其他
  static const int SERVO_OUTPUT_RAW_ID = 36;
  static const int DISTANCE_SENSOR_ID = 132;
  static const int HOME_POSITION_ID = 242; // HOME_POSITION消息ID
  static const int STATUSTEXT = 253;

  // 文件传输协议
  static const int FILE_TRANSFER_PROTOCOL_ID =
      110; // FILE_TRANSFER_PROTOCOL消息ID
  static const int DEBUG_ID = 254;


  // 消息长度（保留原有）
  static const int MAV_PACKET_STATUS_LENGTH = 31;
  static const int MAV_PACKET_HEARTBEAT_LENGTH = 9;
  static const int MAV_PACKET_RC_CHANNEL_LENGTH = 22;
  static const int MAV_PACKET_ATTITUDE_LENGTH = 28;
  static const int MAV_PACKET_VFR_HUD_LENGTH = 20;
  static const int MAV_PACKET_GPS_RAW_LENGTH = 30;
  static const int MAV_PACKET_RADIO_STATUS_LENGTH = 9;
}
