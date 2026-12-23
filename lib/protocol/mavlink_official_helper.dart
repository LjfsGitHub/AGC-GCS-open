/// MAVLink官方库辅助类
/// 使用NUS版本的dart_mavlink库进行消息序列化和反序列化
/// 参考QGC和MP地面站的实现方式
import 'package:flutter/foundation.dart';
import 'package:dart_mavlink/dialects/common.dart' as common;
import 'package:dart_mavlink/mavlink.dart' as mavlink;
import '../utils/app_text.dart';

/// MAVLink官方库辅助类
class MavlinkOfficialHelper {
  // 地面站系统ID和组件ID
  static const int GCS_SYSTEM_ID = 255;
  static const int GCS_COMPONENT_ID = 190; // MAV_COMP_ID_MISSIONPLANNER，与MP一致

  // 序列号（递增）
  static int _sequence = 0;

  /// 获取下一个序列号
  static int _getNextSequence() {
    _sequence = (_sequence + 1) % 256;
    return _sequence;
  }

  /// 序列化COMMAND_LONG消息
  /// 使用NUS版本的dart_mavlink库进行序列化（包括CRC）
  /// 返回字节数组，如果失败则返回null
  static Uint8List? serializeCommandLong(
    int targetSystem,
    int targetComponent,
    int command,
    double param1,
    double param2,
    double param3,
    double param4,
    double param5,
    double param6,
    double param7,
    int confirmation,
  ) {
    try {
      // 创建COMMAND_LONG消息
      final message = common.CommandLong(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
        command: command,
        confirmation: confirmation,
        param1: param1,
        param2: param2,
        param3: param3,
        param4: param4,
        param5: param5,
        param6: param6,
        param7: param7,
      );

      // 使用NUS版本的MavlinkFrame.v2()和serialize()方法（包括CRC）
      final frame = mavlink.MavlinkFrame.v2(
        _getNextSequence(),
        GCS_SYSTEM_ID,
        GCS_COMPONENT_ID,
        message,
      );
      final bytes = frame.serialize();
      if (bytes.isNotEmpty) {
        return bytes;
      }
      debugPrint('❌ [NUS官方库] COMMAND_LONG序列化返回空结果');
      return null;
    } catch (e, stackTrace) {
      debugPrint('❌ [NUS官方库] 序列化COMMAND_LONG异常: $e');
      debugPrint('堆栈: $stackTrace');
      return null;
    }
  }

  /// 序列化PARAM_REQUEST_LIST消息
  /// 使用NUS版本的dart_mavlink库进行序列化（包括CRC）
  static Uint8List? serializeParamRequestList(
    int targetSystem,
    int targetComponent,
  ) {
    try {
      final message = common.ParamRequestList(
        targetSystem: targetSystem,
        targetComponent: targetComponent,
      );

      // 使用NUS版本的MavlinkFrame.v2()和serialize()方法（包括CRC）
      final frame = mavlink.MavlinkFrame.v2(
        _getNextSequence(),
        GCS_SYSTEM_ID,
        GCS_COMPONENT_ID,
        message,
      );
      final bytes = frame.serialize();
      if (bytes.isNotEmpty) {
        return bytes;
      }
      debugPrint('❌ [NUS官方库] PARAM_REQUEST_LIST序列化返回空结果');
      return null;
    } catch (e) {
      debugPrint('❌ [NUS官方库] 序列化PARAM_REQUEST_LIST异常: $e');
      return null;
    }
  }

  /// 反序列化消息
  /// 根据消息ID反序列化payload
  ///
  /// ⚠️ 已废弃：推荐使用 MavlinkParser.parse() 解析完整帧，而不是手动解析payload
  /// 这个方法仅作为后备，用于不支持 MavlinkParser 的场景
  @Deprecated('使用 MavlinkParser.parse() 代替，该方法会自动解析完整帧并返回消息对象')
  static dynamic deserializeMessage(int messageId, Uint8List payload) {
    try {
      switch (messageId) {
        case 0: // HEARTBEAT
          return _deserializeHeartbeat(payload);
        case 1: // SYS_STATUS
          return _deserializeSysStatus(payload);
        case 30: // ATTITUDE
          return _deserializeAttitude(payload);
        case 33: // GLOBAL_POSITION_INT
          return _deserializeGlobalPositionInt(payload);
        case 74: // VFR_HUD
          return _deserializeVfrHud(payload);
        case 77: // COMMAND_ACK
        case 295: // COMMAND_ACK (扩展ID)
          return _deserializeCommandAck(payload);
        case 22: // PARAM_VALUE
          return _deserializeParamValue(payload);
        case 253: // STATUSTEXT
          return _deserializeStatusText(payload);
        default:
          debugPrint('⚠️ [官方库] 未处理的消息ID: $messageId');
          return null;
      }
    } catch (e, stackTrace) {
      debugPrint('❌ [官方库] 反序列化消息异常: $e');
      debugPrint('堆栈: $stackTrace');
      return null;
    }
  }

  /// 反序列化HEARTBEAT
  ///
  /// ⚠️ 已废弃：推荐使用 MavlinkParser.parse() 解析完整帧
  /// 这个方法包含复杂的手动解析逻辑，容易出错
  @Deprecated('使用 MavlinkParser.parse() 代替')
  static dynamic _deserializeHeartbeat(Uint8List payload) {
    try {
      debugPrint('🔍 [官方库] 开始反序列化HEARTBEAT，payload长度=${payload.length}字节');
      final payloadHex =
          payload.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ');
      debugPrint('📦 [官方库] HEARTBEAT payload (hex): $payloadHex');
      debugPrint(
          '📦 [官方库] HEARTBEAT payload (十进制): ${payload.map((b) => b.toString()).join(' ')}');

      // 注意：dart_mavlink库的Heartbeat类没有unpack/deserialize/fromBytes等静态方法
      // 这些方法是Type对象的方法（不是实例方法），所以无法通过类名调用
      // 官方库只能通过构造函数创建对象，需要手动解析payload字段
      debugPrint('🔍 [官方库] dart_mavlink库不支持直接反序列化，需要使用构造函数手动构造');

      // 尝试使用构造函数（如果支持）
      try {
        debugPrint('🔍 [官方库] 尝试使用Heartbeat构造函数');
        // 根据MAVLink协议，HEARTBEAT消息格式（MAVLink 2.0）：
        // offset 0: type (uint8_t)
        // offset 1: autopilot (uint8_t)
        // offset 2: base_mode (uint8_t)
        // offset 3-6: custom_mode (uint32_t, 小端序，4字节)
        // offset 7: system_status (uint8_t)
        // offset 8: mavlink_version (uint8_t)
        if (payload.length >= 9) {
          // 移除payload前导无效00填充，按官方偏移提取字段
          // 策略1：检测前4字节是否全为0（填充），如果是则跳过
          // 策略2：检测特殊格式（payload[0]是有效type，payload[1-3]是0，payload[4]是有效autopilot）
          bool hasPadding = false;

          // 策略1：前4字节全为0
          if (payload.length >= 9 &&
              payload[0] == 0 &&
              payload[1] == 0 &&
              payload[2] == 0 &&
              payload[3] == 0) {
            hasPadding = true;
          }

          // 策略2：特殊格式检测（改进：先尝试标准格式，如果autopilot校验失败再尝试特殊格式）
          // MAV_AUTOPILOT: 1=RESERVED, 3=ArduPilot(AP), 12=PX4；不可用 0x01 判断 AP，否则会把 AP(3) 误拒导致识别异常
          bool trySpecialFormat = false;
          const int mavAutopilotArdupilot = 3; // MAV_AUTOPILOT_ARDUPILOTMEGA
          if (!hasPadding &&
              payload.length >= 9 &&
              payload[0] >= 1 &&
              payload[0] <= 20 && // 有效type范围
              payload[1] == 0 &&
              payload[2] == 0 &&
              payload[3] == 0 &&
              payload[4] == mavAutopilotArdupilot) {
            // autopilot=3（ArduPilot）在 offset 4 的特殊格式
            final standardAutopilot = payload[1] & 0xFF;
            if (standardAutopilot != mavAutopilotArdupilot &&
                payload[4] == mavAutopilotArdupilot) {
              trySpecialFormat = true;
              debugPrint(
                  '🔍 [官方库] 标准格式autopilot=$standardAutopilot不是ArduPilot(3)，但payload[4]=3，尝试特殊格式');
            }
          }

          int baseOffset = hasPadding ? 4 : 0;

          if (payload.length >= 9) {
            int type, autopilot, baseMode, systemStatus, mavlinkVersion;
            int customMode;

            if (hasPadding) {
              // 移除填充后：type=payload[4], customMode=payload[5-8]（4字节，小端序）
              type = payload[4] & 0xFF;
              customMode = payload[5] |
                  (payload[6] << 8) |
                  (payload[7] << 16) |
                  (payload[8] << 24);
              // payload只有9字节，其他字段无法获取，使用默认值
              autopilot =
                  3; // MAV_AUTOPILOT_ARDUPILOTMEGA（ArduPilot），与 MAVLink 协议一致
              baseMode = 0;
              systemStatus = 0;
              mavlinkVersion = 0;
            } else if (trySpecialFormat) {
              // 特殊格式：type=payload[0], autopilot=payload[4], customMode=payload[5-8]
              type = payload[0] & 0xFF;
              autopilot = payload[4] & 0xFF;
              baseMode = 0; // 无法获取
              // customMode在offset 5-8（4字节，小端序）
              customMode = payload[5] |
                  (payload[6] << 8) |
                  (payload[7] << 16) |
                  (payload[8] << 24);
              systemStatus = 0; // 无法获取
              mavlinkVersion = 0; // 无法获取
              debugPrint(
                  '🔍 [官方库] 使用特殊格式解析: type=$type, autopilot=$autopilot, customMode=$customMode');
            } else {
              // 标准格式：type=payload[0], customMode=payload[3-6]
              type = payload[0] & 0xFF;
              autopilot = payload[1] & 0xFF;
              baseMode = payload[2] & 0xFF;
              // customMode在offset 3-6（4字节，小端序）
              customMode = payload[3] |
                  (payload[4] << 8) |
                  (payload[5] << 16) |
                  (payload[6] << 24);
              systemStatus = payload[7] & 0xFF;
              mavlinkVersion = payload[8] & 0xFF;
              debugPrint(
                  '🔍 [官方库] 使用标准格式解析: type=$type, autopilot=$autopilot, baseMode=$baseMode, customMode=$customMode');
            }

            // 接受 MAVLink 标准 MAV_AUTOPILOT 值：3=ArduPilot, 12=PX4, 0/1/2/4-20 等均为有效；不再用错误的 0x01 过滤导致 AP 被拒
            const int mavAutopilotArdupilotMega = 3;
            const int mavAutopilotPx4 = 12;
            final bool knownAutopilot =
                autopilot == mavAutopilotArdupilotMega ||
                    autopilot == mavAutopilotPx4 ||
                    (autopilot >= 0 &&
                        autopilot <= 20 &&
                        autopilot != 1); // 1=RESERVED 通常不用
            if (!knownAutopilot) {
              debugPrint(
                  '⚠️ [官方库] autopilot=$autopilot 非常见飞控类型(3=ArduPilot,12=PX4等)，仍继续解析');
            }

            debugPrint(
                '🔍 [官方库] 手动构造Heartbeat对象: hasPadding=$hasPadding, trySpecialFormat=$trySpecialFormat, baseOffset=$baseOffset');
            debugPrint(
                '🔍 [官方库] 字段解析: type=$type, autopilot=$autopilot, baseMode=$baseMode, customMode=$customMode (0x${customMode.toRadixString(16)}), systemStatus=$systemStatus, mavlinkVersion=$mavlinkVersion');

            // 尝试使用命名构造函数或普通构造函数
            try {
              final heartbeat = common.Heartbeat(
                type: type,
                autopilot: autopilot,
                baseMode: baseMode,
                customMode: customMode,
                systemStatus: systemStatus,
                mavlinkVersion: mavlinkVersion,
              );
              debugPrint('✅ [官方库] 使用构造函数创建Heartbeat成功');
              return heartbeat;
            } catch (e) {
              debugPrint('❌ [官方库] 使用构造函数创建Heartbeat失败: $e');
            }
          } else {
            debugPrint(
                '❌ [官方库] payload长度不足（考虑填充后）: ${payload.length} < ${baseOffset + 9}');
          }
        } else {
          debugPrint('❌ [官方库] payload长度不足: ${payload.length} < 9');
        }
      } catch (e) {
        debugPrint('❌ [官方库] 构造函数方法失败: $e');
      }

      debugPrint('❌ [官方库] 所有反序列化方法都失败');
      return null;
    } catch (e, stackTrace) {
      debugPrint('❌ [官方库] 反序列化HEARTBEAT异常: $e');
      debugPrint('堆栈: $stackTrace');
      return null;
    }
  }

  /// 反序列化SYS_STATUS
  static dynamic _deserializeSysStatus(Uint8List payload) {
    return _deserializeMessageType(common.SysStatus, payload, 'SYS_STATUS');
  }

  /// 反序列化ATTITUDE
  static dynamic _deserializeAttitude(Uint8List payload) {
    return _deserializeMessageType(common.Attitude, payload, 'ATTITUDE');
  }

  /// 反序列化GLOBAL_POSITION_INT
  static dynamic _deserializeGlobalPositionInt(Uint8List payload) {
    return _deserializeMessageType(
        common.GlobalPositionInt, payload, 'GLOBAL_POSITION_INT');
  }

  /// 反序列化VFR_HUD
  static dynamic _deserializeVfrHud(Uint8List payload) {
    return _deserializeMessageType(common.VfrHud, payload, 'VFR_HUD');
  }

  /// 反序列化COMMAND_ACK
  static dynamic _deserializeCommandAck(Uint8List payload) {
    return _deserializeMessageType(common.CommandAck, payload, 'COMMAND_ACK');
  }

  /// 反序列化PARAM_VALUE
  static dynamic _deserializeParamValue(Uint8List payload) {
    return _deserializeMessageType(common.ParamValue, payload, 'PARAM_VALUE');
  }

  /// 反序列化STATUSTEXT
  static dynamic _deserializeStatusText(Uint8List payload) {
    return _deserializeMessageType(common.Statustext, payload, 'STATUSTEXT');
  }

  /// 通用的反序列化方法
  static dynamic _deserializeMessageType(
      Type messageType, Uint8List payload, String typeName) {
    try {
      // 尝试不同的反序列化方法（使用动态调用）
      try {
        final unpackMethod = (messageType as dynamic).unpack;
        if (unpackMethod != null) {
          return unpackMethod(payload);
        }
      } catch (e) {}

      try {
        final deserializeMethod = (messageType as dynamic).deserialize;
        if (deserializeMethod != null) {
          return deserializeMethod(payload);
        }
      } catch (e) {}

      try {
        final fromBytesMethod = (messageType as dynamic).fromBytes;
        if (fromBytesMethod != null) {
          return fromBytesMethod(payload);
        }
      } catch (e) {}

      return null;
    } catch (e) {
      debugPrint('❌ [官方库] 反序列化$typeName异常: $e');
      return null;
    }
  }
}
