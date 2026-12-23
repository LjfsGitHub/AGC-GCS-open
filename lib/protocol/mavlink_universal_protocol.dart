/// MAVLink通用协议实现 - 完全移植自Android工程 MAVLinkUniversalProtocol.java
/// 参考：com.agc.groundcontrol.protocol.mavlink.MAVLinkUniversalProtocol
import 'package:flutter/foundation.dart';
import 'dart:typed_data';
import 'mavlink_protocol_base.dart';
import 'mavlink_data_decoder.dart';
import 'mavlink_constants.dart';

const bool _kDebugMavlinkUniversal = false;

void _mavlinkUniversalLog(String message) {
  if (kDebugMode && _kDebugMavlinkUniversal) {
    debugPrint(message);
  }
}

/// MAVLink通用协议实现类
/// 继承自MAVLinkProtocolBase，实现MAVLink 1.0和2.0协议解析
class MAVLinkUniversalProtocol extends MAVLinkProtocolBase {
  bool isMavlink2 = false;
  int packetIncompatibility = 0;
  int packetCompatibility = 0;
  final List<int> messageIdBuffer = [0, 0, 0, 0]; // MAVLink2 的 messageId 长度
  int messageIdIndex = 0;

  MAVLinkUniversalProtocol(MAVLinkDataDecoder decoder) : super(decoder);

  MAVLinkUniversalProtocol.withDecoder(MAVLinkDataDecoder decoder)
      : super.withDecoder(decoder);

  @override
  void process(int data) {
    switch (state) {
      case MavLinkState.idle:
        if (data == MAVLinkConstants.PACKET_MARKER_V2) {
          isMavlink2 = true;
          state = MavLinkState.length;
        } else if (data == MAVLinkConstants.PACKET_MARKER_V1) {
          isMavlink2 = false;
          state = MavLinkState.length;
        } else {
          resetState();
        }
        break;

      case MavLinkState.length:
        packetLength = data;
        _mavlinkUniversalLog(
            '🔍 [状态机] 读取packetLength: $packetLength (0x${data.toRadixString(16)})');
        if (isMavlink2) {
          state = MavLinkState.incompatibility;
        } else {
          state = MavLinkState.sequence;
        }
        break;

      case MavLinkState.incompatibility:
        if (isMavlink2) {
          packetIncompatibility = data;
          state = MavLinkState.compatibility;
        }
        break;

      case MavLinkState.compatibility:
        if (isMavlink2) {
          packetCompatibility = data;
          state = MavLinkState.sequence;
        }
        break;

      case MavLinkState.sequence:
        packetIndex = data;
        state = MavLinkState.systemId;
        break;

      case MavLinkState.systemId:
        systemId = data;
        state = MavLinkState.componentId;
        break;

      case MavLinkState.componentId:
        componentId = data;
        state = MavLinkState.messageId;
        messageIdIndex = 0; // 初始化 MAVLink2 的 messageId 索引
        break;

      case MavLinkState.messageId:
        if (isMavlink2) {
          messageIdBuffer[messageIdIndex++] = data;
          if (messageIdIndex >= 3) {
            // 小端序解析3字节messageId
            messageId = messageIdBuffer[0] |
                (messageIdBuffer[1] << 8) |
                (messageIdBuffer[2] << 16);
            state = MavLinkState.payload;
            payloadIndex = 0;
            buffer = List.filled(packetLength, 0);
          }
        } else {
          messageId = data;
          _mavlinkUniversalLog(
              '🔍 [状态机] 读取messageId: $messageId (0x${data.toRadixString(16)}), packetLength=$packetLength');
          state = MavLinkState.payload;
          payloadIndex = 0;
          buffer = List.filled(packetLength, 0);
          if (messageId == 0) {
            // HEARTBEAT消息
            _mavlinkUniversalLog(
                '🔍 [状态机] HEARTBEAT消息: 初始化buffer，长度=$packetLength（应该是9字节）');
          }
        }
        break;

      case MavLinkState.payload:
        if (payloadIndex < packetLength) {
          buffer[payloadIndex++] = data;
          // 调试日志：对于HEARTBEAT消息，记录payload填充过程
          if (messageId == 0 && payloadIndex <= 9) {
            _mavlinkUniversalLog(
                '🔍 [payload填充] HEARTBEAT消息: payloadIndex=$payloadIndex, data=0x${data.toRadixString(16).padLeft(2, '0')}, buffer[0-${payloadIndex - 1}]=${buffer.take(payloadIndex).map((b) => (b & 0xFF).toRadixString(16).padLeft(2, '0')).join(' ')}');
          }
        } else {
          // payload填充完成，直接处理数据包
          // 注意：CRC校验已由NUS版本的解析器处理，这里不再进行手动CRC校验
          if (messageId == 0) {
            _mavlinkUniversalLog(
                '🔍 [payload填充] HEARTBEAT消息payload填充完成: packetLength=$packetLength, payloadIndex=$payloadIndex, buffer完整内容(hex): ${buffer.map((b) => (b & 0xFF).toRadixString(16).padLeft(2, '0')).join(' ')}');
          }
          // 跳过CRC字节（2字节），直接处理数据包
          // 注意：此解析器已废弃，应使用NUS版本的官方解析器
          processPacket();
          resetState();
        }
        break;

      case MavLinkState.crc:
        // 已废弃：CRC校验已由NUS版本的解析器处理
        // 跳过CRC字节，直接重置状态
        resetState();
        break;
    }
  }

  void processPacket() {
    // 将buffer转换为ByteData并传递给解码器
    // 关键验证：buffer应该只包含payload部分，不包含头部和CRC
    _mavlinkUniversalLog(
        '🔍 [processPacket] ⚡⚡⚡ 开始处理数据包 ⚡⚡⚡: messageId=$messageId, packetLength=$packetLength, buffer长度=${buffer.length}');
    if (messageId == 0) {
      // HEARTBEAT消息
      // 打印完整的HEARTBEAT消息payload（用于调试官方库解析）
      final byteArray = buffer.map((b) => b & 0xFF).toList();
      final fullHex =
          byteArray.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ');
      _mavlinkUniversalLog(
          '📦 [processPacket] HEARTBEAT完整payload (${byteArray.length}字节, hex): $fullHex');
      _mavlinkUniversalLog(
          '📦 [processPacket] HEARTBEAT payload (${byteArray.length}字节, 十进制): ${byteArray.map((b) => b.toString()).join(' ')}');
      _mavlinkUniversalLog(
          '📦 [processPacket] HEARTBEAT payload前9字节(hex): ${byteArray.take(9).map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ')}');
      _mavlinkUniversalLog(
          '📦 [processPacket] HEARTBEAT payload前9字节(十进制): ${byteArray.take(9).map((b) => b.toString()).join(' ')}');
    }
    final byteArray = buffer.map((b) => b & 0xFF).toList();
    final byteBuffer = ByteData.view(Uint8List.fromList(byteArray).buffer);
    decodeData(byteBuffer);
  }
}
