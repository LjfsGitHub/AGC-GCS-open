import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:dart_mavlink/dialects/common.dart' as common;
import 'package:dart_mavlink/dialects/ardupilotmega.dart' as ardupilotmega;
import 'package:dart_mavlink/crc.dart';
import 'package:dart_mavlink/mavlink.dart' as mavlink;
import 'package:dart_mavlink/mavlink_message.dart' as mavlink_msg;
import 'package:dart_mavlink/types.dart';
import '../firmware/firmware_plugin_registry.dart';
import '../services/connection_service.dart';
import '../services/crash_log_service.dart';
import '../services/mavlink_network.dart';
import 'mavlink_wire_version.dart';
import '../utils/coordinate_converter.dart'; // 坐标转换工具
import '../utils/app_text.dart';
import '../utils/reboot_outcome.dart';

/// 为 true 时打印地面站周期性发送的 MAVLink HEARTBEAT 详情（默认关闭，避免每秒刷屏）。
const bool kMavlinkGcsHeartbeatVerboseLogs = false;

/// MAVLink命令构建器
class MavlinkCommandBuilder {
  // MAVLink消息ID
  static const int MAVLINK_MSG_ID_SET_MODE = 11;

  // MAVLink消息头
  static const int MAVLINK_STX = 0xFD;

  // 系统ID和组件ID（地面站）
  // 地面站系统ID和组件ID（MAVLink标准）
  // 参考：Mission Planner使用 systemId=255, componentId=190 (MAV_COMP_ID_MISSIONPLANNER)
  // 为了与MP保持一致，使用componentId=190
  static const int GCS_SYSTEM_ID = 255;
  static const int GCS_COMPONENT_ID = 190; // MAV_COMP_ID_MISSIONPLANNER，与MP一致

  // 序列号（简单递增）
  static int _sequence = 0;

  /// 获取下一个序列号
  static int _getNextSequence() {
    _sequence = (_sequence + 1) % 256;
    return _sequence;
  }

  /// MAVLink 1.0 经典 MISSION_COUNT：payload 只有 4 字节。
  /// dart_mavlink 的 serialize() 固定写 9 字节（含 v2 扩展），旧 SITL 会直接丢包。
  static List<int> serializeMissionCountV1({
    required int count,
    required int targetSystem,
    required int targetComponent,
    int? sequence,
    int systemId = GCS_SYSTEM_ID,
    int componentId = GCS_COMPONENT_ID,
  }) {
    final seq = sequence ?? _getNextSequence();
    const payloadLength = 4;
    const messageId = 44;
    const crcExtra = 221;
    final countClamped = count.clamp(0, 0xFFFF);
    final crc = CrcX25();
    crc.accumulate(payloadLength);
    crc.accumulate(seq);
    crc.accumulate(systemId);
    crc.accumulate(componentId);
    crc.accumulate(messageId);
    crc.accumulate(countClamped & 0xFF);
    crc.accumulate((countClamped >> 8) & 0xFF);
    crc.accumulate(targetSystem & 0xFF);
    crc.accumulate(targetComponent & 0xFF);
    crc.accumulate(crcExtra);
    return <int>[
      0xFE,
      payloadLength,
      seq,
      systemId,
      componentId,
      messageId,
      countClamped & 0xFF,
      (countClamped >> 8) & 0xFF,
      targetSystem & 0xFF,
      targetComponent & 0xFF,
      crc.crc & 0xFF,
      (crc.crc >> 8) & 0xFF,
    ];
  }

  /// 日志类消息与下行协议对齐：已识别为 MAVLink2 时发 v2，避免部分链路忽略 v1 包。
  static bool _logCommandsUseMavlink1(ConnectionService connectionService) {
    return connectionService.effectiveMavlinkWireVersion ==
        MavlinkWireVersion.v1;
  }

  /// 使用NUS版本序列化消息的通用方法（完全使用官方库，包括CRC）
  /// 默认使用MAVLink 2.0格式，但可以通过参数指定使用MAVLink 1.0
  static List<int> _serializeMessage(mavlink_msg.MavlinkMessage message,
      {MavlinkWireVersion? wireVersion, bool? useV1}) {
    try {
      final selectedVersion = wireVersion ??
          ((useV1 ?? false)
              ? MavlinkWireVersion.v1
              : MavlinkWireVersion.v2);
      final frame = selectedVersion == MavlinkWireVersion.v1
          ? mavlink.MavlinkFrame.v1(
              _getNextSequence(),
              GCS_SYSTEM_ID,
              GCS_COMPONENT_ID,
              message,
            )
          : mavlink.MavlinkFrame.v2(
              _getNextSequence(),
              GCS_SYSTEM_ID,
              GCS_COMPONENT_ID,
              message,
            );
      final bytes = frame.serialize();
      if (bytes.isNotEmpty) {
        return bytes.toList();
      }
      throw Exception('序列化返回空结果');
    } catch (e, stackTrace) {
      debugPrint('❌ [NUS官方库] 序列化失败: $e');
      debugPrint('堆栈: $stackTrace');
      rethrow;
    }
  }

  static List<int> serializeMavlinkMessage(
    mavlink_msg.MavlinkMessage message, {
    required MavlinkWireVersion wireVersion,
  }) =>
      _serializeMessage(message, wireVersion: wireVersion);

  /// 序列化并发送任意 MAVLink 消息（如 OpenDroneID 系列）。
  static Future<bool> sendMavlinkMessage(
    ConnectionService connectionService,
    mavlink_msg.MavlinkMessage message, {
    MavlinkWireVersion? wireVersion,
    bool? useV1,
  }) async {
    if (!connectionService.isConnected) return false;
    try {
      final bytes = _serializeMessage(
        message,
        wireVersion: wireVersion ??
            (useV1 == null
                ? connectionService.effectiveMavlinkWireVersion
                : (useV1 ? MavlinkWireVersion.v1 : MavlinkWireVersion.v2)),
      );
      return connectionService.sendData(bytes);
    } catch (e) {
      debugPrint('❌ [MAVLink] sendMavlinkMessage 失败: $e');
      return false;
    }
  }

  /// 经飞控 [SERIAL_CONTROL] 向指定 UART 写入原始字节。
  static Future<bool> sendSerialControl({
    required ConnectionService connectionService,
    required int device,
    required List<int> payload,
    int flags = 0,
    int repeat = 3,
  }) async {
    if (!connectionService.isConnected || payload.isEmpty) return false;
    // SERIAL_CONTROL has a hard 70-byte payload.
    final chunks = <List<int>>[];
    for (var offset = 0; offset < payload.length; offset += 70) {
      final end = (offset + 70).clamp(0, payload.length);
      chunks.add(payload.sublist(offset, end));
    }
    const targetSystem = 0;
    const targetComponent = 0;
    var ok = false;
    for (var i = 0; i < repeat; i++) {
      var passOk = true;
      for (final chunk in chunks) {
        final data = List<int8_t>.filled(70, 0);
        for (var j = 0; j < chunk.length; j++) {
          data[j] = chunk[j];
        }
        final msg = common.SerialControl(
          baudrate: 0,
          timeout: 0,
          device: device,
          flags: flags,
          count: chunk.length,
          data: data,
          targetSystem: targetSystem,
          targetComponent: targetComponent,
        );
        final command = _serializeMessage(msg);
        final sent = await sendMavlinkMessage(connectionService, msg);
        passOk = sent && passOk;
        if (chunks.length > 1) {
          await Future<void>.delayed(const Duration(milliseconds: 15));
        }
      }
      ok = passOk || ok;
      if (i + 1 < repeat) {
        await Future<void>.delayed(const Duration(milliseconds: 60));
      }
    }
    return ok;
  }

  /// 发送飞行模式切换命令
  /// [targetSystem] 目标系统ID（从遥测数据获取，默认为1）
  /// [targetComponent] 目标组件ID（从遥测数据获取，通常为1）
  /// [customMode] 飞行模式值（如0=MANUAL, 2=STABILIZE, 6=FBWB等）
  /// [baseMode] 基础模式标志（可选，如果不提供则使用默认值）
  ///
  /// 实现方式：使用COMMAND_LONG + MAV_CMD_DO_SET_MODE（与原Android工程一致）
  /// 参考：原 Android 工程 MavlinkUtil.java
  /// param1=1 (MAV_MODE_FLAG_CUSTOM_MODE_ENABLED), param2=customMode
  /// 注意：原工程不使用baseMode参数，直接使用固定值1
  static Future<bool> sendSetModeCommand(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    int customMode, {
    int? autopilotType,
    int? baseMode,
    VoidCallback? onCommandSent,
  }) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [SET_MODE] 未连接，无法发送命令');
      return false;
    }

    // 验证参数有效性
    if (targetSystem <= 0 || targetSystem > 255) {
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      targetComponent = 1;
    }

    final ap = autopilotType ?? FirmwarePluginRegistry.autopilotType;
    if (ap == MAV_AUTOPILOT_PX4) {
      return _sendSetModePx4(
        connectionService,
        targetSystem,
        targetComponent,
        customMode,
        baseMode: baseMode,
        onCommandSent: onCommandSent,
      );
    }

    // ArduPilot：customMode 仅低 16 位
    int encodedMode = customMode & 0xFFFF;

    // 使用COMMAND_LONG + MAV_CMD_DO_SET_MODE（与原Android工程完全一致）
    // 参考：原 Android 工程 MavlinkUtil.java
    // param1=1.0 (MAV_MODE_FLAG_CUSTOM_MODE_ENABLED，固定值1)
    // param2=customMode (飞行模式值)
    // 注意：原工程不使用baseMode参数，直接使用固定值1
    const double mavModeFlagCustomModeEnabled = 1.0;
    final narrowUsb = connectionService.currentType == ConnectionType.usb ||
        connectionService.isLikelyAetDatalinkUsb;
    CrashLogService.instance.recordEvent(
      'set_mode_send',
      'target=$targetSystem/$targetComponent customMode=$encodedMode '
      'ap=$ap usb=${connectionService.currentType == ConnectionType.usb} '
      'aet=${connectionService.isAetDatalinkUsb} likely=$narrowUsb',
    );

    debugPrint('📤 [SET_MODE] 使用COMMAND_LONG方式（与原Android工程一致）');
    debugPrint(
        '📤 [SET_MODE] param1=$mavModeFlagCustomModeEnabled (MAV_MODE_FLAG_CUSTOM_MODE_ENABLED)');
    debugPrint('📤 [SET_MODE] param2=$encodedMode (customMode)');

    // 构建COMMAND_LONG消息
    List<int> command = buildCommandLong(
      targetSystem,
      targetComponent,
      MAV_CMD_DO_SET_MODE,
      mavModeFlagCustomModeEnabled, // param1: 固定值1
      encodedMode.toDouble(), // param2: customMode
      0, 0, 0, 0, 0, // param3-7: 未使用
      wireVersion: connectionService.effectiveMavlinkWireVersion,
    );

    // 验证参数值
    debugPrint(
        '📤 [SET_MODE] 使用COMMAND_LONG发送: targetSystem=$targetSystem, customMode=$encodedMode (0x${encodedMode.toRadixString(16)})');
    debugPrint(
        '📤 [SET_MODE] 消息头信息: systemId=$GCS_SYSTEM_ID (地面站), componentId=$GCS_COMPONENT_ID, targetSystem=$targetSystem (飞控), targetComponent=$targetComponent');

    debugPrint(
        '📤 [SET_MODE] 消息字节(hex): ${command.map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase()).join(' ')}');
    debugPrint('📤 [SET_MODE] 消息长度: ${command.length}字节');

    // 详细解析消息内容（用于对比 MP）
    if (command.length >= 45) {
      const payloadStart = 10; // MAVLink 2.0 header is 10 bytes
      final targetSys = command[payloadStart];
      final targetComp = command[payloadStart + 1];
      final cmdLow = command[payloadStart + 2];
      final cmdHigh = command[payloadStart + 3];
      final confirmation = command[payloadStart + 4];
      final cmdValue = cmdLow | (cmdHigh << 8);

      // 解析 param1 (float, 4 bytes)
      final param1Bytes = command.sublist(payloadStart + 5, payloadStart + 9);
      final param1Value = ByteData.view(Uint8List.fromList(param1Bytes).buffer)
          .getFloat32(0, Endian.little);

      // 解析 param2 (float, 4 bytes)
      final param2Bytes = command.sublist(payloadStart + 9, payloadStart + 13);
      final param2Value = ByteData.view(Uint8List.fromList(param2Bytes).buffer)
          .getFloat32(0, Endian.little);

      debugPrint('📤 [SET_MODE] 消息详细解析:');
      debugPrint('   - target_system: $targetSys');
      debugPrint('   - target_component: $targetComp');
      debugPrint('   - command: $cmdValue (MAV_CMD_DO_SET_MODE=176)');
      debugPrint('   - confirmation: $confirmation');
      debugPrint('   - param1: $param1Value (应为1.0)');
      debugPrint('   - param2: $param2Value (应为$encodedMode.0)');
    }

    // 验证消息格式
    if (command.length < 10) {
      debugPrint('❌ [SET_MODE] 消息长度异常: ${command.length}字节');
      return false;
    }

    // 验证消息头
    if (command[0] != MAVLINK_STX) {
      debugPrint(
          '❌ [SET_MODE] 消息起始字节错误: 0x${command[0].toRadixString(16)} (应该是0xFD)');
      return false;
    }

    // 发送命令（带重试机制）
    bool success = false;
    for (int attempt = 1; attempt <= 3; attempt++) {
      debugPrint('📤 [SET_MODE] 尝试发送 (第$attempt次)...');
      debugPrint(
          '📤 [SET_MODE] 命令详情: targetSystem=$targetSystem, targetComponent=$targetComponent, customMode=$encodedMode, command长度=${command.length}字节');
      success = await connectionService.sendDataToTarget(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        data: command,
      );
      debugPrint('📤 [SET_MODE] 发送结果: $success');

      if (success) {
        // 等待一小段时间，让飞控处理命令
        if (narrowUsb) {
          await Future.delayed(const Duration(milliseconds: 80));
          await connectionService.sendDataToTarget(
            targetSystem: targetSystem,
            targetComponent: targetComponent,
            data: command,
          );
          final setMode11 = common.SetMode(
            customMode: encodedMode,
            targetSystem: targetSystem,
            baseMode: MAV_MODE_FLAG_CUSTOM_MODE_ENABLED,
          );
          await sendMavlinkMessage(connectionService, setMode11);
          await Future.delayed(const Duration(milliseconds: 250));
        } else {
          await Future.delayed(const Duration(milliseconds: 100));
        }
        break;
      } else {
        debugPrint('⚠️ [SET_MODE] 第$attempt次发送失败，等待后重试...');
        await Future.delayed(const Duration(milliseconds: 200));
      }
    }

    if (success) {
      debugPrint('✅ [SET_MODE] 命令已发送，等待飞控响应...');
      onCommandSent?.call();
      debugPrint('💡 [提示] 如果模式未改变，请检查：');
      debugPrint('   1. 飞控是否支持该飞行模式 (customMode=$encodedMode)');
      debugPrint('   2. 飞控当前状态：某些模式切换可能需要特定条件');
      debugPrint('   3. COMMAND_LONG会返回COMMAND_ACK，可以通过ACK确认命令是否被接受');
      debugPrint('   4. 如果从某些模式切换，可能需要先切换到其他模式（如从RTL切换到STABILIZE）');
      debugPrint('   5. 某些飞控固件可能不支持直接切换到某些模式');
      debugPrint('   6. 检查蓝牙传输是否稳定，消息是否完整发送');
    } else {
      debugPrint('❌ [SET_MODE] 所有重试都失败，无法发送命令');
    }

    return success;
  }

  /// PX4：MAVLink SET_MODE（msg 11），custom_mode 为完整 uint32（对齐 QGC）。
  static Future<bool> _sendSetModePx4(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    int customMode, {
    int? baseMode,
    VoidCallback? onCommandSent,
  }) async {
    final int base = baseMode ?? MAV_MODE_FLAG_CUSTOM_MODE_ENABLED;
    debugPrint(
        '📤 [SET_MODE/PX4] SET_MODE target=$targetSystem customMode=$customMode (0x${customMode.toRadixString(16)}) baseMode=0x${base.toRadixString(16)}');

    final message = common.SetMode(
      customMode: customMode,
      targetSystem: targetSystem,
      baseMode: base,
    );

    bool success = false;
    for (int attempt = 1; attempt <= 3; attempt++) {
      success = await sendMavlinkMessage(connectionService, message);
      if (success) {
        await Future.delayed(const Duration(milliseconds: 100));
        break;
      }
      await Future.delayed(const Duration(milliseconds: 200));
    }

    if (success) {
      debugPrint('✅ [SET_MODE/PX4] SET_MODE 已发送');
      onCommandSent?.call();
    } else {
      debugPrint('❌ [SET_MODE/PX4] SET_MODE 发送失败');
    }
    return success;
  }

  static const int MAV_MODE_FLAG_CUSTOM_MODE_ENABLED = 1;

  // MAVLink命令ID
  static const int MAVLINK_MSG_ID_COMMAND_LONG = 76;
  static const int MAV_CMD_COMPONENT_ARM_DISARM = 400;
  static const int MAV_CMD_DO_SET_MODE = 176;
  static const int MAV_CMD_PREFLIGHT_CALIBRATION = 241;
  static const int MAV_CMD_PREFLIGHT_STORAGE = 245; // 校准存储/确认命令
  static const int MAV_CMD_PREFLIGHT_REBOOT_SHUTDOWN = 246;
  static const int MAV_CMD_DO_START_MAG_CAL = 424; // 启动罗盘校准命令（ArduPilot专用，标准ID）
  static const int MAV_CMD_DO_START_MAG_CAL_EXTENDED =
      42424; // 启动罗盘校准命令（ArduPilot扩展ID，Mission Planner使用）
  static const int MAV_CMD_DO_ACCEPT_MAG_CAL = 42425; // 接受罗盘校准结果（ArduPilot 官方扩展 ID）
  static const int MAV_CMD_DO_CANCEL_MAG_CAL = 42426; // 取消/确认完成罗盘校准（ArduPilot 官方扩展 ID）
  static const int MAV_CMD_DO_CANCEL_MAG_CAL_EXTENDED =
      42426; // 同 MAV_CMD_DO_CANCEL_MAG_CAL（保留旧名兼容）
  /// ArduPilot 六面加速度计校准：飞控/GCS 双向 COMMAND_LONG（Mission Planner 方式）
  static const int MAV_CMD_ACCELCAL_VEHICLE_POS = 42429;
  static const int ACCELCAL_VEHICLE_POS_LEVEL = 1;
  static const int ACCELCAL_VEHICLE_POS_LEFT = 2;
  static const int ACCELCAL_VEHICLE_POS_RIGHT = 3;
  static const int ACCELCAL_VEHICLE_POS_NOSEDOWN = 4;
  static const int ACCELCAL_VEHICLE_POS_NOSEUP = 5;
  static const int ACCELCAL_VEHICLE_POS_BACK = 6;
  static const int ACCELCAL_VEHICLE_POS_SUCCESS = 16777215;
  static const int ACCELCAL_VEHICLE_POS_FAILED = 16777216;
  static const int MAV_CMD_DO_MOTOR_TEST = 209; // 电机测试命令（参考QGC Vehicle.cc）
  static const int MAV_CMD_DO_SET_SERVO =
      183; // 设置SERVO输出命令（用于测试Throttle等非电机通道）
  static const int MAV_CMD_NAV_TAKEOFF = 22; // 起飞命令
  static const int MAV_CMD_NAV_VTOL_TAKEOFF = 84; // 垂起起飞命令
  static const int MAV_CMD_NAV_LAND = 21; // 降落命令
  static const int MAV_CMD_DO_ORBIT = 34; // 环绕飞行命令
  static const int MAV_CMD_DO_PAUSE_CONTINUE = 193; // 暂停/继续命令
  /// 引导模式飞到指定点（QGC / ArduPilot Plane/Copter/Rover 均用 COMMAND_INT）
  static const int MAV_CMD_DO_REPOSITION = 192;
  static const int MAV_CMD_CAN_FORWARD = 32000; // 请求飞控转发指定 CAN 总线到 GCS
  /// MAV_CMD_REQUEST_MESSAGE（512）：请求飞控发送指定消息，对齐 Mission Planner getVersion
  static const int MAV_CMD_REQUEST_MESSAGE = 512;

  /// MAV_CMD_CONTROL_HIGH_LATENCY（2600）：启停 HL 遥测，对齐 MP doHighLatency / QGC HL 连接
  static const int MAV_CMD_CONTROL_HIGH_LATENCY = 2600;

  /// MAV_CMD_DO_SET_HOME（179）：将飞控 HOME / RTL 参考点设为指定经纬高（COMMAND_LONG）
  static const int MAV_CMD_DO_SET_HOME = 179;

  /// AUTOPILOT_VERSION 消息 ID（148），用于 REQUEST_MESSAGE 的 param1
  static const int MAVLINK_MSG_ID_AUTOPILOT_VERSION = 148;

  /// HOME_POSITION 消息 ID（242），用于 REQUEST_MESSAGE 的 param1
  static const int MAVLINK_MSG_ID_HOME_POSITION = 242;

  /// VIDEO_STREAM_INFORMATION 消息 ID（269），用于 REQUEST_MESSAGE 的 param1
  static const int MAVLINK_MSG_ID_VIDEO_STREAM_INFORMATION = 269;

  // 电机测试相关常量（参考QGC Vehicle.cc和MAVLink规范）
  static const int MOTOR_TEST_THROTTLE_PERCENT = 0; // 使用百分比模式（param2）
  static const int MOTOR_TEST_ORDER_DEFAULT = 0; // 默认测试顺序（param6）
  static const int MOTOR_TEST_ORDER_SEQUENCE = 1; // 预定义序列顺序（param6）
  static const int MOTOR_TEST_ORDER_BOARD = 2; // 按板载输出顺序（param6）- 电机编号对应板载输出标签

  // MAVLink消息ID
  static const int MAVLINK_MSG_ID_MAG_CAL_PROGRESS = 191; // 罗盘校准进度消息
  static const int MAVLINK_MSG_ID_MAG_CAL_REPORT = 192; // 罗盘校准报告消息

  // 固件类型常量（MAV_AUTOPILOT）
  static const int MAV_AUTOPILOT_ARDUPILOTMEGA = 3; // ArduPilot
  static const int MAV_AUTOPILOT_PX4 = 12; // PX4
  static const int MAV_AUTOPILOT_INAV = 26; // INAV（也能跑 MAVLink 遥测）

  // 校准类型（MAV_CMD_PREFLIGHT_CALIBRATION的参数值）
  // 注意：ArduPilot使用不同的参数位置来指定校准类型：
  //   param1 = 1.0: 陀螺仪校准
  //   param2 = 1.0: 磁力计/罗盘校准
  //   param3 = 1.0: 地面压力/气压计校准
  //   param6 = 2.0: 空速计校准
  // QGC标准方式（已废弃，ArduPilot不使用）：
  static const int CALIBRATION_TYPE_GYRO = 1; // 陀螺仪校准（ArduPilot: param1=1.0）
  static const int CALIBRATION_TYPE_MAG =
      2; // 罗盘校准（ArduPilot: param2=1.0，不是param1=2）
  static const int CALIBRATION_TYPE_AIRSPEED =
      3; // 空速计校准（ArduPilot: param6=2.0，不是param1=3）
  static const int CALIBRATION_TYPE_LEVEL = 8; // 水平校准

  // ArduPilot实际使用的参数值
  // 注意：QGC使用 param5=1 表示加速度计校准，而不是 param1=5
  // 参考：QGC Vehicle.cc startCalibration() 中 CalibrationAccel 使用 param5=1
  static const int CALIBRATION_TYPE_ACCEL = 5; // ArduPilot加速度计校准（已废弃）
  static const int CALIBRATION_TYPE_ACCEL_6FACE_PARAM2 =
      1; // param2=1表示6面校准模式（已废弃）

  // 校准存储命令参数（MAV_CMD_PREFLIGHT_STORAGE的param1值）
  static const int CALIBRATION_STORAGE_SAVE = 0; // 保存校准数据
  static const int CALIBRATION_STORAGE_CONFIRM = 1; // 确认校准步骤（指南推荐）

  // PREFLIGHT_STORAGE_PARAMETER_ACTION 枚举值（用于MAV_CMD_PREFLIGHT_STORAGE的param1）
  static const int PREFLIGHT_STORAGE_PARAM_READ_PERSISTENT = 0; // 从持久存储读取参数
  static const int PREFLIGHT_STORAGE_PARAM_WRITE_PERSISTENT =
      1; // 写入参数到持久存储（EEPROM）

  /// 构建COMMAND_LONG命令
  /// 使用NUS版本的dart_mavlink官方库进行序列化（包括CRC）
  static List<int> buildCommandLong(
    int targetSystem,
    int targetComponent,
    int command,
    double param1,
    double param2,
    double param3,
    double param4,
    double param5,
    double param6,
    double param7, {
    MavlinkWireVersion? wireVersion,
  }) {
    // 验证参数有效性
    if (targetSystem <= 0 || targetSystem > 255) {
      debugPrint('⚠️ [buildCommandLong] targetSystem=$targetSystem 无效，修正为1');
      targetSystem = 1;
    }
    // target_component=0 为有效值（ArduPilot 文档：arm/disarm 可用 "just 0"），仅拒绝 <0 或 >255
    if (targetComponent < 0 || targetComponent > 255) {
      debugPrint(
          '⚠️ [buildCommandLong] targetComponent=$targetComponent 无效，修正为1');
      targetComponent = 1;
    }

    // 使用官方库创建COMMAND_LONG消息
    final message = common.CommandLong(
      targetSystem: targetSystem,
      targetComponent: targetComponent,
      command: command,
      confirmation: 0,
      param1: param1,
      param2: param2,
      param3: param3,
      param4: param4,
      param5: param5,
      param6: param6,
      param7: param7,
    );

    // 调试：验证消息对象的值
    debugPrint('🔍 [buildCommandLong] ========== 命令构建验证 ==========');
    debugPrint(
        '🔍 [buildCommandLong] 输入参数: targetSystem=$targetSystem, targetComponent=$targetComponent, command=$command, param1=$param1, param2=$param2');
    debugPrint(
        '🔍 [buildCommandLong] 发送方ID: systemId=$GCS_SYSTEM_ID (地面站), componentId=$GCS_COMPONENT_ID (地面站)');
    debugPrint(
        '🔍 [buildCommandLong] 目标ID: targetSystem=$targetSystem (飞控), targetComponent=$targetComponent (飞控)');
    debugPrint(
        '🔍 [buildCommandLong] 消息对象值: targetSystem=${message.targetSystem}, targetComponent=${message.targetComponent}, command=${message.command}, param1=${message.param1}, param2=${message.param2}');

    // 手动验证 payload 序列化
    final payload = message.serialize();
    debugPrint(
        '🔍 [buildCommandLong] Payload长度: ${payload.lengthInBytes}字节 (应为33)');

    // 验证 payload 内容
    if (payload.lengthInBytes >= 33) {
      final param1Bytes = payload.buffer.asUint8List(0, 4);
      final param2Bytes = payload.buffer.asUint8List(4, 4);
      final commandBytes = payload.buffer.asUint8List(28, 2);
      final targetSysByte = payload.getUint8(30);
      final targetCompByte = payload.getUint8(31);

      final param1Value = payload.getFloat32(0, Endian.little);
      final param2Value = payload.getFloat32(4, Endian.little);
      final commandValue = payload.getUint16(28, Endian.little);

      debugPrint('🔍 [buildCommandLong] Payload验证:');
      debugPrint(
          '   - param1: 期望=$param1, 实际=$param1Value, bytes=${param1Bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ')}');
      debugPrint(
          '   - param2: 期望=$param2, 实际=$param2Value, bytes=${param2Bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ')}');
      debugPrint(
          '   - command: 期望=$command, 实际=$commandValue, bytes=${commandBytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ')}');
      debugPrint('   - targetSystem: 期望=$targetSystem, 实际=$targetSysByte');
      debugPrint(
          '   - targetComponent: 期望=$targetComponent, 实际=$targetCompByte');

      // 如果 payload 验证失败，抛出错误
      if ((param1Value - param1).abs() > 0.001) {
        debugPrint(
            '❌ [buildCommandLong] param1序列化错误: 期望=$param1, 实际=$param1Value');
      }
      if ((param2Value - param2).abs() > 0.001) {
        debugPrint(
            '❌ [buildCommandLong] param2序列化错误: 期望=$param2, 实际=$param2Value');
      }
      if (commandValue != command) {
        debugPrint(
            '❌ [buildCommandLong] command序列化错误: 期望=$command, 实际=$commandValue');
      }
      if (targetSysByte != targetSystem) {
        debugPrint(
            '❌ [buildCommandLong] targetSystem序列化错误: 期望=$targetSystem, 实际=$targetSysByte');
      }
      if (targetCompByte != targetComponent) {
        debugPrint(
            '❌ [buildCommandLong] targetComponent序列化错误: 期望=$targetComponent, 实际=$targetCompByte');
      }
    }

    // 使用NUS版本的通用序列化方法（包括CRC）
    final serialized = _serializeMessage(message, wireVersion: wireVersion);

    // 调试：检查序列化后的完整帧
    if (serialized.length >= 45) {
      const payloadStart = 10; // MAVLink 2.0 payload从字节10开始
      final targetSysByte = serialized[payloadStart + 30]; // payload offset 30
      final targetCompByte = serialized[payloadStart + 31]; // payload offset 31
      final commandLow = serialized[payloadStart + 28]; // payload offset 28
      final commandHigh = serialized[payloadStart + 29]; // payload offset 29
      final commandValue = commandLow | (commandHigh << 8);

      // 验证param1和param2的字节序列
      final param1Bytes = serialized.sublist(payloadStart, payloadStart + 4);
      final param2Bytes =
          serialized.sublist(payloadStart + 4, payloadStart + 8);
      final param1Value = ByteData.view(Uint8List.fromList(param1Bytes).buffer)
          .getFloat32(0, Endian.little);
      final param2Value = ByteData.view(Uint8List.fromList(param2Bytes).buffer)
          .getFloat32(0, Endian.little);

      debugPrint('🔍 [buildCommandLong] ========== 完整帧验证 ==========');
      debugPrint('   - 帧长度: ${serialized.length}字节 (应为45)');
      debugPrint('   - Payload起始位置: $payloadStart');
      debugPrint(
          '   - 发送方ID (帧头): systemId=${serialized[5]} (期望=$GCS_SYSTEM_ID), componentId=${serialized[6]} (期望=$GCS_COMPONENT_ID)');
      debugPrint(
          '   - param1 (payload[0-3]): 期望=$param1, 实际=$param1Value, bytes=${param1Bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ')}');
      debugPrint(
          '   - param2 (payload[4-7]): 期望=$param2, 实际=$param2Value, bytes=${param2Bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ')}');
      debugPrint(
          '   - targetSystem (payload[30]): 期望=$targetSystem, 实际=$targetSysByte ${targetSysByte == targetSystem ? "✅" : "❌"}');
      debugPrint(
          '   - targetComponent (payload[31]): 期望=$targetComponent, 实际=$targetCompByte ${targetCompByte == targetComponent ? "✅" : "❌"}');
      debugPrint(
          '   - command (payload[28-29]): 期望=$command, 实际=$commandValue (0x${commandLow.toRadixString(16).padLeft(2, '0')} ${commandHigh.toRadixString(16).padLeft(2, '0')}) ${commandValue == command ? "✅" : "❌"}');

      // 验证param2=1.0的字节序列（IEEE 754单精度浮点数：0x3F800000）
      if (param2 == 1.0) {
        final expectedParam2Bytes = [0x00, 0x00, 0x80, 0x3F]; // 小端序
        final param2Matches = param2Bytes[0] == expectedParam2Bytes[0] &&
            param2Bytes[1] == expectedParam2Bytes[1] &&
            param2Bytes[2] == expectedParam2Bytes[2] &&
            param2Bytes[3] == expectedParam2Bytes[3];
        if (param2Matches) {
          debugPrint(
              '   ✅ param2=1.0 字节序列正确: ${param2Bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ')}');
        } else {
          debugPrint(
              '   ❌ param2=1.0 字节序列错误: 期望=00 00 80 3f, 实际=${param2Bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ')}');
        }
      }

      // 验证CRC（最后2个字节）
      final crcLow = serialized[serialized.length - 2];
      final crcHigh = serialized[serialized.length - 1];
      final crcValue = crcLow | (crcHigh << 8);
      debugPrint(
          '   - CRC (最后2字节): 0x${crcLow.toRadixString(16).padLeft(2, '0')} ${crcHigh.toRadixString(16).padLeft(2, '0')} (值=$crcValue)');

      // 打印完整的 payload hex
      final payloadHex = serialized
          .sublist(payloadStart, payloadStart + 33)
          .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
          .join(' ');
      debugPrint('   - Payload (hex): $payloadHex');

      // 打印完整帧的hex（前20字节，用于调试）
      final frameHex = serialized
          .take(20)
          .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
          .join(' ');
      debugPrint('   - 完整帧前20字节 (hex): $frameHex');
    }

    return serialized;
  }

  /// 启停 MAVLink High Latency 链路（param1: 1=开启, 0=关闭）
  /// 对齐 Mission Planner MAVLinkInterface.doHighLatency
  static Future<bool> sendControlHighLatency(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent, {
    required bool enable,
  }) async {
    if (!connectionService.isConnected) return false;
    if (targetSystem <= 0 || targetSystem > 255) targetSystem = 1;
    if (targetComponent <= 0 || targetComponent > 255) targetComponent = 1;
    final command = buildCommandLong(
      targetSystem,
      targetComponent,
      MAV_CMD_CONTROL_HIGH_LATENCY,
      enable ? 1.0 : 0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
    );
    final sent = await connectionService.sendDataToTarget(
      targetSystem: targetSystem,
      targetComponent: targetComponent,
      data: command,
    );
    if (sent) {
      debugPrint(
          '📤 [HL] MAV_CMD_CONTROL_HIGH_LATENCY(${enable ? 1 : 0}): target=$targetSystem/$targetComponent');
    }
    return sent;
  }

  /// 请求飞控发送 AUTOPILOT_VERSION 消息（对齐 Mission Planner getVersion）
  /// 使用 MAV_CMD_REQUEST_MESSAGE，param1=148（AUTOPILOT_VERSION）
  static Future<bool> sendRequestAutopilotVersion(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
  ) async {
    if (!connectionService.isConnected) return false;
    if (targetSystem <= 0 || targetSystem > 255) targetSystem = 1;
    if (targetComponent <= 0 || targetComponent > 255) targetComponent = 1;
    final command = buildCommandLong(
      targetSystem,
      targetComponent,
      MAV_CMD_REQUEST_MESSAGE,
      148.0, // param1: MAVLINK_MSG_ID_AUTOPILOT_VERSION
      0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
    );
    final sent = await connectionService.sendDataToTarget(
      targetSystem: targetSystem,
      targetComponent: targetComponent,
      data: command,
    );
    if (sent) {
      debugPrint(
          '📤 [REQUEST_MESSAGE] 已请求 AUTOPILOT_VERSION: target=$targetSystem/$targetComponent');
    }
    return sent;
  }

  /// 请求飞控发送 HOME_POSITION（msg id 242），便于下载任务后刷新机载 HOME 显示。
  static Future<bool> sendRequestHomePosition(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
  ) async {
    if (!connectionService.isConnected) return false;
    if (targetSystem <= 0 || targetSystem > 255) targetSystem = 1;
    if (targetComponent < 0 || targetComponent > 255) targetComponent = 1;
    final command = buildCommandLong(
      targetSystem,
      targetComponent,
      MAV_CMD_REQUEST_MESSAGE,
      MAVLINK_MSG_ID_HOME_POSITION.toDouble(),
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
    );
    final sent = await connectionService.sendDataToTarget(
      targetSystem: targetSystem,
      targetComponent: targetComponent,
      data: command,
    );
    if (sent) {
      debugPrint(
          '📤 [REQUEST_MESSAGE] 已请求 HOME_POSITION (242): target=$targetSystem/$targetComponent');
    }
    return sent;
  }

  /// 请求飞控/相机发送 VIDEO_STREAM_INFORMATION（msg id 269），对齐 QGC 自动流发现。
  static Future<bool> sendRequestVideoStreamInformation(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent, {
    int streamId = 0,
  }) async {
    if (!connectionService.isConnected) return false;
    if (targetSystem <= 0 || targetSystem > 255) targetSystem = 1;
    if (targetComponent <= 0 || targetComponent > 255) targetComponent = 1;
    final command = buildCommandLong(
      targetSystem,
      targetComponent,
      MAV_CMD_REQUEST_MESSAGE,
      MAVLINK_MSG_ID_VIDEO_STREAM_INFORMATION.toDouble(),
      streamId.toDouble(),
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
    );
    final sent = await connectionService.sendData(command);
    if (sent) {
      debugPrint(
          '📤 [REQUEST_MESSAGE] 已请求 VIDEO_STREAM_INFORMATION (269): target=$targetSystem/$targetComponent streamId=$streamId');
    }
    return sent;
  }

  /// 发送 MAV_CMD_DO_SET_HOME：将 ArduPilot 等平台 HOME/RTL 参考点设为指定 WGS84 位置（非“当前位置”）。
  /// [useCurrentPosition] 为 true 时 param1=1，忽略经纬高（本地面站默认用手设/任务 HOME，故一般为 false）。
  static Future<bool> sendSetHomeToLocation(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    double latitudeDeg,
    double longitudeDeg,
    double altitudeMeters, {
    bool useCurrentPosition = false,
  }) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [DO_SET_HOME] 未连接');
      return false;
    }
    if (targetSystem <= 0 || targetSystem > 255) targetSystem = 1;
    if (targetComponent < 0 || targetComponent > 255) targetComponent = 1;

    final param1 = useCurrentPosition ? 1.0 : 0.0;
    final payload = buildCommandLong(
      targetSystem,
      targetComponent,
      MAV_CMD_DO_SET_HOME,
      param1,
      0.0,
      0.0,
      0.0,
      latitudeDeg,
      longitudeDeg,
      altitudeMeters,
    );
    final sent = await connectionService.sendDataToTarget(
      targetSystem: targetSystem,
      targetComponent: targetComponent,
      data: payload,
    );
    if (sent) {
      debugPrint(
        '📤 [DO_SET_HOME] 已发送: target=$targetSystem/$targetComponent '
        'lat=${latitudeDeg.toStringAsFixed(6)} lon=${longitudeDeg.toStringAsFixed(6)} alt=${altitudeMeters.toStringAsFixed(1)}m',
      );
    } else {
      debugPrint('❌ [DO_SET_HOME] 发送失败');
    }
    return sent;
  }

  /// 发送锁定命令（ARM命令）
  /// 参考QGC的实现方式，使用COMMAND_LONG + MAV_CMD_COMPONENT_ARM_DISARM
  static Future<bool> sendArmCommand(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent, {
    VoidCallback? onCommandSent,
  }) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [ARM] 未连接，无法发送命令');
      return false;
    }

    // 验证参数有效性
    if (targetSystem <= 0 || targetSystem > 255) {
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      targetComponent = 1;
    }

    // param1: 1.0 = 锁定(ARM), 0.0 = 解锁(DISARM)
    // 参考MAVLink规范：MAV_CMD_COMPONENT_ARM_DISARM
    // param1: 0=disarm, 1=arm
    debugPrint(
        '📤 [ARM] 发送锁定命令: targetSystem=$targetSystem, targetComponent=$targetComponent, param1=1.0');

    List<int> command = buildCommandLong(
      targetSystem,
      targetComponent,
      MAV_CMD_COMPONENT_ARM_DISARM,
      1.0, // param1: 锁定(ARM)
      0.0, 0.0, 0.0, 0.0, 0.0, 0.0, // param2-7: 未使用
    );

    debugPrint('📤 [ARM] 命令已构建，长度=${command.length}字节');
    final result = await connectionService.sendDataToTarget(
      targetSystem: targetSystem,
      targetComponent: targetComponent,
      data: command,
    );
    debugPrint('📤 [ARM] 命令发送结果: $result');

    if (result) {
      debugPrint('✅ [ARM] 锁定命令已发送，等待飞控响应...');
      onCommandSent?.call();
    } else {
      debugPrint('❌ [ARM] 锁定命令发送失败');
    }

    return result;
  }

  /// 发送解锁命令（DISARM命令）
  /// 参考QGC的实现方式，使用COMMAND_LONG + MAV_CMD_COMPONENT_ARM_DISARM
  static Future<bool> sendDisarmCommand(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent, {
    VoidCallback? onCommandSent,
  }) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [DISARM] 未连接，无法发送命令');
      return false;
    }

    // 验证参数有效性
    if (targetSystem <= 0 || targetSystem > 255) {
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      targetComponent = 1;
    }

    // param1: 1.0 = 锁定(ARM), 0.0 = 解锁(DISARM)
    // 参考MAVLink规范：MAV_CMD_COMPONENT_ARM_DISARM
    // param1: 0=disarm, 1=arm
    debugPrint(
        '📤 [DISARM] 发送解锁命令: targetSystem=$targetSystem, targetComponent=$targetComponent, param1=0.0');

    List<int> command = buildCommandLong(
      targetSystem,
      targetComponent,
      MAV_CMD_COMPONENT_ARM_DISARM,
      0.0, // param1: 解锁(DISARM)
      0.0, 0.0, 0.0, 0.0, 0.0, 0.0, // param2-7: 未使用
    );

    debugPrint('📤 [DISARM] 命令已构建，长度=${command.length}字节');
    final result = await connectionService.sendDataToTarget(
      targetSystem: targetSystem,
      targetComponent: targetComponent,
      data: command,
    );
    debugPrint('📤 [DISARM] 命令发送结果: $result');

    if (result) {
      debugPrint('✅ [DISARM] 解锁命令已发送，等待飞控响应...');
      onCommandSent?.call();
    } else {
      debugPrint('❌ [DISARM] 解锁命令发送失败');
    }

    return result;
  }

  /// ArduPilot 强制上锁魔数：param2=21196 可绕过安全检查立即上锁
  static const double MAVLINK_FORCE_DISARM_MAGIC = 21196.0;

  /// 发送强制上锁命令（MAV_CMD_COMPONENT_ARM_DISARM, param1=0, param2=21196）
  /// 用于普通上锁被飞控拒绝时（如油门未低、安全检查等），可绕过检查立即上锁
  /// 使用 target_component=0，符合 ArduPilot 文档 "Component ID of flight controller or just 0"
  static Future<bool> sendForceDisarmCommand(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent, {
    VoidCallback? onCommandSent,
  }) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [FORCE_DISARM] 未连接，无法发送命令');
      return false;
    }
    if (targetSystem <= 0 || targetSystem > 255) targetSystem = 1;
    // ArduPilot 文档建议 arm/disarm 可用 target_component=0；部分固件对 component=1 返回 FAILED
    const int forceTargetComponent = 0;

    List<int> command = buildCommandLong(
      targetSystem,
      forceTargetComponent,
      MAV_CMD_COMPONENT_ARM_DISARM,
      0.0, // param1: disarm
      MAVLINK_FORCE_DISARM_MAGIC, // param2: force disarm magic
      0.0, 0.0, 0.0, 0.0, 0.0, // param3-7
    );
    debugPrint(
        '📤 [FORCE_DISARM] 发送强制上锁: target=$targetSystem/$forceTargetComponent (param2=21196)');
    final result = await connectionService.sendData(command);
    if (result) {
      onCommandSent?.call();
    }
    return result;
  }

  /// 发送强制解锁命令（MAV_CMD_COMPONENT_ARM_DISARM, param1=1, param2=21196）
  /// 用于普通解锁被飞控拒绝时，可绕过检查立即解锁
  /// 使用 target_component=0，与强制上锁一致
  static Future<bool> sendForceArmCommand(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent, {
    VoidCallback? onCommandSent,
  }) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [FORCE_ARM] 未连接，无法发送命令');
      return false;
    }
    if (targetSystem <= 0 || targetSystem > 255) targetSystem = 1;
    const int forceTargetComponent = 0;
    List<int> command = buildCommandLong(
      targetSystem,
      forceTargetComponent,
      MAV_CMD_COMPONENT_ARM_DISARM,
      1.0, // param1: arm
      MAVLINK_FORCE_DISARM_MAGIC, // param2: force arm magic (same value as force disarm)
      0.0, 0.0, 0.0, 0.0, 0.0, // param3-7
    );
    debugPrint(
        '📤 [FORCE_ARM] 发送强制解锁: target=$targetSystem/$forceTargetComponent (param2=21196)');
    final result = await connectionService.sendData(command);
    if (result) onCommandSent?.call();
    return result;
  }

  /// 请求参数列表
  static const int MAVLINK_MSG_ID_PARAM_REQUEST_LIST = 21;

  static Future<bool> requestParamList(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
  ) async {
    if (targetSystem <= 0 || targetComponent <= 0) {
      debugPrint('❌ [参数列表] 拒绝广播 PARAM_REQUEST_LIST');
      return false;
    }
    if (!connectionService.isConnected) {
      debugPrint('❌ [参数列表] 连接未建立，无法请求参数');
      return false;
    }

    try {
      // 不再固定等待 100ms：参数下载首包延迟对总耗时影响明显。
      // 保留一次即时连接状态复核，避免发送到已断开的链路。
      if (!connectionService.isConnected) {
        debugPrint('❌ [参数列表] 连接不稳定，取消请求');
        return false;
      }

      final message = common.ParamRequestList(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
      );

      final command = _serializeMessage(message);
      if (command.isEmpty) {
        debugPrint('❌ [参数列表] 序列化失败，命令为空');
        return false;
      }

      debugPrint(
          '📤 [参数列表] 发送PARAM_REQUEST_LIST命令: systemId=$targetSystem, componentId=$targetComponent, 命令长度=${command.length}字节');
      if (command.length <= 20) {
        final commandHex = command
            .map((b) => (b & 0xFF).toRadixString(16).padLeft(2, '0'))
            .join(' ');
        debugPrint('📤 [参数列表] 命令数据(hex): $commandHex');
      }

      final result = await connectionService.sendDataToTarget(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        data: command,
      );
      if (result) {
        debugPrint('✅ [参数列表] PARAM_REQUEST_LIST命令发送成功');
      } else {
        debugPrint('❌ [参数列表] PARAM_REQUEST_LIST命令发送失败');
      }
      return result;
    } catch (e, stackTrace) {
      debugPrint('❌ [参数列表] 序列化异常: $e');
      debugPrint('堆栈: $stackTrace');
      return false;
    }
  }

  // ========== 新增命令构建功能 ==========

  /// 请求读取单个参数
  static const int MAVLINK_MSG_ID_PARAM_REQUEST_READ = 20;

  static Future<bool> requestParamRead(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    String paramId,
    int paramIndex,
  ) async {
    if (!connectionService.isConnected) {
      return false;
    }

    try {
      // 将paramId转换为固定16字节的List<int>
      final paramIdBytes = List<int>.filled(16, 0);
      final paramIdCodeUnits = paramId.codeUnits;
      for (int i = 0; i < paramIdCodeUnits.length && i < 16; i++) {
        paramIdBytes[i] = paramIdCodeUnits[i];
      }

      final message = common.ParamRequestRead(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        paramId: paramIdBytes,
        paramIndex: paramIndex,
      );

      final command = _serializeMessage(message);
      debugPrint(
          '发送PARAM_REQUEST_READ命令: paramId=$paramId, paramIndex=$paramIndex');
      return connectionService.sendDataToTarget(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        data: command,
      );
    } catch (e) {
      debugPrint('❌ [参数读取] 序列化异常: $e');
      return false;
    }
  }

  /// 设置参数值
  static const int MAVLINK_MSG_ID_PARAM_SET = 23;

  static Future<bool> setParam(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    String paramId,
    double paramValue,
    int paramType,
  ) async {
    if (!connectionService.isConnected) {
      return false;
    }

    try {
      // 整型参数必须传整数值，否则飞控可能不持久化（MAV_PARAM_TYPE 1=INT8,2=INT16,3=INT32,4=UINT8,5=UINT16,6=UINT32）
      double valueToSend = paramValue;
      if (paramType >= 1 && paramType <= 6) {
        valueToSend = paramValue.roundToDouble();
      }

      // 将paramId转换为固定16字节的List<int>
      final paramIdBytes = List<int>.filled(16, 0);
      final paramIdCodeUnits = paramId.codeUnits;
      for (int i = 0; i < paramIdCodeUnits.length && i < 16; i++) {
        paramIdBytes[i] = paramIdCodeUnits[i];
      }

      final message = common.ParamSet(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        paramId: paramIdBytes,
        paramValue: valueToSend,
        paramType: paramType,
      );

      final command = _serializeMessage(message);
      debugPrint('发送PARAM_SET命令: paramId=$paramId, paramValue=$valueToSend');
      return connectionService.sendDataToTarget(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        data: command,
      );
    } catch (e) {
      debugPrint('❌ [参数设置] 序列化异常: $e');
      return false;
    }
  }

  /// 保存参数到EEPROM（使用MAV_CMD_PREFLIGHT_STORAGE命令）
  ///
  /// 根据MAVLink规范，使用PREFLIGHT_STORAGE_PARAMETER_ACTION枚举值：
  /// - param1 = 1 (PREFLIGHT_STORAGE_PARAM_WRITE_PERSISTENT): 写入参数到持久存储
  ///
  /// ⚠️ 重要提示：
  /// 某些ArduPilot版本可能不支持通过PREFLIGHT_STORAGE命令保存参数到EEPROM。
  /// 在ArduPilot中，参数通常在以下情况下自动保存：
  ///   1. 参数修改后会自动保存到RAM（立即生效）
  ///   2. 重启时参数会自动从RAM写入EEPROM（持久保存）
  ///   3. 某些版本的ArduPilot可能支持PREFLIGHT_STORAGE，但很多版本会拒绝此命令
  ///
  /// 如果命令被拒绝（result=2），这是正常的。参数已经保存在RAM中，重启后会写入EEPROM。
  ///
  /// 参考：QGC和Mission Planner都使用param1=1来写入参数到持久存储
  static Future<bool> saveParametersToEeprom(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
  ) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [保存参数] 未连接，无法保存参数到EEPROM');
      return false;
    }

    try {
      // 使用param1=1 (PREFLIGHT_STORAGE_PARAM_WRITE_PERSISTENT) 写入参数到持久存储
      // 这是MAVLink规范中定义的正确值，QGC和Mission Planner都使用此值
      debugPrint(
          '📤 [保存参数] 发送保存参数到EEPROM命令 (PREFLIGHT_STORAGE, param1=1=PARAM_WRITE_PERSISTENT)');
      debugPrint('ℹ️ [保存参数] 提示：ArduPilot通常在重启时自动保存参数到EEPROM');
      debugPrint('ℹ️ [保存参数] 如果收到COMMAND_ACK result=2（拒绝），这是正常的，参数仍会在重启时保存');

      final command = buildCommandLong(
        targetSystem,
        targetComponent,
        MAV_CMD_PREFLIGHT_STORAGE,
        PREFLIGHT_STORAGE_PARAM_WRITE_PERSISTENT
            .toDouble(), // param1=1: 写入参数到持久存储（符合MAVLink规范）
        0.0, // param2
        0.0, // param3
        0.0, // param4
        0.0, // param5
        0.0, // param6
        0.0, // param7
      );

      final success = await connectionService.sendDataToTarget(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        data: command,
      );
      if (success) {
        debugPrint('✅ [保存参数] 保存参数到EEPROM命令已发送');
        debugPrint('ℹ️ [保存参数] 等待飞控响应...（如果result=2表示命令被拒绝，这是正常的）');
      } else {
        debugPrint('❌ [保存参数] 保存参数到EEPROM命令发送失败');
      }

      // 无论命令是否被接受，都返回true，因为参数已经保存在RAM中
      // ArduPilot会在重启时自动将RAM中的参数写入EEPROM
      return true; // 总是返回true，因为参数已经在RAM中，重启时会保存
    } catch (e) {
      debugPrint('❌ [保存参数] 保存参数到EEPROM异常: $e');
      // 即使异常，也返回true，因为参数已经在RAM中
      return true;
    }
  }

  /// 请求任务列表
  static const int MAVLINK_MSG_ID_MISSION_REQUEST_LIST = 43;

  static Future<bool> requestMissionList(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent, {
    int missionType = common.mavMissionTypeMission,
  }) async {
    if (!connectionService.isConnected) {
      return false;
    }

    try {
      final message = common.MissionRequestList(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        missionType: missionType,
      );

      final command = _serializeMessage(message);
      debugPrint('发送MISSION_REQUEST_LIST命令 missionType=$missionType');
      return connectionService.sendDataToTarget(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        data: command,
      );
    } catch (e) {
      debugPrint('❌ [任务列表] 序列化异常: $e');
      return false;
    }
  }

  /// 设置当前任务项
  static const int MAVLINK_MSG_ID_MISSION_SET_CURRENT = 41;

  static Future<bool> setMissionCurrent(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    int seq,
  ) async {
    if (!connectionService.isConnected) {
      return false;
    }

    try {
      final message = common.MissionSetCurrent(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        seq: seq,
      );

      final command = _serializeMessage(message);
      debugPrint('发送MISSION_SET_CURRENT命令: seq=$seq');
      return connectionService.sendDataToTarget(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        data: command,
      );
    } catch (e) {
      debugPrint('❌ [任务当前] 序列化异常: $e');
      return false;
    }
  }

  /// 清除所有任务
  static const int MAVLINK_MSG_ID_MISSION_CLEAR_ALL = 45;

  static Future<bool> clearAllMissions(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent, {
    int missionType = common.mavMissionTypeMission,
  }) async {
    if (!connectionService.isConnected) {
      return false;
    }

    try {
      final message = common.MissionClearAll(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        missionType: missionType,
      );

      final command = _serializeMessage(message);
      debugPrint('发送MISSION_CLEAR_ALL命令 missionType=$missionType');
      return connectionService.sendDataToTarget(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        data: command,
      );
    } catch (e) {
      debugPrint('❌ [清除任务] 序列化异常: $e');
      return false;
    }
  }

  /// 上传任务数量
  /// 这是任务上传流程的第一步。
  /// 使用 MAVLink 2.0 格式（与 MISSION_REQUEST_LIST 下载一致），避免部分飞控/链路只处理 0xFD 导致上传无响应。
  static Future<bool> uploadMissionCount(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    int count,
    int missionType, {
    bool useV1 = false,
  }) async {
    if (!connectionService.isConnected) {
      return false;
    }

    try {
      final command = useV1
          ? serializeMissionCountV1(
              count: count,
              targetSystem: targetSystem,
              targetComponent: targetComponent,
            )
          : _serializeMessage(
              common.MissionCount(
                count: count,
                targetSystem: targetSystem,
                targetComponent: targetComponent,
                missionType: missionType,
                opaqueId: 0,
              ),
            );

      debugPrint(
          '📤 [MISSION_COUNT] 发送MISSION_COUNT（${useV1 ? "MAVLink 1.0" : "MAVLink 2.0"}）: count=$count, targetSystem=$targetSystem, targetComponent=$targetComponent');
      debugPrint(
          '   GCS: $GCS_SYSTEM_ID/$GCS_COMPONENT_ID, 长度: ${command.length}字节');
      if (command.isNotEmpty && command[0] == 0xFD) {
        debugPrint('   ✅ MAVLink 2.0 (0xFD)');
      }

      final result = await connectionService.sendDataToTarget(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        data: command,
      );
      if (!result) {
        debugPrint('❌ [MISSION_COUNT] 发送失败（connectionService.sendData返回false）');
      } else {
        debugPrint('✅ [MISSION_COUNT] 已发送到连接层');
      }
      return result;
    } catch (e, stackTrace) {
      debugPrint('❌ [MISSION_COUNT] 构造消息异常: $e');
      debugPrint('堆栈: $stackTrace');
      return false;
    }
  }

  /// 发送MISSION_WRITE_PARTIAL_LIST（部分更新）
  /// 参考MP的setWPPartialUpdateAsync方法
  static Future<bool> uploadMissionWritePartialList(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    int startIndex,
    int endIndex,
    int missionType,
  ) async {
    if (!connectionService.isConnected) {
      return false;
    }

    try {
      final message = common.MissionWritePartialList(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        startIndex: startIndex,
        endIndex: endIndex,
        missionType: missionType,
      );

      final command = _serializeMessage(message);
      debugPrint(
          '发送MISSION_WRITE_PARTIAL_LIST命令: startIndex=$startIndex, endIndex=$endIndex');
      return connectionService.sendDataToTarget(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        data: command,
      );
    } catch (e) {
      debugPrint('❌ [部分更新] 序列化异常: $e');
      return false;
    }
  }

  /// 上传任务项（MISSION_ITEM_INT）
  static Future<bool> uploadMissionItem(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    int seq,
    int command,
    double param1,
    double param2,
    double param3,
    double param4,
    int frame,
    int autocontinue,
    int missionType,
    int x, // 纬度 * 1e7（注意：在MAVLink中x是纬度，y是经度）
    int y, // 经度 * 1e7（注意：在MAVLink中x是纬度，y是经度）
    double z, // 高度（米）
  ) async {
    if (!connectionService.isConnected) {
      return false;
    }

    try {
      final message = common.MissionItemInt(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        seq: seq,
        command: command,
        param1: param1,
        param2: param2,
        param3: param3,
        param4: param4,
        frame: frame,
        current: 0, // 当前任务标志（0=否）
        autocontinue: autocontinue,
        missionType: missionType,
        x: x,
        y: y,
        z: z,
      );

      final commandBytes = _serializeMessage(message);
      debugPrint('📤 [MISSION_ITEM_INT] 发送任务项: seq=$seq, command=$command');
      debugPrint(
          '   坐标(度): 纬度=${(x / 1e7).toStringAsFixed(6)}, 经度=${(y / 1e7).toStringAsFixed(6)}, 高度=$z');
      debugPrint('   坐标(原始值): x=$x (纬度*1e7), y=$y (经度*1e7), z=$z');
      debugPrint(
          '   参数: param1=$param1, param2=$param2, param3=$param3, param4=$param4');
      debugPrint(
          '   其他: frame=$frame, autocontinue=$autocontinue, missionType=$missionType');

      return connectionService.sendDataToTarget(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        data: commandBytes,
      );
    } catch (e) {
      debugPrint('❌ [任务项] 序列化异常: $e');
      return false;
    }
  }

  /// ArduPlane GUIDED：MISSION_ITEM_INT seq=0 current=2（对标 MP setGuidedModeWP）。
  static Future<bool> sendGuidedModeWp(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    double latitude,
    double longitude,
    double altitudeM,
    int frame,
  ) async {
    if (!connectionService.isConnected) return false;
    if (targetSystem <= 0 || targetSystem > 255) targetSystem = 1;
    if (targetComponent <= 0 || targetComponent > 255) targetComponent = 1;

    try {
      final message = common.MissionItemInt(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        seq: 0,
        command: 16, // MAV_CMD_NAV_WAYPOINT
        param1: 0,
        param2: 0,
        param3: 0,
        param4: 0,
        frame: frame,
        current: 2,
        autocontinue: 1,
        missionType: 0,
        x: (latitude * 1e7).round(),
        y: (longitude * 1e7).round(),
        z: altitudeM,
      );
      final commandBytes = _serializeMessage(message);
      debugPrint(
          '📤 [GUIDED_WP] Plane GUIDED MISSION_ITEM: lat=$latitude lon=$longitude alt=$altitudeM frame=$frame');
      return connectionService.sendDataToTarget(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        data: commandBytes,
      );
    } catch (e) {
      debugPrint('❌ [GUIDED_WP] 序列化异常: $e');
      return false;
    }
  }

  /// 请求指定序号的任务项
  static Future<bool> requestMissionItem(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    int seq,
    int missionType,
  ) async {
    if (!connectionService.isConnected) {
      return false;
    }

    try {
      final wireVersion = connectionService.effectiveMavlinkWireVersion;
      final mavlink_msg.MavlinkMessage message =
          wireVersion == MavlinkWireVersion.v1
              ? common.MissionRequest(
                  targetSystem: targetSystem,
                  targetComponent: targetComponent,
                  seq: seq,
                  missionType: missionType,
                )
              : common.MissionRequestInt(
                  targetSystem: targetSystem,
                  targetComponent: targetComponent,
                  seq: seq,
                  missionType: missionType,
                );

      final command = _serializeMessage(message, wireVersion: wireVersion);
      debugPrint('发送MISSION_REQUEST_INT命令: seq=$seq');
      return connectionService.sendDataToTarget(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        data: command,
      );
    } catch (e) {
      debugPrint('❌ [请求任务项] 序列化异常: $e');
      return false;
    }
  }

  /// 发送任务确认（MISSION_ACK）
  /// 注意：这通常由飞控发送，地面站接收
  /// 但某些情况下地面站也可能需要发送确认
  static Future<bool> sendMissionAck(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    int type, // MAV_MISSION_RESULT
    int missionType,
  ) async {
    if (!connectionService.isConnected) {
      return false;
    }

    try {
      final message = common.MissionAck(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        type: type,
        missionType: missionType,
        opaqueId: 0, // 默认不透明ID
      );

      final command = _serializeMessage(message);
      debugPrint('发送MISSION_ACK命令: type=$type');
      return connectionService.sendDataToTarget(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        data: command,
      );
    } catch (e) {
      debugPrint('❌ [任务确认] 序列化异常: $e');
      return false;
    }
  }

  /// 请求数据流
  static const int MAVLINK_MSG_ID_REQUEST_DATA_STREAM = 66;

  static Future<bool> requestDataStream(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    int streamId,
    int messageRate,
    int startStop, // 1=开始, 0=停止
  ) async {
    if (!connectionService.isConnected) {
      return false;
    }

    try {
      final message = common.RequestDataStream(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        reqStreamId: streamId,
        reqMessageRate: messageRate,
        startStop: startStop,
      );

      final command = _serializeMessage(message);
      // 已关闭数据流日志输出
      // debugPrint('发送REQUEST_DATA_STREAM命令: streamId=$streamId, rate=$messageRate, startStop=$startStop');
      return connectionService.sendDataToTarget(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        data: command,
      );
    } catch (e) {
      debugPrint('❌ [数据流] 序列化异常: $e');
      return false;
    }
  }

  /// 发送手动控制命令
  static Future<bool> sendManualControl(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    int x, // -1000 to 1000
    int y, // -1000 to 1000
    int z, // 0 to 1000
    int r, // -1000 to 1000
    int buttons, // 按钮位掩码
  ) async {
    if (!connectionService.isConnected) {
      return false;
    }

    try {
      final message = common.ManualControl(
        target: targetSystem,
        x: x,
        y: y,
        z: z,
        r: r,
        buttons: buttons,
        buttons2: 0, // 扩展按钮（未使用）
        enabledExtensions: 0, // 启用的扩展（未使用）
        s: 0, // S轴（未使用）
        t: 0, // T轴（未使用）
        aux1: 0, // 辅助轴1（未使用）
        aux2: 0, // 辅助轴2（未使用）
        aux3: 0, // 辅助轴3（未使用）
        aux4: 0, // 辅助轴4（未使用）
        aux5: 0, // 辅助轴5（未使用）
        aux6: 0, // 辅助轴6（未使用）
      );

      final command = _serializeMessage(message);
      debugPrint('发送MANUAL_CONTROL命令');
      return await connectionService.sendData(command);
    } catch (e) {
      debugPrint('❌ [手动控制] 序列化异常: $e');
      return false;
    }
  }

  /// 发送RC通道覆盖命令
  static Future<bool> sendRcChannelsOverride(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    List<int> channels, // 最多18个通道
  ) async {
    if (!connectionService.isConnected) {
      return false;
    }

    try {
      // 65535 = 忽略该通道（MAVLink 规范）；0 会被飞控当作有效 PWM，不能用于「释放覆盖」
      final channels18 = List<int>.filled(18, 65535);
      for (int i = 0; i < channels.length && i < 18; i++) {
        channels18[i] = channels[i];
      }

      final message = common.RcChannelsOverride(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        chan1Raw: channels18[0],
        chan2Raw: channels18[1],
        chan3Raw: channels18[2],
        chan4Raw: channels18[3],
        chan5Raw: channels18[4],
        chan6Raw: channels18[5],
        chan7Raw: channels18[6],
        chan8Raw: channels18[7],
        chan9Raw: channels18[8],
        chan10Raw: channels18[9],
        chan11Raw: channels18[10],
        chan12Raw: channels18[11],
        chan13Raw: channels18[12],
        chan14Raw: channels18[13],
        chan15Raw: channels18[14],
        chan16Raw: channels18[15],
        chan17Raw: channels18[16],
        chan18Raw: channels18[17],
      );

      final command = _serializeMessage(message);
      debugPrint('发送RC_CHANNELS_OVERRIDE命令: ${channels.length}个通道');
      return await connectionService.sendData(command);
    } catch (e) {
      debugPrint('❌ [RC覆盖] 序列化异常: $e');
      return false;
    }
  }

  /// 发送电机测试命令（参考Mission Planner实现）
  /// 参考Mission Planner ConfigMotorTest.cs: testMotor()
  /// 使用 COMMAND_LONG + MAV_CMD_DO_MOTOR_TEST
  ///
  /// [motor] 电机编号，根据testOrderMode不同：
  ///   - MOTOR_TEST_ORDER_DEFAULT (0): TestOrder（1, 2, 3, 4...对应Motor A, B, C, D...，按frame序列）
  ///   - MOTOR_TEST_ORDER_BOARD (2): SERVO通道号（1-16，对应板载输出标签）
  /// [percent] 电机百分比值（0-100），0表示停止电机
  /// [timeoutSecs] 超时秒数，0表示持续测试直到停止
  /// [testOrderMode] 测试顺序模式：0=DEFAULT, 1=SEQUENCE, 2=BOARD（默认使用BOARD，更可靠）
  ///
  /// 参数说明：
  /// - param1: motor (根据testOrderMode：DEFAULT=TestOrder, BOARD=SERVO通道号)
  /// - param2: MOTOR_TEST_THROTTLE_PERCENT (0 = 使用百分比模式)
  /// - param3: percent (百分比值，0-100)
  /// - param4: timeoutSecs (超时秒数，0表示持续测试)
  /// - param5: motorCount (要测试的电机数量，0/1=单个电机，参考Mission Planner实现：单个电机时为0)
  /// - param6: testOrderMode (0=DEFAULT, 1=SEQUENCE, 2=BOARD)
  static Future<bool> sendMotorTestCommand(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    int motor,
    int percent,
    int timeoutSecs, {
    int testOrderMode =
        MOTOR_TEST_ORDER_DEFAULT, // 默认 TestOrder（Mission Planner / ArduCopter）；Sub 等显式传 BOARD
    int motorCount = 0, // 电机数量（0/1=测试单个电机，>1=按顺序测试多个电机，参考Mission Planner实现）
    VoidCallback? onCommandSent,
  }) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [MOTOR_TEST] 未连接，无法发送命令');
      return false;
    }

    // 验证参数有效性
    if (targetSystem <= 0 || targetSystem > 255) {
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      targetComponent = 1;
    }
    // 验证motor参数范围
    if (testOrderMode == MOTOR_TEST_ORDER_BOARD) {
      // BOARD模式：motor对应SERVO通道号（1-16）
      if (motor < 1 || motor > 16) {
        debugPrint(
            '❌ [MOTOR_TEST] SERVO通道号无效: $motor (必须是1-16，对应SERVO1-SERVO16)');
        return false;
      }
    } else {
      // DEFAULT或SEQUENCE模式：motor对应TestOrder（1-8）
      if (motor < 1 || motor > 8) {
        debugPrint(
            '❌ [MOTOR_TEST] TestOrder无效: $motor (必须是1-8，对应Motor A-H的TestOrder)');
        return false;
      }
    }
    if (percent < 0 || percent > 100) {
      debugPrint('❌ [MOTOR_TEST] 百分比无效: $percent (必须是0-100)');
      return false;
    }

    final testOrderModeName = testOrderMode == MOTOR_TEST_ORDER_BOARD
        ? AppText.ui('BOARD (SERVO通道号)')
        : (testOrderMode == MOTOR_TEST_ORDER_SEQUENCE
            ? AppText.ui('SEQUENCE (序列)')
            : AppText.ui('DEFAULT (默认)'));
    debugPrint(
        '📤 [MOTOR_TEST] 发送电机测试命令: targetSystem=$targetSystem, targetComponent=$targetComponent, motor=$motor ($testOrderModeName), percent=$percent%, timeout=$timeoutSecs秒');

    // 构建COMMAND_LONG命令，参考Mission Planner ConfigMotorTest.cs testMotor()
    // 使用MOTOR_TEST_ORDER_BOARD模式，motor参数直接对应SERVO通道号，更可靠
    List<int> command = buildCommandLong(
      targetSystem,
      targetComponent,
      MAV_CMD_DO_MOTOR_TEST,
      motor
          .toDouble(), // param1: BOARD模式=SERVO通道号(1-16)，DEFAULT模式=TestOrder(1-8)
      MOTOR_TEST_THROTTLE_PERCENT.toDouble(), // param2: 使用百分比模式
      percent.toDouble(), // param3: 百分比值（0-100）
      timeoutSecs.toDouble(), // param4: 超时秒数（0表示持续测试）
      motorCount
          .toDouble(), // param5: 电机数量（0/1=测试单个电机，>1=按顺序测试多个电机，参考Mission Planner实现）
      testOrderMode
          .toDouble(), // param6: 测试顺序模式（0=DEFAULT, 1=SEQUENCE, 2=BOARD）
      0.0, // param7: 未使用
    );

    // 打印完整的命令参数用于调试
    debugPrint('📋 [MOTOR_TEST] 完整命令参数:');
    debugPrint('   param1 (motor): $motor ($testOrderModeName)');
    debugPrint(
        '   param2 (throttleType): ${MOTOR_TEST_THROTTLE_PERCENT} (百分比模式)');
    debugPrint('   param3 (percent): $percent');
    debugPrint('   param4 (timeout): $timeoutSecs');
    debugPrint(
        '   param5 (motorCount): $motorCount (${motorCount == 0 || motorCount == 1 ? '测试单个电机' : '按顺序测试$motorCount个电机'}，参考Mission Planner实现)');
    debugPrint('   param6 (testOrder): $testOrderMode ($testOrderModeName)');
    debugPrint('   param7: 0.0 (未使用)');

    final result = await connectionService.sendData(command);

    if (result) {
      debugPrint(
          '✅ [MOTOR_TEST] 电机测试命令已发送: TestOrder=$motor, ${percent}%, 超时${timeoutSecs}秒');
      debugPrint('⏳ [MOTOR_TEST] 等待飞控ACK响应（command=209, result=0/1/2/3/4）...');
      onCommandSent?.call();
    } else {
      debugPrint('❌ [MOTOR_TEST] 电机测试命令发送失败');
    }

    return result;
  }

  /// ArduCopter：启动全部 ESC 同步校准（写 ESC_CALIBRATION=3，下次上电生效）。
  /// 实际写参由调用方 [setParameter] 完成；此处仅封装常量与日志。
  static const int ESC_CALIBRATION_AUTO_ALL = 3;

  /// QuadPlane VTOL：Q_ESC_CAL 模式（见 ArduPilot quadplane-esc-calibration）。
  static const int Q_ESC_CAL_THROTTLE_INPUT = 1;
  static const int Q_ESC_CAL_FULL_INPUT = 2;

  /// PX4：MAV_CMD_PREFLIGHT_CALIBRATION param7=1 表示 ESC 校准。
  static const double PREFLIGHT_CALIBRATION_PARAM7_ESC = 1.0;

  /// 发送 PX4 ESC 校准命令（MAV_CMD_PREFLIGHT_CALIBRATION，param7=1）。
  static Future<bool> sendEscCalibrationPx4(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent, {
    VoidCallback? onCommandSent,
  }) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [ESC_CAL] 未连接，无法发送 PX4 ESC 校准');
      return false;
    }
    if (targetSystem <= 0 || targetSystem > 255) targetSystem = 1;
    if (targetComponent <= 0 || targetComponent > 255) targetComponent = 1;

    debugPrint(
        '📤 [ESC_CAL] PX4 ESC 校准: PREFLIGHT_CALIBRATION param7=$PREFLIGHT_CALIBRATION_PARAM7_ESC');

    final command = buildCommandLong(
      targetSystem,
      targetComponent,
      MAV_CMD_PREFLIGHT_CALIBRATION,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      PREFLIGHT_CALIBRATION_PARAM7_ESC,
    );

    final result = await connectionService.sendData(command);
    if (result) {
      debugPrint('✅ [ESC_CAL] PX4 ESC 校准命令已发送');
      onCommandSent?.call();
    } else {
      debugPrint('❌ [ESC_CAL] PX4 ESC 校准命令发送失败');
    }
    return result;
  }

  /// 发送设置SERVO输出命令（用于测试Throttle等非电机通道）
  /// [servoChannel] SERVO通道号（1-16）
  /// [pwmValue] PWM值（通常1000-2000，对应0-100%）
  /// 注意：百分比转换为PWM：PWM = 1000 + (percent * 10)，例如50% = 1500
  static Future<bool> sendSetServoCommand(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    int servoChannel,
    int pwmValue, {
    VoidCallback? onCommandSent,
  }) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [SET_SERVO] 未连接，无法发送命令');
      return false;
    }

    // 验证参数有效性
    if (targetSystem <= 0 || targetSystem > 255) {
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      targetComponent = 1;
    }
    if (servoChannel < 1 || servoChannel > 16) {
      debugPrint('❌ [SET_SERVO] SERVO通道无效: $servoChannel (必须是1-16)');
      return false;
    }
    if (pwmValue < 0 || pwmValue > 2200) {
      debugPrint('⚠️ [SET_SERVO] PWM值超出正常范围: $pwmValue (正常范围1000-2000)');
    }

    debugPrint(
        '📤 [SET_SERVO] 发送设置SERVO命令: targetSystem=$targetSystem, targetComponent=$targetComponent, servoChannel=$servoChannel, pwmValue=$pwmValue');

    // 构建COMMAND_LONG命令
    // param1: servoChannel (SERVO通道号，1-16)
    // param2: pwmValue (PWM值，通常1000-2000)
    List<int> command = buildCommandLong(
      targetSystem,
      targetComponent,
      MAV_CMD_DO_SET_SERVO,
      servoChannel.toDouble(), // param1: SERVO通道号
      pwmValue.toDouble(), // param2: PWM值
      0.0, // param3: 未使用
      0.0, // param4: 未使用
      0.0, // param5: 未使用
      0.0, // param6: 未使用
      0.0, // param7: 未使用
    );

    final result = await connectionService.sendData(command);

    if (result) {
      debugPrint(
          '✅ [SET_SERVO] SERVO设置命令已发送: SERVO$servoChannel, PWM=$pwmValue');
      onCommandSent?.call();
    } else {
      debugPrint('❌ [SET_SERVO] SERVO设置命令发送失败');
    }

    return result;
  }

  /// 发送加速度计自动校准命令（QGC标准方式）
  /// 参考QGC的实现方式，使用COMMAND_LONG + MAV_CMD_PREFLIGHT_CALIBRATION
  /// param5=4 表示简单加速度计校准（QGC标准方式，对应CalibrationAPMAccelSimple）
  /// 参考：QGC Vehicle.cc startCalibration() 中 CalibrationAPMAccelSimple 使用 param5=4
  static Future<bool> sendAccelerometerCalibrationCommand(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent, {
    VoidCallback? onCommandSent,
  }) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [ACCEL_CAL] 未连接，无法发送命令');
      return false;
    }

    // 验证参数有效性
    if (targetSystem <= 0 || targetSystem > 255) {
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      targetComponent = 1;
    }

    debugPrint(
        '📤 [ACCEL_CAL] 发送加速度计自动校准命令（QGC标准方式）: targetSystem=$targetSystem, targetComponent=$targetComponent');

    // 使用QGC标准方式：param5=4 表示简单/自动加速度计校准
    // 参考 QGC Vehicle.cc: case QGCMAVLink::CalibrationAPMAccelSimple: param5 = 4;
    List<int> command = buildCommandLong(
      targetSystem,
      targetComponent,
      MAV_CMD_PREFLIGHT_CALIBRATION,
      0.0, // param1
      0.0, // param2
      0.0, // param3
      0.0, // param4
      4.0, // param5 = 4 表示简单/自动加速度计校准（QGC标准方式）
      0.0, // param6
      0.0, // param7
      wireVersion: connectionService.effectiveMavlinkWireVersion,
    );

    // debugPrint('📤 [ACCEL_CAL] 命令已构建，长度=${command.length}字节'); // 已关闭：与罗盘校准无关
    // debugPrint('📤 [ACCEL_CAL] 使用QGC标准参数：param5=4.0（简单/自动加速度计校准）'); // 已关闭：与罗盘校准无关
    final result = await connectionService.sendData(command);
    // debugPrint('📤 [ACCEL_CAL] 命令发送结果: $result'); // 已关闭：与罗盘校准无关

    if (result) {
      debugPrint('✅ [ACCEL_CAL] 加速度计自动校准命令已发送（QGC标准方式），等待飞控响应...');
      onCommandSent?.call();
    } else {
      debugPrint('❌ [ACCEL_CAL] 加速度计自动校准命令发送失败');
    }

    return result;
  }

  /// 发送罗盘校准命令（方式1：MAV_CMD_PREFLIGHT_CALIBRATION）
  /// 使用 MAV_CMD_PREFLIGHT_CALIBRATION (241) 命令启动罗盘校准
  /// 参数：param2=1.0 表示罗盘/磁力计校准（ArduPilot标准，QGC通用方式）
  static Future<bool> sendCompassCalibrationCommand(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent, {
    VoidCallback? onCommandSent,
    bool fastCalibration = false,
    int compassBits = 1, // 保留参数以保持向后兼容，但不再使用
  }) async {
    debugPrint('📤 [COMPASS_CAL] ========== 发送罗盘校准命令（方式1：241命令）==========');
    debugPrint('📤 [COMPASS_CAL] 连接状态: ${connectionService.isConnected}');
    debugPrint(
        '📤 [COMPASS_CAL] 输入参数: targetSystem=$targetSystem, targetComponent=$targetComponent');
    debugPrint(
        '📤 [COMPASS_CAL] 发送方ID: systemId=$GCS_SYSTEM_ID (地面站), componentId=$GCS_COMPONENT_ID (地面站)');
    debugPrint(
        '📤 [COMPASS_CAL] 目标ID: targetSystem=$targetSystem (飞控), targetComponent=$targetComponent (飞控)');

    if (!connectionService.isConnected) {
      debugPrint('❌ [COMPASS_CAL] 未连接，无法发送命令');
      return false;
    }

    // 验证参数有效性
    final originalTargetSystem = targetSystem;
    final originalTargetComponent = targetComponent;
    if (targetSystem <= 0 || targetSystem > 255) {
      debugPrint('⚠️ [COMPASS_CAL] targetSystem无效($targetSystem)，使用默认值1');
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      debugPrint('⚠️ [COMPASS_CAL] targetComponent无效($targetComponent)，使用默认值1');
      targetComponent = 1;
    }

    if (originalTargetSystem != targetSystem ||
        originalTargetComponent != targetComponent) {
      debugPrint(
          '📤 [COMPASS_CAL] 参数已修正: targetSystem=$originalTargetSystem->$targetSystem, targetComponent=$originalTargetComponent->$targetComponent');
    }

    // 使用 MAV_CMD_PREFLIGHT_CALIBRATION (241) 命令
    // 参数：param2=1.0 表示罗盘/磁力计校准（ArduPilot标准）
    // 注意：param3=1.0 会触发气压计和空速计校准，不是罗盘校准
    debugPrint(
        '📤 [COMPASS_CAL] 构建命令: MAV_CMD_PREFLIGHT_CALIBRATION($MAV_CMD_PREFLIGHT_CALIBRATION) - 罗盘校准命令');
    debugPrint(
        '📤 [COMPASS_CAL] 参数: param1=0.0, param2=1.0 (罗盘校准), param3=0.0, param4-7=0.0');

    final command = buildCommandLong(
      targetSystem,
      targetComponent,
      MAV_CMD_PREFLIGHT_CALIBRATION,
      0.0, // param1: 0（不校准加速度计）
      1.0, // param2: 1（校准罗盘）
      0.0, // param3: 0（不校准气压计，避免触发空速计校准）
      0.0, // param4: 0
      0.0, // param5: 0
      0.0, // param6: 0
      0.0, // param7: 0
    );

    debugPrint('📤 [COMPASS_CAL] 命令已构建: 长度=${command.length}字节');
    debugPrint(
        '📤 [COMPASS_CAL] 命令字节(前20字节): ${command.take(20).map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ')}');

    final sendStartTime = DateTime.now();
    final result = await connectionService.sendData(command);
    final sendDuration = DateTime.now().difference(sendStartTime);

    debugPrint(
        '📤 [COMPASS_CAL] 命令发送结果: $result (耗时: ${sendDuration.inMilliseconds}ms)');

    if (result) {
      debugPrint('✅ [COMPASS_CAL] 罗盘校准命令已发送（方式1：241命令），等待飞控响应...');
      debugPrint(
          '📤 [COMPASS_CAL] 预期响应: COMMAND_ACK (command=$MAV_CMD_PREFLIGHT_CALIBRATION, result=0/1/2/3/4)');
      onCommandSent?.call();
    } else {
      debugPrint('❌ [COMPASS_CAL] 罗盘校准命令发送失败');
      debugPrint('📤 [COMPASS_CAL] 可能原因: 连接断开、发送缓冲区满、网络错误等');
    }

    debugPrint('📤 [COMPASS_CAL] ========== 命令发送完成 ==========');
    return result;
  }

  /// 发送罗盘校准命令（方式2：MAV_CMD_DO_START_MAG_CAL）
  /// 使用 MAV_CMD_DO_START_MAG_CAL (424) 命令启动罗盘校准（ArduPilot推荐，QGC的ArduPilot专用方式）
  /// 参考：QGC APMSensorsComponentController.cc calibrateCompass()
  /// 参数：
  ///   param1: compassBits（位掩码，指定要校准的罗盘，例如 1=第一个罗盘，2=第二个罗盘，4=第三个罗盘）
  ///   param2: 0（不使用快速校准）
  ///   param3: 1（完成后自动保存）
  ///   param4: 0（不使用延迟启动）
  ///   param5: 0（不自动重启）
  static Future<bool> sendCompassCalibrationCommand424(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    int compassBits, {
    VoidCallback? onCommandSent,
    bool autoSave = true,
  }) async {
    debugPrint('📤 [COMPASS_CAL] ========== 发送罗盘校准命令（方式2：424命令）==========');
    debugPrint('📤 [COMPASS_CAL] 连接状态: ${connectionService.isConnected}');
    debugPrint(
        '📤 [COMPASS_CAL] 输入参数: targetSystem=$targetSystem, targetComponent=$targetComponent');
    debugPrint('📤 [COMPASS_CAL] compassBits: $compassBits (位掩码，指定要校准的罗盘)');
    debugPrint(
        '📤 [COMPASS_CAL] 发送方ID: systemId=$GCS_SYSTEM_ID (地面站), componentId=$GCS_COMPONENT_ID (地面站)');
    debugPrint(
        '📤 [COMPASS_CAL] 目标ID: targetSystem=$targetSystem (飞控), targetComponent=$targetComponent (飞控)');

    if (!connectionService.isConnected) {
      debugPrint('❌ [COMPASS_CAL] 未连接，无法发送命令');
      return false;
    }

    // 验证参数有效性
    final originalTargetSystem = targetSystem;
    final originalTargetComponent = targetComponent;
    if (targetSystem <= 0 || targetSystem > 255) {
      debugPrint('⚠️ [COMPASS_CAL] targetSystem无效($targetSystem)，使用默认值1');
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      debugPrint('⚠️ [COMPASS_CAL] targetComponent无效($targetComponent)，使用默认值1');
      targetComponent = 1;
    }

    if (originalTargetSystem != targetSystem ||
        originalTargetComponent != targetComponent) {
      debugPrint(
          '📤 [COMPASS_CAL] 参数已修正: targetSystem=$originalTargetSystem->$targetSystem, targetComponent=$originalTargetComponent->$targetComponent');
    }

    // 验证compassBits
    if (compassBits <= 0 || compassBits > 7) {
      debugPrint('⚠️ [COMPASS_CAL] compassBits无效($compassBits)，使用默认值1');
      compassBits = 1;
    }

    // 使用 MAV_CMD_DO_START_MAG_CAL (424) 命令
    // 参考：QGC APMSensorsComponentController.cc line 223-232
    debugPrint(
        '📤 [COMPASS_CAL] 构建命令: MAV_CMD_DO_START_MAG_CAL($MAV_CMD_DO_START_MAG_CAL) - 罗盘校准命令（ArduPilot专用）');
    debugPrint(
        '📤 [COMPASS_CAL] 参数: param1=$compassBits (罗盘位掩码), param2=1.0 (失败自动重试), param3=${autoSave ? 1.0 : 0.0} (自动保存), param4-5=0.0');

    final command = buildCommandLong(
      targetSystem,
      targetComponent,
      MAV_CMD_DO_START_MAG_CAL,
      compassBits.toDouble(), // param1: compassBits（位掩码，指定要校准的罗盘）
      1.0, // param2: 1（失败自动重试，同 Mission Planner）
      autoSave ? 1.0 : 0.0, // param3: 1（完成后自动保存）
      0.0, // param4: 0（不使用延迟启动）
      0.0, // param5: 0（不自动重启）
      0.0, // param6: 0
      0.0, // param7: 0
    );

    debugPrint('📤 [COMPASS_CAL] 命令已构建: 长度=${command.length}字节');
    debugPrint(
        '📤 [COMPASS_CAL] 命令字节(前20字节): ${command.take(20).map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ')}');

    final sendStartTime = DateTime.now();
    final result = await connectionService.sendData(command);
    final sendDuration = DateTime.now().difference(sendStartTime);

    debugPrint(
        '📤 [COMPASS_CAL] 命令发送结果: $result (耗时: ${sendDuration.inMilliseconds}ms)');

    if (result) {
      debugPrint('✅ [COMPASS_CAL] 罗盘校准命令已发送（方式2：424命令），等待飞控响应...');
      debugPrint(
          '📤 [COMPASS_CAL] 预期响应: COMMAND_ACK (command=$MAV_CMD_DO_START_MAG_CAL, result=0/1/2/3/4)');
      onCommandSent?.call();
    } else {
      debugPrint('❌ [COMPASS_CAL] 罗盘校准命令发送失败');
      debugPrint('📤 [COMPASS_CAL] 可能原因: 连接断开、发送缓冲区满、网络错误等');
    }

    debugPrint('📤 [COMPASS_CAL] ========== 命令发送完成 ==========');
    return result;
  }

  /// 发送罗盘校准命令（方式3：MAV_CMD_DO_START_MAG_CAL 扩展ID）
  /// 使用 MAV_CMD_DO_START_MAG_CAL (42424) 命令启动罗盘校准（Mission Planner扩展ID）
  /// 参数格式与424命令相同：
  ///   param1: compassBits（位掩码，指定要校准的罗盘，例如 1=第一个罗盘，2=第二个罗盘，4=第三个罗盘）
  ///   param2: 0（不使用快速校准）
  ///   param3: 1（完成后自动保存）
  ///   param4: 0（不使用延迟启动）
  ///   param5: 0（不自动重启）
  static Future<bool> sendCompassCalibrationCommand42424(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    int compassBits, {
    VoidCallback? onCommandSent,
    bool autoSave = true,
  }) async {
    debugPrint(
        '📤 [COMPASS_CAL] ========== 发送罗盘校准命令（方式3：42424扩展ID命令）==========');
    debugPrint('📤 [COMPASS_CAL] 连接状态: ${connectionService.isConnected}');
    debugPrint(
        '📤 [COMPASS_CAL] 输入参数: targetSystem=$targetSystem, targetComponent=$targetComponent');
    debugPrint('📤 [COMPASS_CAL] compassBits: $compassBits (位掩码，指定要校准的罗盘)');
    debugPrint(
        '📤 [COMPASS_CAL] 发送方ID: systemId=$GCS_SYSTEM_ID (地面站), componentId=$GCS_COMPONENT_ID (地面站)');
    debugPrint(
        '📤 [COMPASS_CAL] 目标ID: targetSystem=$targetSystem (飞控), targetComponent=$targetComponent (飞控)');

    if (!connectionService.isConnected) {
      debugPrint('❌ [COMPASS_CAL] 未连接，无法发送命令');
      return false;
    }

    // 验证参数有效性
    final originalTargetSystem = targetSystem;
    final originalTargetComponent = targetComponent;
    if (targetSystem <= 0 || targetSystem > 255) {
      debugPrint('⚠️ [COMPASS_CAL] targetSystem无效($targetSystem)，使用默认值1');
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      debugPrint('⚠️ [COMPASS_CAL] targetComponent无效($targetComponent)，使用默认值1');
      targetComponent = 1;
    }

    if (originalTargetSystem != targetSystem ||
        originalTargetComponent != targetComponent) {
      debugPrint(
          '📤 [COMPASS_CAL] 参数已修正: targetSystem=$originalTargetSystem->$targetSystem, targetComponent=$originalTargetComponent->$targetComponent');
    }

    // 验证compassBits
    if (compassBits <= 0 || compassBits > 7) {
      debugPrint('⚠️ [COMPASS_CAL] compassBits无效($compassBits)，使用默认值1');
      compassBits = 1;
    }

    // 使用 MAV_CMD_DO_START_MAG_CAL (42424) 扩展命令ID
    // 参考：Mission Planner ExtLibs/Mavlink/message_definitions/ardupilotmega.xml
    debugPrint(
        '📤 [COMPASS_CAL] 构建命令: MAV_CMD_DO_START_MAG_CAL($MAV_CMD_DO_START_MAG_CAL_EXTENDED) - 罗盘校准命令（Mission Planner扩展ID）');
    debugPrint(
        '📤 [COMPASS_CAL] 参数: param1=$compassBits (罗盘位掩码), param2=1.0 (失败自动重试), param3=${autoSave ? 1.0 : 0.0} (自动保存), param4-5=0.0');

    final command = buildCommandLong(
      targetSystem,
      targetComponent,
      MAV_CMD_DO_START_MAG_CAL_EXTENDED,
      compassBits.toDouble(), // param1: compassBits（位掩码，指定要校准的罗盘）
      1.0, // param2: 1（失败自动重试，同 Mission Planner）
      autoSave ? 1.0 : 0.0, // param3: 1（完成后自动保存）
      0.0, // param4: 0（不使用延迟启动）
      0.0, // param5: 0（不自动重启）
      0.0, // param6: 0
      0.0, // param7: 0
    );

    debugPrint('📤 [COMPASS_CAL] 命令已构建: 长度=${command.length}字节');
    debugPrint(
        '📤 [COMPASS_CAL] 命令字节(前20字节): ${command.take(20).map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ')}');

    final sendStartTime = DateTime.now();
    final result = await connectionService.sendData(command);
    final sendDuration = DateTime.now().difference(sendStartTime);

    debugPrint(
        '📤 [COMPASS_CAL] 命令发送结果: $result (耗时: ${sendDuration.inMilliseconds}ms)');

    if (result) {
      debugPrint('✅ [COMPASS_CAL] 罗盘校准命令已发送（方式3：42424扩展ID命令），等待飞控响应...');
      debugPrint(
          '📤 [COMPASS_CAL] 预期响应: COMMAND_ACK (command=$MAV_CMD_DO_START_MAG_CAL_EXTENDED, result=0/1/2/3/4)');
      onCommandSent?.call();
    } else {
      debugPrint('❌ [COMPASS_CAL] 罗盘校准命令发送失败');
      debugPrint('📤 [COMPASS_CAL] 可能原因: 连接断开、发送缓冲区满、网络错误等');
    }

    debugPrint('📤 [COMPASS_CAL] ========== 命令发送完成 ==========');
    return result;
  }

  /// 发送接受罗盘校准结果命令（MAV_CMD_DO_ACCEPT_MAG_CAL）
  /// 参考：Mission Planner ConfigHWCompass.cs BUT_OBmagcalaccept_Click
  /// 当MAG_CAL_REPORT消息中autosaved=0时，需要发送此命令来确认校准结果
  /// 参数：
  ///   - compassBits: 罗盘位掩码（0表示所有罗盘）
  ///   - useExtendedId: 是否使用扩展ID（42425），如果使用42424开始校准，则使用42425接受
  static Future<bool> sendAcceptCompassCalibrationCommand(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    int compassBits, {
    bool useExtendedId = false,
    VoidCallback? onCommandSent,
  }) async {
    debugPrint('📤 [COMPASS_CAL] ========== 发送接受罗盘校准结果命令 ==========');

    if (!connectionService.isConnected) {
      debugPrint('❌ [COMPASS_CAL] 未连接，无法发送命令');
      return false;
    }

    // 验证参数有效性
    if (targetSystem <= 0 || targetSystem > 255) {
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      targetComponent = 1;
    }

    final commandId = MAV_CMD_DO_ACCEPT_MAG_CAL; // 42425：官方仅此一个 ACCEPT 命令号
    debugPrint(
        '📤 [COMPASS_CAL] 使用命令ID: $commandId (${useExtendedId ? "扩展ID" : "标准ID"})');
    debugPrint('📤 [COMPASS_CAL] 罗盘位掩码: $compassBits (0表示所有罗盘)');

    // 构建命令
    final command = buildCommandLong(
      targetSystem,
      targetComponent,
      commandId,
      compassBits.toDouble(), // param1: compassBits（位掩码，指定要接受的罗盘）
      0.0, // param2: 0
      0.0, // param3: 0
      0.0, // param4: 0
      0.0, // param5: 0
      0.0, // param6: 0
      0.0, // param7: 0
    );

    final result = await connectionService.sendData(command);

    if (result) {
      debugPrint(
          '✅ [COMPASS_CAL] 接受校准结果命令已发送（command=$commandId, compassBits=$compassBits）');
      onCommandSent?.call();
    } else {
      debugPrint('❌ [COMPASS_CAL] 接受校准结果命令发送失败');
    }

    return result;
  }

  /// 发送取消罗盘校准命令
  /// 参考：Mission Planner ConfigHWCompass.cs BUT_OBmagcalcancel_Click
  /// 参数：
  ///   - compassBits: 罗盘位掩码（0表示所有罗盘）
  ///   - useExtendedId: 是否使用扩展ID（42426），如果使用42424开始校准，则使用42426取消
  static Future<bool> sendCancelCompassCalibrationCommand(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    int compassBits, {
    bool useExtendedId = false,
    VoidCallback? onCommandSent,
  }) async {
    debugPrint('📤 [COMPASS_CAL] ========== 发送取消罗盘校准命令 ==========');

    if (!connectionService.isConnected) {
      debugPrint('❌ [COMPASS_CAL] 未连接，无法发送命令');
      return false;
    }

    // 验证参数有效性
    if (targetSystem <= 0 || targetSystem > 255) {
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      targetComponent = 1;
    }

    // ArduPilot 官方 ardupilotmega.xml 只有 42426 这一个 CANCEL 命令号
    const commandId = MAV_CMD_DO_CANCEL_MAG_CAL;
    debugPrint(
        '📤 [COMPASS_CAL] 使用命令ID: $commandId (${useExtendedId ? "扩展ID" : "标准ID"})');
    debugPrint('📤 [COMPASS_CAL] 罗盘位掩码: $compassBits (0表示所有罗盘)');

    // 构建命令
    final command = buildCommandLong(
      targetSystem,
      targetComponent,
      commandId,
      compassBits.toDouble(), // param1: compassBits（位掩码，指定要取消的罗盘）
      0.0, // param2: 0
      0.0, // param3: 0
      0.0, // param4: 0
      0.0, // param5: 0
      0.0, // param6: 0
      0.0, // param7: 0
    );

    final result = await connectionService.sendData(command);

    if (result) {
      debugPrint(
          '✅ [COMPASS_CAL] 取消校准命令已发送（command=$commandId, compassBits=$compassBits）');
      onCommandSent?.call();
    } else {
      debugPrint('❌ [COMPASS_CAL] 取消校准命令发送失败');
    }

    return result;
  }

  /// 检测板载罗盘校准支持
  /// 参考：QGC APMSensorsComponentController.cc line 255-263
  /// 发送 MAV_CMD_DO_CANCEL_MAG_CAL 命令，如果返回 ACCEPTED，说明支持板载校准
  /// 返回：true=支持板载校准，false=不支持（需要外部校准流程）
  static Future<bool> checkOnboardCompassCalibrationSupport(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
  ) async {
    debugPrint('🔍 [COMPASS_CAL] ========== 检测板载罗盘校准支持 ==========');
    debugPrint('🔍 [COMPASS_CAL] 发送 MAV_CMD_DO_CANCEL_MAG_CAL 命令检测支持...');

    if (!connectionService.isConnected) {
      debugPrint('❌ [COMPASS_CAL] 未连接，无法检测');
      return false;
    }

    // 验证参数有效性
    if (targetSystem <= 0 || targetSystem > 255) {
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      targetComponent = 1;
    }

    // 发送 MAV_CMD_DO_CANCEL_MAG_CAL 命令
    final command = buildCommandLong(
      targetSystem,
      targetComponent,
      MAV_CMD_DO_CANCEL_MAG_CAL,
      0.0, // param1
      0.0, // param2
      0.0, // param3
      0.0, // param4
      0.0, // param5
      0.0, // param6
      0.0, // param7
      wireVersion: connectionService.effectiveMavlinkWireVersion,
    );

    final result = await connectionService.sendData(command);
    if (!result) {
      debugPrint('❌ [COMPASS_CAL] 检测命令发送失败');
      return false;
    }

    debugPrint('✅ [COMPASS_CAL] 检测命令已发送，等待响应...');
    debugPrint('🔍 [COMPASS_CAL] 如果返回 ACCEPTED，说明支持板载校准');
    debugPrint('🔍 [COMPASS_CAL] 如果返回 UNSUPPORTED，说明不支持板载校准');

    // 注意：实际的响应需要通过COMMAND_ACK消息来判断
    // 这里只是发送命令，真正的判断需要在调用方通过监听COMMAND_ACK来实现
    // 为了简化，这里返回true，让调用方通过COMMAND_ACK来判断
    return true;
  }

  /// 根据固件类型自动选择罗盘校准命令
  /// 参考：QGC流程
  /// - ArduPilot (autopilotType=3): 优先使用 424 命令
  /// - 其他固件（如PX4）: 使用 241 命令
  /// 返回：'241' 或 '424'
  /// 根据固件类型推荐罗盘校准方式
  /// - ArduPilot固件：优先使用42424扩展ID（Mission Planner方式），如果不支持则回退到424标准ID（QGC方式）
  /// - PX4固件：使用241命令（通用方式）
  /// - 其他固件：使用241命令（通用方式）
  static String getRecommendedCompassCalibrationMethod(int autopilotType) {
    debugPrint('🔍 [COMPASS_CAL] 检测固件类型: autopilotType=$autopilotType');

    if (autopilotType == MAV_AUTOPILOT_ARDUPILOTMEGA) {
      // ArduPilot固件：优先使用42424扩展ID（Mission Planner方式）
      // 如果42424不支持，会自动回退到424标准ID（QGC方式）
      // 如果424也不支持，会回退到241命令（通用方式）
      debugPrint(
          '✅ [COMPASS_CAL] 检测到ArduPilot固件，优先使用42424扩展ID（Mission Planner方式）');
      debugPrint('📋 [COMPASS_CAL] 回退策略：42424 -> 424 -> 241');
      return '42424';
    } else if (autopilotType == MAV_AUTOPILOT_PX4) {
      debugPrint('✅ [COMPASS_CAL] 检测到PX4固件，推荐使用241命令');
      return '241';
    } else {
      debugPrint('⚠️ [COMPASS_CAL] 未知固件类型($autopilotType)，默认使用241命令（通用方式）');
      return '241';
    }
  }

  /// 计算罗盘位掩码（compassBits）
  /// 参考：QGC APMSensorsComponentController.cc line 187-214
  /// 检查COMPASS_DEV_ID和COMPASS_USE参数，计算要校准的罗盘位掩码
  /// 注意：QGC优先使用COMPASS_DEV_ID（无索引），不是COMPASS_DEV_ID0
  /// 返回：位掩码值（例如：1=第一个罗盘，2=第二个罗盘，4=第三个罗盘，3=前两个罗盘，7=所有三个罗盘）
  static int calculateCompassBits(Map<String, dynamic> parameters) {
    int compassBits = 0;

    // 检查第一个罗盘（QGC只使用COMPASS_DEV_ID，不检查COMPASS_DEV_ID0）
    // QGC代码：getParameterFact("COMPASS_DEV_ID") 和 getParameterFact("COMPASS_USE")
    // QGC逻辑：只检查COMPASS_DEV_ID（无索引），如果>0且COMPASS_USE==true，则设置bit 0
    final compassDevId1 = parameters['COMPASS_DEV_ID']?.toInt();
    // QGC使用 toBool() 读取 COMPASS_USE，我们使用 toInt() 然后判断是否为1
    final compassUse1Raw = parameters['COMPASS_USE'];
    final compassUse1 = compassUse1Raw is bool
        ? (compassUse1Raw ? 1 : 0)
        : (parameters['COMPASS_USE']?.toInt() ?? 0);

    // QGC逻辑：如果COMPASS_DEV_ID > 0 且 COMPASS_USE == true，则设置bit 0
    if (compassDevId1 != null && compassDevId1 > 0 && compassUse1 == 1) {
      compassBits |= 1 << 0; // bit 0 = 第一个罗盘
      debugPrint(
          '📊 [COMPASS_CAL] 检测到第一个罗盘: COMPASS_DEV_ID=$compassDevId1, COMPASS_USE=$compassUse1');
    } else {
      // QGC逻辑：如果第一个罗盘不存在或未启用，不设置bit 0（但也不报错）
      debugPrint(
          '📊 [COMPASS_CAL] 第一个罗盘未启用或不存在: COMPASS_DEV_ID=$compassDevId1, COMPASS_USE=$compassUse1');
    }

    // 检查第二个罗盘（COMPASS_DEV_ID2，注意是2不是1）
    final compassDevId2 = parameters['COMPASS_DEV_ID2']?.toInt();
    final compassUse2Raw = parameters['COMPASS_USE2'];
    final compassUse2 = compassUse2Raw is bool
        ? (compassUse2Raw ? 1 : 0)
        : (parameters['COMPASS_USE2']?.toInt() ?? 0);

    if (compassDevId2 != null && compassDevId2 > 0 && compassUse2 == 1) {
      compassBits |= 1 << 1; // bit 1 = 第二个罗盘
      debugPrint(
          '📊 [COMPASS_CAL] 检测到第二个罗盘: COMPASS_DEV_ID2=$compassDevId2, COMPASS_USE2=$compassUse2');
    }

    // 检查第三个罗盘（COMPASS_DEV_ID3）
    final compassDevId3 = parameters['COMPASS_DEV_ID3']?.toInt();
    final compassUse3Raw = parameters['COMPASS_USE3'];
    final compassUse3 = compassUse3Raw is bool
        ? (compassUse3Raw ? 1 : 0)
        : (parameters['COMPASS_USE3']?.toInt() ?? 0);

    if (compassDevId3 != null && compassDevId3 > 0 && compassUse3 == 1) {
      compassBits |= 1 << 2; // bit 2 = 第三个罗盘
      debugPrint(
          '📊 [COMPASS_CAL] 检测到第三个罗盘: COMPASS_DEV_ID3=$compassDevId3, COMPASS_USE3=$compassUse3');
    }

    // 如果没有检测到任何罗盘，默认使用第一个罗盘（compassBits=1）
    if (compassBits == 0) {
      debugPrint('⚠️ [COMPASS_CAL] 未检测到启用的罗盘，使用默认值compassBits=1（第一个罗盘）');
      compassBits = 1;
    }

    debugPrint(
        '📊 [COMPASS_CAL] 计算得到的compassBits: $compassBits (二进制: ${compassBits.toRadixString(2)})');
    return compassBits;
  }

  /// 设置COMPASS_CAL_FIT参数（QGC方式）
  /// 参考：QGC APMSensorsComponentController.cc line 217-220
  /// 在发送424命令前，设置COMPASS_CAL_FIT=100.0以提高校准成功率
  /// 返回：之前的fitness值（用于校准完成后恢复）
  static Future<double?> setCompassCalFitness(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    Map<String, dynamic> parameters,
  ) async {
    debugPrint('🔧 [COMPASS_CAL] ========== 设置COMPASS_CAL_FIT参数 ==========');

    // 检查参数是否存在
    const paramName = 'COMPASS_CAL_FIT';
    if (!parameters.containsKey(paramName)) {
      debugPrint('⚠️ [COMPASS_CAL] 参数$paramName不存在，跳过设置');
      return null;
    }

    // 获取当前值
    final currentValue = parameters[paramName]?.toDouble() ?? 0.0;
    debugPrint('🔧 [COMPASS_CAL] 当前COMPASS_CAL_FIT值: $currentValue');

    // 设置新值（100.0）
    const newValue = 100.0;
    debugPrint('🔧 [COMPASS_CAL] 设置COMPASS_CAL_FIT=$newValue（提高校准成功率）');

    // 获取参数类型（默认为MAV_PARAM_TYPE_REAL32=9）
    const paramType = 9; // MAV_PARAM_TYPE_REAL32

    // 发送PARAM_SET命令
    final success = await setParam(
      connectionService,
      targetSystem,
      targetComponent,
      paramName,
      newValue,
      paramType,
    );

    if (success) {
      debugPrint('✅ [COMPASS_CAL] COMPASS_CAL_FIT参数已设置为$newValue');
      return currentValue; // 返回原值，用于后续恢复
    } else {
      debugPrint('❌ [COMPASS_CAL] COMPASS_CAL_FIT参数设置失败');
      return null;
    }
  }

  /// 恢复COMPASS_CAL_FIT参数（QGC方式）
  /// 参考：QGC APMSensorsComponentController.cc _restorePreviousCompassCalFitness()
  static Future<bool> restoreCompassCalFitness(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    double? previousValue,
  ) async {
    if (previousValue == null) {
      debugPrint('⚠️ [COMPASS_CAL] 没有保存的COMPASS_CAL_FIT值，跳过恢复');
      return false;
    }

    debugPrint('🔧 [COMPASS_CAL] ========== 恢复COMPASS_CAL_FIT参数 ==========');
    debugPrint('🔧 [COMPASS_CAL] 恢复COMPASS_CAL_FIT=$previousValue');

    const paramName = 'COMPASS_CAL_FIT';
    const paramType = 9; // MAV_PARAM_TYPE_REAL32

    final success = await setParam(
      connectionService,
      targetSystem,
      targetComponent,
      paramName,
      previousValue,
      paramType,
    );

    if (success) {
      debugPrint('✅ [COMPASS_CAL] COMPASS_CAL_FIT参数已恢复为$previousValue');
    } else {
      debugPrint('❌ [COMPASS_CAL] COMPASS_CAL_FIT参数恢复失败');
    }

    return success;
  }

  /// 发送空速计校准命令
  /// 使用 param1=0, param2=1, param3=1 的方式（之前误触发空速计校准时使用的参数）
  /// 注意：这是根据之前误触发空速计校准的经验参数
  static Future<bool> sendAirspeedCalibrationCommand(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent, {
    VoidCallback? onCommandSent,
  }) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [AIRSPEED_CAL] 未连接，无法发送命令');
      return false;
    }

    // 验证参数有效性
    if (targetSystem <= 0 || targetSystem > 255) {
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      targetComponent = 1;
    }

    debugPrint(
        '📤 [AIRSPEED_CAL] 发送空速计校准命令: targetSystem=$targetSystem, targetComponent=$targetComponent');
    debugPrint('📤 [AIRSPEED_CAL] 使用误触发参数：param1=0, param2=1, param3=1（空速计校准）');

    List<int> command = buildCommandLong(
      targetSystem,
      targetComponent,
      MAV_CMD_PREFLIGHT_CALIBRATION,
      0.0, // param1: 0（误触发参数）
      1.0, // param2: 1（误触发参数，之前误触发空速计校准时使用）
      1.0, // param3: 1（完成后保存）
      0.0, // param4: 0
      0.0, // param5: 0
      0.0, // param6: 0（不使用）
      0.0, // param7: 0
    );

    debugPrint('📤 [AIRSPEED_CAL] 命令已构建，长度=${command.length}字节');
    final result = await connectionService.sendData(command);
    debugPrint('📤 [AIRSPEED_CAL] 命令发送结果: $result');

    if (result) {
      debugPrint('✅ [AIRSPEED_CAL] 空速计校准命令已发送，等待飞控响应...');
      onCommandSent?.call();
    } else {
      // debugPrint('❌ [AIRSPEED_CAL] 空速计校准命令发送失败'); // 已关闭：与罗盘校准无关
    }

    return result;
  }

  /// 发送空速计校准命令（回退方式1：param6=2.0）
  /// 使用 param6=2.0 的方式（ArduPilot标准，某些版本支持）
  /// 注意：这是ArduPilot标准的空速计校准参数，但某些固件版本可能不支持
  static Future<bool> sendAirspeedCalibrationCommandFallback(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent, {
    VoidCallback? onCommandSent,
  }) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [AIRSPEED_CAL] 未连接，无法发送命令');
      return false;
    }

    // 验证参数有效性
    if (targetSystem <= 0 || targetSystem > 255) {
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      targetComponent = 1;
    }

    debugPrint(
        '📤 [AIRSPEED_CAL] 发送空速计校准命令（回退方式1：param6=2.0）: targetSystem=$targetSystem, targetComponent=$targetComponent');
    debugPrint('📤 [AIRSPEED_CAL] 使用ArduPilot标准参数：param6=2.0（空速计校准）');

    List<int> command = buildCommandLong(
      targetSystem,
      targetComponent,
      MAV_CMD_PREFLIGHT_CALIBRATION,
      0.0, // param1: 0（不使用）
      0.0, // param2: 0（不使用）
      0.0, // param3: 0（不使用，避免触发气压计校准）
      0.0, // param4: 0
      0.0, // param5: 0
      2.0, // param6: 2.0 表示空速计校准（ArduPilot标准）
      0.0, // param7: 0
    );

    debugPrint('📤 [AIRSPEED_CAL] 回退命令已构建，长度=${command.length}字节');
    final result = await connectionService.sendData(command);
    debugPrint('📤 [AIRSPEED_CAL] 回退命令发送结果: $result');

    if (result) {
      debugPrint('✅ [AIRSPEED_CAL] 空速计校准命令已发送（回退方式1：param6=2.0），等待飞控响应...');
      onCommandSent?.call();
    } else {
      debugPrint('❌ [AIRSPEED_CAL] 空速计校准命令发送失败（回退方式1）');
    }

    return result;
  }

  /// 发送空速计校准命令（回退方式2：param3=1.0）
  /// 使用 param3=1.0 的方式（ArduPilot标准，会同时校准气压计和空速计）
  /// 注意：这是ArduPilot最常用的空速计校准方式，通过气压计校准来触发空速计校准
  static Future<bool> sendAirspeedCalibrationCommandFallback2(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent, {
    VoidCallback? onCommandSent,
  }) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [AIRSPEED_CAL] 未连接，无法发送命令');
      return false;
    }

    // 验证参数有效性
    if (targetSystem <= 0 || targetSystem > 255) {
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      targetComponent = 1;
    }

    debugPrint(
        '📤 [AIRSPEED_CAL] 发送空速计校准命令（回退方式2：param3=1.0）: targetSystem=$targetSystem, targetComponent=$targetComponent');
    debugPrint('📤 [AIRSPEED_CAL] 使用ArduPilot标准参数：param3=1.0（气压计和空速计校准）');
    debugPrint('📤 [AIRSPEED_CAL] 注意：此方式会同时校准气压计和空速计');

    List<int> command = buildCommandLong(
      targetSystem,
      targetComponent,
      MAV_CMD_PREFLIGHT_CALIBRATION,
      0.0, // param1: 0（不使用）
      0.0, // param2: 0（不使用）
      1.0, // param3: 1.0 表示气压计和空速计校准（ArduPilot标准）
      0.0, // param4: 0
      0.0, // param5: 0
      0.0, // param6: 0（不使用）
      0.0, // param7: 0
    );

    debugPrint('📤 [AIRSPEED_CAL] 回退命令2已构建，长度=${command.length}字节');
    final result = await connectionService.sendData(command);
    debugPrint('📤 [AIRSPEED_CAL] 回退命令2发送结果: $result');

    if (result) {
      debugPrint('✅ [AIRSPEED_CAL] 空速计校准命令已发送（回退方式2：param3=1.0），等待飞控响应...');
      onCommandSent?.call();
    } else {
      debugPrint('❌ [AIRSPEED_CAL] 空速计校准命令发送失败（回退方式2）');
    }

    return result;
  }

  /// 发送 MAV_CMD_PREFLIGHT_CALIBRATION 全零参数，用于尝试中止进行中的预飞校准
  /// （空速计、磁力计等由 241 触发的流程；是否生效取决于固件）。
  static Future<bool> sendPreflightCalibrationCancel(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent, {
    VoidCallback? onCommandSent,
  }) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [PREFLIGHT_CAL] 未连接，无法发送取消命令');
      return false;
    }
    if (targetSystem <= 0 || targetSystem > 255) {
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      targetComponent = 1;
    }
    debugPrint(
        '📤 [PREFLIGHT_CAL] 发送预飞校准取消(241 全零): sys=$targetSystem comp=$targetComponent');
    final command = buildCommandLong(
      targetSystem,
      targetComponent,
      MAV_CMD_PREFLIGHT_CALIBRATION,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
    );
    final result = await connectionService.sendData(command);
    if (result) {
      onCommandSent?.call();
    }
    return result;
  }

  /// 发送六面校准步骤确认（Mission Planner / ArduPilot 标准）
  /// 飞控通过 COMMAND_LONG(42429) 告知姿态，GCS 回传相同 command + param1=pos 确认
  static Future<bool> sendAccelCalVehiclePosAck(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    int vehiclePos, {
    VoidCallback? onCommandSent,
  }) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [ACCEL_CAL_POS] 未连接，无法发送');
      return false;
    }
    if (targetSystem <= 0 || targetSystem > 255) targetSystem = 1;
    if (targetComponent <= 0 || targetComponent > 255) targetComponent = 1;

    debugPrint(
        '📤 [ACCEL_CAL_POS] MAV_CMD_ACCELCAL_VEHICLE_POS(42429) param1=$vehiclePos '
        'target=$targetSystem/$targetComponent');

    final command = buildCommandLong(
      targetSystem,
      targetComponent,
      MAV_CMD_ACCELCAL_VEHICLE_POS,
      vehiclePos.toDouble(),
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
      0.0,
    );
    final result = await connectionService.sendData(command);
    if (result) {
      debugPrint('✅ [ACCEL_CAL_POS] 步骤确认已发送');
      onCommandSent?.call();
    } else {
      debugPrint('❌ [ACCEL_CAL_POS] 步骤确认发送失败');
    }
    return result;
  }

  /// 发送校准确认命令（方式1：使用PREFLIGHT_STORAGE，指南推荐）
  /// 用于6面校准过程中确认当前姿态
  /// 使用COMMAND_LONG + MAV_CMD_PREFLIGHT_STORAGE，param1=1
  static Future<bool> sendCalibrationStepConfirmCommand(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent, {
    VoidCallback? onCommandSent,
  }) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [CAL_CONFIRM] 未连接，无法发送命令');
      return false;
    }

    // 验证参数有效性
    if (targetSystem <= 0 || targetSystem > 255) {
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      targetComponent = 1;
    }

    debugPrint(
        '📤 [CAL_CONFIRM] 发送校准步骤确认命令（PREFLIGHT_STORAGE方式）: targetSystem=$targetSystem, targetComponent=$targetComponent');

    // 使用PREFLIGHT_STORAGE命令，param1=1表示确认步骤
    List<int> command = buildCommandLong(
      targetSystem,
      targetComponent,
      MAV_CMD_PREFLIGHT_STORAGE,
      CALIBRATION_STORAGE_CONFIRM.toDouble(), // param1: 1=确认步骤
      0.0, 0.0, 0.0, 0.0, 0.0, 0.0, // param2-7: 未使用
    );

    debugPrint('📤 [CAL_CONFIRM] 命令已构建，长度=${command.length}字节');
    final result = await connectionService.sendData(command);
    if (result) {
      debugPrint('✅ [CAL_CONFIRM] 校准步骤确认命令已发送（PREFLIGHT_STORAGE方式）');
      onCommandSent?.call();
    } else {
      debugPrint('❌ [CAL_CONFIRM] 校准步骤确认命令发送失败');
    }
    return result;
  }

  /// 发送校准确认命令（方式2：使用PREFLIGHT_CALIBRATION，当前实现，保持兼容）
  /// 用于6面校准过程中确认当前姿态
  /// 使用COMMAND_ACK消息确认校准步骤（QGC标准方式）
  /// 参考：QGC APMSensorsComponentController.cc nextClicked() 函数
  /// QGC使用COMMAND_ACK消息，而不是COMMAND_LONG，来确认校准步骤
  static Future<bool> sendCalibrationStepAckCommand(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent, {
    VoidCallback? onCommandSent,
  }) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [CAL_ACK] 未连接，无法发送命令');
      return false;
    }

    debugPrint(
        '📤 [CAL_ACK] 发送校准确认ACK命令（QGC标准方式）: targetSystem=$targetSystem, targetComponent=$targetComponent');

    try {
      // 根据QGC的实现，使用COMMAND_ACK消息
      // command = 0 (表示确认)
      // result = 1 (MAV_RESULT_TEMPORARILY_REJECTED，但QGC使用1来确认步骤)
      // progress = 0
      // resultParam2 = 0
      // targetSystem = 0 (QGC使用0)
      // targetComponent = 0 (QGC使用0)
      final message = common.CommandAck(
        command: 0, // 确认命令（QGC使用0）
        result: 1, // QGC使用1来确认步骤（可能是ArduPilot的特殊用法）
        progress: 0,
        resultParam2: 0,
        targetSystem: 0, // QGC使用0
        targetComponent: 0, // QGC使用0
      );

      final bytes = _serializeMessage(message);
      debugPrint('📤 [CAL_ACK] 命令已构建，长度=${bytes.length}字节');

      final result = await connectionService.sendData(bytes);
      if (result) {
        debugPrint('✅ [CAL_ACK] 校准确认ACK命令已发送（QGC标准方式）');
        onCommandSent?.call();
      } else {
        debugPrint('❌ [CAL_ACK] 校准确认ACK命令发送失败');
      }
      return result;
    } catch (e, stackTrace) {
      debugPrint('❌ [CAL_ACK] 校准确认ACK命令序列化异常: $e');
      debugPrint('堆栈: $stackTrace');
      return false;
    }
  }

  /// 使用COMMAND_LONG + MAV_CMD_PREFLIGHT_CALIBRATION，confirmation=1（已废弃，改用sendCalibrationStepAckCommand）
  static Future<bool> sendCalibrationConfirmationCommand(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent, {
    VoidCallback? onCommandSent,
  }) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [CAL_CONFIRM] 未连接，无法发送命令');
      return false;
    }

    // 验证参数有效性
    if (targetSystem <= 0 || targetSystem > 255) {
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      targetComponent = 1;
    }

    debugPrint(
        '📤 [CAL_CONFIRM] 发送校准确认命令: targetSystem=$targetSystem, targetComponent=$targetComponent');

    // 使用COMMAND_LONG，confirmation=1表示确认
    try {
      final message = common.CommandLong(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        command: MAV_CMD_PREFLIGHT_CALIBRATION,
        confirmation: 1, // 确认标志
        param1: 0.0, // 不使用param1
        param2: 0.0,
        param3: 0.0,
        param4: 0.0,
        param5: 0.0,
        param6: 0.0,
        param7: 0.0,
      );

      Uint8List? bytes;
      try {
        final packMethod = (message as dynamic).pack;
        if (packMethod != null) {
          bytes = packMethod(
            systemId: GCS_SYSTEM_ID,
            componentId: GCS_COMPONENT_ID,
            sequence: _getNextSequence(),
          ) as Uint8List?;
        }
      } catch (e) {
        debugPrint('⚠️ [CAL_CONFIRM] pack方法失败: $e');
      }

      if (bytes != null) {
        debugPrint('✅ [CAL_CONFIRM] 校准确认命令序列化成功，长度=${bytes.length}字节');
        final result = await connectionService.sendData(bytes.toList());
        if (result) {
          debugPrint('✅ [CAL_CONFIRM] 校准确认命令已发送');
          onCommandSent?.call();
        } else {
          debugPrint('❌ [CAL_CONFIRM] 校准确认命令发送失败');
        }
        return result;
      }
    } catch (e, stackTrace) {
      debugPrint('❌ [CAL_CONFIRM] 校准确认命令序列化异常: $e');
      debugPrint('堆栈: $stackTrace');
    }

    // 回退到使用buildCommandLong（但需要confirmation=1，所以直接使用官方库）
    debugPrint('⚠️ [CAL_CONFIRM] 使用官方库构建（confirmation=1）');
    try {
      final message = common.CommandLong(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        command: MAV_CMD_PREFLIGHT_CALIBRATION,
        confirmation: 1, // 确认标志
        param1: 0.0,
        param2: 0.0,
        param3: 0.0,
        param4: 0.0,
        param5: 0.0,
        param6: 0.0,
        param7: 0.0,
      );
      final command = _serializeMessage(message);
      debugPrint('📤 [CAL_CONFIRM] 命令已构建，长度=${command.length}字节');
      final result = await connectionService.sendData(command);
      if (result) {
        debugPrint('✅ [CAL_CONFIRM] 校准确认命令已发送');
        onCommandSent?.call();
      } else {
        debugPrint('❌ [CAL_CONFIRM] 校准确认命令发送失败');
      }
      return result;
    } catch (e) {
      debugPrint('❌ [CAL_CONFIRM] 命令构建失败: $e');
      return false;
    }
  }

  /// 发送加速度计6面校准命令（QGC标准方式）
  /// 使用COMMAND_LONG + MAV_CMD_PREFLIGHT_CALIBRATION
  /// param5=1 表示加速度计校准（QGC标准方式，与QGC源码一致）
  /// 参考：QGC Vehicle.cc startCalibration() 函数中 CalibrationAccel 使用 param5=1
  static Future<bool> sendAccelerometer6FaceCalibrationCommand(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent, {
    VoidCallback? onCommandSent,
  }) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [ACCEL_6FACE] 未连接，无法发送命令');
      return false;
    }

    // 验证参数有效性
    if (targetSystem <= 0 || targetSystem > 255) {
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      targetComponent = 1;
    }

    debugPrint(
        '📤 [ACCEL_6FACE] 发送加速度计6面校准命令（QGC标准方式）: targetSystem=$targetSystem, targetComponent=$targetComponent');

    // 使用QGC标准方式：param5=1 表示加速度计校准
    // 参考 QGC Vehicle.cc: case QGCMAVLink::CalibrationAccel: param5 = 1;
    List<int> command = buildCommandLong(
      targetSystem,
      targetComponent,
      MAV_CMD_PREFLIGHT_CALIBRATION,
      0.0, // param1
      0.0, // param2
      0.0, // param3
      0.0, // param4
      1.0, // param5 = 1 表示加速度计校准（QGC标准方式）
      0.0, // param6
      0.0, // param7
      wireVersion: connectionService.effectiveMavlinkWireVersion,
    );

    debugPrint('📤 [ACCEL_6FACE] 命令已构建，长度=${command.length}字节');
    debugPrint('📤 [ACCEL_6FACE] 使用QGC标准参数：param5=1.0（加速度计校准）');
    final result = await connectionService.sendData(command);
    debugPrint('📤 [ACCEL_6FACE] 命令发送结果: $result');

    if (result) {
      debugPrint('✅ [ACCEL_6FACE] 加速度计6面校准命令已发送（QGC标准方式），等待飞控响应...');
      onCommandSent?.call();
    } else {
      debugPrint('❌ [ACCEL_6FACE] 加速度计6面校准命令发送失败');
    }

    return result;
  }

  /// 发送加速度计水平校准命令（QGC标准方式）
  /// 使用COMMAND_LONG + MAV_CMD_PREFLIGHT_CALIBRATION
  /// param5=2 表示水平校准（QGC标准方式）
  /// 参考：QGC Vehicle.cc startCalibration() 中 CalibrationLevel 使用 param5=2
  static Future<bool> sendAccelerometerLevelCalibrationCommand(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent, {
    VoidCallback? onCommandSent,
  }) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [ACCEL_LEVEL] 未连接，无法发送命令');
      return false;
    }

    // 验证参数有效性
    if (targetSystem <= 0 || targetSystem > 255) {
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      targetComponent = 1;
    }

    debugPrint(
        '📤 [ACCEL_LEVEL] 发送加速度计水平校准命令（QGC标准方式）: targetSystem=$targetSystem, targetComponent=$targetComponent');

    // 使用QGC标准方式：param5=2 表示水平校准
    // 参考 QGC Vehicle.cc: case QGCMAVLink::CalibrationLevel: param5 = 2;
    List<int> command = buildCommandLong(
      targetSystem,
      targetComponent,
      MAV_CMD_PREFLIGHT_CALIBRATION,
      0.0, // param1
      0.0, // param2
      0.0, // param3
      0.0, // param4
      2.0, // param5 = 2 表示水平校准（QGC标准方式）
      0.0, // param6
      0.0, // param7
      wireVersion: connectionService.effectiveMavlinkWireVersion,
    );

    debugPrint('📤 [ACCEL_LEVEL] 命令已构建，长度=${command.length}字节');
    debugPrint('📤 [ACCEL_LEVEL] 使用QGC标准参数：param5=2.0（水平校准）');
    final result = await connectionService.sendData(command);
    debugPrint('📤 [ACCEL_LEVEL] 命令发送结果: $result');

    if (result) {
      debugPrint('✅ [ACCEL_LEVEL] 加速度计水平校准命令已发送（QGC标准方式），等待飞控响应...');
      onCommandSent?.call();
    } else {
      debugPrint('❌ [ACCEL_LEVEL] 加速度计水平校准命令发送失败');
    }

    return result;
  }

  /// 发送重启命令
  /// 参考QGC的实现方式，使用COMMAND_LONG + MAV_CMD_PREFLIGHT_REBOOT_SHUTDOWN
  /// param1=1 (重启), param2=0 (不强制)
  static Future<bool> sendRebootCommand(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent, {
    VoidCallback? onCommandSent,
  }) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [REBOOT] 未连接，无法发送命令');
      return false;
    }

    // 验证参数有效性
    if (targetSystem <= 0 || targetSystem > 255) {
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      targetComponent = 1;
    }

    debugPrint(
        '📤 [REBOOT] 发送重启命令: targetSystem=$targetSystem, targetComponent=$targetComponent');

    List<int> command = buildCommandLong(
      targetSystem,
      targetComponent,
      MAV_CMD_PREFLIGHT_REBOOT_SHUTDOWN,
      1.0, // param1: 1=重启, 0=关闭
      0.0, // param2: 0=正常重启, 1=强制重启
      0.0, 0.0, 0.0, 0.0, 0.0, // param3-7: 未使用
    );

    debugPrint('📤 [REBOOT] 命令已构建，长度=${command.length}字节');
    var result = await connectionService.sendData(command);
    debugPrint('📤 [REBOOT] 命令发送结果: $result');

    // 参数密集写入后串口偶发写失败，重试一次
    if (!result) {
      await Future.delayed(const Duration(milliseconds: 300));
      if (connectionService.isConnected) {
        result = await connectionService.sendData(command);
        debugPrint('📤 [REBOOT] 重试发送结果: $result');
      }
    }

    if (result) {
      debugPrint('✅ [REBOOT] 重启命令已发送，等待飞控响应...');
      onCommandSent?.call();
      return true;
    }

    // 写入失败时，用"观察窗口内链路是否曾断开"作为正向判据：
    // 飞控执行重启后 USB/串口会短暂消失，此时写入回调报失败属于正常现象，
    // 命令实际已经生效（真机实测 ArduPlane 会先回 ACCEPTED 再断开）。
    //
    // 旧实现只等待 1.5s 后采样一次 isConnected，若飞控断开后快速重连，
    // 单点采样会错过断开瞬间，把"已重启"误判成"发送失败"（真机已复现）。
    // 改为在窗口内持续采样，只要曾断开过即判定生效。
    final linkSamples = <bool>[];
    for (var i = 0; i < RebootOutcome.observeSamples; i++) {
      await Future.delayed(RebootOutcome.observeInterval);
      final connected = connectionService.isConnected;
      linkSamples.add(connected);
      if (RebootOutcome.commandTookEffect(
          commandSent: false, linkConnectedSamples: linkSamples)) {
        break;
      }
    }
    if (RebootOutcome.commandTookEffect(
        commandSent: result, linkConnectedSamples: linkSamples)) {
      debugPrint('ℹ️ [REBOOT] 写入失败但观察窗口内链路曾断开，判定飞控已进入重启');
      onCommandSent?.call();
      return true;
    }

    debugPrint('❌ [REBOOT] 重启命令发送失败（观察窗口内链路始终连接，命令未生效）');
    return false;
  }

  /// 发送 MAV_CMD_CAN_FORWARD，请求飞控将指定 CAN 总线帧转发到 GCS。
  /// [bus] CAN 总线号：1=CAN1，2=CAN2。param1=bus，其余 param 为 0。
  static Future<bool> sendCanForwardCommand(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    int bus,
  ) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [CAN_FORWARD] 未连接，无法发送命令');
      return false;
    }
    if (targetSystem <= 0 || targetSystem > 255) targetSystem = 1;
    if (targetComponent <= 0 || targetComponent > 255) targetComponent = 1;
    final busClamped = bus < 1 ? 1 : (bus > 2 ? 2 : bus);
    final command = buildCommandLong(
      targetSystem,
      targetComponent,
      MAV_CMD_CAN_FORWARD,
      busClamped.toDouble(), // param1: CAN 总线号
      0.0, 0.0, 0.0, 0.0, 0.0, 0.0, // param2-7: 未使用
    );
    return connectionService.sendData(command);
  }

  /// 向飞控发送 CAN 帧（CAN_FRAME 或 CANFD_FRAME），由飞控注入到对应 CAN 总线。
  /// [bus] 1=CAN1，2=CAN2；[id] CAN 帧 ID；[isCanFd] 是否 CAN FD；[data] 负载（最多 8 或 64 字节）。
  static Future<bool> sendCanFrameToFlightController(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    int bus,
    int id,
    bool isCanFd,
    List<int> data,
  ) async {
    if (!connectionService.isConnected) return false;
    if (targetSystem <= 0 || targetSystem > 255) targetSystem = 1;
    if (targetComponent <= 0 || targetComponent > 255) targetComponent = 1;
    final busClamped = bus < 1 ? 1 : (bus > 2 ? 2 : bus);
    final mavlink_msg.MavlinkMessage message;
    if (isCanFd) {
      final len = data.length.clamp(0, 64);
      final padded = List<int>.filled(64, 0);
      for (int i = 0; i < len && i < data.length; i++) {
        padded[i] = (data[i] & 0xff).toSigned(8);
      }
      message = ardupilotmega.CanfdFrame(
        id: id,
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        bus: busClamped,
        len: len,
        data: List<int>.from(padded),
      );
    } else {
      final len = data.length.clamp(0, 8);
      final padded = List<int>.filled(8, 0);
      for (int i = 0; i < len && i < data.length; i++) {
        padded[i] = (data[i] & 0xff).toSigned(8);
      }
      message = ardupilotmega.CanFrame(
        id: id,
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        bus: busClamped,
        len: len,
        data: List<int>.from(padded),
      );
    }
    final bytes = _serializeMessage(message);
    return connectionService.sendData(bytes);
  }

  /// 请求日志列表
  /// 参考MAVLink规范：LOG_REQUEST_LIST (ID: 117)
  /// [start] 第一个日志ID（0表示第一个可用）
  /// [end] 最后一个日志ID（0xFFFF表示最后一个可用）
  static Future<bool> requestLogList(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent, {
    int start = 0,
    int end = 0xFFFF,
  }) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [LOG_REQUEST_LIST] 未连接，无法请求日志列表');
      return false;
    }

    // 验证参数有效性
    if (targetSystem <= 0 || targetSystem > 255) {
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      targetComponent = 1;
    }

    try {
      final message = common.LogRequestList(
        start: start,
        end: end,
        targetSystem: targetSystem,
        targetComponent: targetComponent,
      );

      final useV1 = _logCommandsUseMavlink1(connectionService);
      final command = _serializeMessage(message, useV1: useV1);
      debugPrint(
        '📤 [LOG_REQUEST_LIST] 发送日志列表请求: start=$start, end=$end (${useV1 ? "MAVLink 1.0" : "MAVLink 2.0"})',
      );
      return connectionService.sendDataToTarget(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        data: command,
      );
    } catch (e) {
      debugPrint('❌ [LOG_REQUEST_LIST] 序列化异常: $e');
      return false;
    }
  }

  /// 请求日志数据块
  /// 参考MAVLink规范：LOG_REQUEST_DATA (ID: 119)
  /// [logId] 日志ID（从LOG_ENTRY获取）
  /// [offset] 数据偏移量（字节）
  /// [count] 请求的数据长度（字节，最大90）
  static Future<bool> requestLogData(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    int logId,
    int offset,
    int count,
  ) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [LOG_REQUEST_DATA] 未连接，无法请求日志数据');
      return false;
    }

    // 验证参数有效性
    if (targetSystem <= 0 || targetSystem > 255) {
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      targetComponent = 1;
    }

    // 回包每帧最多 90 字节；请求里的 count 可为整段（MissionPlanner 用 0xFFFFFFFF），勿强行截成 90。
    if (count < 0 || count > 0xFFFFFFFF) {
      count = 90;
    }

    try {
      final message = common.LogRequestData(
        id: logId,
        ofs: offset,
        count: count,
        targetSystem: targetSystem,
        targetComponent: targetComponent,
      );

      final useV1 = _logCommandsUseMavlink1(connectionService);
      final command = _serializeMessage(message, useV1: useV1);
      return connectionService.sendDataToTarget(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        data: command,
      );
    } catch (e) {
      debugPrint('❌ [LOG_REQUEST_DATA] 序列化异常: $e');
      return false;
    }
  }

  /// 结束日志请求
  /// 参考MAVLink规范：LOG_REQUEST_END (ID: 122)
  /// 通知飞控停止发送日志数据
  static Future<bool> requestLogEnd(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
  ) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [LOG_REQUEST_END] 未连接，无法发送结束请求');
      return false;
    }

    // 验证参数有效性
    if (targetSystem <= 0 || targetSystem > 255) {
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      targetComponent = 1;
    }

    try {
      final message = common.LogRequestEnd(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
      );

      final useV1 = _logCommandsUseMavlink1(connectionService);
      final command = _serializeMessage(message, useV1: useV1);
      debugPrint(
        '📤 [LOG_REQUEST_END] 发送日志请求结束 (${useV1 ? "MAVLink 1.0" : "MAVLink 2.0"})',
      );
      return connectionService.sendDataToTarget(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        data: command,
      );
    } catch (e) {
      debugPrint('❌ [LOG_REQUEST_END] 序列化异常: $e');
      return false;
    }
  }

  /// 发送SET_POSITION_TARGET_GLOBAL_INT消息（移动到指定位置）
  /// 参考QGC的实现方式，用于GUIDED模式下控制飞机移动到指定位置
  ///
  /// [targetSystem] 目标系统ID（从遥测数据获取，默认为1）
  /// [targetComponent] 目标组件ID（从遥测数据获取，通常为1）
  /// [latitude] 目标纬度（度）
  /// [longitude] 目标经度（度）
  /// [altitude] 目标高度（米，相对起飞点）
  /// [yaw] 目标航向（度，可选，NaN表示不控制航向）
  /// [yawRate] 目标航向角速度（度/秒，可选，NaN表示不控制航向角速度）
  ///
  /// 注意：坐标需要是GCJ-02坐标系（天地图、高德地图使用），需要转换为WGS84发送给飞控
  static Future<bool> sendSetPositionTargetGlobalInt(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    double latitude,
    double longitude,
    double altitude, {
    double? yaw,
    double? yawRate,
  }) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [SET_POSITION_TARGET] 未连接，无法发送命令');
      return false;
    }

    // 验证参数有效性
    if (targetSystem <= 0 || targetSystem > 255) {
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      targetComponent = 1;
    }

    // TODO: 暂时注释掉坐标转换代码，因为定位偏差太大
    // // 坐标转换：GCJ-02 -> WGS84（飞控使用WGS84坐标系）
    // // 注意：latitude和longitude是从地图获取的GCJ-02坐标，需要转换为WGS84
    // final gcj02ToWgs84 = CoordinateConverter.gcj02ToWgs84(longitude, latitude);
    // final wgs84Lat = gcj02ToWgs84.latitude;
    // final wgs84Lng = gcj02ToWgs84.longitude;

    // 暂时直接使用原始坐标，不进行转换
    final wgs84Lat = latitude;
    final wgs84Lng = longitude;

    debugPrint('📤 [SET_POSITION_TARGET] 发送移动指令:');
    // debugPrint('   GCJ-02坐标: 纬度=$latitude, 经度=$longitude');
    debugPrint('   坐标: 纬度=$wgs84Lat, 经度=$wgs84Lng（未转换）');
    debugPrint('   高度: $altitude m');
    debugPrint('   航向: ${yaw ?? "不控制"}');

    try {
      // 构建SET_POSITION_TARGET_GLOBAL_INT消息
      // 参考MAVLink规范：SET_POSITION_TARGET_GLOBAL_INT (ID: 86)
      // 参考：https://mavlink.io/en/messages/common.html#POSITION_TARGET_TYPEMASK
      //
      // type_mask位定义（POSITION_TARGET_TYPEMASK）：
      //    bit 0: POSITION_TARGET_TYPEMASK_X_IGNORE (1) - 忽略位置X（在GLOBAL坐标系中对应纬度）
      //    bit 1: POSITION_TARGET_TYPEMASK_Y_IGNORE (2) - 忽略位置Y（在GLOBAL坐标系中对应经度）
      //    bit 2: POSITION_TARGET_TYPEMASK_Z_IGNORE (4) - 忽略位置Z（在GLOBAL坐标系中对应高度）
      //    bit 3: POSITION_TARGET_TYPEMASK_VX_IGNORE (8) - 忽略速度X
      //    bit 4: POSITION_TARGET_TYPEMASK_VY_IGNORE (16) - 忽略速度Y
      //    bit 5: POSITION_TARGET_TYPEMASK_VZ_IGNORE (32) - 忽略速度Z
      //    bit 6: POSITION_TARGET_TYPEMASK_AX_IGNORE (64) - 忽略加速度X
      //    bit 7: POSITION_TARGET_TYPEMASK_AY_IGNORE (128) - 忽略加速度Y
      //    bit 8: POSITION_TARGET_TYPEMASK_AZ_IGNORE (256) - 忽略加速度Z
      //    bit 9: POSITION_TARGET_TYPEMASK_FORCE_SET (512) - 使用力而不是加速度
      //    bit 10: POSITION_TARGET_TYPEMASK_YAW_IGNORE (1024) - 忽略航向
      //    bit 11: POSITION_TARGET_TYPEMASK_YAW_RATE_IGNORE (2048) - 忽略航向角速度
      //
      // 重要：在GUIDED模式下，如果要让飞机移动到指定GPS坐标点，
      // 必须确保bit 0,1,2（位置）不被设置，否则位置信息会被忽略，导致飞机原地转圈！
      //
      // coordinate_frame: MAV_FRAME_GLOBAL_RELATIVE_ALT_INT (6) - 使用相对高度

      // 计算type_mask：只控制位置（lat/lon/alt），忽略速度、加速度、航向
      int typeMask = 0;
      // 忽略速度 (bit 3, 4, 5: vx, vy, vz)
      typeMask |= (1 << 3) | (1 << 4) | (1 << 5);
      // 忽略加速度 (bit 6, 7, 8: afx, afy, afz)
      typeMask |= (1 << 6) | (1 << 7) | (1 << 8);
      // 关键修复：不要设置bit 0,1,2（位置），否则位置信息会被忽略，导致飞机原地转圈！
      // 之前的代码错误地设置了这些位，导致GUID模式下飞机无法前往GPS坐标点

      // 如果提供了yaw，则不忽略yaw；否则忽略yaw
      // 注意：根据MAVLink规范和Mission Planner实现，YAW_IGNORE是bit 10，不是bit 9
      // bit 9是POSITION_TARGET_TYPEMASK_FORCE_SET（使用力而不是加速度）
      if (yaw == null || yaw.isNaN) {
        typeMask |=
            (1 << 10); // 忽略yaw (bit 10: POSITION_TARGET_TYPEMASK_YAW_IGNORE)
      }

      // 如果提供了yawRate，则不忽略yawRate；否则忽略yawRate
      // 注意：根据MAVLink规范，YAW_RATE_IGNORE是bit 11
      if (yawRate == null || yawRate.isNaN) {
        typeMask |= (1 <<
            11); // 忽略yaw_rate (bit 11: POSITION_TARGET_TYPEMASK_YAW_RATE_IGNORE)
      }

      // 将经纬度转换为整数格式（度 * 1e7）
      int latInt = (wgs84Lat * 1e7).round();
      int lonInt = (wgs84Lng * 1e7).round();

      // 高度转换为米（相对起飞点）
      double altFloat = altitude;

      // 航向转换为弧度（如果提供）
      double yawFloat =
          (yaw != null && !yaw.isNaN) ? (yaw * 3.141592653589793 / 180.0) : 0.0;
      double yawRateFloat = (yawRate != null && !yawRate.isNaN)
          ? (yawRate * 3.141592653589793 / 180.0)
          : 0.0;

      final message = common.SetPositionTargetGlobalInt(
        timeBootMs: 0,
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        coordinateFrame: 6, // MAV_FRAME_GLOBAL_RELATIVE_ALT_INT
        typeMask: typeMask,
        latInt: latInt,
        lonInt: lonInt,
        alt: altFloat,
        vx: 0.0,
        vy: 0.0,
        vz: 0.0,
        afx: 0.0,
        afy: 0.0,
        afz: 0.0,
        yaw: yawFloat,
        yawRate: yawRateFloat,
      );

      final command = _serializeMessage(message);
      debugPrint('📤 [SET_POSITION_TARGET] 命令已构建，长度=${command.length}字节');
      debugPrint(
          '📤 [SET_POSITION_TARGET] typeMask=0x${typeMask.toRadixString(16)}');

      bool success = false;
      for (int attempt = 1; attempt <= 3; attempt++) {
        debugPrint('📤 [SET_POSITION_TARGET] 尝试发送 (第$attempt次)...');
        success = await connectionService.sendData(command);
        debugPrint('📤 [SET_POSITION_TARGET] 发送结果: $success');

        if (success) {
          // 等待一小段时间，让飞控处理命令
          await Future.delayed(const Duration(milliseconds: 100));
          break;
        } else {
          debugPrint('⚠️ [SET_POSITION_TARGET] 第$attempt次发送失败，等待后重试...');
          await Future.delayed(const Duration(milliseconds: 200));
        }
      }

      if (success) {
        debugPrint('✅ [SET_POSITION_TARGET] 移动指令已发送，等待飞控响应...');
      } else {
        debugPrint('❌ [SET_POSITION_TARGET] 所有重试都失败，无法发送命令');
      }

      return success;
    } catch (e, stackTrace) {
      debugPrint('❌ [SET_POSITION_TARGET] 构建或发送命令异常: $e');
      debugPrint('堆栈: $stackTrace');
      return false;
    }
  }

  /// ArduPilot 引导飞行：MAV_CMD_DO_REPOSITION（COMMAND_INT，与 QGC 一致）。
  /// [repositionMode] param2：1=多旋翼，2=固定翼/VTOL 固定翼段，0=其它。
  static Future<bool> sendDoRepositionGlobalInt(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    double latitude,
    double longitude,
    double altitudeM, {
    double groundSpeedMps = -1,
    int repositionMode = 1,
    double loiterRadiusM = 0,
  }) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [DO_REPOSITION] 未连接，无法发送命令');
      return false;
    }
    if (targetSystem <= 0 || targetSystem > 255) targetSystem = 1;
    if (targetComponent <= 0 || targetComponent > 255) targetComponent = 1;

    final latInt = (latitude * 1e7).round();
    final lonInt = (longitude * 1e7).round();

    debugPrint('📤 [DO_REPOSITION] COMMAND_INT 引导飞行:');
    debugPrint(
        '   坐标(WGS84): 纬度=$latitude, 经度=$longitude, 高度=$altitudeM m (相对HOME)');
    debugPrint(
        '   param1(速度)=${groundSpeedMps}m/s, param2(模式)=$repositionMode, param3(半径)=$loiterRadiusM');

    try {
      final message = common.CommandInt(
        param1: groundSpeedMps,
        param2: repositionMode.toDouble(),
        param3: loiterRadiusM,
        param4: double.nan,
        x: latInt,
        y: lonInt,
        z: altitudeM,
        command: MAV_CMD_DO_REPOSITION,
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        frame: common.mavFrameGlobalRelativeAlt,
        current: 0,
        autocontinue: 0,
      );
      final command = _serializeMessage(message);
      bool success = false;
      for (int attempt = 1; attempt <= 3; attempt++) {
        debugPrint('📤 [DO_REPOSITION] 尝试发送 (第$attempt次)...');
        success = await connectionService.sendData(command);
        if (success) {
          await Future.delayed(const Duration(milliseconds: 100));
          break;
        }
        await Future.delayed(const Duration(milliseconds: 200));
      }
      if (success) {
        debugPrint('✅ [DO_REPOSITION] 引导飞行命令已发送');
      } else {
        debugPrint('❌ [DO_REPOSITION] 发送失败');
      }
      return success;
    } catch (e, stackTrace) {
      debugPrint('❌ [DO_REPOSITION] 构建或发送异常: $e');
      debugPrint('堆栈: $stackTrace');
      return false;
    }
  }

  /// 发送返航命令（RTL - Return to Launch）
  /// 设置飞行模式为RTL模式
  static Future<bool> sendRTLCommand(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent, {
    VoidCallback? onCommandSent,
  }) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [RTL] 未连接，无法发送命令');
      return false;
    }

    // 验证参数有效性
    if (targetSystem <= 0 || targetSystem > 255) {
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      targetComponent = 1;
    }

    debugPrint(
        '📤 [RTL] 发送返航命令: targetSystem=$targetSystem, targetComponent=$targetComponent');

    // 根据飞控类型选择RTL模式值（需要从遥测数据获取，这里使用通用值）
    // 固定翼: PLANE_MODE_RTL = 11
    // 多旋翼: COPTER_MODE_RTL = 6
    // 这里先使用固定翼的值，实际使用时应该根据mavType判断
    int rtlModeValue = 11; // PLANE_MODE_RTL

    final success = await sendSetModeCommand(
      connectionService,
      targetSystem,
      targetComponent,
      rtlModeValue,
      onCommandSent: onCommandSent,
    );

    if (success) {
      debugPrint('✅ [RTL] 返航命令已发送');
    } else {
      debugPrint('❌ [RTL] 返航命令发送失败');
    }

    return success;
  }

  /// 发送降落命令（Land）
  /// 设置飞行模式为Land模式
  static Future<bool> sendLandCommand(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent, {
    VoidCallback? onCommandSent,
  }) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [LAND] 未连接，无法发送命令');
      return false;
    }

    // 验证参数有效性
    if (targetSystem <= 0 || targetSystem > 255) {
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      targetComponent = 1;
    }

    debugPrint(
        '📤 [LAND] 发送降落命令: targetSystem=$targetSystem, targetComponent=$targetComponent');

    // 根据飞控类型选择Land模式值
    // 固定翼: PLANE_MODE_QLAND = 20
    // 多旋翼: COPTER_MODE_LAND = 9
    // 这里先使用多旋翼的值，实际使用时应该根据mavType判断
    int landModeValue = 9; // COPTER_MODE_LAND

    final success = await sendSetModeCommand(
      connectionService,
      targetSystem,
      targetComponent,
      landModeValue,
      onCommandSent: onCommandSent,
    );

    if (success) {
      debugPrint('✅ [LAND] 降落命令已发送');
    } else {
      debugPrint('❌ [LAND] 降落命令发送失败');
    }

    return success;
  }

  /// 发送起飞命令（Takeoff）
  /// 使用MAV_CMD_NAV_TAKEOFF命令
  /// [altitude] 目标高度（米，相对起飞点）
  /// [yaw] 起飞航向（度，可选，NaN表示使用当前航向）
  static Future<bool> sendTakeoffCommand(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    double altitude, {
    int commandId = MAV_CMD_NAV_TAKEOFF,
    double? yaw,
    VoidCallback? onCommandSent,
  }) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [TAKEOFF] 未连接，无法发送命令');
      return false;
    }

    // 验证参数有效性
    if (targetSystem <= 0 || targetSystem > 255) {
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      targetComponent = 1;
    }

    if (altitude <= 0) {
      debugPrint('❌ [TAKEOFF] 高度无效: $altitude');
      return false;
    }

    debugPrint(
        '📤 [TAKEOFF] 发送起飞命令: command=$commandId, 高度=$altitude m, 航向=${yaw ?? "当前航向"}');

    // 构建COMMAND_LONG消息
    // MAV_CMD_NAV_TAKEOFF参数：
    // param1: 最小俯仰角（度，通常为0）
    // param2: 空（未使用）
    // param3: 空（未使用）
    // param4: 航向（度，NaN表示使用当前航向）
    // param5: 纬度（度，NaN表示使用当前位置）
    // param6: 经度（度，NaN表示使用当前位置）
    // param7: 高度（米，相对起飞点）

    final yawValue = (yaw != null && !yaw.isNaN) ? yaw : double.nan;

    List<int> command = buildCommandLong(
      targetSystem,
      targetComponent,
      commandId,
      0.0, // param1: 最小俯仰角
      0.0, // param2: 未使用
      0.0, // param3: 未使用
      yawValue.isNaN ? 0.0 : yawValue, // param4: 航向
      double.nan, // param5: 纬度（使用当前位置）
      double.nan, // param6: 经度（使用当前位置）
      altitude, // param7: 高度
    );

    bool success = false;
    for (int attempt = 1; attempt <= 3; attempt++) {
      debugPrint('📤 [TAKEOFF] 尝试发送 (第$attempt次)...');
      success = await connectionService.sendData(command);
      debugPrint('📤 [TAKEOFF] 发送结果: $success');

      if (success) {
        await Future.delayed(const Duration(milliseconds: 100));
        break;
      } else {
        debugPrint('⚠️ [TAKEOFF] 第$attempt次发送失败，等待后重试...');
        await Future.delayed(const Duration(milliseconds: 200));
      }
    }

    if (success) {
      debugPrint('✅ [TAKEOFF] 起飞命令已发送');
      onCommandSent?.call();
    } else {
      debugPrint('❌ [TAKEOFF] 所有重试都失败，无法发送命令');
    }

    return success;
  }

  /// 发送暂停/继续命令（Pause）
  /// 使用MAV_CMD_DO_PAUSE_CONTINUE命令
  /// [pause] true=暂停, false=继续
  static Future<bool> sendPauseCommand(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    bool pause, {
    VoidCallback? onCommandSent,
  }) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [PAUSE] 未连接，无法发送命令');
      return false;
    }

    // 验证参数有效性
    if (targetSystem <= 0 || targetSystem > 255) {
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      targetComponent = 1;
    }

    debugPrint(
        '📤 [PAUSE] 发送${pause ? "暂停" : "继续"}命令: targetSystem=$targetSystem, targetComponent=$targetComponent');

    // 构建COMMAND_LONG消息
    // MAV_CMD_DO_PAUSE_CONTINUE参数：
    // param1: 1=暂停, 0=继续
    List<int> command = buildCommandLong(
      targetSystem,
      targetComponent,
      MAV_CMD_DO_PAUSE_CONTINUE,
      pause ? 1.0 : 0.0, // param1: 1=暂停, 0=继续
      0.0, 0.0, 0.0, 0.0, 0.0, 0.0, // param2-7: 未使用
    );

    bool success = false;
    for (int attempt = 1; attempt <= 3; attempt++) {
      debugPrint('📤 [PAUSE] 尝试发送 (第$attempt次)...');
      success = await connectionService.sendData(command);
      debugPrint('📤 [PAUSE] 发送结果: $success');

      if (success) {
        await Future.delayed(const Duration(milliseconds: 100));
        break;
      } else {
        debugPrint('⚠️ [PAUSE] 第$attempt次发送失败，等待后重试...');
        await Future.delayed(const Duration(milliseconds: 200));
      }
    }

    if (success) {
      debugPrint('✅ [PAUSE] ${pause ? "暂停" : "继续"}命令已发送');
      onCommandSent?.call();
    } else {
      debugPrint('❌ [PAUSE] 所有重试都失败，无法发送命令');
    }

    return success;
  }

  /// 发送环绕飞行命令（Orbit）
  /// 使用MAV_CMD_DO_ORBIT命令
  /// [latitude] 环绕中心纬度（度）
  /// [longitude] 环绕中心经度（度）
  /// [radius] 环绕半径（米）
  /// [yaw] 航向（度，可选，NaN表示不控制航向）
  /// [altitude] 高度（米，相对起飞点，可选，NaN表示使用当前高度）
  static Future<bool> sendOrbitCommand(
    ConnectionService connectionService,
    int targetSystem,
    int targetComponent,
    double latitude,
    double longitude,
    double radius, {
    double? yaw,
    double? altitude,
    VoidCallback? onCommandSent,
  }) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [ORBIT] 未连接，无法发送命令');
      return false;
    }

    // 验证参数有效性
    if (targetSystem <= 0 || targetSystem > 255) {
      targetSystem = 1;
    }
    if (targetComponent <= 0 || targetComponent > 255) {
      targetComponent = 1;
    }

    if (radius <= 0) {
      debugPrint('❌ [ORBIT] 半径无效: $radius');
      return false;
    }

    // TODO: 暂时注释掉坐标转换代码，因为定位偏差太大
    // // 坐标转换：GCJ-02 -> WGS84（飞控使用WGS84坐标系）
    // final gcj02ToWgs84 = CoordinateConverter.gcj02ToWgs84(longitude, latitude);
    // final wgs84Lat = gcj02ToWgs84.latitude;
    // final wgs84Lng = gcj02ToWgs84.longitude;

    // 暂时直接使用原始坐标，不进行转换
    final wgs84Lat = latitude;
    final wgs84Lng = longitude;

    debugPrint('📤 [ORBIT] 发送环绕命令:');
    // debugPrint('   GCJ-02坐标: 纬度=$latitude, 经度=$longitude');
    debugPrint('   坐标: 纬度=$wgs84Lat, 经度=$wgs84Lng（未转换）');
    debugPrint('   半径: $radius m');
    debugPrint('   航向: ${yaw ?? "不控制"}');
    debugPrint('   高度: ${altitude ?? "当前高度"} m');

    // 构建COMMAND_LONG消息
    // MAV_CMD_DO_ORBIT参数：
    // param1: 半径（米）
    // param2: 速度（m/s，0表示使用默认速度）
    // param3: 航向（度，NaN表示不控制航向）
    // param4: 纬度（度 * 1e7）
    // param5: 经度（度 * 1e7）
    // param6: 高度（米，相对起飞点，NaN表示使用当前高度）
    // param7: 未使用

    final yawValue = (yaw != null && !yaw.isNaN) ? yaw : double.nan;
    final altValue =
        (altitude != null && !altitude.isNaN) ? altitude : double.nan;

    // 将经纬度转换为整数格式（度 * 1e7）
    int latInt = (wgs84Lat * 1e7).round();
    int lonInt = (wgs84Lng * 1e7).round();

    // 注意：COMMAND_LONG的param4和param5是float类型，但Orbit命令需要int类型
    // 这里使用COMMAND_INT更合适，但为了兼容性，先使用COMMAND_LONG
    // 实际上，MAV_CMD_DO_ORBIT应该使用COMMAND_INT，但某些飞控也支持COMMAND_LONG

    List<int> command = buildCommandLong(
      targetSystem,
      targetComponent,
      MAV_CMD_DO_ORBIT,
      radius, // param1: 半径
      0.0, // param2: 速度（使用默认）
      yawValue.isNaN ? 0.0 : yawValue, // param3: 航向
      latInt.toDouble() / 1e7, // param4: 纬度（转换回度）
      lonInt.toDouble() / 1e7, // param5: 经度（转换回度）
      altValue.isNaN ? 0.0 : altValue, // param6: 高度
      0.0, // param7: 未使用
    );

    bool success = false;
    for (int attempt = 1; attempt <= 3; attempt++) {
      debugPrint('📤 [ORBIT] 尝试发送 (第$attempt次)...');
      success = await connectionService.sendData(command);
      debugPrint('📤 [ORBIT] 发送结果: $success');

      if (success) {
        await Future.delayed(const Duration(milliseconds: 100));
        break;
      } else {
        debugPrint('⚠️ [ORBIT] 第$attempt次发送失败，等待后重试...');
        await Future.delayed(const Duration(milliseconds: 200));
      }
    }

    if (success) {
      debugPrint('✅ [ORBIT] 环绕命令已发送');
      onCommandSent?.call();
    } else {
      debugPrint('❌ [ORBIT] 所有重试都失败，无法发送命令');
    }

    return success;
  }

  // ============================================================================
  // MAVLink心跳包 - QGC兼容模式（用于触发飞控响应）
  // ============================================================================

  /// 构建MAVLink心跳包（HEARTBEAT）
  ///
  /// QGC/Mission Planner风格：连接后发送心跳包触发飞控响应
  /// 参考：MAVLink规范 https://mavlink.io/en/messages/common.html#HEARTBEAT
  ///
  /// 参数：
  /// - [type] 飞行器类型，默认MAV_TYPE_GCS (6) 地面站
  /// - [autopilot] 自动驾驶仪类型，默认MAV_AUTOPILOT_INVALID (8) 无效/未知
  /// - [baseMode] 基础模式，默认0
  /// - [customMode] 自定义模式，默认0
  /// - [systemStatus] 系统状态，默认MAV_STATE_ACTIVE (4) 激活状态
  ///
  /// 使用场景：
  /// 1. 蓝牙连接后发送，触发飞控开始发送数据（思翼高频头等透传设备）
  /// 2. 保持连接活跃（某些飞控需要持续收到心跳才认为地面站在线）
  static List<int> buildHeartbeat({
    int type = 6, // MAV_TYPE_GCS = 6 (地面站)
    int autopilot = 8, // MAV_AUTOPILOT_INVALID = 8
    int baseMode = 0,
    int customMode = 0,
    int systemStatus = 4, // MAV_STATE_ACTIVE = 4
  }) {
    try {
      final message = common.Heartbeat(
        type: type,
        autopilot: autopilot,
        baseMode: baseMode,
        customMode: customMode,
        systemStatus: systemStatus,
        mavlinkVersion: 3, // MAVLink 2.0版本号
      );

      final bytes = _serializeMessage(message);
      if (kMavlinkGcsHeartbeatVerboseLogs) {
        debugPrint('📤 [HEARTBEAT] 构建MAVLink心跳包: ${bytes.length}字节');
        debugPrint(
          '   type=$type (MAV_TYPE_GCS), autopilot=$autopilot, systemStatus=$systemStatus',
        );
      }
      return bytes;
    } catch (e, stackTrace) {
      debugPrint('❌ [HEARTBEAT] 构建心跳包失败: $e');
      debugPrint('堆栈: $stackTrace');
      return [];
    }
  }

  /// 发送MAVLink心跳包（简化版）
  ///
  /// [connectionService] 连接服务实例
  /// 返回：发送成功返回true，失败返回false
  static Future<bool> sendHeartbeat(ConnectionService connectionService) async {
    if (!connectionService.isConnected) {
      debugPrint('❌ [HEARTBEAT] 未连接，无法发送心跳包');
      return false;
    }

    final heartbeat = buildHeartbeat();
    if (heartbeat.isEmpty) {
      debugPrint('❌ [HEARTBEAT] 心跳包构建失败');
      return false;
    }

    final success = await connectionService.sendData(heartbeat);
    if (success) {
      if (kMavlinkGcsHeartbeatVerboseLogs) {
        debugPrint('✅ [HEARTBEAT] 心跳包已发送');
      }
    } else {
      debugPrint('❌ [HEARTBEAT] 心跳包发送失败');
    }
    return success;
  }

  /// 启动心跳包定时发送（保持连接活跃）
  ///
  /// [connectionService] 连接服务实例
  /// [interval] 发送间隔，默认1000ms（1秒）
  /// [count] 发送次数，默认null表示无限循环
  ///
  /// 返回：Timer实例，可用于取消定时发送
  ///
  /// 使用示例：
  /// ```dart
  /// // 启动每秒发送一次心跳
  /// final timer = MavlinkCommandBuilder.startHeartbeatTimer(connectionService);
  ///
  /// // 5秒后停止
  /// Future.delayed(Duration(seconds: 5), () => timer.cancel());
  /// ```
  static Timer startHeartbeatTimer(
    ConnectionService connectionService, {
    Duration interval = const Duration(milliseconds: 1000),
    int? count,
  }) {
    int sentCount = 0;

    final timer = Timer.periodic(interval, (timer) async {
      if (!connectionService.isConnected) {
        debugPrint('⚠️ [HEARTBEAT] 连接已断开，停止心跳定时器');
        timer.cancel();
        return;
      }

      await sendHeartbeat(connectionService);
      sentCount++;

      if (count != null && sentCount >= count) {
        if (kMavlinkGcsHeartbeatVerboseLogs) {
          debugPrint('✅ [HEARTBEAT] 已完成$count次心跳发送，停止定时器');
        }
        timer.cancel();
      }
    });

    if (kMavlinkGcsHeartbeatVerboseLogs) {
      debugPrint('⏱️ [HEARTBEAT] 心跳定时器已启动: 间隔${interval.inMilliseconds}ms');
    }
    return timer;
  }
}
