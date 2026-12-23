/// MAVLink解析器 - 完全移植自Android工程 MavlinkParser.java
/// 参考：com.agc.groundcontrol.protocol.mavlink.MavlinkParser
///
/// ⚠️ 已废弃：此解析器已被 MavlinkOfficialParser（NUS版本）替代
/// 请使用 lib/protocol/mavlink_official_parser.dart 中的 MavlinkOfficialParser
///
/// @Deprecated('使用 MavlinkOfficialParser 代替，该解析器使用NUS版本的dart_mavlink库')
import 'package:flutter/foundation.dart';
import '../models/telemetry_data.dart';
import 'mavlink_universal_protocol.dart';
import 'mavlink_data_decoder.dart' hide TelemetryData;
import 'mavlink_adapter_listener.dart';
import '../utils/app_text.dart';

/// 临时监听器（仅用于初始化，解决循环依赖）
class _DummyDataDecoderListener implements DataDecoderListener {
  @override
  void onConnectionFailed() {}
  @override
  void onConnected() {}
  @override
  void onDisconnected() {}
  @override
  void onFuelData(int fuel) {}
  @override
  void onGPSData(double latitude, double longitude) {}
  @override
  void onVBATData(double voltage) {}
  @override
  void onCurrentData(double current) {}
  @override
  void onHeadingData(double heading) {}
  @override
  void onYawData(double yawDeg) {}
  @override
  void onRSSIData(int rssi) {}
  @override
  void onLQData(int lq) {}
  @override
  void onGPSState(int satellites, bool gpsFix, [int? fixType]) {}
  @override
  void onGPSAccuracy(double eph, double epv) {}
  @override
  void onVSpeedData(double vspeed) {}
  @override
  void onAltitudeData(double altitude) {}
  @override
  void onGPSAltitudeData(double altitude) {}
  @override
  void onRelativeAltitudeData(double relativeAltitude) {}
  @override
  void onDistanceData(int distance) {}
  @override
  void onRollData(double rollAngle) {}
  @override
  void onPitchData(double pitchAngle) {}
  @override
  void onGSpeedData(double speed) {}
  void onCourseOverGround(double courseDeg) {}
  @override
  void onFlyModeData(bool armed, bool heading, FlyMode? firstFlightMode) {}
  @override
  void onFlyModeData2(bool armed, bool heading, FlyMode? firstFlightMode,
      FlyMode? secondFlightMode) {}
  @override
  void onAirSpeed(double speed) {}
  @override
  void onSuccessDecode() {}
  @override
  void onMissionRequestInt(int seq) {}
  @override
  void onMissionItemtInt(List<int> rawData) {}
  @override
  void onCapacityData(double data) {}
  void onLoadData(int rawLoad) {}
  @override
  void onBatteryStatus(List<int> rawData) {}
  @override
  void onMissionAccepted(List<int> rawData) {}
  @override
  void onParamValueData(List<int> data) {}
  @override
  void onStatusText(int severity, String text, int id, int chunkSeq) {}
  @override
  void onThrottle(int data) {}
  @override
  void onCommandAck(List<int> rawData) {}
  @override
  void onCommandLong(List<int> rawData) {}
  @override
  void onCommandInt(List<int> rawData) {}
  @override
  void onParamSet(List<int> rawData) {}
  @override
  void onParamRequestRead(List<int> rawData) {}
  @override
  void onMissionCount(int count) {}
  @override
  void onMissionCurrent(int seq) {}
  @override
  void onMissionSetCurrent(List<int> rawData) {}
  @override
  void onMissionItem(List<int> rawData) {}
  @override
  void onMissionRequestList(List<int> rawData) {}
  @override
  void onMissionClearAll(List<int> rawData) {}
  @override
  void onMissionItemReached(int seq) {}
  @override
  void onGpsStatus(List<int> rawData) {}
  @override
  void onGps2Raw(List<int> rawData) {}
  @override
  void onAttitudeQuaternion(List<int> rawData) {}
  @override
  void onLocalPositionNed(List<int> rawData) {}
  @override
  void onAttitudeTarget(List<int> rawData) {}
  @override
  void onManualControl(List<int> rawData) {}
  @override
  void onRcChannelsOverride(List<int> rawData) {}
  @override
  void onRcChannelsScaled(List<int> rawData) {}
  @override
  void onRequestDataStream(List<int> rawData) {}
  @override
  void onDataStream(List<int> rawData) {}
  @override
  void onNavControllerOutput(List<int> rawData) {}
  @override
  void onPositionTargetLocalNed(List<int> rawData) {}
  @override
  void onPositionTargetGlobalInt(List<int> rawData) {}
  @override
  void onPowerStatus(List<int> rawData) {}
  @override
  void onSystemTime(List<int> rawData) {}
  @override
  void onSetMode(List<int> rawData) {}
  @override
  void onScaledImu(List<int> rawData) {}
  @override
  void onRawImu(List<int> rawData) {}
  @override
  void onHighresImu(List<int> rawData) {}
  @override
  void onServoOutputRaw(List<int> rawData) {}
  @override
  void onDistanceSensor(List<int> rawData) {}
  @override
  void onAutopilotVersion(List<int> rawData) {}
  @override
  void onHomePosition(
      double latitude, double longitude, double altitude, List<int> rawData) {}
  @override
  void onLogEntry(int id, int numLogs, int lastLogNum, int timeUtc, int size) {}
  @override
  void onLogData(int id, int ofs, int count, List<int> data) {}
  @override
  void onFileTransferProtocol(Uint8List payload) {}

  void onScanResult(List<int> rawData) {}
}

/// MAVLink解析器（完全移植自Android MavlinkParser.java）
///
/// ⚠️ 已废弃：此解析器已被 MavlinkOfficialParser（NUS版本）替代
/// 请使用 lib/protocol/mavlink_official_parser.dart 中的 MavlinkOfficialParser
///
/// @Deprecated('使用 MavlinkOfficialParser 代替，该解析器使用NUS版本的dart_mavlink库')
@Deprecated('使用 MavlinkOfficialParser 代替，该解析器使用NUS版本的dart_mavlink库')
class MavlinkParser {
  // 遥测数据（完全移植自Android）
  final TelemetryData telemetryData = TelemetryData();

  // 参数加载回调（完全移植自Android）
  Function(int count, int index)? onParameterReceived;

  // 状态文本回调（用于报警）（完全移植自Android）
  Function(int systemId, int componentId, int severity, String text, int id,
      int chunkSeq)? onStatustext;

  // 拷贝进来的协议处理器（完全移植自Android）
  late MAVLinkUniversalProtocol mavLinkProtocol;
  late MavlinkAdapterListener adapterListener;
  late MAVLinkDataDecoder mavLinkDataDecoder;

  // 日志计数器（用于控制日志频率）（完全移植自Android）
  static int logCounter = 0;
  static DateTime? lastLogTime;

  /// 构造函数（完全移植自Android MavlinkParser.java）
  /// 默认过滤：只接受来自飞控（systemId=1）的消息，过滤掉地面站（systemId=255）等其他设备
  MavlinkParser() {
    // 创建适配器监听器（完全移植自Android）
    // 注意：需要先创建临时dataDecoder，然后创建adapterListener，最后设置引用
    final dummyListener = _DummyDataDecoderListener();
    final tempDataDecoder = MAVLinkDataDecoder(dummyListener);
    adapterListener = MavlinkAdapterListener(telemetryData, tempDataDecoder);
    mavLinkDataDecoder = MAVLinkDataDecoder(adapterListener);
    adapterListener.dataDecoderRef = mavLinkDataDecoder;

    // 设置回调（完全移植自Android）
    adapterListener.onParameterReceived = (count, index) {
      if (onParameterReceived != null) {
        onParameterReceived!(count, index);
      }
    };
    adapterListener.onStatustext =
        (systemId, componentId, severity, text, id, chunkSeq) {
      if (onStatustext != null) {
        onStatustext!(systemId, componentId, severity, text, id, chunkSeq);
      }
    };

    mavLinkProtocol = MAVLinkUniversalProtocol.withDecoder(mavLinkDataDecoder);

    // 关键修复：暂时禁用过滤，接受所有systemId/componentId的消息
      // 默认过滤：只接受来自飞控（systemId=1）的消息（完全移植自Android）
    // mavLinkProtocol.setAllowedSystemId(1);
    // debugPrint('🔧 [过滤] Enabled设备ID过滤，只接受System ID=1（飞控）的消息');
    mavLinkProtocol.setAllowedSystemId(null);
    mavLinkProtocol.setAllowedComponentId(null);
    debugPrint('🔧 [过滤] 已禁用设备ID过滤，接受所有systemId/componentId的消息');
  }

  /// 设置允许的System ID（完全移植自Android）
  void setAllowedSystemId(int? systemId) {
    mavLinkProtocol.setAllowedSystemId(systemId);
    debugPrint('🔧 [过滤] 设置允许的System ID: ${systemId ?? "不过滤（接受所有）"}');
  }

  /// 设置允许的Component ID（完全移植自Android）
  void setAllowedComponentId(int? componentId) {
    mavLinkProtocol.setAllowedComponentId(componentId);
    debugPrint('🔧 [过滤] 设置允许的Component ID: ${componentId ?? "不过滤（接受所有）"}');
  }

  /// 设置UI更新回调（完全移植自Android工程，每个消息类型回调都立即更新UI）
  void setOnDataUpdatedCallback(Function(bool isCritical)? callback) {
    adapterListener.onDataUpdated = callback;
  }

  /// 同时设置允许的System ID和Component ID（完全移植自Android）
  void setAllowedDeviceIds(int? systemId, int? componentId) {
    mavLinkProtocol.setAllowedDeviceIds(systemId, componentId);
    debugPrint(
        '🔧 [过滤] 设置允许的设备ID: System ID=${systemId ?? "不过滤"}, Component ID=${componentId ?? "不过滤"}');
  }

  /// 禁用设备ID过滤（完全移植自Android）
  void disableFiltering() {
    mavLinkProtocol.setAllowedSystemId(null);
    mavLinkProtocol.setAllowedComponentId(null);
    debugPrint('🔧 [过滤] 已禁用设备ID过滤，接受所有消息');
  }

  /// 解析原始字节数据（完全移植自Android parseData方法）
  /// 这个方法会被BluetoothService的dataListener调用
  void parseData(List<int> data) {
    if (data.isEmpty) {
      if (logCounter % 100 == 0) {
        debugPrint('⚠️ [警告] parseData: 数据为空');
      }
      return;
    }

    // 关闭解析日志，只保留校准相关日志
    // 详细日志：每50次或每2秒记录一次，避免日志过多但保证能发现问题（完全移植自Android）
    // logCounter++;
    // DateTime currentTime = DateTime.now();
    // bool shouldLog = (logCounter % 50 == 0) ||
    //                  (lastLogTime == null || currentTime.difference(lastLogTime!) > const Duration(seconds: 2));
    //
    // if (shouldLog) {
    //   lastLogTime = currentTime;
    //   final dataPreview = data.length > 50
    //       ? data.sublist(0, 50).map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase()).join(' ')
    //       : data.map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase()).join(' ');
    //   debugPrint('📨 [解析] 第$logCounter次调用, 数据长度=${data.length}字节, 数据(前50字节): $dataPreview');
    // }

    // 检查是否包含可能的HEARTBEAT消息（MessageID=0）
    // MAVLink 1.0: [0xFE] [len] [seq] [sys] [comp] [msg=0] [payload...] [crc_low] [crc_high]
    // MAVLink 2.0: [0xFD] [len] [incomp] [comp] [seq] [sys] [comp] [msg_low] [msg_mid] [msg_high] [payload...] [crc_low] [crc_high]
    for (int i = 0; i < data.length - 1; i++) {
      if ((data[i] == 0xFE || data[i] == 0xFD) && i + 5 < data.length) {
        // 检查是否是HEARTBEAT消息（MessageID=0）
        int messageId;
        int payloadLen =
            data[i + 1] & 0xFF; // payload长度在offset 1（MAVLink 1.0和2.0都是）

        if (data[i] == 0xFE) {
          // MAVLink 1.0: messageId在offset 5
          if (i + 5 < data.length) {
            messageId = data[i + 5] & 0xFF;
          } else {
            continue; // 数据不足，跳过
          }
        } else {
          // MAVLink 2.0: messageId在offset 7-9（3字节，小端序）
          // 注意：不是offset 9-11！MAVLink 2.0帧结构：
          // [0xFD] [len] [incomp] [comp] [seq] [sys] [comp] [msg_low] [msg_mid] [msg_high] [payload...]
          // offset:  0     1        2      3     4     5      6         7         8         9
          if (i + 9 < data.length) {
            messageId = (data[i + 7] & 0xFF) |
                ((data[i + 8] & 0xFF) << 8) |
                ((data[i + 9] & 0xFF) << 16);
          } else {
            continue; // 数据不足，跳过
          }
        }

        // 严格校验：消息ID=0 且 payload长度=9（HEARTBEAT的固定要求）
        if (messageId == 0 && payloadLen == 9) {
          // 找到真正的HEARTBEAT消息，打印完整的帧数据
          int frameStart = i;
          int frameLen;
          if (data[i] == 0xFE) {
            // MAVLink 1.0: header(6) + payload + crc(2) = 8 + payloadLen
            frameLen = 8 + payloadLen;
          } else {
            // MAVLink 2.0: header(10) + payload + crc(2) = 12 + payloadLen
            frameLen = 12 + payloadLen;
          }
          if (frameStart + frameLen <= data.length) {
            final frameData = data.sublist(frameStart, frameStart + frameLen);
            final frameHex = frameData
                .map((b) => b.toRadixString(16).padLeft(2, '0'))
                .join(' ');
            debugPrint(
                '💓 [HEARTBEAT帧] ✅ 发现真正的HEARTBEAT消息帧: 起始位置=$frameStart, 帧长度=$frameLen, payload长度=$payloadLen');
            debugPrint('💓 [HEARTBEAT帧] 完整帧数据 (hex): $frameHex');
            debugPrint(
                '💓 [HEARTBEAT帧] 完整帧数据 (十进制): ${frameData.map((b) => b.toString()).join(' ')}');

            // 提取payload（HEARTBEAT固定9字节）
            int payloadStart = data[i] == 0xFE ? i + 6 : i + 10;
            final payloadData = data.sublist(payloadStart, payloadStart + 9);
            final payloadHex = payloadData
                .map((b) => b.toRadixString(16).padLeft(2, '0'))
                .join(' ');
            debugPrint('💓 [HEARTBEAT帧] ✅ 有效payload (9字节, hex): $payloadHex');
            debugPrint(
                '💓 [HEARTBEAT帧] ✅ 有效payload (9字节, 十进制): ${payloadData.map((b) => b.toString()).join(' ')}');
          }
          break; // 只打印第一个HEARTBEAT消息
        } else if (messageId == 0 && payloadLen != 9) {
          // 调试：消息ID=0但payload长度不是9，不是有效的HEARTBEAT消息
          debugPrint(
              '⚠️ [MAVLink帧] 消息ID=0但payload长度=$payloadLen（不是9），不是有效的HEARTBEAT消息');
        }
      }
    }

    // 将字节数据逐个传递给协议处理器（完全移植自Android）
    try {
      for (int b in data) {
        mavLinkProtocol.process(b & 0xFF);
      }
    } catch (e, stackTrace) {
      debugPrint(
          '❌ [错误] process异常, 数据长度=${data.length}, 已处理=$logCounter次, error=$e');
      debugPrint('堆栈: $stackTrace');
    }
  }
}
