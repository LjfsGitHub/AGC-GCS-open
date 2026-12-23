import 'package:flutter/foundation.dart';
import 'mavlink_data_decoder.dart';
import 'mavlink_constants.dart';
import '../utils/coordinate_converter.dart'; // 坐标转换工具

/// 旧版 MAVLink 协议解析器的调试日志开关。
/// Release 模式统一关闭，避免低性能设备上大量 state-machine debugPrint
/// 占用主线程并刷屏。
const bool _kDebugMavlinkProtocol = false;

void _mavlinkLog(String message) {
  if (kDebugMode && _kDebugMavlinkProtocol) {
    debugPrint(message);
  }
}

// 状态机状态（完全移植自Android MavLinkState.java）
enum MavLinkState {
  idle,
  length,
  incompatibility,
  compatibility,
  sequence,
  systemId,
  componentId,
  messageId,
  payload,
  crc,
}

/// MAVLink协议基类（完全移植自Android MAVLinkProtocolBase.java）
/// 注意：CRC计算已完全使用NUS版本
abstract class MAVLinkProtocolBase {
  MavLinkState state = MavLinkState.idle;
  List<int> buffer = [];
  int payloadIndex = 0;
  int packetLength = 0;
  int packetIndex = 0;
  int systemId = 0;
  int componentId = 0;
  int messageId = 0;

  // 状态机超时检测（完全移植自Android）
  DateTime? stateEnterTime;
  static const Duration stateTimeout = Duration(milliseconds: 1000);

  // 状态机日志控制（减少日志输出）
  static int _stateLogCounter = 0;
  static const int _stateLogInterval = 100; // 每100个状态转换打印一次
  static bool _enableVerboseStateLog = false; // 是否启用详细状态日志（调试用）

  // 设备ID过滤配置（完全移植自Android）
  int? allowedSystemId; // null表示不过滤
  int? allowedComponentId; // null表示不过滤
  bool filterEnabled = false;

  // 数据解码器
  final MAVLinkDataDecoder dataDecoder;


  MAVLinkProtocolBase(this.dataDecoder);

  MAVLinkProtocolBase.withDecoder(MAVLinkDataDecoder decoder)
      : dataDecoder = decoder;

  /// 设置允许的System ID（完全移植自Android）
  void setAllowedSystemId(int? systemId) {
    allowedSystemId = systemId;
    filterEnabled = (allowedSystemId != null || allowedComponentId != null);
    _mavlinkLog('🔧 [过滤] 设置允许的System ID: ${systemId ?? "不过滤"}');
  }

  /// 设置允许的Component ID（完全移植自Android）
  void setAllowedComponentId(int? componentId) {
    allowedComponentId = componentId;
    filterEnabled = (allowedSystemId != null || allowedComponentId != null);
    _mavlinkLog('🔧 [过滤] 设置允许的Component ID: ${componentId ?? "不过滤"}');
  }

  /// 同时设置允许的System ID和Component ID（完全移植自Android）
  void setAllowedDeviceIds(int? systemId, int? componentId) {
    allowedSystemId = systemId;
    allowedComponentId = componentId;
    filterEnabled = (allowedSystemId != null || allowedComponentId != null);
    _mavlinkLog(
        '🔧 [过滤] 设置允许的设备ID: System ID=${systemId ?? "不过滤"}, Component ID=${componentId ?? "不过滤"}');
  }

  /// 检查消息是否应该被过滤（完全移植自Android）
  bool shouldFilterMessage() {
    if (!filterEnabled) {
      return false; // 未启用过滤，不丢弃
    }

    bool shouldFilter = false;

    // 检查System ID过滤
    if (allowedSystemId != null && systemId != allowedSystemId) {
      shouldFilter = true;
      // 调试日志：记录被过滤的消息（特别是PARAM_VALUE）
      if (messageId == 22) {
        // PARAM_VALUE消息ID
        _mavlinkLog(
            '🔍 [过滤] PARAM_VALUE消息被过滤: SystemID=$systemId (允许=$allowedSystemId)');
      }
    }

    // 检查Component ID过滤（如果System ID已通过）
    if (!shouldFilter &&
        allowedComponentId != null &&
        componentId != allowedComponentId) {
      shouldFilter = true;
      // 调试日志：记录被过滤的消息（特别是PARAM_VALUE）
      if (messageId == 22) {
        // PARAM_VALUE消息ID
        _mavlinkLog(
            '🔍 [过滤] PARAM_VALUE消息被过滤: ComponentID=$componentId (允许=$allowedComponentId)');
      }
    }

    return shouldFilter;
  }

  /// 重置状态（完全移植自Android）
  void resetState() {
    if (state != MavLinkState.idle) {
      // 只在启用详细日志或每N次时打印
      if (_enableVerboseStateLog || _stateLogCounter % _stateLogInterval == 0) {
        _mavlinkLog('🔄 [状态机] 从$state重置到IDLE');
      }
    }
    state = MavLinkState.idle;
    stateEnterTime = null;
  }

  /// 检查状态超时（完全移植自Android）
  void checkStateTimeout() {
    if (state != MavLinkState.idle && stateEnterTime != null) {
      final duration = DateTime.now().difference(stateEnterTime!);
      if (duration > stateTimeout) {
        _mavlinkLog('⚠️ [状态机超时] 状态=$state已持续${duration.inMilliseconds}ms，强制重置');
        resetState();
      }
    }
  }

  /// 更新状态（完全移植自Android）
  void updateState(MavLinkState newState) {
    if (newState != state) {
      if (state != MavLinkState.idle) {
        _stateLogCounter++;
        // 只在启用详细日志或每N次时打印
        if (_enableVerboseStateLog ||
            _stateLogCounter % _stateLogInterval == 0) {
          final stateDuration = stateEnterTime != null
              ? DateTime.now().difference(stateEnterTime!).inMilliseconds
              : 0;
          _mavlinkLog(
              '🔄 [状态机] $state -> $newState${stateDuration > 0 ? " (持续${stateDuration}ms)" : ""}');
        }
      }
      state = newState;
      stateEnterTime = DateTime.now();
    }
  }

  /// 启用/禁用详细状态日志（用于调试）
  static void setVerboseStateLog(bool enabled) {
    _enableVerboseStateLog = enabled;
    _mavlinkLog('🔧 [状态机日志] ${enabled ? "Enabled" : "已禁用"}详细日志');
  }

  /// 解码数据（完全移植自Android decodeData方法）
  void decodeData(ByteData byteBuffer) {
    // 添加详细日志，追踪消息分发
    _mavlinkLog(
        '🔍 [decodeData] ⚡⚡⚡ 收到消息 ⚡⚡⚡: MessageID=$messageId, SystemID=$systemId, ComponentID=$componentId, payload长度=${byteBuffer.lengthInBytes}字节');

    switch (messageId) {
      case MAVLinkConstants.MAV_PACKET_STATUS_ID:
        _mavlinkLog(
            '✅ [decodeData] 匹配到SYS_STATUS消息 (MessageID=1)，准备调用processStatusPacket');
        processStatusPacket(byteBuffer);
        _mavlinkLog('✅ [decodeData] processStatusPacket调用完成');
        break;
      case MAVLinkConstants.MAV_PACKET_HEARTBEAT_ID:
        _mavlinkLog(
            '✅ [decodeData] ⚡⚡⚡ 匹配到HEARTBEAT消息 (MessageID=0) ⚡⚡⚡，准备调用processHeartbeatPacket');
        processHeartbeatPacket(byteBuffer);
        _mavlinkLog('✅ [decodeData] processHeartbeatPacket调用完成');
        break;
      case MAVLinkConstants.MAV_PACKET_RC_CHANNEL_RAW_ID:
        processRcChannelPacket(byteBuffer);
        break;
      case MAVLinkConstants.MAV_PACKET_RC_CHANNEL_ID:
        processRcChannelRawPacket(byteBuffer);
        break;
      case MAVLinkConstants.MAV_PACKET_ATTITUDE_ID:
        processAttitudePacket(byteBuffer);
        break;
      case MAVLinkConstants.MAV_PACKET_VFR_HUD_ID:
        processVfrHudPacket(byteBuffer);
        break;
      case MAVLinkConstants.MAV_PACKET_RADIO_STATUS_ID:
        processRadioStatusPacket(byteBuffer);
        break;
      case MAVLinkConstants.MAV_PACKET_GPS_RAW_ID:
        processGpsRawPacket(byteBuffer);
        break;
      case MAVLinkConstants.MAV_PACKET_GPS_ORIGIN_ID:
        processGpsOriginPacket(byteBuffer);
        break;
      case MAVLinkConstants.MAV_PACKET_PARAM_VALUE_ID:
        processParamValuePacket(byteBuffer);
        break;
      case MAVLinkConstants.MISSION_ACK_ID:
        processMissionAckPacket(byteBuffer);
        break;
      case MAVLinkConstants.MISSION_REQUEST_INT:
        _mavlinkLog(
            '🔍 [mavlink_protocol_base] 收到MISSION_REQUEST_INT消息 (MessageID=51)，准备调用processMissionRequestIntPacket');
        processMissionRequestIntPacket(byteBuffer);
        _mavlinkLog(
            '✅ [mavlink_protocol_base] processMissionRequestIntPacket调用完成');
        break;
      case MAVLinkConstants.MISSION_REQUEST:
        processMissionRequestPacket(byteBuffer);
        break;
      case MAVLinkConstants.MISSION_ITEM_INT:
        processMissionItemIntPacket(byteBuffer);
        break;
      case MAVLinkConstants.BATTERY_STATUS_ID:
        processBatteryStatusPacket(byteBuffer);
        break;
      case MAVLinkConstants.GLOBAL_POSITION_INT_ID:
        processGlobalPositionIntPacket(byteBuffer);
        break;
      case MAVLinkConstants.HOME_POSITION_ID:
        processHomePositionPacket(byteBuffer);
        break;
      case MAVLinkConstants.AUTOPILOT_VERSION:
        processAutopilotVersionPacket(byteBuffer);
        break;
      case MAVLinkConstants.STATUSTEXT:
        processStatusText(byteBuffer);
        break;

      // 高优先级新增消息类型
      case MAVLinkConstants.COMMAND_ACK_ID:
        processCommandAckPacket(byteBuffer);
        break;
      case MAVLinkConstants.MAVLINK_MSG_ID_COMMAND_LONG:
        processCommandLongPacket(byteBuffer);
        break;
      case MAVLinkConstants.COMMAND_INT_ID:
        processCommandIntPacket(byteBuffer);
        break;
      case MAVLinkConstants.PARAM_SET_ID:
        processParamSetPacket(byteBuffer);
        break;
      case MAVLinkConstants.PARAM_REQUEST_READ_ID:
        processParamRequestReadPacket(byteBuffer);
        break;

      // 任务管理新增消息类型
      case MAVLinkConstants.MISSION_COUNT_ID:
        processMissionCountPacket(byteBuffer);
        break;
      case MAVLinkConstants.MISSION_CURRENT_ID:
        processMissionCurrentPacket(byteBuffer);
        break;
      case MAVLinkConstants.MISSION_SET_CURRENT_ID:
        processMissionSetCurrentPacket(byteBuffer);
        break;
      case MAVLinkConstants.MISSION_ITEM_ID:
        processMissionItemPacket(byteBuffer);
        break;
      case MAVLinkConstants.MISSION_REQUEST_LIST_ID:
        processMissionRequestListPacket(byteBuffer);
        break;
      case MAVLinkConstants.MISSION_CLEAR_ALL_ID:
        processMissionClearAllPacket(byteBuffer);
        break;
      case MAVLinkConstants.MISSION_ITEM_REACHED_ID:
        processMissionItemReachedPacket(byteBuffer);
        break;

      // GPS相关新增消息类型
      case MAVLinkConstants.GPS_STATUS_ID:
        processGpsStatusPacket(byteBuffer);
        break;
      case MAVLinkConstants.GPS2_RAW_ID:
        processGps2RawPacket(byteBuffer);
        break;

      // 姿态相关新增消息类型
      case MAVLinkConstants.ATTITUDE_QUATERNION_ID:
        processAttitudeQuaternionPacket(byteBuffer);
        break;
      case MAVLinkConstants.LOCAL_POSITION_NED_ID:
        processLocalPositionNedPacket(byteBuffer);
        break;
      case MAVLinkConstants.LOCAL_POSITION_NED_COV_ID:
        // 完整解析由 MavlinkOfficialParser 负责；此处仅吞掉，避免旧路径「未处理消息」刷屏
        processLocalPositionNedCovPacket(byteBuffer);
        break;
      case MAVLinkConstants.ATTITUDE_TARGET_ID:
        processAttitudeTargetPacket(byteBuffer);
        break;

      // 控制相关新增消息类型
      case MAVLinkConstants.MANUAL_CONTROL_ID:
        processManualControlPacket(byteBuffer);
        break;
      case MAVLinkConstants.RC_CHANNELS_OVERRIDE_ID:
        processRcChannelsOverridePacket(byteBuffer);
        break;
      case MAVLinkConstants.RC_CHANNELS_SCALED_ID:
        processRcChannelsScaledPacket(byteBuffer);
        break;

      // 数据流控制
      case MAVLinkConstants.REQUEST_DATA_STREAM_ID:
        processRequestDataStreamPacket(byteBuffer);
        break;
      case MAVLinkConstants.DATA_STREAM_ID:
        processDataStreamPacket(byteBuffer);
        break;

      // 导航相关
      case MAVLinkConstants.NAV_CONTROLLER_OUTPUT_ID:
        processNavControllerOutputPacket(byteBuffer);
        break;
      case MAVLinkConstants.POSITION_TARGET_LOCAL_NED_ID:
        processPositionTargetLocalNedPacket(byteBuffer);
        break;
      case MAVLinkConstants.POSITION_TARGET_GLOBAL_INT_ID:
        processPositionTargetGlobalIntPacket(byteBuffer);
        break;

      // 电池相关
      case MAVLinkConstants.POWER_STATUS_ID:
        processPowerStatusPacket(byteBuffer);
        break;

      // 系统相关
      case MAVLinkConstants.SYSTEM_TIME_ID:
        processSystemTimePacket(byteBuffer);
        break;
      case MAVLinkConstants.SET_MODE_ID:
        processSetModePacket(byteBuffer);
        break;

      // IMU相关
      case MAVLinkConstants.SCALED_IMU_ID:
        processScaledImuPacket(byteBuffer);
        break;
      case MAVLinkConstants.RAW_IMU_ID:
        processRawImuPacket(byteBuffer);
        break;
      case MAVLinkConstants.HIGHRES_IMU_ID:
        processHighresImuPacket(byteBuffer);
        break;

      // 其他
      case MAVLinkConstants.SERVO_OUTPUT_RAW_ID:
        processServoOutputRawPacket(byteBuffer);
        break;
      case MAVLinkConstants.DISTANCE_SENSOR_ID:
        processDistanceSensorPacket(byteBuffer);
        break;

      case MAVLinkConstants.FILE_TRANSFER_PROTOCOL_ID:
        processFileTransferProtocolPacket(byteBuffer);
        break;

      default:
        // 记录未处理的消息ID（用于调试）
        if (++_unhandledMessageCounter % 100 == 0) {
          _mavlinkLog('⚠️ [未处理消息] MessageID=$messageId, SystemID=$systemId');
        }
        break;
    }
  }

  // 未处理消息计数器
  static int _unhandledMessageCounter = 0;

  /// 处理状态包（完全移植自Android processStatusPacket）
  /// 注意：这是SYS_STATUS消息（MAVLink消息ID=1）
  void processStatusPacket(ByteData byteBuffer) {
    // 添加调试日志
    _mavlinkLog('🔍 [SYS_STATUS] 收到消息: payload长度=${byteBuffer.lengthInBytes}字节');

    // MAVLink 2.0的SYS_STATUS消息payload长度应该是31字节
    // 但如果收到较短的消息，尝试解析（可能是MAVLink 1.0或其他版本）
    if (byteBuffer.lengthInBytes < 17) {
      _mavlinkLog(
          '⚠️ [SYS_STATUS] payload长度不足: ${byteBuffer.lengthInBytes}字节，至少需要17字节');
      return;
    }

    // 尝试使用官方MAVLink库解析SYS_STATUS消息（更可靠）
    // 注意：当前MavlinkUtil.deserializePayload返回null，所以这里暂时注释掉
    // try {
    //   final rawBytes = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes).toList();
    //   final sysStatus = MavlinkUtil.deserializePayload<common.SysStatus>(rawBytes, () => common.SysStatus());
    //   if (sysStatus != null) {
    //     // 使用官方库解析的数据
    //     int voltage = sysStatus.voltageBattery; // mV
    //     int current = sysStatus.currentBattery; // cA (百分之一安培)
    //     int batteryRemaining = sysStatus.batteryRemaining; // 百分比 (0-100)
    //     int load = sysStatus.load; // 负载百分比
    //
    //     _mavlinkLog('✅ [SYS_STATUS] 使用官方库解析: voltage=${voltage}mV, current=${current}cA, batteryRemaining=$batteryRemaining%, load=$load%');
    //
    //     // 传递电压和电流数据
    //     dataDecoder.decodeData(TelemetryData(TelemetryDataType.VBAT, voltage));
    //     dataDecoder.decodeData(TelemetryData(TelemetryDataType.CURRENT, current));
    //
    //     // 传递电池剩余电量（通过FUEL类型，但实际是batteryRemaining）
    //     // 修复：只有当batteryRemaining大于0时才传递，避免用0覆盖有效值
    //     if (batteryRemaining > 0) {
    //       dataDecoder.decodeData(TelemetryData(TelemetryDataType.FUEL, batteryRemaining));
    //     }
    //
    //     return;
    //   }
    // } catch (e) {
    //   _mavlinkLog('⚠️ [SYS_STATUS] 官方库解析失败: $e，使用手动解析');
    // }

    // 手动解析（兼容旧代码）
    // 注意：如果payload长度不足31字节，只解析可用的字段
    // 忽略未使用的变量（这些字段在官方库解析中已使用）
    // ignore: unused_local_variable
    int sensors = byteBuffer.lengthInBytes >= 4
        ? byteBuffer.getInt32(0, Endian.little)
        : 0;
    // ignore: unused_local_variable
    int enabledSensors = byteBuffer.lengthInBytes >= 8
        ? byteBuffer.getInt32(4, Endian.little)
        : 0;
    // ignore: unused_local_variable
    int healthSensors = byteBuffer.lengthInBytes >= 12
        ? byteBuffer.getInt32(8, Endian.little)
        : 0;
    int load = byteBuffer.lengthInBytes >= 14
        ? byteBuffer.getUint16(12, Endian.little)
        : 0;
    int voltage = byteBuffer.lengthInBytes >= 16
        ? byteBuffer.getUint16(14, Endian.little)
        : 0;
    int current = byteBuffer.lengthInBytes >= 18
        ? byteBuffer.getInt16(16, Endian.little)
        : 0;

    // 如果payload长度足够，解析剩余字段
    // ignore: unused_local_variable
    int dropRate = byteBuffer.lengthInBytes >= 20
        ? byteBuffer.getUint16(18, Endian.little)
        : 0;
    // ignore: unused_local_variable
    int errors = byteBuffer.lengthInBytes >= 22
        ? byteBuffer.getUint16(20, Endian.little)
        : 0;
    // ignore: unused_local_variable
    int errorsCount1 = byteBuffer.lengthInBytes >= 24
        ? byteBuffer.getUint16(22, Endian.little)
        : 0;
    // ignore: unused_local_variable
    int errorsCount2 = byteBuffer.lengthInBytes >= 26
        ? byteBuffer.getUint16(24, Endian.little)
        : 0;
    // ignore: unused_local_variable
    int errorsCount3 = byteBuffer.lengthInBytes >= 28
        ? byteBuffer.getUint16(26, Endian.little)
        : 0;
    // ignore: unused_local_variable
    int errorsCount4 = byteBuffer.lengthInBytes >= 30
        ? byteBuffer.getUint16(28, Endian.little)
        : 0;
    int batteryRemaining = byteBuffer.lengthInBytes >= 31
        ? byteBuffer.getUint8(30)
        : 0; // 注意：这是batteryRemaining，不是fuel

    _mavlinkLog(
        '📊 [SYS_STATUS] 手动解析: voltage=${voltage}mV, current=${current}cA, batteryRemaining=$batteryRemaining%, payload长度=${byteBuffer.lengthInBytes}字节');

    // 只有当电压和电流值有效时才传递数据（0值可能是无效数据）
    if (voltage > 0) {
      _mavlinkLog('🔋 [SYS_STATUS] 准备发送VBAT数据: voltage=$voltage mV');
      dataDecoder.decodeData(TelemetryData(TelemetryDataType.VBAT, voltage));
      _mavlinkLog('🔋 [SYS_STATUS] VBAT数据已发送到dataDecoder');
    } else {
      _mavlinkLog('⚠️ [SYS_STATUS] 电压值为0或无效，跳过VBAT数据发送');
    }
    // 修复：过滤负值和无效值，电池电流应该是正值（放电）或0（无电流）
    // 负值可能是数据错误，应该忽略
    if (current > 0) {
      // 只处理正值
      dataDecoder.decodeData(TelemetryData(TelemetryDataType.CURRENT, current));
    } else if (current < 0) {
      // 记录负值但忽略（可能是数据错误）
      _mavlinkLog('⚠️ [SYS_STATUS手动解析] 检测到负电流值 ${current}cA，忽略（可能是数据错误）');
    }
    // 传递电池剩余电量（通过FUEL类型，但实际是batteryRemaining）
    // 修复：只有当batteryRemaining大于0时才传递，避免用0覆盖有效值（与官方库解析逻辑一致）
    if (batteryRemaining > 0) {
      dataDecoder
          .decodeData(TelemetryData(TelemetryDataType.FUEL, batteryRemaining));
    }
    if (byteBuffer.lengthInBytes >= 14) {
      dataDecoder.decodeData(TelemetryData(TelemetryDataType.LOAD, load));
    }
  }

  /// 处理心跳包（完全移植自Android processHeartbeatPacket）
  /// 参考：MAVLinkProtocolBase.java 第209-218行
  void processHeartbeatPacket(ByteData byteBuffer) {
    _mavlinkLog(
        '🔍 [processHeartbeatPacket] ⚡⚡⚡ 开始处理HEARTBEAT消息 ⚡⚡⚡: payload长度=${byteBuffer.lengthInBytes}字节, systemId=$systemId, componentId=$componentId');

    // 重要：先设置systemId和componentId，这样MissionService等可以使用正确的值
    // 即使后续过滤掉消息，也要先设置这些值（修复MISSION_COUNT不响应的问题）
    dataDecoder.setHeartbeatSystemInfo(systemId, componentId);
    _mavlinkLog(
        '🔍 [processHeartbeatPacket] 已设置systemId=$systemId, componentId=$componentId到dataDecoder');

    // 关键修复：使用过滤机制而不是硬编码过滤
    // 当filterEnabled=false时，接受所有systemId/componentId的消息
    // 当filterEnabled=true时，使用shouldFilterMessage()方法进行过滤
    messageId = 0; // HEARTBEAT消息ID为0
    if (shouldFilterMessage()) {
      _mavlinkLog(
          '⚠️ [processHeartbeatPacket] HEARTBEAT消息被过滤: systemId=$systemId (允许=$allowedSystemId), componentId=$componentId (允许=$allowedComponentId)，跳过处理（但systemId/componentId已设置）');
      return;
    }

    // 直接传递原始数据，不进行手动解析（完全移植自Android）
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    _mavlinkLog(
        '🔍 [processHeartbeatPacket] 准备调用dataDecoder.decodeData, rawData长度=${rawData.length}字节');
    // 打印完整的payload数据（用于调试官方库解析）
    final fullHex =
        rawData.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ');
    _mavlinkLog(
        '📦 [processHeartbeatPacket] HEARTBEAT完整payload (${rawData.length}字节): $fullHex');
    _mavlinkLog(
        '📦 [processHeartbeatPacket] HEARTBEAT payload前9字节: ${rawData.take(9).map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ')}');
    // 打印每个字节的十进制值（用于调试）
    _mavlinkLog(
        '📦 [processHeartbeatPacket] HEARTBEAT payload (十进制): ${rawData.map((b) => b.toString()).join(' ')}');
    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.FLYMODE, 0, rawData));
    _mavlinkLog('🔍 [processHeartbeatPacket] dataDecoder.decodeData调用完成');
  }

  /// 处理RC通道包（完全移植自Android processRcChannelPacket）
  void processRcChannelPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 22) return;

    // ignore: unused_local_variable
    int time = byteBuffer.getInt32(0, Endian.little);
    // ignore: unused_local_variable
    int channel0 = byteBuffer.getInt16(4, Endian.little);
    // ignore: unused_local_variable
    int channel1 = byteBuffer.getInt16(6, Endian.little);
    // ignore: unused_local_variable
    int channel2 = byteBuffer.getInt16(8, Endian.little);
    // ignore: unused_local_variable
    int channel3 = byteBuffer.getInt16(10, Endian.little);
    // ignore: unused_local_variable
    int channel4 = byteBuffer.getInt16(12, Endian.little);
    // ignore: unused_local_variable
    int channel5 = byteBuffer.getInt16(14, Endian.little);
    // ignore: unused_local_variable
    int channel6 = byteBuffer.getInt16(16, Endian.little);
    // ignore: unused_local_variable
    int channel7 = byteBuffer.getInt16(18, Endian.little);
    // ignore: unused_local_variable
    int port = byteBuffer.getUint8(20);
    int rssi = byteBuffer.getUint8(21) & 0xFF;

    dataDecoder.decodeData(TelemetryData(TelemetryDataType.RSSI, rssi));
  }

  /// 处理RC通道原始包（完全移植自Android processRcChannelRawPacket）
  void processRcChannelRawPacket(ByteData byteBuffer) {
    // 使用MAVLink库解析（如果需要）
    // 这里简化处理，直接提取RSSI
    if (byteBuffer.lengthInBytes >= 42) {
      int rssi = byteBuffer.getUint8(41) & 0xFF;
      dataDecoder.decodeData(TelemetryData(TelemetryDataType.RSSI, rssi));
    }
  }

  /// 处理姿态包（完全移植自Android processAttitudePacket）
  void processAttitudePacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 28) {
      _mavlinkLog(
          '⚠️ [ATTITUDE] payload长度不足: ${byteBuffer.lengthInBytes}字节，需要28字节');
      return;
    }

    double roll = byteBuffer.getFloat32(0, Endian.little);
    double pitch = byteBuffer.getFloat32(4, Endian.little);
    double yaw = byteBuffer.getFloat32(8, Endian.little);

    _mavlinkLog(
        '🎯 [ATTITUDE] 解析: roll=${roll.toStringAsFixed(2)}°, pitch=${pitch.toStringAsFixed(2)}°, yaw=${yaw.toStringAsFixed(2)}°');

    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.ATTITUDE, 0, rawData));
  }

  /// 处理VFR_HUD包（完全移植自Android processVfrHudPacket）
  void processVfrHudPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 20) {
      _mavlinkLog(
          '⚠️ [VFR_HUD] payload长度不足: ${byteBuffer.lengthInBytes}字节，需要20字节');
      return;
    }

    // ignore: unused_local_variable
    double airSpeed = byteBuffer.getFloat32(0, Endian.little);
    double groundSpeed = byteBuffer.getFloat32(4, Endian.little);
    int heading = byteBuffer.getUint16(8, Endian.little);
    int throttle = byteBuffer.getUint16(10, Endian.little);
    double alt = byteBuffer.getFloat32(12, Endian.little);
    double climb = byteBuffer.getFloat32(16, Endian.little);

    _mavlinkLog(
        '📊 [VFR_HUD] 解析: airSpeed=${airSpeed.toStringAsFixed(2)}m/s, groundSpeed=${groundSpeed.toStringAsFixed(2)}m/s, heading=$heading°, alt=${alt.toStringAsFixed(2)}m, climb=${climb.toStringAsFixed(2)}m/s');

    dataDecoder.decodeData(TelemetryData(TelemetryDataType.HEADING, heading));
    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.GPS_ALTITUDE, alt.toInt()));
    dataDecoder.decodeData(
        TelemetryData(TelemetryDataType.GSPEED, groundSpeed.toInt()));
    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.VSPEED, climb.toInt()));
    dataDecoder.decodeData(TelemetryData(TelemetryDataType.THROTTLE, throttle));
  }

  /// 处理无线电状态包（完全移植自Android processRadioStatusPacket）
  /// 修复：使用remrssi（远程RSSI，即飞控端的RSSI）而不是rssi（本地RSSI）
  /// 修复：计算LQ = (fixed / (fixed + rxerrors)) * 100
  void processRadioStatusPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 9) return;

    int rssi = byteBuffer.getUint8(0) & 0xFF; // 本地RSSI（地面站的RSSI）
    int remrssi = byteBuffer.getUint8(1) & 0xFF; // 远程RSSI（飞控端的RSSI），地面站应使用此值
    // ignore: unused_local_variable
    int txbuf = byteBuffer.getUint8(2) & 0xFF;
    // ignore: unused_local_variable
    int noise = byteBuffer.getUint8(3) & 0xFF;
    // ignore: unused_local_variable
    int remnoise = byteBuffer.getUint8(4) & 0xFF;
    int rxerrors = byteBuffer.getUint16(5, Endian.little); // 接收错误数
    int fixed = byteBuffer.getUint16(7, Endian.little); // 错误纠正包数

    // 更新RSSI数据：使用remrssi（远程RSSI，即飞控端的RSSI）
    // remrssi范围[0-254]为有效，255=无效/未知，按无信号处理避免遥控器状态误显绿点
    int rssiPercent = remrssi == 255 ? 0 : (remrssi * 100 ~/ 254);
    dataDecoder.decodeData(TelemetryData(TelemetryDataType.RSSI, rssiPercent));

    // 计算LQ：LQ = (fixed / (fixed + rxerrors)) * 100
    // 如果fixed + rxerrors为0，则LQ = 100（表示没有错误）
    int lqPercent = 100;
    int totalPackets = fixed + rxerrors;
    if (totalPackets > 0) {
      lqPercent = (fixed * 100 ~/ totalPackets).clamp(0, 100);
    }
    dataDecoder.decodeData(TelemetryData(TelemetryDataType.LQ, lqPercent));
  }

  /// 处理GPS原始包（完全移植自Android processGpsRawPacket）
  void processGpsRawPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 30) return;

    // 解析GPS_RAW_INT消息（完全移植自Android）
    int fixType = byteBuffer.getUint8(20) & 0xFF;
    int lat = byteBuffer.getInt32(8, Endian.little);
    int lon = byteBuffer.getInt32(12, Endian.little);
    // ignore: unused_local_variable
    int alt = byteBuffer.getInt32(16, Endian.little);
    // ignore: unused_local_variable
    int eph = byteBuffer.getUint16(22, Endian.little);
    // ignore: unused_local_variable
    int epv = byteBuffer.getUint16(24, Endian.little);
    // ignore: unused_local_variable
    int vel = byteBuffer.getUint16(26, Endian.little);
    // ignore: unused_local_variable
    int cog = byteBuffer.getUint16(28, Endian.little);
    int satellitesVisible = byteBuffer.getUint8(29) & 0xFF;

    dataDecoder.decodeData(TelemetryData(TelemetryDataType.GPS_STATE, fixType));
    dataDecoder.decodeData(
        TelemetryData(TelemetryDataType.GPS_SATELLITES, satellitesVisible));
    dataDecoder.decodeData(TelemetryData(TelemetryDataType.GPS_LATITUDE, lat));
    dataDecoder.decodeData(TelemetryData(TelemetryDataType.GPS_LONGITUDE, lon));
    dataDecoder.decodeData(TelemetryData(TelemetryDataType.GPS_EPH, eph));
    dataDecoder.decodeData(TelemetryData(TelemetryDataType.GPS_EPV, epv));
  }

  /// 处理GPS原点包（完全移植自Android processGpsOriginPacket）
  void processGpsOriginPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 8) return;

    int lat = byteBuffer.getInt32(0, Endian.little);
    int lon = byteBuffer.getInt32(4, Endian.little);

    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.GPS_ORIGIN_LATITUDE, lat));
    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.GPS_ORIGIN_LONGITUDE, lon));
  }

  /// 处理参数值包（完全移植自Android processParamValuePacket）
  void processParamValuePacket(ByteData byteBuffer) {
    // 解析PARAM_VALUE消息的基本信息用于日志
    if (byteBuffer.lengthInBytes >= 25) {
      final byteData = ByteData.sublistView(byteBuffer);
      final paramIndex = byteData.getUint16(6, Endian.little);
      final paramCount = byteData.getUint16(4, Endian.little);
      final paramIdBytes = byteBuffer.buffer.asUint8List().sublist(8, 24);
      final paramId =
          String.fromCharCodes(paramIdBytes.where((b) => b != 0)).trim();

      // 每100个参数或前10个参数输出详细日志
      if (paramIndex % 100 == 0 || paramIndex < 10) {
        _mavlinkLog(
            '📋 [PARAM_VALUE] 收到参数: index=$paramIndex/$paramCount, paramId="$paramId", payload长度=${byteBuffer.lengthInBytes}字节');
      }
    } else {
      _mavlinkLog(
          '⚠️ [PARAM_VALUE] payload长度不足: ${byteBuffer.lengthInBytes}字节，需要25字节');
    }

    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.PARAM_VALUE, 0, rawData));
  }

  /// 处理任务确认包（完全移植自Android processMissionAckPacket）
  void processMissionAckPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 3) return;
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder.decodeData(
        TelemetryData(TelemetryDataType.MAV_MISSION_ACCEPTED, 0, rawData));
  }

  /// 处理任务请求INT包（完全移植自Android processMissionRequestIntPacket）
  void processMissionRequestIntPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 4) return;
    int seq = byteBuffer.getUint16(2, Endian.little);
    _mavlinkLog(
        '📋 [MISSION_REQUEST_INT] processMissionRequestIntPacket: seq=$seq');
    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.MISSION_REQUEST_INT, seq));
  }

  /// 处理任务请求包（完全移植自Android processMissionRequestPacket）
  void processMissionRequestPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 4) return;
    int seq = byteBuffer.getUint16(2, Endian.little);
    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.MISSION_REQUEST_INT, seq));
  }

  /// 处理任务项INT包（完全移植自Android processMissionItemIntPacket）
  void processMissionItemIntPacket(ByteData byteBuffer) {
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder.decodeData(
        TelemetryData(TelemetryDataType.MISSION_ITEM_INT, 0, rawData));
  }

  /// 处理电池状态包（完全移植自Android processBatteryStatusPacket）
  /// 注意：应该使用BatteryStatus消息解析，而不是只读取batteryConsumed
  void processBatteryStatusPacket(ByteData byteBuffer) {
    // 将ByteData转换为List<int>，用于反序列化
    final rawData = byteBuffer.buffer
        .asUint8List(byteBuffer.offsetInBytes, byteBuffer.lengthInBytes)
        .toList();
    // 使用dataDecoder处理BATTERY_STATUS消息（会调用onBatteryStatus）
    dataDecoder.decodeData(
        TelemetryData(TelemetryDataType.BATTERY_STATUS, 0, rawData));
  }

  /// 处理全局位置INT包（完全移植自Android processGlobalPositionIntPacket）
  void processGlobalPositionIntPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 28) {
      _mavlinkLog(
          '⚠️ [GLOBAL_POSITION_INT] payload长度不足: ${byteBuffer.lengthInBytes}字节，需要28字节');
      return;
    }

    int lat = byteBuffer.getInt32(4, Endian.little);
    int lon = byteBuffer.getInt32(8, Endian.little);
    int relativeAlt = byteBuffer.getInt32(16, Endian.little);

    _mavlinkLog(
        '🌍 [GLOBAL_POSITION_INT] 解析: lat=${lat / 10000000.0}, lon=${lon / 10000000.0}, relativeAlt=${relativeAlt / 1000.0}m');

    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.GPS_GLOBAL_LATITUDE, lat));
    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.GPS_GLOBAL_LONGITUDE, lon));
    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.ALTITUDE, relativeAlt));
  }

  /// 处理HOME_POSITION消息
  /// HOME_POSITION消息结构（根据MAVLink common.xml）：
  /// - latitude: int32_t (offset 0) - 纬度 * 1e7
  /// - longitude: int32_t (offset 4) - 经度 * 1e7
  /// - altitude: int32_t (offset 8) - 高度 * 1000 (mm)
  /// - x, y, z: float (offset 12, 16, 20) - 本地坐标
  /// - q: float[4] (offset 24-40) - 四元数
  /// - approach_x, approach_y, approach_z: float (offset 40-52)
  /// - time_usec: uint64_t (offset 52)
  void processHomePositionPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 12) {
      _mavlinkLog(
          '⚠️ [HOME_POSITION] payload长度不足: ${byteBuffer.lengthInBytes}字节，需要至少12字节（latitude, longitude, altitude）');
      return;
    }

    // 读取HOME点坐标（纬度、经度、高度）
    int latitude = byteBuffer.getInt32(0, Endian.little); // 纬度 * 1e7
    int longitude = byteBuffer.getInt32(4, Endian.little); // 经度 * 1e7
    int altitude = byteBuffer.getInt32(8, Endian.little); // 高度 * 1000 (mm)

    // 转换为实际值
    double wgs84Lat = latitude / 1e7;
    double wgs84Lon = longitude / 1e7;
    double alt = altitude / 1000.0; // 转换为米

    // TODO: 暂时注释掉坐标转换代码，因为定位偏差太大
    // // HOME点坐标是WGS84坐标系，需要转换为GCJ-02（天地图、高德地图使用）
    // final converted = CoordinateConverter.wgs84ToGcj02(wgs84Lon, wgs84Lat);

    _mavlinkLog(
        '🏠 [HOME_POSITION] 收到HOME点: 纬度=${wgs84Lat.toStringAsFixed(6)}, 经度=${wgs84Lon.toStringAsFixed(6)}, 高度=${alt.toStringAsFixed(1)}m（未转换）');

    // 通过dataDecoder的listener回调传递HOME_POSITION数据
    // 将数据转换为List<int>格式，通过onHomePosition回调传递
    final rawData = byteBuffer.buffer
        .asUint8List(byteBuffer.offsetInBytes, byteBuffer.lengthInBytes)
        .toList();
    // 暂时直接使用原始坐标，不进行转换
    dataDecoder.listener.onHomePosition(wgs84Lat, wgs84Lon, alt, rawData);
  }

  /// 处理自动驾驶版本包（完全移植自Android processAutopilotVersionPacket）
  void processAutopilotVersionPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 60) return;

    // ignore: unused_local_variable
    int capabilities = byteBuffer.getUint64(0, Endian.little);
    // ignore: unused_local_variable
    int flightSwVersion = byteBuffer.getUint32(8, Endian.little);
    // ignore: unused_local_variable
    int middlewareSwVersion = byteBuffer.getUint32(12, Endian.little);
    // ignore: unused_local_variable
    int osSwVersion = byteBuffer.getUint32(16, Endian.little);
    // ignore: unused_local_variable
    int boardVersion = byteBuffer.getUint32(20, Endian.little);
    // ignore: unused_local_variable
    int vendorId = byteBuffer.getUint16(24, Endian.little);
    // ignore: unused_local_variable
    int productId = byteBuffer.getUint16(26, Endian.little);
    // ignore: unused_local_variable
    int uid = byteBuffer.getUint64(28, Endian.little);

    // 可以在这里处理版本信息，更新到telemetryData或触发回调
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder.decodeData(
        TelemetryData(TelemetryDataType.AUTOPILOT_VERSION, 0, rawData));
  }


  /// 处理状态文本包（完全移植自Android processStatusText）
  void processStatusText(ByteData byteBuffer) {
    _mavlinkLog(
        '📢 [STATUSTEXT] ⚡⚡⚡ 收到STATUSTEXT消息 ⚡⚡⚡: payload长度=${byteBuffer.lengthInBytes}字节');
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    _mavlinkLog(
        '📢 [STATUSTEXT] 准备调用dataDecoder.decodeData，rawData长度=${rawData.length}');
    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.STATUSTEXT, 0, rawData));
    _mavlinkLog('✅ [STATUSTEXT] dataDecoder.decodeData调用完成');
  }

  /// 转换为字节数组（完全移植自Android toByteArray）
  List<int> toByteArray(List<int> array, int length) {
    return array.sublist(0, length.clamp(0, array.length));
  }

  // ========== 新增消息类型处理方法 ==========

  /// 处理命令确认包（COMMAND_ACK）
  void processCommandAckPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 3) {
      _mavlinkLog('⚠️ [COMMAND_ACK] payload长度不足: ${byteBuffer.lengthInBytes}字节');
      return;
    }
    final rawData =
        byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes).toList();
    _mavlinkLog('📥 [COMMAND_ACK] 收到命令确认消息，payload长度=${rawData.length}字节');
    _mavlinkLog(
        '📥 [COMMAND_ACK] payload内容(hex): ${rawData.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ')}');
    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.COMMAND_ACK, 0, rawData));
  }

  /// 处理COMMAND_LONG包
  void processCommandLongPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 33) return;
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.COMMAND_LONG, 0, rawData));
  }

  /// 处理COMMAND_INT包
  void processCommandIntPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 35) return;
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.COMMAND_INT, 0, rawData));
  }

  /// 处理参数设置包（PARAM_SET）
  void processParamSetPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 23) return;
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.PARAM_SET, 0, rawData));
  }

  /// 处理参数请求读取包（PARAM_REQUEST_READ）
  void processParamRequestReadPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 20) return;
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder.decodeData(
        TelemetryData(TelemetryDataType.PARAM_REQUEST_READ, 0, rawData));
  }

  /// 处理任务数量包（MISSION_COUNT）
  void processMissionCountPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 4) return;
    // 修复：count字段在偏移0位置，不是偏移2
    // MISSION_COUNT消息结构：count(uint16@0), target_system(uint8@2), target_component(uint8@3), mission_type(uint8@4), opaque_id(uint32@5)
    int count = byteBuffer.getUint16(0, Endian.little);
    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.MISSION_COUNT, count));
  }

  /// 处理当前任务包（MISSION_CURRENT）
  void processMissionCurrentPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 2) return;
    int seq = byteBuffer.getUint16(0, Endian.little);
    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.MISSION_CURRENT, seq));
  }

  /// 处理设置当前任务包（MISSION_SET_CURRENT）
  void processMissionSetCurrentPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 2) return;
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder.decodeData(
        TelemetryData(TelemetryDataType.MISSION_SET_CURRENT, 0, rawData));
  }

  /// 处理任务项包（MISSION_ITEM）
  void processMissionItemPacket(ByteData byteBuffer) {
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.MISSION_ITEM, 0, rawData));
  }

  /// 处理任务请求列表包（MISSION_REQUEST_LIST）
  void processMissionRequestListPacket(ByteData byteBuffer) {
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder.decodeData(
        TelemetryData(TelemetryDataType.MISSION_REQUEST_LIST, 0, rawData));
  }

  /// 处理清除所有任务包（MISSION_CLEAR_ALL）
  void processMissionClearAllPacket(ByteData byteBuffer) {
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder.decodeData(
        TelemetryData(TelemetryDataType.MISSION_CLEAR_ALL, 0, rawData));
  }

  /// 处理任务项到达包（MISSION_ITEM_REACHED）
  void processMissionItemReachedPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 2) return;
    int seq = byteBuffer.getUint16(0, Endian.little);
    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.MISSION_ITEM_REACHED, seq));
  }

  /// 处理GPS状态包（GPS_STATUS）
  void processGpsStatusPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 101) return;
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.GPS_STATUS, 0, rawData));
  }

  /// 处理GPS2原始包（GPS2_RAW）
  void processGps2RawPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 30) return;
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.GPS2_RAW, 0, rawData));
  }

  /// 处理四元数姿态包（ATTITUDE_QUATERNION）
  void processAttitudeQuaternionPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 32) return;
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder.decodeData(
        TelemetryData(TelemetryDataType.ATTITUDE_QUATERNION, 0, rawData));
  }

  /// 处理本地位置NED包（LOCAL_POSITION_NED）
  void processLocalPositionNedPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 28) return;
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder.decodeData(
        TelemetryData(TelemetryDataType.LOCAL_POSITION_NED, 0, rawData));
  }

  /// 处理 LOCAL_POSITION_NED_COV（ID=64）；载荷 225 字节，与 LOCAL_POSITION_NED 布局不同，不可复用 32 号解码。
  void processLocalPositionNedCovPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 44) return;
  }

  /// 处理姿态目标包（ATTITUDE_TARGET）
  void processAttitudeTargetPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 37) return;
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder.decodeData(
        TelemetryData(TelemetryDataType.ATTITUDE_TARGET, 0, rawData));
  }

  /// 处理手动控制包（MANUAL_CONTROL）
  void processManualControlPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 11) return;
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder.decodeData(
        TelemetryData(TelemetryDataType.MANUAL_CONTROL, 0, rawData));
  }

  /// 处理RC通道覆盖包（RC_CHANNELS_OVERRIDE）
  void processRcChannelsOverridePacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 18) return;
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder.decodeData(
        TelemetryData(TelemetryDataType.RC_CHANNELS_OVERRIDE, 0, rawData));
  }

  /// 处理RC通道缩放包（RC_CHANNELS_SCALED）
  void processRcChannelsScaledPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 22) return;
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder.decodeData(
        TelemetryData(TelemetryDataType.RC_CHANNELS_SCALED, 0, rawData));
  }

  /// 处理请求数据流包（REQUEST_DATA_STREAM）
  void processRequestDataStreamPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 6) return;
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder.decodeData(
        TelemetryData(TelemetryDataType.REQUEST_DATA_STREAM, 0, rawData));
  }

  /// 处理数据流包（DATA_STREAM）
  void processDataStreamPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 4) return;
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.DATA_STREAM, 0, rawData));
  }

  /// 处理导航控制器输出包（NAV_CONTROLLER_OUTPUT）
  void processNavControllerOutputPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 26) return;
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder.decodeData(
        TelemetryData(TelemetryDataType.NAV_CONTROLLER_OUTPUT, 0, rawData));
  }

  /// 处理位置目标本地NED包（POSITION_TARGET_LOCAL_NED）
  void processPositionTargetLocalNedPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 51) return;
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder.decodeData(
        TelemetryData(TelemetryDataType.POSITION_TARGET_LOCAL_NED, 0, rawData));
  }

  /// 处理位置目标全局INT包（POSITION_TARGET_GLOBAL_INT）
  void processPositionTargetGlobalIntPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 51) return;
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder.decodeData(TelemetryData(
        TelemetryDataType.POSITION_TARGET_GLOBAL_INT, 0, rawData));
  }

  /// 处理电源状态包（POWER_STATUS）
  void processPowerStatusPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 6) return;
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.POWER_STATUS, 0, rawData));
  }

  /// 处理系统时间包（SYSTEM_TIME）
  void processSystemTimePacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 12) return;
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.SYSTEM_TIME, 0, rawData));
  }

  /// 处理设置模式包（SET_MODE）
  void processSetModePacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 6) return;
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.SET_MODE, 0, rawData));
  }

  /// 处理缩放IMU包（SCALED_IMU）
  void processScaledImuPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 22) return;
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.SCALED_IMU, 0, rawData));
  }

  /// 处理原始IMU包（RAW_IMU）
  void processRawImuPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 26) return;
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.RAW_IMU, 0, rawData));
  }

  /// 处理高分辨率IMU包（HIGHRES_IMU）
  void processHighresImuPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 62) return;
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder
        .decodeData(TelemetryData(TelemetryDataType.HIGHRES_IMU, 0, rawData));
  }

  /// 处理舵机输出原始包（SERVO_OUTPUT_RAW）
  void processServoOutputRawPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 21) return;
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder.decodeData(
        TelemetryData(TelemetryDataType.SERVO_OUTPUT_RAW, 0, rawData));
  }

  /// 处理距离传感器包（DISTANCE_SENSOR）
  void processDistanceSensorPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 14) return;
    final rawData = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);
    dataDecoder.decodeData(
        TelemetryData(TelemetryDataType.DISTANCE_SENSOR, 0, rawData));
  }

  /// 处理文件传输协议包（FILE_TRANSFER_PROTOCOL）
  /// 参考Mission Planner: MAVFtp.cs
  void processFileTransferProtocolPacket(ByteData byteBuffer) {
    if (byteBuffer.lengthInBytes < 12) return;

    // FILE_TRANSFER_PROTOCOL消息的payload包含FTP协议数据
    // 完整的payload包含：target_network(1) + target_system(1) + target_component(1) + payload(251)
    // 但实际payload从offset 0开始（包含所有251字节）
    final payload = byteBuffer.buffer.asUint8List(0, byteBuffer.lengthInBytes);

    // 通知FTP服务处理响应
    // 注意：需要通过TelemetryProvider的FTP服务实例来处理
    // 这里先记录日志，FTP服务会在TelemetryProvider中注册并处理响应
    _mavlinkLog('📥 [FILE_TRANSFER_PROTOCOL] 收到FTP响应: ${payload.length} bytes');

    // TODO: 将响应传递给MavlinkFtpService处理
    // 可以通过TelemetryProvider的FTP服务实例来处理
    // 需要在TelemetryProvider中创建FTP服务实例并注册响应处理
  }

  /// 处理数据（抽象方法，由子类实现）
  void process(int data);
}
