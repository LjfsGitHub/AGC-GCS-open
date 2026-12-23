/// MAVLink官方库解析器
/// 使用dart_mavlink官方库进行完整的MAVLink消息解析
/// 参考QGC的实现方式
import 'package:flutter/foundation.dart';

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dart_mavlink/mavlink_parser.dart' as mavlink;
import 'package:dart_mavlink/dialects/common.dart' as common;
import 'package:dart_mavlink/dialects/ardupilotmega.dart' as ardupilotmega;
import 'package:dart_mavlink/mavlink_message.dart' as mavlink_msg;
import 'package:dart_mavlink/mavlink_frame.dart' as mavlink_frame;

import 'dart:convert';

import '../models/telemetry_data.dart' as models;
import 'mavlink_data_decoder.dart'; // 使用mavlink_data_decoder中的TelemetryData
import 'mavlink_adapter_listener.dart';
import '../utils/latency_probe.dart';
import '../utils/performance_monitor.dart';
import '../services/mavlink_inspector_service.dart';

import '../providers/vibration_provider.dart';
import '../services/mavlink_network.dart';
import 'mavlink_envelope.dart';
import '../utils/app_text.dart';

// 尝试导入 MavlinkDialectCommon（如果存在）
// 如果直接导入失败，将使用动态访问

/// 单机 MAVLink 收包/丢包统计（与 Mission Planner MAVState 一致，用于计算 linkqualitygcs）
class _MavLinkPacketState {
  int recvpacketcount = 0;
  double packetslost = 0;
  double packetsnotlost = 0;
  DateTime lastDecayTime = DateTime.now();
}

/// MAVLink官方库解析器
/// 完全使用dart_mavlink官方库，参考QGC实现
class MavlinkOfficialParser {
  // 遥测数据（使用models中的TelemetryData）
  final models.TelemetryData telemetryData = models.TelemetryData();

  /// 按 (sysId, componentId) 的 MAVLink 收包统计，用于计算 linkQualityGcs（与 MP 一致）
  final Map<String, _MavLinkPacketState> _packetStateByMav = {};
  static const _linkQualityDecaySeconds = 5;

  // 参数加载回调
  Function(int count, int index)? onParameterReceived;

  // 状态文本回调（用于报警）
  Function(
    int systemId,
    int componentId,
    int severity,
    String text,
    int id,
    int chunkSeq,
  )?
  onStatustext;

  // 罗盘校准进度回调（MAG_CAL_PROGRESS）
  Function(
    int compassId,
    int calMask,
    int calStatus,
    int attempt,
    int completionPct,
  )?
  onMagCalProgress;

  // 罗盘校准报告回调（MAG_CAL_REPORT）
  // 参数：compassId, calMask, calStatus, fitness, ofsX, ofsY, ofsZ, autosaved
  Function(
    int compassId,
    int calMask,
    int calStatus,
    double fitness,
    double ofsX,
    double ofsY,
    double ofsZ,
    int autosaved,
  )?
  onMagCalReport;

  /// CAN 帧回调（CAN_FRAME 386 / CANFD_FRAME 387）：bus, canId, isCanFd, data（仅有效长度）
  void Function(int bus, int id, bool isCanFd, List<int> data)? onCanFrame;

  /// VIDEO_STREAM_INFORMATION（269）：URI、`VIDEO_STREAM_TYPE` 与可选编码枚举值
  void Function(String uri, int videoStreamType, int? videoStreamEncoding)?
  onVideoStreamInformation;

  // 官方库解析器
  late mavlink.MavlinkParser _parser;
  bool _parserCreated = false; // 解析器是否已创建
  String _dialectType = 'unknown'; // 当前使用的方言类型：'ardupilotmega' 或 'common'

  // 固件类型检测
  bool _autopilotDetected = false; // 是否已检测到固件类型
  int? _detectedAutopilotType; // 检测到的固件类型（3=ArduPilot, 12=PX4等）

  /// 本会话是否已收到标准 HEARTBEAT（msg 0）；HL2 可替代连接目标但不能代表常规 MAVLink 链路。
  bool _receivedStandardHeartbeat = false;
  bool _hlOnlyLinkNotified = false;

  /// 收到标准 HEARTBEAT 时回调（用于取消 HL-only 探测定时器）
  void Function()? onStandardHeartbeatSeen;

  /// 每条入站消息都回调一次，供链路把预算表以外的持续报文关掉。
  void Function(int messageId)? onInboundMessage;

  /// 收到 HL 消息且尚无标准 HEARTBEAT 时回调（用于发送 MAV_CMD_CONTROL_HIGH_LATENCY）
  void Function(int systemId, int componentId)? onHighLatencyOnlyLinkSeen;

  bool get receivedStandardHeartbeat => _receivedStandardHeartbeat;

  /// 连接断开或重连时重置 HL/HEARTBEAT 探测状态
  void resetLinkDetectionState() {
    _receivedStandardHeartbeat = false;
    _hlOnlyLinkNotified = false;
  }

  // Stream subscription（需要保存以避免被垃圾回收）
  StreamSubscription<mavlink_frame.MavlinkFrame>? _streamSubscription;

  // 适配器监听器
  late MavlinkAdapterListener adapterListener;
  late MAVLinkDataDecoder mavLinkDataDecoder;

  MavlinkInspectorService? inspectorService;
  VibrationProvider? vibrationProvider;

  // 设备ID过滤配置（只接收来自飞控的消息）
  // 飞控通常使用 systemId=1，地面站（如Mission Planner）使用 systemId=255
  // 注意：某些飞控也可能使用 systemId=255，所以需要动态适配
  int? allowedSystemId; // null表示接受所有SystemID（动态适配）
  int? allowedComponentId; // null表示不过滤componentId
  bool filterEnabled = false; // 默认禁用过滤，接受所有消息（避免过滤掉使用255的飞控）

  // 日志计数器
  static int logCounter = 0;
  static DateTime? lastLogTime;

  // 消息解析统计（用于诊断数据丢失问题）
  int _totalDataPackets = 0; // 总接收数据包数
  int _totalParsedMessages = 0; // 成功解析的消息数
  int _attitudeMessageCount = 0; // ATTITUDE消息接收数
  int _incompletePackets = 0; // 不完整数据包数（可能被分包）
  int _parseErrors = 0; // 解析错误次数
  int _attitudeFrameDetected = 0; // 检测到ATTITUDE消息帧头但可能解析失败的次数
  DateTime? _parseStatsStartTime; // 统计开始时间
  Timer? _parseStatsReportTimer; // 统计报告定时器
  DateTime? _lastAttitudeMessageTime; // 上次收到ATTITUDE消息的时间
  int _attitudeCheckCounter = 0; // ATTITUDE消息帧检测计数器（用于控制日志频率）
  bool _enablePacketDiagnostics = false; // 默认关闭，减少热路径开销
  bool _enableParseStatsReport = false; // 默认关闭，避免连接后持续日志与计时器开销
  bool _preferByteWiseParsing = false; // USB MAVLink2 低延迟模式：优先逐字节推进，降低跨包边界影响

  /// 2026-11-30 G3-1：字节积压深度。>0 时派发层丢弃「高频遥测帧」，
  /// 关键帧（HEARTBEAT/参数/任务/命令ACK/告警等）始终保留。
  /// 字节本身永不丢弃，解析器状态机保持连续。
  int _frameDropLevel = 0;
  /// 2026-11-30 G3-2：方言切换延迟到下一批次执行。
  /// HEARTBEAT 在 parse() 循环内被同步回调，此时 cancel 订阅会让同一 chunk
  /// 中 HEARTBEAT 之后的字节喂进已取消的 stream → 静默丢帧。
  String? _pendingDialectSwitch;

  int _latencyDroppedFrameCount = 0; // 帧级丢弃累计（可观测）
  int get latencyDroppedFrameCount => _latencyDroppedFrameCount;
  int get frameDropLevel => _frameDropLevel;
  set frameDropLevel(int value) => _frameDropLevel = value < 0 ? 0 : value;

  /// 可丢弃的高频遥测消息 ID（丢帧只影响显示刷新，不影响控制/参数/任务）。
  /// 不在列表中的消息一律保留。
  static const Set<int> _droppableTelemetryIds = {
    1, // SYS_STATUS
    24, // GPS_RAW_INT
    27, // RAW_IMU
    29, // SCALED_PRESSURE
    30, // ATTITUDE
    31, // ATTITUDE_QUATERNION
    32, // LOCAL_POSITION_NED
    33, // GLOBAL_POSITION_INT
    35, // RC_CHANNELS_RAW
    36, // SERVO_OUTPUT_RAW
    65, // RC_CHANNELS
    74, // VFR_HUD
    105, // HIGHRES_IMU
    147, // BATTERY_STATUS（低电量告警另走 STATUSTEXT，这里可丢显示值）
  };
  bool _supportsParseByte = false; // 当前 dart_mavlink 版本是否支持 parseByte
  bool _parseByteUnsupportedLogged = false; // 避免热路径反复打印同一条日志
  DateTime? _lastBatteryRemainingWarnAt; // batteryRemaining 越界日志节流
  int? _lastBatteryRemainingWarnValue;

  // 主界面相关消息统计
  Map<int, int> _mainUiMessageCounts = {}; // 主界面相关消息的接收计数（messageId -> count）
  static const List<int> _mainUiMessageIds = [
    30, // ATTITUDE - 地平仪
    1, // SYS_STATUS - 电压、电流等状态栏
    24, // GPS_RAW_INT - GPS信息
    33, // GLOBAL_POSITION_INT - GPS位置
    74, // VFR_HUD - 速度、高度等
    147, // BATTERY_STATUS - 电池状态
    35, // RC_CHANNELS_RAW - RC通道（ELRS等场景常用）
    65, // RC_CHANNELS - RC通道
    235, // HIGH_LATENCY2 - 卫星/HL 数传汇总遥测
  ];

  /// 记录主界面相关消息接收
  void _recordMainUiMessage(int messageId) {
    if (_mainUiMessageIds.contains(messageId)) {
      _mainUiMessageCounts[messageId] =
          (_mainUiMessageCounts[messageId] ?? 0) + 1;
    }
  }

  /// 获取主界面相关消息统计
  Map<int, int> get mainUiMessageCounts =>
      Map.unmodifiable(_mainUiMessageCounts);

  /// 获取主界面相关消息总数
  int get mainUiMessageTotal {
    return _mainUiMessageCounts.values.fold(0, (sum, count) => sum + count);
  }

  /// 获取总数据包数（用于统计对比）
  int get totalDataPackets => _totalDataPackets;

  /// 性能诊断开关：默认关闭，避免高频串口链路中的额外扫描负担。
  void setHotPathDiagnostics({
    required bool packetDiagnostics,
    bool? parseStatsReport,
  }) {
    _enablePacketDiagnostics = packetDiagnostics;
    if (parseStatsReport != null) {
      _enableParseStatsReport = parseStatsReport;
      if (!_enableParseStatsReport) {
        stopParseStatsReport();
      }
    }
  }

  void setByteWiseParsingPreferred(bool value) {
    if (_preferByteWiseParsing == value) return;
    _preferByteWiseParsing = value;
    if (kDebugMode) {
      debugPrint('🔧 [官方库解析器] byteWiseParsing=${value ? "ON" : "OFF"}');
    }
  }

  /// null 表示主链路；次要解析器必须传 ConnectionService 的连接 ID。
  final String? connectionId;

  /// 构造函数
  MavlinkOfficialParser({this.connectionId}) {
    // debugPrint('🔧 [官方库解析器] ⚡⚡⚡ 开始初始化 MavlinkOfficialParser ⚡⚡⚡');

    try {
      // 创建适配器监听器
      // debugPrint('🔧 [官方库解析器] 创建适配器监听器...');
      final dummyListener = _DummyDataDecoderListener();
      final tempDataDecoder = MAVLinkDataDecoder(dummyListener);
      adapterListener = MavlinkAdapterListener(telemetryData, tempDataDecoder);
      mavLinkDataDecoder = MAVLinkDataDecoder(adapterListener);
      adapterListener.dataDecoderRef = mavLinkDataDecoder;
      // debugPrint('✅ [官方库解析器] 适配器监听器创建成功');

      // 创建官方库解析器
      // 尝试多种构造方法以兼容不同版本的dart_mavlink
      // 注意：MavlinkParser构造函数需要一个MavlinkDialect参数
      // debugPrint('🔧 [官方库解析器] 尝试创建 MavlinkParser...');
      bool parserCreated = false;

      // 2026-11-30 G4-3：方言全量常驻。
      // ardupilotmega 方言的 parse switch 完全包含 common 的 224 个消息 ID
      // （额外多 81 个），因此用它初始化可覆盖所有固件（PX4/ArduPilot 等），
      // 无需 HEARTBEAT 后再热切换。根治切换时 cancel 订阅丢 chunk 的问题。
      try {
        final dialect = ardupilotmega.MavlinkDialectArdupilotmega();
        _parser = mavlink.MavlinkParser(dialect);
        parserCreated = true;
        _parserCreated = true;
        _dialectType = 'ardupilotmega';
        debugPrint('✅ [官方库解析器] MavlinkParser创建成功（初始使用MavlinkDialectCommon）');
        debugPrint('💡 [官方库解析器] 方言全量常驻（ardupilotmega 超集），覆盖全部固件');
      } catch (e) {
        debugPrint('❌ [官方库解析器] 创建common方言失败: $e');
        parserCreated = false;
      }

      if (!parserCreated) {
        _parserCreated = false;
        _dialectType = 'unknown';
        debugPrint('⚠️ [官方库解析器] MavlinkParser创建失败，官方库解析将被禁用');
        // 不抛出异常，允许继续运行但禁用官方库解析
        // _parser 将保持未初始化状态，后续使用时需要检查
      }

      // 设置消息回调（仅在parser创建成功时）
      // 注意：MavlinkParser.stream 返回 Stream<MavlinkFrame>，不是 Stream<MavlinkMessage>
      if (parserCreated) {
        _probeParserCapabilities();
        // debugPrint('🔧 [官方库解析器] 尝试设置消息回调...');
        bool callbackSet = false;
        try {
          // 使用 stream.listen 来监听 MavlinkFrame
          // MavlinkFrame 包含 message 属性（类型为 MavlinkMessage）
          // debugPrint('🔧 [官方库解析器] 设置stream.listen回调...');
          _streamSubscription = _parser.stream.listen(
            (mavlink_frame.MavlinkFrame frame) {
              // 从 frame 中提取 message 并处理
              final message = frame.message;
              final messageId = message.mavlinkMessageId;

              // 对于MAG_CAL_PROGRESS消息，记录详细日志
              if (messageId == 191) {
                debugPrint('🎯 [官方库解析器] ⚡⚡⚡ stream回调被触发（MAG_CAL_PROGRESS）⚡⚡⚡');
                debugPrint(
                  '📦 [官方库解析器] 收到MavlinkFrame: version=${frame.version}, sequence=${frame.sequence}, systemId=${frame.systemId}, componentId=${frame.componentId}',
                );
                debugPrint(
                  '📦 [官方库解析器] frame.message类型: ${message.runtimeType}, messageId=$messageId',
                );
              }

              // 与 Mission Planner 一致：先按 MAVLink 序列号更新收包/丢包统计并写入 linkQualityGcs
              _updateLinkQualityGcs(frame);
              // 传递 frame 和 message，因为 systemId 和 componentId 在 frame 中
              _handleMessage(frame, message);
            },
            onError: (error, stackTrace) {
              // debugPrint('❌ [官方库解析器] stream错误: $error');
              // debugPrint('堆栈: $stackTrace');
            },
            onDone: () {
              // debugPrint('⚠️ [官方库解析器] stream已关闭');
            },
            cancelOnError: false,
          );
          callbackSet = true;
          // debugPrint('✅ [官方库解析器] 消息回调设置成功（使用stream.listen监听MavlinkFrame）');
          // debugPrint('✅ [官方库解析器] stream subscription已保存: ${_streamSubscription != null}');
        } catch (e) {
          // debugPrint('⚠️ [官方库解析器] 设置消息回调失败: $e');
          // debugPrint('⚠️ [官方库解析器] 警告：无法设置消息回调，消息可能无法被处理');
        }

        if (!callbackSet) {
          // debugPrint('⚠️ [官方库解析器] 警告：无法设置消息回调，消息可能无法被处理');
          // debugPrint('⚠️ [官方库解析器] 将继续运行，但可能无法接收解析的消息');
        }
      } else {
        // debugPrint('⚠️ [官方库解析器] 跳过消息回调设置：parser未创建');
      }

      // 设置回调
      adapterListener.onParameterReceived = (count, index) {
        if (onParameterReceived != null) {
          onParameterReceived!(count, index);
        }
      };

      adapterListener.onStatustext =
          (systemId, componentId, severity, text, id, chunkSeq) {
            // 保留STATUSTEXT相关日志，因为校准状态消息需要这个日志
            // debugPrint('📢 [官方库解析器] adapterListener.onStatustext被调用: severity=$severity, text="$text", id=$id, chunkSeq=$chunkSeq, onStatustext=${onStatustext != null ? "已设置" : "未设置"}');
            if (onStatustext != null) {
              onStatustext!(
                systemId,
                componentId,
                severity,
                text,
                id,
                chunkSeq,
              );
              // debugPrint('✅ [官方库解析器] onStatustext回调已执行');
            } else {
              // debugPrint('⚠️ [官方库解析器] onStatustext回调未设置，报警信息无法传递');
            }
          };

      // 修复：禁用过滤，接受所有消息（某些飞控使用SystemID=255）
      // 这样可以避免过滤掉使用255的飞控消息
      filterEnabled = false;
      allowedSystemId = null; // null表示接受所有SystemID
      allowedComponentId = null; // 不过滤componentId
      debugPrint('🔧 [官方库解析器] 已禁用消息过滤，接受所有SystemID的消息（包括255）');

      // debugPrint('✅ [官方库解析器] ⚡⚡⚡ MavlinkOfficialParser初始化完成 ⚡⚡⚡');
    } catch (e) {
      // debugPrint('❌ [官方库解析器] ⚡⚡⚡ 初始化异常 ⚡⚡⚡: $e');
      // debugPrint('堆栈: $stackTrace');
      rethrow; // 重新抛出异常，让调用者知道初始化失败
    }
  }

  /// 设置UI更新回调
  void setOnDataUpdatedCallback(Function(bool isCritical)? callback) {
    adapterListener.onDataUpdated = callback;
  }

  /// 重新创建解析器并切换到指定方言
  /// [dialectType] 方言类型：'ardupilotmega' 或 'common'
  void _recreateParserWithDialect(String dialectType) {
    if (!_parserCreated) {
      debugPrint('⚠️ [官方库解析器] 解析器未创建，无法切换方言');
      return;
    }

    if (_dialectType == dialectType) {
      debugPrint('💡 [官方库解析器] 当前已使用 $dialectType 方言，无需切换');
      return;
    }

    try {
      debugPrint('🔄 [官方库解析器] 开始切换到 $dialectType 方言...');

      // 关闭旧的 stream subscription
      _streamSubscription?.cancel();
      _streamSubscription = null;

      // 创建新的方言
      dynamic dialect;
      if (dialectType == 'ardupilotmega') {
        dialect = ardupilotmega.MavlinkDialectArdupilotmega();
      } else {
        dialect = common.MavlinkDialectCommon();
      }

      // 重新创建解析器
      _parser = mavlink.MavlinkParser(dialect);
      _probeParserCapabilities();
      _dialectType = dialectType;

      // 重新设置 stream subscription
      _streamSubscription = _parser.stream.listen(
        (mavlink_frame.MavlinkFrame frame) {
          _updateLinkQualityGcs(frame);
          final message = frame.message;
          final messageId = message.mavlinkMessageId;
          final systemId = frame.systemId;
          final componentId = frame.componentId;
          // 传递 frame 和 message，因为 systemId 和 componentId 在 frame 中
          _handleMessage(frame, message);
        },
        onError: (error, stackTrace) {
          // debugPrint('❌ [官方库解析器] stream错误: $error');
        },
        onDone: () {
          // debugPrint('⚠️ [官方库解析器] stream已关闭');
        },
        cancelOnError: false,
      );

      debugPrint('✅ [官方库解析器] 已成功切换到 $dialectType 方言');
    } catch (e, stackTrace) {
      debugPrint('❌ [官方库解析器] 切换方言失败: $e');
      debugPrint('堆栈: $stackTrace');
      // 如果切换失败，保持当前方言不变
    }
  }

  /// 设置允许的System ID和Component ID
  void setAllowedDeviceIds(int? systemId, int? componentId) {
    allowedSystemId = systemId;
    allowedComponentId = componentId;
    filterEnabled = (allowedSystemId != null || allowedComponentId != null);
    // debugPrint('🔧 [官方库解析器] 设置允许的设备ID: System ID=${systemId ?? "不过滤"}, Component ID=${componentId ?? "不过滤"}, filterEnabled=$filterEnabled');
  }

  /// 禁用设备ID过滤
  void disableFiltering() {
    allowedSystemId = null;
    allowedComponentId = null;
    filterEnabled = false;
    // debugPrint('🔧 [官方库解析器] 已禁用设备ID过滤，接受所有消息');
  }

  /// 检查消息是否应该被过滤（只接收来自飞控的消息）
  /// 任务/参数/命令响应不设 msgid 白名单；它们必须来自当前载具。
  bool _shouldFilterMessage(int systemId, int componentId, {int? messageId}) {
    if (!filterEnabled) {
      return false; // 未启用过滤，不丢弃
    }
    // HIGH_LATENCY* 必须放行（HL 链路可替代 HEARTBEAT 建立连接，见 MP MAVLinkInterface）
    if (messageId != null && (messageId == 234 || messageId == 235)) {
      return false;
    }
    // FILE_TRANSFER_PROTOCOL：uarts.txt 等 FTP 回包。组件过滤会把 ACK 丢掉，
    // 串口页就只能显示占位 UART1。是否属于当前载具由 TelemetryProvider 再判断。
    if (messageId == 110) {
      return false;
    }
    // 检查System ID过滤（飞控通常使用systemId=1，地面站使用systemId=255）
    if (allowedSystemId != null && systemId != allowedSystemId) {
      debugPrint(
        '🔍 [消息过滤] 消息被过滤: SystemID=$systemId (允许=$allowedSystemId, 可能是地面站消息)',
      );
      return true; // 过滤掉非飞控消息
    }

    // 检查Component ID过滤（如果System ID已通过）
    if (allowedComponentId != null && componentId != allowedComponentId) {
      debugPrint(
        '🔍 [消息过滤] 消息被过滤: ComponentID=$componentId (允许=$allowedComponentId)',
      );
      return true;
    }

    return false; // 通过过滤
  }




  /// 解析原始字节数据
  /// 这个方法会被BluetoothService的dataListener调用
  void parseData(List<int> data) {
    if (data.isEmpty) {
      // if (logCounter % 100 == 0) {
      //   debugPrint('⚠️ [官方库解析器] parseData: 数据为空');
      // }
      return;
    }
    // 2026-11-30 G3-2：执行上一批次 HEARTBEAT 触发的方言切换。
    // 此时不在 parse() 循环内，cancel/重建不会丢当前 chunk 字节。
    final pendingDialect = _pendingDialectSwitch;
    if (pendingDialect != null) {
      _pendingDialectSwitch = null;
      _recreateParserWithDialect(pendingDialect);
    }
    final baselineStopwatch = kReleaseMode ? null : (Stopwatch()..start());
    var baselinePath = 'started';
    var baselineCopiedToUint8List = false;
    var baselineRecorded = false;
    void recordBaseline(String path) {
      if (baselineRecorded || kReleaseMode || baselineStopwatch == null) {
        return;
      }
      baselineRecorded = true;
      baselineStopwatch.stop();
      PerformanceMonitor().recordMavlinkParseBatch(
        bytes: data.length,
        path: path,
        duration: baselineStopwatch.elapsed,
        copiedToUint8List: baselineCopiedToUint8List,
        byteWisePreferred: _preferByteWiseParsing,
      );
    }

    // 统计：记录接收的数据包
    _totalDataPackets++;
    if (_parseStatsStartTime == null) {
      _parseStatsStartTime = DateTime.now();
      if (_enableParseStatsReport) {
        startParseStatsReport();
      }
    }

    // 日志控制 - 启用详细日志用于排查
    logCounter++;
    DateTime currentTime = DateTime.now();
    bool shouldLog =
        (logCounter % 10 == 0) ||
        (lastLogTime == null ||
            currentTime.difference(lastLogTime!) > const Duration(seconds: 1));

    if (shouldLog) {
      // final dataPreview = data.length > 50
      //     ? data.sublist(0, 50).map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase()).join(' ')
      //     : data.map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase()).join(' ');
      // debugPrint('📨 [官方库解析器] 第$logCounter次调用parseData, 数据长度=${data.length}字节, 数据(前50字节): $dataPreview'); // 已关闭：频繁日志
      lastLogTime = currentTime;
    }

    if (_enablePacketDiagnostics) {
      // 诊断：检查数据包中是否包含ATTITUDE消息的帧头（用于排查分包问题）
      _checkForAttitudeMessageFrames(data);
      // 诊断：检查分包和跨包解析问题
      _diagnosePacketFragmentation(data);
    }

    // 检查解析器是否已创建
    try {
      // 检查解析器是否已创建（如果未创建，无法解析）
      if (!_parserCreated) {
        if (shouldLog) {
          debugPrint('⚠️ [官方库解析器] 解析器未创建，无法解析数据');
        }
        recordBaseline('no_parser');
        return;
      }

      // 使用官方库解析器处理数据
      // dart_mavlink.parse 接受 Uint8List。平台通道给的通常已是 Uint8List，
      // 类型匹配时直接复用，避免每包一次整包拷贝（BLE 高频小包下尤其明显）。
      final dataBytes = data is Uint8List ? data : Uint8List.fromList(data);
      baselineCopiedToUint8List = dataBytes != data;
      bool parseSuccess = false;

      // 低延迟模式（USB MAVLink2）：优先逐字节推进，降低跨批次边界带来的迟出包概率。
      if (_preferByteWiseParsing) {
        if (!_supportsParseByte) {
          if (!_parseByteUnsupportedLogged && shouldLog) {
            debugPrint(
              'ℹ️ [官方库解析器] 当前dart_mavlink不支持parseByte，已自动使用batch parse',
            );
            _parseByteUnsupportedLogged = true;
          }
        } else {
          try {
            final parseByteMethod = (_parser as dynamic).parseByte;
            for (int b in data) {
              parseByteMethod(b);
            }
            parseSuccess = true;
            baselinePath = 'prefer_parseByte';
          } catch (e) {
            _supportsParseByte = false;
            if (shouldLog) {
              debugPrint('⚠️ [官方库解析器] byte-wise解析失败，回退batch parse: $e');
            }
          }
        }
      }

      // 方法1: 使用parse方法（接受Uint8List）
      // 参考：mavlink_parser.dart 中的 parse(Uint8List data) 方法
      // 注意：parse方法会逐字节处理数据，只有当解析出完整的消息包且CRC校验通过时，才会触发stream
      if (!parseSuccess) {
        try {
          if (shouldLog) {
            // debugPrint('🔧 [官方库解析器] 调用_parser.parse()，数据长度=${dataBytes.length}字节'); // 已关闭：频繁日志
          }
          _parser.parse(dataBytes);
          parseSuccess = true;
          baselinePath = 'parse';
          if (shouldLog) {
            // debugPrint('✅ [官方库解析器] parse方法调用成功，数据长度=${dataBytes.length}字节'); // 已关闭：频繁日志
            // debugPrint('💡 [官方库解析器] 注意：如果解析出完整的消息包，stream回调会被触发'); // 已关闭：频繁日志
            // debugPrint('💡 [官方库解析器] stream subscription状态: ${_streamSubscription != null}'); // 已关闭：频繁日志
          }
          // 注意：parse方法会触发stream，消息会在_handleMessage回调中处理
          // 如果stream回调没有被触发，可能是数据不完整或者消息包被分割了
        } catch (e, stackTrace) {
          _parseErrors++;
          if (shouldLog) {
            debugPrint('⚠️ [官方库解析器] parse方法失败: $e');
            debugPrint('堆栈: $stackTrace');
          }
        }
      }

      if (parseSuccess) {
        recordBaseline(baselinePath);
        return;
      }

      // 方法2: 尝试使用parseBytes方法
      try {
        final parseBytesMethod = (_parser as dynamic).parseBytes;
        if (parseBytesMethod != null) {
          parseBytesMethod(dataBytes);
          parseSuccess = true;
          baselinePath = 'parseBytes';
          if (shouldLog) {
            // debugPrint('✅ [官方库解析器] 使用parseBytes方法解析成功');
          }
        }
      } catch (e) {
        if (shouldLog) {
          // debugPrint('⚠️ [官方库解析器] parseBytes方法失败: $e');
        }
      }

      if (parseSuccess) {
        recordBaseline(baselinePath);
        return;
      }

      // 方法3: 尝试逐字节解析（parseByte，仅在能力探测支持时启用）
      if (_supportsParseByte) {
        try {
          final parseByteMethod = (_parser as dynamic).parseByte;
          for (int b in data) {
            parseByteMethod(b);
          }
          parseSuccess = true;
          baselinePath = 'fallback_parseByte';
          if (shouldLog) {
            // debugPrint('✅ [官方库解析器] 使用parseByte方法解析成功');
          }
        } catch (e) {
          _supportsParseByte = false;
          if (shouldLog) {
            // debugPrint('⚠️ [官方库解析器] parseByte方法失败: $e');
          }
        }
      }

      if (parseSuccess) {
        recordBaseline(baselinePath);
        return;
      }

      // 如果所有方法都失败，记录错误
      if (shouldLog) {
        // debugPrint('❌ [官方库解析器] 所有解析方法都失败，无法解析数据');
        // debugPrint('❌ [官方库解析器] 解析器状态: _parser=${_parser != null}');
      }
      recordBaseline('all_failed');
    } catch (e) {
      // debugPrint('❌ [官方库解析器] 解析异常: $e');
      // debugPrint('堆栈: $stackTrace');
      recordBaseline('exception');
    }
  }

  /// 运行时探测解析器能力，避免热路径中对不存在 API 的反复异常开销。
  void _probeParserCapabilities() {
    _supportsParseByte = false;
    _parseByteUnsupportedLogged = false;
    if (!_parserCreated) return;
    try {
      final parseByteMethod = (_parser as dynamic).parseByte;
      _supportsParseByte = parseByteMethod is Function;
    } catch (_) {
      _supportsParseByte = false;
    }
  }

  // 分包诊断统计
  int _fragmentedPacketsDetected = 0; // 检测到的分包数据包数
  int _crossPacketMessagesDetected = 0; // 检测到的跨包消息数
  int _recoveredMessages = 0; // 成功恢复的跨包消息数
  Map<int, int> _incompleteFrameStarts = {}; // 不完整帧的起始位置（用于跨包检测）
  Map<int, DateTime> _incompleteFrameTimes = {}; // 不完整帧的检测时间（用于超时检测）
  Map<int, int> _incompleteFrameMessageIds = {}; // 不完整帧的消息ID（用于匹配恢复）
  Set<String> _processedFragments = {}; // 已处理的分包消息标识（用于避免重复计数）
  DateTime? _lastFragmentationDiagnosisTime; // 上次分包诊断时间
  static const Duration _fragmentationDiagnosisInterval = Duration(
    seconds: 5,
  ); // 分包诊断报告间隔
  static const Duration _fragmentTimeout = Duration(seconds: 2); // 分包消息超时时间

  /// 诊断分包和跨包解析问题
  void _diagnosePacketFragmentation(List<int> data) {
    if (data.isEmpty) return;

    // 控制日志频率
    final now = DateTime.now();
    final shouldLog =
        _lastFragmentationDiagnosisTime == null ||
        now.difference(_lastFragmentationDiagnosisTime!) >=
            _fragmentationDiagnosisInterval;

    // 检查数据包中是否有不完整的MAVLink帧
    for (int i = 0; i < data.length - 1; i++) {
      if (data[i] == 0xFE || data[i] == 0xFD) {
        // 找到可能的MAVLink帧头
        int payloadLen;
        int frameLen;
        bool isV2 = data[i] == 0xFD;

        if (i + 1 >= data.length) {
          // 帧头不完整，可能是跨包分割
          if (shouldLog) {
            debugPrint('⚠️ [分包诊断] 检测到不完整的帧头: offset=$i, 数据包长度=${data.length}');
          }
          _fragmentedPacketsDetected++;
          continue;
        }

        payloadLen = data[i + 1] & 0xFF;

        // 🔧 关键修复：验证payload长度的合理性
        // MAVLink协议规定payload长度最大为255字节
        // 如果payload长度 > 255，说明这不是一个有效的帧头（可能是payload数据中的0xFE/0xFD）
        if (payloadLen > 255) {
          // 这不是一个有效的帧头，跳过
          continue;
        }

        frameLen = isV2
            ? (12 + payloadLen)
            : (8 + payloadLen); // header + payload + crc

        // 🔧 关键修复：验证帧长度的合理性
        // MAVLink 1.0最大帧长度 = 8 + 255 = 263字节
        // MAVLink 2.0最大帧长度 = 12 + 255 = 267字节
        // 如果计算出的帧长度超过这个值，说明这不是一个有效的帧头
        if (frameLen > 267) {
          // 这不是一个有效的帧头，跳过
          continue;
        }

        // 检查帧是否完整
        if (i + frameLen > data.length) {
          // 帧不完整，可能是跨包分割

          // 记录不完整帧的信息
          final messageId = isV2
              ? (i + 9 < data.length
                    ? ((data[i + 7] & 0xFF) |
                          ((data[i + 8] & 0xFF) << 8) |
                          ((data[i + 9] & 0xFF) << 16))
                    : -1)
              : (i + 5 < data.length ? (data[i + 5] & 0xFF) : -1);

          // 🔧 关键修复：验证消息ID的合理性
          // MAVLink标准消息ID范围通常是0-255，某些自定义消息可能更大（但通常不超过512）
          // 如果消息ID不在合理范围内，可能是误报
          if (messageId >= 0 && messageId <= 512) {
            // 生成唯一标识，避免重复计数
            final fragmentId = '${messageId}_${i}_${frameLen}';

            // 只报告未处理过的分包消息
            if (!_processedFragments.contains(fragmentId)) {
              _processedFragments.add(fragmentId);
              _fragmentedPacketsDetected++;
              _crossPacketMessagesDetected++;

              if (shouldLog) {
                debugPrint(
                  '⚠️ [分包诊断] 检测到跨包分割的消息: messageId=$messageId, offset=$i, 需要$frameLen字节, 只有${data.length - i}字节',
                );
                debugPrint(
                  '   📦 [分包诊断] payload长度=$payloadLen字节, 数据预览(前30字节): ${data.sublist(i, i + (data.length - i < 30 ? data.length - i : 30)).map((b) => (b & 0xFF).toRadixString(16).padLeft(2, '0')).join(' ')}',
                );
              }

              // 记录不完整帧的起始位置、时间和消息ID（用于后续包检测和匹配）
              _incompleteFrameStarts[i] = frameLen;
              _incompleteFrameTimes[i] = now;
              _incompleteFrameMessageIds[i] = messageId;
            }
          }
          // 如果消息ID不在合理范围内，不报告为分包（可能是误报）
        }
      }
    }

    // 检查是否有之前记录的不完整帧在当前包中完成
    // 改进：检查数据包中是否包含完整的帧（通过查找帧头）
    final completedFrames = <int>[];
    final timeoutFrames = <int>[];

    for (final entry in _incompleteFrameStarts.entries) {
      final startOffset = entry.key;
      final expectedLength = entry.value;
      final messageId = _incompleteFrameMessageIds[startOffset] ?? -1;
      final frameTime = _incompleteFrameTimes[startOffset];

      // 检查超时
      if (frameTime != null && now.difference(frameTime) > _fragmentTimeout) {
        timeoutFrames.add(startOffset);
        if (shouldLog) {
          debugPrint(
            '⏱️ [分包诊断] 跨包消息超时: offset=$startOffset, messageId=$messageId, 期望长度=$expectedLength',
          );
        }
        continue;
      }

      // 改进：在当前数据包中查找完整的帧
      // 检查数据包开头是否有完整的帧（可能是之前不完整帧的延续）
      bool foundCompleteFrame = false;

      // 方法1: 检查数据包开头是否有完整的帧，且消息ID匹配
      if (data.length >= 10 && (data[0] == 0xFE || data[0] == 0xFD)) {
        int payloadLen = data[1] & 0xFF;
        bool isV2 = data[0] == 0xFD;
        int frameLen = isV2 ? (12 + payloadLen) : (8 + payloadLen);
        int currentMessageId = -1;

        if (isV2 && data.length >= 10) {
          currentMessageId =
              (data[7] & 0xFF) |
              ((data[8] & 0xFF) << 8) |
              ((data[9] & 0xFF) << 16);
        } else if (!isV2 && data.length >= 6) {
          currentMessageId = data[5] & 0xFF;
        }

        // 如果消息ID匹配且帧完整，认为已恢复
        if (currentMessageId == messageId && data.length >= frameLen) {
          foundCompleteFrame = true;
        }
      }

      // 方法2: 如果数据包足够大，可能包含完整的帧
      // 这是一个简化的检测，实际恢复应该通过消息解析成功来验证
      if (!foundCompleteFrame && data.length >= expectedLength) {
        // 简化处理：如果数据包足够大，假设帧已恢复
        // 注意：这不是100%准确，但可以作为一个指标
        foundCompleteFrame = true;
      }

      if (foundCompleteFrame) {
        completedFrames.add(startOffset);
        _recoveredMessages++;
        if (shouldLog) {
          debugPrint(
            '✅ [分包诊断] 跨包消息已恢复: offset=$startOffset, messageId=$messageId, 期望长度=$expectedLength',
          );
        }
      }
    }

    // 清理已完成的帧记录
    for (final offset in completedFrames) {
      _incompleteFrameStarts.remove(offset);
      _incompleteFrameTimes.remove(offset);
      _incompleteFrameMessageIds.remove(offset);
    }

    // 清理超时的帧记录
    for (final offset in timeoutFrames) {
      _incompleteFrameStarts.remove(offset);
      _incompleteFrameTimes.remove(offset);
      _incompleteFrameMessageIds.remove(offset);
    }

    // 定期报告分包诊断统计
    if (shouldLog && _fragmentedPacketsDetected > 0) {
      final recoveryRate = _crossPacketMessagesDetected > 0
          ? (_recoveredMessages / _crossPacketMessagesDetected * 100)
          : 0.0;
      debugPrint(
        '📊 [分包诊断统计] 检测到分包数据包: $_fragmentedPacketsDetected次, 跨包消息: $_crossPacketMessagesDetected次',
      );
      debugPrint(
        '   📦 [分包诊断] 当前不完整帧数: ${_incompleteFrameStarts.length}, 已恢复: $_recoveredMessages次',
      );
      if (_crossPacketMessagesDetected > 0) {
        debugPrint('   ✅ [分包诊断] 跨包消息恢复率: ${recoveryRate.toStringAsFixed(1)}%');
      }
      _lastFragmentationDiagnosisTime = now;
    }
  }

  /// 检查数据包中是否包含ATTITUDE消息的帧头（用于排查分包问题）
  void _checkForAttitudeMessageFrames(List<int> data) {
    if (data.isEmpty) return;

    // 控制日志频率（每100个数据包检查一次）
    _attitudeCheckCounter++;
    if (_attitudeCheckCounter % 100 != 0) return;

    // ATTITUDE消息ID = 30 (0x1E)
    // MAVLink 1.0: messageId在offset 5
    // MAVLink 2.0: messageId在offset 7-9（3字节，小端序）

    for (int i = 0; i < data.length - 1; i++) {
      if (data[i] == 0xFE || data[i] == 0xFD) {
        int messageId = -1;
        int payloadLen;
        int frameLen;
        bool isV2 = data[i] == 0xFD;

        if (isV2) {
          // MAVLink 2.0
          if (i + 9 < data.length) {
            payloadLen = data[i + 1] & 0xFF;
            messageId =
                (data[i + 7] & 0xFF) |
                ((data[i + 8] & 0xFF) << 8) |
                ((data[i + 9] & 0xFF) << 16);
            frameLen = 12 + payloadLen;
          } else {
            continue; // 数据不足
          }
        } else {
          // MAVLink 1.0
          if (i + 5 < data.length) {
            payloadLen = data[i + 1] & 0xFF;
            messageId = data[i + 5] & 0xFF;
            frameLen = 8 + payloadLen;
          } else {
            continue; // 数据不足
          }
        }

        // 检查是否是ATTITUDE消息（ID=30）
        if (messageId == 30) {
          _attitudeFrameDetected++;

          // 检查帧是否完整
          if (i + frameLen > data.length) {
            // 帧不完整，可能是分包
            debugPrint(
              '⚠️ [ATTITUDE检测] 检测到不完整的ATTITUDE消息帧: offset=$i, 需要$frameLen字节, 只有${data.length - i}字节',
            );
            _incompletePackets++;
          } else {
            // 帧完整，但可能解析失败
            if (_attitudeCheckCounter % 500 == 0) {
              debugPrint(
                '✅ [ATTITUDE检测] 检测到完整的ATTITUDE消息帧: offset=$i, 长度=$frameLen字节',
              );
            }
          }
        }
      }
    }
  }

  /// 按 Mission Planner 逻辑更新 GCS 链路质量：根据 MAVLink 序列号统计收包/丢包，写入 [telemetryData.linkQualityGcs]。
  void _updateLinkQualityGcs(mavlink_frame.MavlinkFrame frame) {
    try {
      final packetSeqNo = frame.sequence & 0xFF;
      final sysId = frame.systemId;
      final compId = frame.componentId;
      final key = '$sysId-$compId';
      final state = _packetStateByMav.putIfAbsent(
        key,
        () => _MavLinkPacketState(),
      );

      final now = DateTime.now();
      if (now.difference(state.lastDecayTime).inSeconds >=
          _linkQualityDecaySeconds) {
        state.packetslost *= 0.8;
        state.packetsnotlost *= 0.8;
        state.lastDecayTime = now;
      }

      final expectedPacketSeqNo = (state.recvpacketcount + 1) % 0x100;
      if (packetSeqNo != expectedPacketSeqNo &&
          packetSeqNo != state.recvpacketcount) {
        int numLost;
        if (packetSeqNo < (state.recvpacketcount + 1)) {
          numLost = 0x100 - expectedPacketSeqNo + packetSeqNo;
        } else {
          numLost = packetSeqNo - expectedPacketSeqNo;
        }
        state.packetslost += numLost;
      }

      state.packetsnotlost++;
      state.recvpacketcount = packetSeqNo;

      final total = state.packetsnotlost + state.packetslost;
      if (total > 0) {
        final lq = (state.packetsnotlost / total * 100).round().clamp(0, 100);
        telemetryData.linkQualityGcs = lq;
      }
    } catch (_) {}
  }

  /// 处理官方库解析的消息
  /// 这个方法会被MavlinkParser.stream的回调调用
  /// [frame] MavlinkFrame包含systemId和componentId
  /// [message] MavlinkMessage包含消息内容
  MavlinkEnvelope<Object> _buildEnvelope(
    mavlink_frame.MavlinkFrame frame,
    mavlink_msg.MavlinkMessage message,
  ) {
    // 性能修复：删掉 dynamic try/catch 探测 targetSystem/targetComponent。
    // 旧代码对每条消息抛 2 次 NoSuchMethodError（MavlinkMessage 接口无
    // target 字段，99% 遥测消息中招），占解析 CPU 40~60%。
    // 而这两个字段全项目零消费——MavlinkEnvelope 注释明确写业务层用
    // sourceSystem/sourceComponent 关联响应，payload 里的 target 不能用来
    // 判断来源。留 null 即可，完全等价且不抛异常。
    const int? targetSystem = null;
    const int? targetComponent = null;
    return MavlinkEnvelope<Object>(
      connectionId: connectionId,
      sourceSystem: frame.systemId,
      sourceComponent: frame.componentId,
      sequence: frame.sequence,
      messageId: message.mavlinkMessageId,
      payload: message,
      targetSystem: targetSystem,
      targetComponent: targetComponent,
      receivedAt: DateTime.now(),
    );
  }

  void _observeNetworkHeartbeat(
    MavlinkEnvelope<Object> envelope,
    mavlink_msg.MavlinkMessage message,
  ) {
    if (envelope.messageId != 0) return;
    dynamic heartbeat;
    if (message is ardupilotmega.Heartbeat) {
      heartbeat = message;
    } else if (message is common.Heartbeat) {
      heartbeat = message;
    } else {
      return;
    }
    MavlinkNetwork.instance.observeHeartbeat(
      envelope: envelope,
      autopilotType: heartbeat.autopilot,
      mavType: heartbeat.type,
      baseMode: heartbeat.baseMode,
      customMode: heartbeat.customMode,
      systemStatus: heartbeat.systemStatus,
    );
  }

  // ── 临时诊断：按消息类型统计接收频率 ────────────────────────────────
  // 目的：BLE 上 ATTITUDE 只有 5~6Hz，需要确认是模块吞吐被别的消息吃掉了，
  // 还是飞控压根没按 SR 参数发。用这份统计可以直接看到「谁在占带宽」。
  static final Map<int, int> _diagMsgCounts = <int, int>{};
  static DateTime? _diagMsgStart;
  static Timer? _diagMsgTimer;

  static const Map<int, String> _diagMsgNames = {
    0: 'HEARTBEAT',
    1: 'SYS_STATUS',
    2: 'SYSTEM_TIME',
    22: 'PARAM_VALUE',
    24: 'GPS_RAW_INT',
    27: 'RAW_IMU',
    29: 'SCALED_PRESSURE',
    30: 'ATTITUDE',
    31: 'ATTITUDE_QUATERNION',
    32: 'LOCAL_POSITION_NED',
    33: 'GLOBAL_POSITION_INT',
    35: 'RC_CHANNELS_RAW',
    36: 'SERVO_OUTPUT_RAW',
    65: 'RC_CHANNELS',
    74: 'VFR_HUD',
    77: 'COMMAND_ACK',
    105: 'HIGHRES_IMU',
    111: 'ALTITUDE',
    125: 'POWER_STATUS',
    147: 'BATTERY_STATUS',
    152: 'MEMINFO',
    163: 'AHRS',
    168: 'WIND',
    193: 'EKF_STATUS_REPORT',
    241: 'VIBRATION',
    253: 'STATUSTEXT',
    11020: 'AOA_SSA',
  };

  /// 2026-11-30 链路时序诊断开关：`--dart-define=AGC_DIAG_ATT=true` 构建时启用。
  ///
  /// release（AOT）包里 `debugPrint`/`print` 不会进 logcat，无法在真机上量化
  /// 姿态流到达节奏。这里把每条 ATTITUDE 的到达时刻攒起来，每 10 秒追加写入
  /// 公共下载目录，由 `scripts/analyze_att_timing.py` 离线算频率/间隔分布。
  /// 默认 false —— 正式包零开销、零副作用。
  static const bool _diagAttLogEnabled =
      bool.fromEnvironment('AGC_DIAG_ATT', defaultValue: false);
  static const String _diagAttLogPath =
      '/storage/emulated/0/Download/agc_att_ts.log';
  /// 每 10 秒的「各消息类型计数」快照，用于定位谁在吃 BLE 带宽。
  static const String _diagMsgLogPath =
      '/storage/emulated/0/Download/agc_msg_counts.log';
  static final List<int> _diagAttTimestamps = <int>[];

  static void _flushDiagAttTimestamps() {
    if (_diagAttTimestamps.isEmpty) return;
    final batch = _diagAttTimestamps.join(',');
    _diagAttTimestamps.clear();
    try {
      File(_diagAttLogPath).writeAsStringSync(
        '${DateTime.now().millisecondsSinceEpoch}|$batch\n',
        mode: FileMode.append,
        flush: true,
      );
    } catch (_) {
      // 诊断失败绝不能影响主链路
    }
  }

  /// 写完 `ms|elapsedSec|id:count,id:count,...`，两次快照相减即得该窗口频率。
  static void _flushDiagMsgCounts(int elapsedSec) {
    if (_diagMsgCounts.isEmpty) return;
    final parts = _diagMsgCounts.entries
        .map((e) => '${e.key}:${e.value}')
        .join(',');
    try {
      File(_diagMsgLogPath).writeAsStringSync(
        '${DateTime.now().millisecondsSinceEpoch}|$elapsedSec|$parts\n',
        mode: FileMode.append,
        flush: true,
      );
    } catch (_) {}
  }

  void _trackMessageTypeForDiagnostics(int messageId) {
    LatencyProbe.onMessage(messageId);
    if (_diagAttLogEnabled && messageId == 30) {
      _diagAttTimestamps.add(DateTime.now().microsecondsSinceEpoch);
    }
    _diagMsgStart ??= DateTime.now();
    _diagMsgCounts[messageId] = (_diagMsgCounts[messageId] ?? 0) + 1;
    _diagMsgTimer ??= Timer.periodic(const Duration(seconds: 10), (_) {
      final start = _diagMsgStart;
      if (start == null || _diagMsgCounts.isEmpty) return;
      final elapsed = DateTime.now().difference(start).inSeconds;
      if (elapsed <= 0) return;
      final sorted = _diagMsgCounts.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      final total = _diagMsgCounts.values.fold<int>(0, (a, b) => a + b);
      final summary = sorted.take(10).map((e) {
        final name = _diagMsgNames[e.key] ?? 'ID${e.key}';
        return '$name=${(e.value / elapsed).toStringAsFixed(1)}';
      }).join(' ');
      debugPrint('📊 [消息类型统计] 总=${(total / elapsed).toStringAsFixed(1)}Hz '
          '| $summary');
      if (_diagAttLogEnabled) {
        _flushDiagMsgCounts(elapsed);
        _flushDiagAttTimestamps();
      }
      _diagMsgCounts.clear();
      _diagMsgStart = DateTime.now();
    });
  }

  void _handleMessage(
    mavlink_frame.MavlinkFrame frame,
    mavlink_msg.MavlinkMessage message,
  ) {
    // 性能监控：记录解析开始时间
    final parseStartTime = DateTime.now();

    try {
      // 从frame中获取systemId和componentId（这些信息在frame中，不在message中）
      // 重要：systemId和componentId在MavlinkFrame中，不在MavlinkMessage中
      final systemId = frame.systemId;
      final componentId = frame.componentId;
      // 从message中获取messageId
      final messageId = message.mavlinkMessageId;
      onInboundMessage?.call(messageId);

      // 2026-11-30 G3-1 帧级背压：积压时只丢高频遥测帧。
      // 关键帧（HEARTBEAT/参数/任务/命令ACK/STATUSTEXT/告警等）不在白名单，
      // 永不丢弃 —— 保证控制链路与状态同步不受影响。字节层已全部保序喂入。
      if (_frameDropLevel > 0 && _droppableTelemetryIds.contains(messageId)) {
        _latencyDroppedFrameCount++;
        return;
      }

      _trackMessageTypeForDiagnostics(messageId);
      final envelope = _buildEnvelope(frame, message);
      adapterListener.dispatchEnvelope(envelope);
      MavlinkNetwork.instance.observe(envelope);
      _observeNetworkHeartbeat(envelope, message);

      // 修复：动态适配SystemID（如果过滤启用，则检查；否则接受所有消息）
      // 某些飞控使用SystemID=255，所以默认禁用过滤
      // 特别处理MAG_CAL_PROGRESS消息，确保不被过滤
      if (messageId == 191 && kDebugMode) {
        debugPrint(
          '📊 [官方库解析器] ========== 收到MAG_CAL_PROGRESS消息（ID=191）==========',
        );
        debugPrint('📊 [官方库解析器] SystemID=$systemId, ComponentID=$componentId');
        debugPrint(
          '📊 [官方库解析器] 过滤状态: filterEnabled=$filterEnabled, allowedSystemId=$allowedSystemId',
        );
      }

      if (_shouldFilterMessage(systemId, componentId, messageId: messageId)) {
        // 消息被过滤，不处理
        // 对于关键消息（SYS_STATUS, ATTITUDE, BATTERY_STATUS），记录详细日志以便调试
        if (messageId == 1 || messageId == 30 || messageId == 147) {
          debugPrint(
            '⚠️ [官方库解析器] 关键消息被过滤: MessageID=$messageId, SystemID=$systemId (允许=$allowedSystemId), ComponentID=$componentId',
          );
        }
        // 对于STATUSTEXT消息，记录日志以便调试
        if (messageId == 253) {
          // debugPrint('⚠️ [官方库解析器] STATUSTEXT消息被过滤: SystemID=$systemId (允许=$allowedSystemId)');
        }
        // 对于MAG_CAL_PROGRESS消息，绝对不能过滤
        if (messageId == 191) {
          debugPrint('❌ [官方库解析器] ❌❌❌ MAG_CAL_PROGRESS消息被过滤！这不应该发生！❌❌❌');
          debugPrint(
            '❌ [官方库解析器] SystemID=$systemId (允许=$allowedSystemId), ComponentID=$componentId',
          );
          debugPrint('❌ [官方库解析器] 强制处理此消息，忽略过滤规则');
          // 强制处理，不返回
        } else {
          // 性能监控：记录被过滤的消息（解析耗时很短）
          final parseEndTime = DateTime.now();
          final parseDuration = parseEndTime.difference(parseStartTime);
          PerformanceMonitor().recordDataParsed(
            messageId: messageId,
            duration: parseDuration,
          );
          return;
        }
      }

      // 记录收到的关键消息（用于调试）- 已关闭：频繁日志
      // if (messageId == 1 || messageId == 30 || messageId == 147) {
      //   debugPrint('✅ [官方库解析器] 收到关键消息: MessageID=$messageId (${messageId == 1 ? "SYS_STATUS" : messageId == 30 ? "ATTITUDE" : "BATTERY_STATUS"}), SystemID=$systemId, ComponentID=$componentId');
      // }

      // 对于STATUSTEXT消息，保留日志以便调试校准状态
      if (messageId == 253) {
        // STATUSTEXT日志已关闭
      }

      // 根据消息类型处理
      // 对于MAG_CAL_PROGRESS消息，记录详细日志
      if (messageId == 191 && kDebugMode) {
        debugPrint(
          '📨 [官方库解析器] ========== 进入switch语句（MAG_CAL_PROGRESS）==========',
        );
        debugPrint(
          '📨 [官方库解析器] messageId=$messageId, SystemID=$systemId, ComponentID=$componentId',
        );
        debugPrint('📨 [官方库解析器] message类型: ${message.runtimeType}');
      }

      // 记录收到的所有消息（用于调试）- 已关闭：频繁日志
      // debugPrint('📨 [官方库解析器] 收到消息: MessageID=$messageId, SystemID=$systemId, ComponentID=$componentId');
      switch (messageId) {
        case 0: // HEARTBEAT
          _handleHeartbeat(message, systemId, componentId);
          break;
        case 1: // SYS_STATUS
          // 任务目标仅由 HEARTBEAT 驱动，不再从 SYS_STATUS 同步（与 MP 一致）
          // 统计：记录主界面相关消息接收
          _recordMainUiMessage(messageId);
          _handleSysStatus(message);
          break;
        case 30: // ATTITUDE
          // 任务目标仅由 HEARTBEAT 驱动，不再从 ATTITUDE 同步（与 MP 一致）
          // 统计：记录ATTITUDE消息接收
          _attitudeMessageCount++;
          _totalParsedMessages++;
          _lastAttitudeMessageTime = DateTime.now();
          // 统计：记录主界面相关消息接收
          _recordMainUiMessage(messageId);
          // 性能监控：记录ATTITUDE消息接收（用于诊断地平仪刷新问题）
          // 注意：这里不频繁打印，避免影响性能
          _handleAttitude(message);
          break;
        case 31: // ATTITUDE_QUATERNION
          // debugPrint('📥 [官方库解析器] 收到ATTITUDE_QUATERNION消息'); // 已关闭：频繁日志
          _handleAttitudeQuaternion(message);
          break;
        case 32: // LOCAL_POSITION_NED
          _handleLocalPositionNed(message);
          break;
        case 24: // GPS_RAW_INT
          // 统计：记录主界面相关消息接收
          _recordMainUiMessage(messageId);
          _handleGpsRawInt(message);
          break;
        case 33: // GLOBAL_POSITION_INT
          // 任务目标仅由 HEARTBEAT 驱动，不再从 GLOBAL_POSITION_INT 同步（与 MP 一致）
          // 统计：记录主界面相关消息接收
          _recordMainUiMessage(messageId);
          _handleGlobalPositionInt(message);
          break;
        case 64: // LOCAL_POSITION_NED_COV
          _handleLocalPositionNedCov(message);
          break;
        case 62: // NAV_CONTROLLER_OUTPUT
          _handleNavControllerOutput(message);
          break;
        case 74: // VFR_HUD
          // 统计：记录主界面相关消息接收
          _recordMainUiMessage(messageId);
          _handleVfrHud(message);
          break;
        case 132: // DISTANCE_SENSOR
          _handleDistanceSensor(message);
          break;
        case 76: // COMMAND_LONG（ArduPilot 六面校准姿态提示 42429）
          _handleCommandLong(message);
          break;
        case 77: // COMMAND_ACK
        case 295: // COMMAND_ACK (扩展ID)
          _handleCommandAck(message);
          break;
        case 126: // SERIAL_CONTROL
          break;
        case 22: // PARAM_VALUE
          _handleParamValue(message);
          break;
        case 36: // SERVO_OUTPUT_RAW
          _handleServoOutputRaw(message);
          break;
        case 35: // RC_CHANNELS_RAW
          // 统计：记录主界面相关消息接收
          _recordMainUiMessage(messageId);
          _handleRcChannelsRaw(message, systemId, componentId);
          break;
        case 65: // RC_CHANNELS
          // 统计：记录主界面相关消息接收
          _recordMainUiMessage(messageId);
          _handleRcChannels(message, systemId, componentId);
          break;
        case 147: // BATTERY_STATUS
          // 统计：记录主界面相关消息接收
          _recordMainUiMessage(messageId);
          // debugPrint('🔋 [官方库解析器] 处理BATTERY_STATUS消息'); // 已关闭：频繁日志
          _handleBatteryStatus(message);
          break;
        case 253: // STATUSTEXT
          _handleStatusText(message);
          break;
        case 191: // MAG_CAL_PROGRESS
          if (kDebugMode) {
            debugPrint('📊 [官方库解析器] ========== 收到MAG_CAL_PROGRESS消息 ==========');
            debugPrint(
              '📊 [官方库解析器] SystemID=$systemId, ComponentID=$componentId',
            );
            debugPrint('📊 [官方库解析器] 准备调用_handleMagCalProgress...');
          }
          _handleMagCalProgress(frame, message);
          if (kDebugMode) {
            debugPrint('📊 [官方库解析器] _handleMagCalProgress调用完成');
          }
          break;
        case 192: // MAG_CAL_REPORT
          _handleMagCalReport(message);
          break;
        case 26: // SCALED_IMU
          _handleScaledImu(message);
          break;
        case 27: // RAW_IMU
          _handleRawImu(message);
          break;
        case 105: // HIGHRES_IMU
          _handleHighresImu(message);
          break;
        case 43: // MISSION_REQUEST_LIST (消息ID=43)
          _handleMissionRequestList(message);
          break;
        case 44: // MISSION_COUNT (消息ID=44)
          debugPrint(
            '🔍 [官方库解析器] 收到MISSION_COUNT消息 (MessageID=44)，准备调用_handleMissionCount',
          );
          _handleMissionCount(message);
          debugPrint('✅ [官方库解析器] _handleMissionCount调用完成');
          break;
        case 73: // MISSION_ITEM_INT (消息ID=73)
          _handleMissionItemInt(message);
          break;
        case 39: // MISSION_ITEM (MAVLink 1)
          _handleMissionItem(message);
          break;
        case 40: // MISSION_REQUEST (MAVLink 1.0, 消息ID=40) — 与 Mission Planner 一致，飞控常发 #40 而非 #51
          _handleMissionRequest(message);
          break;
        case 51: // MISSION_REQUEST_INT (消息ID=51)
          debugPrint(
            '🔍 [官方库解析器] 收到MISSION_REQUEST_INT消息 (MessageID=51)，准备调用_handleMissionRequestInt',
          );
          _handleMissionRequestInt(message);
          debugPrint('✅ [官方库解析器] _handleMissionRequestInt调用完成');
          break;
        case 47: // MISSION_ACK (消息ID=47)
          _handleMissionAck(message);
          break;
        case 42: // MISSION_CURRENT (消息ID=42)
          _handleMissionCurrent(message);
          break;
        case 118: // LOG_ENTRY
          _handleLogEntry(message);
          break;
        case 120: // LOG_DATA
          _handleLogData(message);
          break;
        case 110: // FILE_TRANSFER_PROTOCOL
          _handleFileTransferProtocol(message, systemId, componentId);
          break;
        case 12918: // OPEN_DRONE_ID_ARM_STATUS
          _handleOpenDroneIdArmStatus(message);
          break;
        case 386: // CAN_FRAME (ardupilotmega)
          _handleCanFrame(message);
          break;
        case 387: // CANFD_FRAME (ardupilotmega)
          _handleCanfdFrame(message);
          break;
        case 269: // VIDEO_STREAM_INFORMATION
          _handleVideoStreamInformation(message);
          break;
        case 127: // GPS_RTK
          _handleGpsRtkMessage(message, isGps2: false);
          break;
        case 128: // GPS2_RTK
          _handleGpsRtkMessage(message, isGps2: true);
          break;
        case 241: // VIBRATION
          _handleVibration(message);
          break;
        case 133: // TERRAIN_REQUEST
          _handleTerrainRequest(frame, message);
          break;
        case 136: // TERRAIN_REPORT
          _handleTerrainReport(frame, message);
          break;
        case 235: // HIGH_LATENCY2
          _recordMainUiMessage(messageId);
          _handleHighLatency2(message, systemId, componentId);
          break;
        case 234: // HIGH_LATENCY (deprecated)
          _handleHighLatency(message, systemId, componentId);
          break;
        default:
          final msgId =
              (message as dynamic).messageId ?? (message as dynamic).id ?? 0;
          // 对于消息ID=191，即使不在switch中，也要记录并尝试处理
          if (messageId == 191) {
            debugPrint('❌ [官方库解析器] ❌❌❌ MAG_CAL_PROGRESS消息进入了default分支！❌❌❌');
            debugPrint('❌ [官方库解析器] 这意味着消息ID不匹配或消息类型无法识别');
            debugPrint(
              '❌ [官方库解析器] messageId=$messageId, message类型: ${message.runtimeType}',
            );
            debugPrint('❌ [官方库解析器] 可能原因：使用common方言无法识别MAG_CAL_PROGRESS消息');
            // 即使进入default，也尝试手动处理
            debugPrint('❌ [官方库解析器] 尝试在default分支中手动处理MAG_CAL_PROGRESS消息...');
            _handleMagCalProgress(frame, message);
          }
        // debugPrint('⚠️ [官方库解析器] 未处理的消息类型: MessageID=$msgId');
      }

      _notifyInspector(systemId, componentId, messageId, message);

      // 性能修复：不要在解析器层对“每条消息”额外触发 onDataUpdated。
      // 业务数据更新应由各消息处理路径（adapterListener 的具体回调）驱动。
      // 否则会造成回调放大（同一消息多次刷新），在参数洪峰期显著挤占主线程，
      // 表现为“链路收包很高、有效解析/参数落库偏低”。

      // 统计：记录成功解析的消息（除了ATTITUDE，因为已经在case 30中统计）
      if (messageId != 30) {
        _totalParsedMessages++;
      }

      // 性能监控：记录解析完成（如果消息未被过滤）
      final parseEndTime = DateTime.now();
      final parseDuration = parseEndTime.difference(parseStartTime);
      PerformanceMonitor().recordDataParsed(
        messageId: messageId,
        duration: parseDuration,
      );
    } catch (e) {
      // debugPrint('❌ [官方库解析器] 处理消息异常: $e');
      // debugPrint('堆栈: $stackTrace');

      // 即使异常也要记录解析完成（用于统计）
      final parseEndTime = DateTime.now();
      final parseDuration = parseEndTime.difference(parseStartTime);
      final messageId = (message as dynamic).mavlinkMessageId ?? 0;
      PerformanceMonitor().recordDataParsed(
        messageId: messageId,
        duration: parseDuration,
      );
    }
  }

  /// 从任意消息的 frame 同步任务目标（HEARTBEAT 可能未收到或为 1/1，故用 SYS_STATUS/ATTITUDE 等遥测消息兜底）。
  void _syncMissionTargetFromFrame(
    int systemId,
    int componentId,
    String source,
  ) {
    if (systemId <= 0 || componentId <= 0) return;
    if (filterEnabled) {
      if (allowedSystemId != null && systemId != allowedSystemId) return;
      if (allowedComponentId != null && componentId != allowedComponentId) {
        return;
      }
    }
    adapterListener.syncHeartbeatSystemTarget(systemId, componentId);
    if (!(systemId == 1 &&
        componentId == 1 &&
        mavLinkDataDecoder.getLastHeartbeatSystemId() > 1)) {
      mavLinkDataDecoder.setHeartbeatSystemInfo(systemId, componentId);
    }
    if (systemId != 1 || componentId != 1) {
      debugPrint(
        '📡 [MissionTarget] 已从 $source 设置任务目标: systemId=$systemId, componentId=$componentId（上传/下载将使用此目标）',
      );
    }
    adapterListener.onDataUpdated?.call(false);
  }

  /// 处理HEARTBEAT消息
  /// [systemId] 消息来源的systemId
  /// [componentId] 消息来源的componentId，用于过滤地面站消息
  void _handleHeartbeat(
    mavlink_msg.MavlinkMessage message,
    int systemId,
    int componentId,
  ) {
    try {
      // 过滤地面站的HEARTBEAT消息（地面站componentId通常是190=MAV_COMP_ID_MISSIONPLANNER）
      // 飞控通常使用componentId=1（autopilot）
      // 如果componentId是地面站的标识，则忽略此消息
      const int mavCompIdMissionplanner = 190; // Mission Planner地面站
      if (componentId == mavCompIdMissionplanner) {
        // 忽略地面站的HEARTBEAT消息，避免解锁状态被地面站消息干扰
        // debugPrint('🔍 [官方库解析器] 过滤地面站HEARTBEAT消息: SystemID=$systemId, ComponentID=$componentId (地面站)'); // 已关闭：频繁日志
        return;
      }
      // 排除广播 compid（与 MP 连接阶段一致），不更新目标、不参与解锁/模式
      if (componentId == 0) return;

      _receivedStandardHeartbeat = true;
      onStandardHeartbeatSeen?.call();

      const int mavCompIdAutopilot1 = 1; // MAV_COMP_ID_AUTOPILOT1
      final bool fromAutopilot = componentId == mavCompIdAutopilot1;

      // 仅 AUTOPILOT1 心跳可建立载具和任务目标；其他组件挂在系统下。
      if (systemId > 0 && fromAutopilot) {
        if (systemId != 1 && kDebugMode) {
          debugPrint(
            '📡 [HEARTBEAT] 收到非默认 systemId: $systemId, componentId: $componentId（可用于 MLRS 等）',
          );
        }
        _syncMissionTargetFromFrame(systemId, componentId, 'HEARTBEAT');
        adapterListener.onHeartbeatSeen?.call(systemId, componentId);
        adapterListener.registerDeviceSeen(systemId, componentId);
      }

      // 尝试转换为Heartbeat消息（支持两种方言）
      dynamic heartbeat;
      if (message is ardupilotmega.Heartbeat) {
        heartbeat = message;
      } else if (message is common.Heartbeat) {
        heartbeat = message;
      } else {
        debugPrint('⚠️ [官方库解析器] HEARTBEAT消息类型不匹配: ${message.runtimeType}');
        return;
      }

      if (heartbeat != null) {
        // 2026-11-30 G4-3：方言已全量常驻（ardupilotmega 超集），
        // HEARTBEAT 只记录固件类型供飞行模式解码使用，不再热切换解析器。
        if (fromAutopilot && !_autopilotDetected) {
          _autopilotDetected = true;
          final autopilot = heartbeat.autopilot;
          _detectedAutopilotType = autopilot;
          debugPrint(
            '🔍 [官方库解析器] 检测到固件类型: autopilot=$autopilot（方言全量常驻，无需切换）',
          );
        }

        // 飞控类型(autopilot=3/4)的 HEARTBEAT 写入 decoder，供 decodeFlyMode 等使用；目标 ID 已在上面对所有非地面站 HEARTBEAT 同步
        final int autopilot = heartbeat.autopilot;
        final bool isAutopilotType =
            (autopilot == 3 ||
            autopilot ==
                12); // MAV_AUTOPILOT_ARDUPILOTMEGA=3, MAV_AUTOPILOT_PX4=12
        if (fromAutopilot || isAutopilotType) {
          mavLinkDataDecoder.setHeartbeatSystemInfo(systemId, componentId);
        }

        // 仅用飞控(componentId=1)的 HEARTBEAT 更新解锁/飞行模式，避免多源 HEARTBEAT 导致解锁状态闪烁
        if (fromAutopilot) {
          // 直接使用官方库解析的Heartbeat对象，不再手动构造TelemetryData
          // 这是推荐的方式，避免重复解析和格式检测错误
          // 注意：需要转换为 common.Heartbeat 类型，因为 decodeFlyModeFromHeartbeat 接受该类型
          if (heartbeat is common.Heartbeat) {
            mavLinkDataDecoder.decodeFlyModeFromHeartbeat(heartbeat);
          } else if (heartbeat is ardupilotmega.Heartbeat) {
            // ardupilotmega.Heartbeat 与 common.Heartbeat 结构相同，可以安全转换
            // 创建一个 common.Heartbeat 对象用于解码
            final commonHeartbeat = common.Heartbeat(
              type: heartbeat.type,
              autopilot: heartbeat.autopilot,
              baseMode: heartbeat.baseMode,
              customMode: heartbeat.customMode,
              systemStatus: heartbeat.systemStatus,
              mavlinkVersion: heartbeat.mavlinkVersion,
            );
            mavLinkDataDecoder.decodeFlyModeFromHeartbeat(commonHeartbeat);
          }

          // 触发UI更新（HEARTBEAT不是关键数据，使用节流）
          adapterListener.onDataUpdated?.call(false);
        }
      }
    } catch (e) {
      // debugPrint('❌ [官方库解析器] 处理HEARTBEAT异常: $e');
      // debugPrint('堆栈: $stackTrace');
    }
  }

  /// HIGH_LATENCY2 / HIGH_LATENCY 共用：等同 MP SetupMavConnect，替代 HEARTBEAT 建立链路目标
  void _registerHighLatencyLink(
    int systemId,
    int componentId,
    String source,
    dynamic hl,
  ) {
    const int mavCompIdMissionplanner = 190;
    if (componentId == mavCompIdMissionplanner || componentId == 0) return;

    if (systemId > 0 && componentId > 0) {
      _syncMissionTargetFromFrame(systemId, componentId, source);
      adapterListener.onHeartbeatSeen?.call(systemId, componentId);
      adapterListener.registerDeviceSeen(systemId, componentId);
    }

    if (!_autopilotDetected && hl != null) {
      _autopilotDetected = true;
      final autopilot = hl.autopilot as int;
      _detectedAutopilotType = autopilot;
      if (autopilot == 3 && _dialectType != 'ardupilotmega') {
        _recreateParserWithDialect('ardupilotmega');
      }
    }

    mavLinkDataDecoder.setHeartbeatSystemInfo(systemId, componentId);
    adapterListener.syncHeartbeatSystemTarget(systemId, componentId);

    if (!_receivedStandardHeartbeat && !_hlOnlyLinkNotified) {
      _hlOnlyLinkNotified = true;
      onHighLatencyOnlyLinkSeen?.call(systemId, componentId);
    }
  }

  /// 处理 HIGH_LATENCY2 (235) — 对齐 Mission Planner CurrentState
  void _handleHighLatency2(
    mavlink_msg.MavlinkMessage message,
    int systemId,
    int componentId,
  ) {
    try {
      dynamic hl;
      if (message is ardupilotmega.HighLatency2) {
        hl = message;
      } else if (message is common.HighLatency2) {
        hl = message;
      } else {
        return;
      }

      final mavType = hl.type as int;
      if (mavType == 6) return; // MAV_TYPE_GCS

      _registerHighLatencyLink(systemId, componentId, 'HIGH_LATENCY2', hl);
      mavLinkDataDecoder.decodeHighLatency2(
        hl,
        systemId: systemId,
        componentId: componentId,
      );
      adapterListener.onDataUpdated?.call(false);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ [官方库解析器] 处理HIGH_LATENCY2异常: $e');
      }
    }
  }

  /// 处理 HIGH_LATENCY (234, deprecated)
  void _handleHighLatency(
    mavlink_msg.MavlinkMessage message,
    int systemId,
    int componentId,
  ) {
    try {
      dynamic hl;
      if (message is ardupilotmega.HighLatency) {
        hl = message;
      } else if (message is common.HighLatency) {
        hl = message;
      } else {
        return;
      }

      _registerHighLatencyLink(systemId, componentId, 'HIGH_LATENCY', null);
      mavLinkDataDecoder.decodeHighLatency(
        hl,
        systemId: systemId,
        componentId: componentId,
      );
      adapterListener.onDataUpdated?.call(false);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('❌ [官方库解析器] 处理HIGH_LATENCY异常: $e');
      }
    }
  }

  /// 处理SYS_STATUS消息
  void _handleSysStatus(mavlink_msg.MavlinkMessage message) {
    try {
      // 支持两种方言
      dynamic sysStatus;
      if (message is ardupilotmega.SysStatus) {
        sysStatus = message;
      } else if (message is common.SysStatus) {
        sysStatus = message;
      } else {
        return;
      }

      if (sysStatus != null) {
        // debugPrint('📊 [官方库解析器] SYS_STATUS: voltage=${sysStatus.voltageBattery}mV, current=${sysStatus.currentBattery}cA, batteryRemaining=${sysStatus.batteryRemaining}%'); // 已关闭：频繁日志

        // 提取传感器状态
        telemetryData.sensorsPresent = sysStatus.onboardControlSensorsPresent;
        telemetryData.sensorsEnabled = sysStatus.onboardControlSensorsEnabled;
        telemetryData.sensorsHealth = sysStatus.onboardControlSensorsHealth;

        // CPU 主循环负载（0–1000 → 0%–100%）
        final rawLoad = sysStatus.load;
        if (rawLoad is int && rawLoad >= 0) {
          adapterListener.onLoadData(rawLoad);
        }

        // 提取电池电压（单位：mV）
        final voltageBattery = sysStatus.voltageBattery;
        if (voltageBattery > 0 && voltageBattery < 0xFFFF) {
          // 转换为伏特
          final voltage = voltageBattery / 1000.0;
          // debugPrint('🔋 [官方库解析器] SYS_STATUS: 调用onVBATData, voltage=${voltage}V (${voltageBattery}mV)'); // 已关闭：频繁日志
          adapterListener.onVBATData(voltage);
        } else {
          // debugPrint('⚠️ [官方库解析器] SYS_STATUS: 电压值为0或无效: ${voltageBattery}mV'); // 已关闭：频繁日志
        }

        // 提取电池电流（单位：cA）
        // 修复：过滤负值和无效值，电池电流应该是正值（放电）或0（无电流）
        final currentBattery = sysStatus.currentBattery;
        if (currentBattery > 0) {
          // 只处理正值，负值可能是错误数据
          // 转换为安培
          final current = currentBattery / 100.0;
          // debugPrint('📊 [官方库解析器] SYS_STATUS: 调用onCurrentData, current=${current}A'); // 已关闭：频繁日志
          adapterListener.onCurrentData(current);
        } else if (currentBattery < 0) {
          // 记录负值但忽略（可能是数据错误）
          // debugPrint('⚠️ [官方库解析器] SYS_STATUS: 检测到负电流值 ${currentBattery}cA，忽略（可能是数据错误）'); // 已关闭：频繁日志
        } else {
          // debugPrint('⚠️ [官方库解析器] SYS_STATUS: 电流值为0: ${currentBattery}cA'); // 已关闭：频繁日志
        }

        // 提取电池剩余百分比
        final batteryRemaining = sysStatus.batteryRemaining;
        // 修复：即使batteryRemaining为0也要传递，因为0可能是有效值（电池完全耗尽）
        // 但onCapacityData方法会检查并决定是否更新（避免用无效的0覆盖有效值）
        if (batteryRemaining >= 0 && batteryRemaining <= 100) {
          adapterListener.onCapacityData(batteryRemaining.toDouble());
        } else {
          // 如果 batteryRemaining 不在有效范围内，按值变化/时间节流日志，避免热路径刷屏。
          final now = DateTime.now();
          final shouldLog =
              _enablePacketDiagnostics &&
              (_lastBatteryRemainingWarnAt == null ||
                  now.difference(_lastBatteryRemainingWarnAt!) >=
                      const Duration(seconds: 30) ||
                  _lastBatteryRemainingWarnValue != batteryRemaining);
          if (shouldLog) {
            _lastBatteryRemainingWarnAt = now;
            _lastBatteryRemainingWarnValue = batteryRemaining;
            debugPrint(
              '⚠️ [官方库解析器] SYS_STATUS: batteryRemaining值异常: $batteryRemaining% (应在0-100范围内)',
            );
          }
        }
      }
    } catch (e) {
      // debugPrint('❌ [官方库解析器] 处理SYS_STATUS异常: $e');
    }
  }

  /// 处理ATTITUDE消息
  void _handleAttitude(mavlink_msg.MavlinkMessage message) {
    try {
      // debugPrint('🔍 [官方库解析器] _handleAttitude: 消息类型=${message.runtimeType}, 方言类型=$_dialectType'); // 已关闭：频繁日志

      // 支持两种方言，使用动态访问以兼容不同版本
      dynamic attitude;
      double? roll, pitch, yaw;
      double? rollspeed, pitchspeed, yawspeed;

      // 方法1: 尝试类型检查
      if (message is ardupilotmega.Attitude) {
        attitude = message;
        // debugPrint('✅ [官方库解析器] ATTITUDE: 检测到ardupilotmega.Attitude类型'); // 已关闭：频繁日志
      } else if (message is common.Attitude) {
        attitude = message;
        // debugPrint('✅ [官方库解析器] ATTITUDE: 检测到common.Attitude类型'); // 已关闭：频繁日志
      } else {
        // 方法2: 尝试动态访问（兼容不同版本的dart_mavlink库）
        // debugPrint('⚠️ [官方库解析器] ATTITUDE: 类型检查失败，尝试动态访问'); // 已关闭：频繁日志
        try {
          // 尝试作为动态对象访问
          final dynamic msg = message;
          roll = msg.roll?.toDouble() ?? (msg.roll is double ? msg.roll : null);
          pitch =
              msg.pitch?.toDouble() ?? (msg.pitch is double ? msg.pitch : null);
          yaw = msg.yaw?.toDouble() ?? (msg.yaw is double ? msg.yaw : null);
          rollspeed =
              msg.rollspeed?.toDouble() ??
              (msg.rollspeed is double ? msg.rollspeed : null);
          pitchspeed =
              msg.pitchspeed?.toDouble() ??
              (msg.pitchspeed is double ? msg.pitchspeed : null);
          yawspeed =
              msg.yawspeed?.toDouble() ??
              (msg.yawspeed is double ? msg.yawspeed : null);

          if (roll != null && pitch != null && yaw != null) {
            // debugPrint('✅ [官方库解析器] ATTITUDE: 通过动态访问成功获取数据'); // 已关闭：频繁日志
            attitude = message; // 标记为成功
          } else {
            debugPrint(
              '❌ [官方库解析器] ATTITUDE: 动态访问失败，roll=$roll, pitch=$pitch, yaw=$yaw',
            );
            debugPrint('🔍 [官方库解析器] ATTITUDE: 消息对象属性: ${msg.runtimeType}');
            // 尝试打印所有属性
            try {
              debugPrint('🔍 [官方库解析器] ATTITUDE: 尝试访问所有可能的属性名...');
            } catch (e) {
              debugPrint('❌ [官方库解析器] ATTITUDE: 无法访问消息属性: $e');
            }
          }
        } catch (e, stackTrace) {
          debugPrint('❌ [官方库解析器] ATTITUDE: 动态访问异常: $e');
          debugPrint('堆栈: $stackTrace');
        }
      }

      // 如果通过类型检查获取到attitude对象，提取数据
      if (attitude != null && roll == null) {
        try {
          roll =
              attitude.roll?.toDouble() ??
              (attitude.roll is double ? attitude.roll : null);
          pitch =
              attitude.pitch?.toDouble() ??
              (attitude.pitch is double ? attitude.pitch : null);
          yaw =
              attitude.yaw?.toDouble() ??
              (attitude.yaw is double ? attitude.yaw : null);
          rollspeed =
              attitude.rollspeed?.toDouble() ??
              (attitude.rollspeed is double ? attitude.rollspeed : null);
          pitchspeed =
              attitude.pitchspeed?.toDouble() ??
              (attitude.pitchspeed is double ? attitude.pitchspeed : null);
          yawspeed =
              attitude.yawspeed?.toDouble() ??
              (attitude.yawspeed is double ? attitude.yawspeed : null);
          final boot = attitude.timeBootMs;
          if (boot is int) LatencyProbe.onAttitude(boot);
        } catch (e) {
          debugPrint('❌ [官方库解析器] ATTITUDE: 从attitude对象提取数据失败: $e');
        }
      }

      // 检查数据是否有效
      if (roll != null && pitch != null && yaw != null) {
        // 转换为度数（ATTITUDE消息中的值是弧度）
        const double radToDeg = 180.0 / 3.141592653589793;
        final rollDeg = roll * radToDeg;
        final pitchDeg = pitch * radToDeg;
        final yawDeg = yaw * radToDeg;

        // debugPrint('🎯 [官方库解析器] ATTITUDE: roll=${rollDeg.toStringAsFixed(2)}°, pitch=${pitchDeg.toStringAsFixed(2)}°, yaw=${yawDeg.toStringAsFixed(2)}°'); // 已关闭：频繁日志
        // debugPrint('🎯 [官方库解析器] ATTITUDE: 原始值(弧度) roll=$roll, pitch=$pitch, yaw=$yaw'); // 已关闭：频繁日志

        // 直接调用adapterListener的方法更新姿态数据（修复姿态数据未刷新问题）
        adapterListener.onRollData(rollDeg);
        adapterListener.onPitchData(pitchDeg);
        // yaw：仅用于姿态（地平仪），不要复用 heading 回调，避免罗盘/姿态互相覆盖导致跳动
        adapterListener.onYawData(yawDeg);

        // 同时更新rollSpeed、pitchSpeed、yawSpeed
        if (rollspeed != null) {
          telemetryData.rollSpeed = rollspeed * radToDeg;
        }
        if (pitchspeed != null) {
          telemetryData.pitchSpeed = pitchspeed * radToDeg;
        }
        if (yawspeed != null) {
          telemetryData.yawSpeed = yawspeed * radToDeg;
        }

        // debugPrint('✅ [官方库解析器] ATTITUDE数据已更新并通知UI'); // 已关闭：频繁日志
      } else {
        debugPrint(
          '❌ [官方库解析器] ATTITUDE消息解析失败: roll=$roll, pitch=$pitch, yaw=$yaw',
        );
        debugPrint(
          '🔍 [官方库解析器] ATTITUDE: 消息类型=${message.runtimeType}, 方言=$_dialectType',
        );
      }
    } catch (e, stackTrace) {
      debugPrint('❌ [官方库解析器] 处理ATTITUDE异常: $e');
      debugPrint('堆栈: $stackTrace');
    }
  }

  /// 处理ATTITUDE_QUATERNION消息（消息ID=31）
  /// 将四元数转换为欧拉角（roll, pitch, yaw）
  /// 参考：MAVLink规范 ATTITUDE_QUATERNION消息格式
  void _handleAttitudeQuaternion(mavlink_msg.MavlinkMessage message) {
    try {
      // 支持两种方言
      dynamic attitudeQuat;
      if (message is ardupilotmega.AttitudeQuaternion) {
        attitudeQuat = message;
      } else if (message is common.AttitudeQuaternion) {
        attitudeQuat = message;
      } else {
        return;
      }

      if (attitudeQuat != null) {
        // 获取四元数分量（q1, q2, q3, q4对应w, x, y, z）
        // 注意：MAVLink中q1是w（标量），q2是x，q3是y，q4是z
        double? q1, q2, q3, q4;
        try {
          q1 =
              attitudeQuat.q1?.toDouble() ??
              (attitudeQuat.q1 is double ? attitudeQuat.q1 : null);
          q2 =
              attitudeQuat.q2?.toDouble() ??
              (attitudeQuat.q2 is double ? attitudeQuat.q2 : null);
          q3 =
              attitudeQuat.q3?.toDouble() ??
              (attitudeQuat.q3 is double ? attitudeQuat.q3 : null);
          q4 =
              attitudeQuat.q4?.toDouble() ??
              (attitudeQuat.q4 is double ? attitudeQuat.q4 : null);
        } catch (e) {
          debugPrint(
            '❌ [官方库解析器] ATTITUDE_QUATERNION: 从attitudeQuat对象提取数据失败: $e',
          );
        }

        // 检查数据是否有效
        if (q1 != null && q2 != null && q3 != null && q4 != null) {
          // 四元数到欧拉角转换（ZYX顺序，MAVLink标准）
          // q1=w, q2=x, q3=y, q4=z
          final w = q1;
          final x = q2;
          final y = q3;
          final z = q4;

          // 转换为欧拉角（弧度）
          // roll (绕X轴旋转)
          final rollRad = math.atan2(
            2.0 * (w * x + y * z),
            1.0 - 2.0 * (x * x + y * y),
          );

          // pitch (绕Y轴旋转)
          final sinPitch = 2.0 * (w * y - z * x);
          final pitchRad = math.asin(sinPitch.clamp(-1.0, 1.0));

          // yaw (绕Z轴旋转)
          final yawRad = math.atan2(
            2.0 * (w * z + x * y),
            1.0 - 2.0 * (y * y + z * z),
          );

          // 转换为度数
          const double radToDeg = 180.0 / 3.141592653589793;
          final rollDeg = rollRad * radToDeg;
          final pitchDeg = pitchRad * radToDeg;
          final yawDeg = yawRad * radToDeg;

          // 注意：pitch需要取反（与ATTITUDE消息保持一致）
          final pitchDegCorrected = -pitchDeg;

          // debugPrint('🎯 [官方库解析器] ATTITUDE_QUATERNION: roll=${rollDeg.toStringAsFixed(2)}°, pitch=${pitchDegCorrected.toStringAsFixed(2)}°, yaw=${yawDeg.toStringAsFixed(2)}°'); // 已关闭：频繁日志

          // 更新姿态数据（与ATTITUDE消息使用相同的回调）
          adapterListener.onRollData(rollDeg);
          adapterListener.onPitchData(pitchDegCorrected);
          // yaw：仅用于姿态（地平仪）
          adapterListener.onYawData(yawDeg);

          // 同时更新角速度（如果可用）
          try {
            final rollspeed =
                attitudeQuat.rollspeed?.toDouble() ??
                (attitudeQuat.rollspeed is double
                    ? attitudeQuat.rollspeed
                    : null);
            final pitchspeed =
                attitudeQuat.pitchspeed?.toDouble() ??
                (attitudeQuat.pitchspeed is double
                    ? attitudeQuat.pitchspeed
                    : null);
            final yawspeed =
                attitudeQuat.yawspeed?.toDouble() ??
                (attitudeQuat.yawspeed is double
                    ? attitudeQuat.yawspeed
                    : null);

            if (rollspeed != null) {
              telemetryData.rollSpeed = rollspeed * radToDeg;
            }
            if (pitchspeed != null) {
              telemetryData.pitchSpeed = pitchspeed * radToDeg;
            }
            if (yawspeed != null) {
              telemetryData.yawSpeed = yawspeed * radToDeg;
            }
          } catch (e) {
            // 角速度字段可能不存在，忽略错误
          }

          // debugPrint('✅ [官方库解析器] ATTITUDE_QUATERNION数据已更新并通知UI'); // 已关闭：频繁日志
        } else {
          debugPrint(
            '❌ [官方库解析器] ATTITUDE_QUATERNION消息解析失败: q1=$q1, q2=$q2, q3=$q3, q4=$q4',
          );
          debugPrint(
            '🔍 [官方库解析器] ATTITUDE_QUATERNION: 消息类型=${message.runtimeType}, 方言=$_dialectType',
          );
        }
      }
    } catch (e, stackTrace) {
      debugPrint('❌ [官方库解析器] 处理ATTITUDE_QUATERNION异常: $e');
      debugPrint('堆栈: $stackTrace');
    }
  }

  /// 处理GLOBAL_POSITION_INT消息
  void _handleGlobalPositionInt(mavlink_msg.MavlinkMessage message) {
    try {
      // 支持两种方言
      dynamic gps;
      if (message is ardupilotmega.GlobalPositionInt) {
        gps = message;
      } else if (message is common.GlobalPositionInt) {
        gps = message;
      } else {
        return;
      }

      if (gps != null) {
        // debugPrint('🌍 [官方库解析器] GLOBAL_POSITION_INT: lat=${gps.lat / 1e7}°, lon=${gps.lon / 1e7}°, alt=${gps.alt / 1000.0}m, relativeAlt=${gps.relativeAlt / 1000.0}m');

        // 转换为度数和米
        final latitude = gps.lat / 1e7;
        final longitude = gps.lon / 1e7;
        final altitude = gps.alt / 1000.0; // 转换为米（MSL高度）
        final relativeAltitude = gps.relativeAlt / 1000.0; // 转换为米（相对高度）

        // 更新GPS数据
        adapterListener.onGPSData(latitude, longitude);
        adapterListener.onGPSAltitudeData(altitude); // 海拔高度（MSL）
        adapterListener.onRelativeAltitudeData(relativeAltitude); // 相对高度（相对起飞点）

        // 更新地面速度（m/s）。NED: vx=北向 cm/s，vy=东向 cm/s，地速 = sqrt(vx^2+vy^2)/100
        final vxCms = gps.vx.toDouble();
        final vyCms = gps.vy.toDouble();
        final groundSpeed = math.sqrt(vxCms * vxCms + vyCms * vyCms) / 100.0;
        adapterListener.onGSpeedData(groundSpeed);
        // 地面航向（预测飞行轨迹方向）：与 MP 一致，地速 > 0.5 m/s 时由速度矢量计算
        if (groundSpeed > 0.5) {
          final cogRad = math.atan2(vyCms, vxCms);
          double cogDeg = cogRad * 180.0 / math.pi;
          if (cogDeg < 0) cogDeg += 360.0;
          adapterListener.onCourseOverGround(cogDeg);
        }
        // 与原安卓实现对齐：罗盘 heading 优先来自 VFR_HUD.heading。
        // GLOBAL_POSITION_INT.hdg 在无 GPS/无效时可能为 0 或 65535（unknown），容易覆盖有效航向导致跳动。
        // 如确需兜底，可在确认无 VFR_HUD 时再启用，并过滤 hdg=65535。

        // debugPrint('🌍 [官方库解析器] GLOBAL_POSITION_INT数据已更新: lat=$latitude°, lon=$longitude°, alt=${altitude}m, relativeAlt=${relativeAltitude}m, speed=${groundSpeed}m/s, heading=${heading}°');
      }
    } catch (e) {
      // debugPrint('❌ [官方库解析器] 处理GLOBAL_POSITION_INT异常: $e');
      // debugPrint('堆栈: $stackTrace');
    }
  }

  /// LOCAL_POSITION_NED (32)
  void _handleLocalPositionNed(mavlink_msg.MavlinkMessage message) {
    try {
      dynamic m;
      if (message is ardupilotmega.LocalPositionNed) {
        m = message;
      } else if (message is common.LocalPositionNed) {
        m = message;
      } else {
        return;
      }
      final payload = m.serialize();
      final raw = payload.buffer.asUint8List(
        payload.offsetInBytes,
        payload.lengthInBytes,
      );
      adapterListener.onLocalPositionNed(List<int>.from(raw));
    } catch (e) {
      debugPrint('❌ [官方库解析器] 处理LOCAL_POSITION_NED异常: $e');
    }
  }

  /// LOCAL_POSITION_NED_COV (64) — 带协方差的本地 NED 位置（视觉/融合估计等）
  void _handleLocalPositionNedCov(mavlink_msg.MavlinkMessage message) {
    try {
      if (message is ardupilotmega.LocalPositionNedCov ||
          message is common.LocalPositionNedCov) {
        // 已由 dart_mavlink 解析；主界面位置仍以 GLOBAL_POSITION_INT / GPS 为主，避免与 GPS 抢写。
      }
    } catch (e) {
      debugPrint('❌ [官方库解析器] 处理LOCAL_POSITION_NED_COV异常: $e');
    }
  }

  /// 处理GPS_RAW_INT消息
  void _handleGpsRawInt(mavlink_msg.MavlinkMessage message) {
    try {
      // 支持两种方言
      dynamic gpsRaw;
      if (message is ardupilotmega.GpsRawInt) {
        gpsRaw = message;
      } else if (message is common.GpsRawInt) {
        gpsRaw = message;
      } else {
        return;
      }

      if (gpsRaw != null) {
        // GPS_RAW_INT消息包含：fixType, satellitesVisible, lat, lon, eph, epv等
        // debugPrint('📡 [官方库解析器] GPS_RAW_INT: fixType=${gpsRaw.fixType}, satellites=${gpsRaw.satellitesVisible}, eph=${gpsRaw.eph}, epv=${gpsRaw.epv}');

        // 更新GPS状态（fixType和卫星数量）
        final fixType = gpsRaw.fixType;
        final satellitesVisible = gpsRaw.satellitesVisible;
        final gpsFix = fixType > 2; // 2D或3D定位为true
        adapterListener.onGPSState(satellitesVisible, gpsFix, fixType);

        // 有有效定位时，用 GPS_RAW_INT 的 lat/lon 更新坐标（避免只收到 GPS_RAW_INT 时“已定位但无坐标”）
        if (fixType >= 2) {
          final latDeg = (gpsRaw.lat ?? 0) / 1e7;
          final lonDeg = (gpsRaw.lon ?? 0) / 1e7;
          if ((latDeg != 0.0 || lonDeg != 0.0) &&
              latDeg >= -90.0 &&
              latDeg <= 90.0 &&
              lonDeg >= -180.0 &&
              lonDeg <= 180.0) {
            adapterListener.onGPSData(latDeg, lonDeg);
          }
        }

        // 更新GPS精度（eph和epv，单位是cm，需要转换为米）
        final eph = gpsRaw.eph / 100.0; // 转换为米
        final epv = gpsRaw.epv / 100.0; // 转换为米
        adapterListener.onGPSAccuracy(eph, epv);
        // 地面航向（COG）：与 MP 一致，地速 > 0.5 m/s 时更新，cog 为 centidegrees，65535 表示未知
        final velCms = gpsRaw.vel;
        final cogCdeg = gpsRaw.cog;
        if (velCms != null &&
            cogCdeg != null &&
            velCms > 50 &&
            cogCdeg != 65535) {
          adapterListener.onCourseOverGround(cogCdeg / 100.0);
        }
        // debugPrint('📡 [官方库解析器] GPS_RAW_INT数据已更新: fixType=$fixType, satellites=$satellitesVisible, eph=${eph}m, epv=${epv}m');
      }
    } catch (e) {
      debugPrint('❌ [官方库解析器] 处理GPS_RAW_INT异常: $e');
      // debugPrint('堆栈: $stackTrace');
    }
  }

  /// 处理VFR_HUD消息
  void _handleVfrHud(mavlink_msg.MavlinkMessage message) {
    try {
      // 支持两种方言
      dynamic vfrHud;
      if (message is ardupilotmega.VfrHud) {
        vfrHud = message;
      } else if (message is common.VfrHud) {
        vfrHud = message;
      } else {
        return;
      }

      if (vfrHud != null) {
        // debugPrint('📊 [官方库解析器] VFR_HUD: airSpeed=${vfrHud.airspeed}m/s, groundSpeed=${vfrHud.groundspeed}m/s, heading=${vfrHud.heading}°, alt=${vfrHud.alt}m, climb=${vfrHud.climb}m/s');

        // 更新地面速度（m/s）
        adapterListener.onGSpeedData(vfrHud.groundspeed);

        // 更新空速（m/s）
        adapterListener.onAirSpeed(vfrHud.airspeed);

        // 更新航向（度）
        // 修复：heading可能是int或double类型，需要转换为double
        final headingValue = vfrHud.heading is int
            ? (vfrHud.heading as int).toDouble()
            : (vfrHud.heading as num).toDouble();
        adapterListener.onHeadingData(headingValue);

        // 更新高度（米）。VFR_HUD.alt 为 MSL 海拔，使用 onGPSAltitudeData
        adapterListener.onGPSAltitudeData(vfrHud.alt);

        // 更新垂直速度（m/s）
        adapterListener.onVSpeedData(vfrHud.climb);

        final throttleValue = vfrHud.throttle is int
            ? vfrHud.throttle as int
            : (vfrHud.throttle as num).toInt();
        adapterListener.onThrottle(throttleValue);

        // debugPrint('📊 [官方库解析器] VFR_HUD数据已更新: airSpeed=${vfrHud.airspeed}m/s, groundSpeed=${vfrHud.groundspeed}m/s, heading=${vfrHud.heading}°, alt=${vfrHud.alt}m, climb=${vfrHud.climb}m/s');
      }
    } catch (e) {
      // debugPrint('❌ [官方库解析器] 处理VFR_HUD异常: $e');
    }
  }

  void _handleNavControllerOutput(mavlink_msg.MavlinkMessage message) {
    try {
      dynamic nav;
      if (message is ardupilotmega.NavControllerOutput) {
        nav = message;
      } else if (message is common.NavControllerOutput) {
        nav = message;
      } else {
        return;
      }
      adapterListener.applyNavControllerOutput(
        navRoll: (nav.navRoll as num).toDouble(),
        navPitch: (nav.navPitch as num).toDouble(),
        altError: (nav.altError as num).toDouble(),
        aspdError: (nav.aspdError as num).toDouble(),
        xtrackError: (nav.xtrackError as num).toDouble(),
        navBearing: (nav.navBearing as num).toDouble(),
        targetBearing: (nav.targetBearing as num).toDouble(),
        wpDist: (nav.wpDist as num).toDouble(),
      );
    } catch (_) {}
  }

  void _handleDistanceSensor(mavlink_msg.MavlinkMessage message) {
    try {
      dynamic sensor;
      if (message is ardupilotmega.DistanceSensor) {
        sensor = message;
      } else if (message is common.DistanceSensor) {
        sensor = message;
      } else {
        return;
      }
      final cm = (sensor.currentDistance as num).toInt();
      adapterListener.onDistanceData(cm);
    } catch (_) {}
  }

  /// 处理COMMAND_LONG消息（ArduPilot ACCELCAL_VEHICLE_POS 等）
  void _handleCommandLong(mavlink_msg.MavlinkMessage message) {
    try {
      dynamic cmd;
      if (message is ardupilotmega.CommandLong) {
        cmd = message;
      } else if (message is common.CommandLong) {
        cmd = message;
      } else {
        return;
      }

      final bytes = ByteData(33);
      bytes.setFloat32(0, cmd.param1, Endian.little);
      bytes.setFloat32(4, cmd.param2, Endian.little);
      bytes.setFloat32(8, cmd.param3, Endian.little);
      bytes.setFloat32(12, cmd.param4, Endian.little);
      bytes.setFloat32(16, cmd.param5, Endian.little);
      bytes.setFloat32(20, cmd.param6, Endian.little);
      bytes.setFloat32(24, cmd.param7, Endian.little);
      bytes.setUint16(28, cmd.command, Endian.little);
      bytes.setUint8(30, cmd.targetSystem);
      bytes.setUint8(31, cmd.targetComponent);
      bytes.setUint8(32, cmd.confirmation);
      adapterListener.onCommandLong(bytes.buffer.asUint8List(0, 33).toList());
    } catch (e, stackTrace) {
      debugPrint('❌ [官方库解析器] 处理COMMAND_LONG异常: $e');
      debugPrint('堆栈: $stackTrace');
    }
  }

  /// 处理COMMAND_ACK消息
  void _handleCommandAck(mavlink_msg.MavlinkMessage message) {
    try {
      // 支持两种方言
      dynamic ack;
      if (message is ardupilotmega.CommandAck) {
        ack = message;
      } else if (message is common.CommandAck) {
        ack = message;
      } else {
        return;
      }

      if (ack != null) {
        // 保留COMMAND_ACK日志，因为校准命令需要这个日志
        debugPrint(
          '📨 [官方库解析器] COMMAND_ACK: command=${ack.command}, result=${ack.result}, progress=${ack.progress}, targetSystem=${ack.targetSystem}, targetComponent=${ack.targetComponent}',
        );

        // 传递给adapterListener
        // 注意：由于pack()方法可能不存在，我们直接使用解析的数据
        // 构造原始字节数据（COMMAND_ACK消息格式）
        final ackBytes = <int>[
          ack.command & 0xFF,
          (ack.command >> 8) & 0xFF,
          ack.result,
          ack.progress & 0xFF,
          (ack.progress >> 8) & 0xFF,
          (ack.progress >> 16) & 0xFF,
          (ack.progress >> 24) & 0xFF,
          ack.resultParam2 & 0xFF,
          (ack.resultParam2 >> 8) & 0xFF,
          (ack.resultParam2 >> 16) & 0xFF,
          (ack.resultParam2 >> 24) & 0xFF,
          ack.targetSystem,
          ack.targetComponent,
        ];
        // 保留COMMAND_ACK日志，因为校准命令需要这个日志
        debugPrint(
          '📨 [官方库解析器] COMMAND_ACK已传递给adapterListener: command=${ack.command}, result=${ack.result}',
        );
        adapterListener.onCommandAck(ackBytes);
      }
    } catch (e, stackTrace) {
      // debugPrint('❌ [官方库解析器] 处理COMMAND_ACK异常: $e');
      debugPrint('堆栈: $stackTrace');
    }
  }


  /// 处理PARAM_VALUE消息
  void _handleParamValue(mavlink_msg.MavlinkMessage message) {
    try {
      // 支持两种方言：ardupilotmega 和 common
      // ardupilotmega 方言包含所有 common 消息，所以两种方言的 ParamValue 结构相同
      dynamic param;
      if (message is ardupilotmega.ParamValue) {
        param = message;
        // debugPrint('📋 [官方库解析器] PARAM_VALUE消息（ardupilotmega方言）');
      } else if (message is common.ParamValue) {
        param = message;
        // debugPrint('📋 [官方库解析器] PARAM_VALUE消息（common方言）');
      } else {
        debugPrint('❌ [官方库解析器] PARAM_VALUE消息类型不匹配: ${message.runtimeType}');
        return;
      }

      if (param != null) {
        // 先取 param_id，用于区分「按名响应」
        List<int> paramIdBytes = param.paramId is List<int>
            ? param.paramId as List<int>
            : [];
        String paramIdStr = String.fromCharCodes(
          paramIdBytes.where((b) => b != 0),
        ).trim();

        // 验证 paramIndex：65535(0xFFFF) 为按名请求时飞控常见回包，若 param_id 有效则接受
        const int maxReasonableParamIndex = 5000;
        const int invalidParamIndexThreshold = 65535;
        final bool isByNameResponse =
            param.paramIndex >= invalidParamIndexThreshold ||
            param.paramIndex > maxReasonableParamIndex;
        if (isByNameResponse && paramIdStr.isEmpty) {
          debugPrint(
            '⚠️ [官方库解析器] paramIndex异常(${param.paramIndex})且param_id为空，跳过此参数',
          );
          return;
        }

        // 关键修复：验证paramCount是否合理（按名响应时 param_count 常无效，用 1 即可）
        int validParamCount = param.paramCount;
        const int maxReasonableParamCount = 5000;
        const int invalidParamCountThreshold = 65535;

        if (isByNameResponse) {
          validParamCount = 1;
        } else if (validParamCount > maxReasonableParamCount ||
            validParamCount >= invalidParamCountThreshold ||
            validParamCount == 0) {
          if (param.paramIndex == 0) {
            validParamCount = 1;
            debugPrint(
              '⚠️ [参数解析] paramCount异常(${param.paramCount})，使用初始值1，等待后续更新',
            );
          } else {
            validParamCount = param.paramIndex + 1;
            debugPrint(
              '⚠️ [参数解析] paramCount异常(${param.paramCount})，基于index估算为$validParamCount',
            );
          }
        }

        // 修复参数解析：按照MAVLink PARAM_VALUE消息的正确格式构造字节数组
        // PARAM_VALUE消息格式（25字节）：
        // param_value (float, 4字节, 偏移0)
        // param_count (uint16_t, 2字节, 偏移4)
        // param_index (uint16_t, 2字节, 偏移6)
        // param_id (char[16], 16字节, 偏移8)
        // param_type (uint8_t, 1字节, 偏移24)
        final paramBytes = ByteData(25);

        // 1. param_value (float, 4字节, 偏移0)
        paramBytes.setFloat32(0, param.paramValue, Endian.little);

        // 2. param_count (uint16_t, 2字节, 偏移4) - 使用验证后的值
        // 确保不超过uint16最大值
        final safeParamCount = validParamCount > 65535
            ? 65535
            : validParamCount;
        paramBytes.setUint16(4, safeParamCount, Endian.little);

        // 3. param_index (uint16_t, 2字节, 偏移6)
        paramBytes.setUint16(6, param.paramIndex, Endian.little);

        // 4. param_id (char[16], 16字节, 偏移8) — paramIdBytes/paramIdStr 已在上方解析
        // 确保长度为16，不足补0，超过截断
        for (int i = 0; i < 16; i++) {
          paramBytes.setUint8(
            8 + i,
            i < paramIdBytes.length ? paramIdBytes[i] : 0,
          );
        }

        // 5. param_type (uint8_t, 1字节, 偏移24)
        paramBytes.setUint8(24, param.paramType);

        // 传递给adapterListener
        adapterListener.onParamValueData(
          paramBytes.buffer.asUint8List().toList(),
        );

        // debugPrint('📋 [官方库解析器] PARAM_VALUE已处理: paramId="$paramIdStr", value=${param.paramValue}, index=${param.paramIndex}/${param.paramCount}');
      }
    } catch (e) {
      // debugPrint('❌ [官方库解析器] 处理PARAM_VALUE异常: $e');
      // debugPrint('堆栈: $stackTrace');
    }
  }

  /// 处理RC_CHANNELS消息（消息ID=65）
  void _handleRcChannels(
    mavlink_msg.MavlinkMessage message,
    int systemId,
    int componentId,
  ) {
    try {
      // 支持两种方言
      dynamic rcChannels;
      if (message is ardupilotmega.RcChannels) {
        rcChannels = message;
      } else if (message is common.RcChannels) {
        rcChannels = message;
      } else {
        return;
      }

      if (rcChannels != null) {
        telemetryData.systemId = systemId;
        telemetryData.componentId = componentId;
        bool isPwmPlausible(int v) => v >= 800 && v <= 2200;

        int tryReadChanCount(dynamic msg) {
          // dart_mavlink 生成字段名可能是 chancount / chanCount
          try {
            final v = msg.chancount;
            if (v is int) return v;
            if (v is num) return v.toInt();
          } catch (_) {}
          try {
            final v = msg.chanCount;
            if (v is int) return v;
            if (v is num) return v.toInt();
          } catch (_) {}
          return -1; // unknown
        }

        // 提取RC通道数据（最多18个通道）
        final channels = <int>[];
        channels.add(rcChannels.chan1Raw);
        channels.add(rcChannels.chan2Raw);
        channels.add(rcChannels.chan3Raw);
        channels.add(rcChannels.chan4Raw);
        channels.add(rcChannels.chan5Raw);
        channels.add(rcChannels.chan6Raw);
        channels.add(rcChannels.chan7Raw);
        channels.add(rcChannels.chan8Raw);
        channels.add(rcChannels.chan9Raw);
        channels.add(rcChannels.chan10Raw);
        channels.add(rcChannels.chan11Raw);
        channels.add(rcChannels.chan12Raw);
        channels.add(rcChannels.chan13Raw);
        channels.add(rcChannels.chan14Raw);
        channels.add(rcChannels.chan15Raw);
        channels.add(rcChannels.chan16Raw);
        channels.add(rcChannels.chan17Raw);
        channels.add(rcChannels.chan18Raw);

        // 提取RSSI并转换为百分比
        // - MAVLink常见约定：0-254映射到0-100%，255=无效/未知
        // - 兼容部分固件/链路：直接发送0-100%（如将LQ/百分比写入rssi字段）
        final rssiRaw = rcChannels.rssi;
        int rssiPercent;
        if (rssiRaw == 255) {
          rssiPercent = 0;
        } else if (rssiRaw <= 100) {
          rssiPercent = rssiRaw;
        } else {
          rssiPercent = (rssiRaw * 100 ~/ 254);
        }
        rssiPercent = rssiPercent.clamp(0, 100);

        // RC通道数量（优先使用RC_CHANNELS.chancount，若不可用则退回基于通道值的“最佳努力”估算）
        // MAVLink规范：无RC时 chancount 应为0。
        final countFromMsg = tryReadChanCount(rcChannels);
        final estimatedCount = channels.where(isPwmPlausible).length;
        final rcChannelCount = countFromMsg >= 0
            ? countFromMsg
            : (estimatedCount > 0 ? estimatedCount : 0);

        // 更新RC通道数据到telemetryData
        telemetryData.rcChannels = channels;
        telemetryData.rcChannelCount = rcChannelCount;
        telemetryData.rssi = rssiPercent;
        // MAVLink标准并不携带LQ字段，这里做一个“最佳努力”赋值，避免UI长期显示0
        telemetryData.lq = rssiPercent;

        // 触发数据更新（RC通道是关键数据，立即更新UI）
        adapterListener.onRcChannelsMessageReceived?.call();
        adapterListener.onDataUpdated?.call(true);

        // debugPrint('📡 [官方库解析器] RC_CHANNELS: RSSI=$rssiPercent, 通道数=${channels.length}');
      }
    } catch (e, stackTrace) {
      debugPrint('❌ [官方库解析器] 处理RC_CHANNELS异常: $e');
      debugPrint('堆栈: $stackTrace');
    }
  }

  /// 处理RC_CHANNELS_RAW消息（消息ID=35）
  /// 兼容ELRS等只发送RAW通道更新的场景（参考QGC）
  void _handleRcChannelsRaw(
    mavlink_msg.MavlinkMessage message,
    int systemId,
    int componentId,
  ) {
    try {
      dynamic rcChannelsRaw;
      if (message is ardupilotmega.RcChannelsRaw) {
        rcChannelsRaw = message;
      } else if (message is common.RcChannelsRaw) {
        rcChannelsRaw = message;
      } else {
        return;
      }

      telemetryData.systemId = systemId;
      telemetryData.componentId = componentId;

      // 现有通道列表（保持18通道长度）
      final current = telemetryData.rcChannels.length == 18
          ? List<int>.from(telemetryData.rcChannels)
          : List<int>.filled(18, 0);

      // RAW只有前8个通道
      current[0] = rcChannelsRaw.chan1Raw;
      current[1] = rcChannelsRaw.chan2Raw;
      current[2] = rcChannelsRaw.chan3Raw;
      current[3] = rcChannelsRaw.chan4Raw;
      current[4] = rcChannelsRaw.chan5Raw;
      current[5] = rcChannelsRaw.chan6Raw;
      current[6] = rcChannelsRaw.chan7Raw;
      current[7] = rcChannelsRaw.chan8Raw;

      // RAW消息没有 chancount，这里用通道值是否合理做“最佳努力”估算：
      // - 前8通道中只要存在一个 800~2200us 的值，即认为有RC输入
      bool isPwmPlausible(int v) => v >= 800 && v <= 2200;
      final hasAnyPlausible = current.take(8).any(isPwmPlausible);

      // RSSI换算（与RC_CHANNELS一致的兼容规则）
      final rssiRaw = rcChannelsRaw.rssi;
      int rssiPercent;
      if (rssiRaw == 255) {
        rssiPercent = 0;
      } else if (rssiRaw <= 100) {
        rssiPercent = rssiRaw;
      } else {
        rssiPercent = (rssiRaw * 100 ~/ 254);
      }
      rssiPercent = rssiPercent.clamp(0, 100);

      telemetryData.rcChannels = current;
      telemetryData.rcChannelCount = hasAnyPlausible ? 8 : 0;
      telemetryData.rssi = rssiPercent;
      // MAVLink RAW同样没有LQ，保持“最佳努力”同步，避免UI长期显示0
      telemetryData.lq = rssiPercent;

      adapterListener.onRcChannelsMessageReceived?.call();
      adapterListener.onDataUpdated?.call(true);
    } catch (e, stackTrace) {
      debugPrint('❌ [官方库解析器] 处理RC_CHANNELS_RAW异常: $e');
      debugPrint('堆栈: $stackTrace');
    }
  }

  /// 处理BATTERY_STATUS消息（消息ID=147）
  /// 多轴固件通常使用BATTERY_STATUS消息发送电池数据
  void _handleBatteryStatus(mavlink_msg.MavlinkMessage message) {
    try {
      // 支持两种方言
      dynamic batteryStatus;
      if (message is ardupilotmega.BatteryStatus) {
        batteryStatus = message;
      } else if (message is common.BatteryStatus) {
        batteryStatus = message;
      } else {
        return;
      }

      if (batteryStatus != null) {
        // BATTERY_STATUS消息格式：
        // current_consumed (int32_t) - 已消耗电流（mAh）
        // energy_consumed (int16_t) - 已消耗能量（hJ）
        // temperature (int16_t) - 温度（0.01°C）
        // voltages (uint16_t[10]) - 电池电压数组（mV，每个cell）
        // current_battery (int16_t) - 电流（cA，百分之一安培）
        // battery_remaining (int8_t) - 剩余百分比（-1表示未知）
        // time_remaining (int32_t) - 剩余时间（秒，-1表示未知）
        // charge_state (uint8_t) - 充电状态

        // 提取电池电压（从voltages数组中获取第一个有效值，或计算总和）
        // 多轴固件通常使用voltages[0]作为总电压，或者所有cell的总和
        int voltageBattery = 0;
        int validCellCount = 0;
        if (batteryStatus.voltages.isNotEmpty) {
          // 计算所有有效电压值的总和（用于多cell电池）
          int totalVoltage = 0;
          for (var voltage in batteryStatus.voltages) {
            final voltageValue = voltage is int
                ? voltage
                : (voltage as num).toInt();
            if (voltageValue > 0 && voltageValue < 65535) {
              // 过滤无效值（65535通常表示无效）
              totalVoltage += voltageValue;
              validCellCount++;
            }
          }
          if (validCellCount > 0) {
            voltageBattery = totalVoltage; // 总电压（mV）
          } else if (batteryStatus.voltages[0] > 0) {
            // 如果没有有效值，使用第一个值（可能是总电压）
            voltageBattery = batteryStatus.voltages[0];
          }
        }

        // 提取电池电流（单位：cA）
        final currentBattery = batteryStatus.currentBattery;

        // 提取电池剩余百分比
        final batteryRemaining = batteryStatus.batteryRemaining;

        // debugPrint('🔋 [官方库解析器] BATTERY_STATUS: voltage=${voltageBattery}mV, current=${currentBattery}cA, batteryRemaining=$batteryRemaining%'); // 已关闭：频繁日志

        // 更新电压数据（仅当 voltageBattery > 0 时调用，与 SYS_STATUS 一致，避免无效 0 覆盖有效值导致电压闪烁）
        if (voltageBattery > 0) {
          final voltage = voltageBattery / 1000.0; // 转换为伏特
          // debugPrint('🔋 [官方库解析器] BATTERY_STATUS: 调用onVBATData, voltage=${voltage}V (${voltageBattery}mV, validCellCount=$validCellCount)'); // 已关闭：频繁日志
          adapterListener.onVBATData(voltage);
        }
        // voltageBattery == 0 时不更新，避免部分设备间歇上报 0 导致界面在实际值与 0 之间闪烁

        // 更新电流数据（允许0值，过滤负值）
        if (currentBattery >= 0) {
          final current = currentBattery / 100.0; // 转换为安培
          // debugPrint('🔋 [官方库解析器] BATTERY_STATUS: 调用onCurrentData, current=${current}A'); // 已关闭：频繁日志
          adapterListener.onCurrentData(current);
        } else {
          // debugPrint('⚠️ [官方库解析器] BATTERY_STATUS: 电流值无效: ${currentBattery}cA'); // 已关闭：频繁日志
        }

        // 更新电池剩余百分比（-1表示未知，不更新）
        if (batteryRemaining >= 0 && batteryRemaining <= 100) {
          adapterListener.onCapacityData(batteryRemaining.toDouble());
        }

        final consumed = batteryStatus.currentConsumed;
        if (consumed is num && consumed >= 0) {
          adapterListener.onCurrentConsumed(consumed.toInt());
        }
      }
    } catch (e) {
      // debugPrint('❌ [官方库解析器] 处理BATTERY_STATUS异常: $e');
      // debugPrint('堆栈: $stackTrace');
    }
  }

  /// 处理 OPEN_DRONE_ID_ARM_STATUS 消息（消息 ID=12918）
  /// 用于 Drone ID 页显示 RID Comms / ARM 状态
  void _handleOpenDroneIdArmStatus(mavlink_msg.MavlinkMessage message) {
    try {
      final armStatus = message as ardupilotmega.OpenDroneIdArmStatus;
      final status = armStatus.status;
      final errorList = armStatus.error;
      final errorStr = errorList
          .map((e) => e is int ? e : (e as num).toInt())
          .where((c) => c > 0 && c < 256)
          .map((c) => String.fromCharCode(c))
          .join()
          .trim();
      telemetryData.openDroneIdArmStatus = status;
      telemetryData.openDroneIdArmError = errorStr.isEmpty ? null : errorStr;
    } catch (e) {
      // ignore
    }
  }

  void _handleGpsRtkMessage(
    mavlink_msg.MavlinkMessage message, {
    required bool isGps2,
  }) {
    try {
      int nsats = 0;
      int health = 0;
      int accuracy = 0;
      if (!isGps2) {
        if (message is ardupilotmega.GpsRtk) {
          nsats = message.nsats;
          health = message.rtkHealth;
          accuracy = message.accuracy;
        } else if (message is common.GpsRtk) {
          nsats = message.nsats;
          health = message.rtkHealth;
          accuracy = message.accuracy;
        } else {
          return;
        }
      } else {
        if (message is ardupilotmega.Gps2Rtk) {
          nsats = message.nsats;
          health = message.rtkHealth;
          accuracy = message.accuracy;
        } else if (message is common.Gps2Rtk) {
          nsats = message.nsats;
          health = message.rtkHealth;
          accuracy = message.accuracy;
        } else {
          return;
        }
      }
      adapterListener.applyGpsRtkSummary(
        isGps2: isGps2,
        nsats: nsats,
        health: health,
        accuracyMm: accuracy,
      );
    } catch (_) {}
  }

  String _mavlinkCharUriToString(List<int> chars) {
    final out = <int>[];
    for (final c in chars) {
      if (c == 0) break;
      out.add(c & 0xFF);
    }
    return String.fromCharCodes(out);
  }

  /// VIDEO_STREAM_INFORMATION：对齐 QGC 对 RTPUDP / MPEG_TS / TCP_MPEG 的 URI 补全逻辑
  void _handleVideoStreamInformation(mavlink_msg.MavlinkMessage message) {
    if (onVideoStreamInformation == null) return;
    try {
      if (message is! ardupilotmega.VideoStreamInformation) return;
      final m = message;
      final raw = _mavlinkCharUriToString(m.uri).trim();
      if (raw.isEmpty) return;
      onVideoStreamInformation!(raw, m.type, m.encoding);
    } catch (_) {}
  }

  void _handleCanFrame(mavlink_msg.MavlinkMessage message) {
    if (onCanFrame == null) return;
    try {
      final frame = message as ardupilotmega.CanFrame;
      final len = frame.len.clamp(0, 8);
      final data = frame.data.sublist(0, len).map((e) => e & 0xff).toList();
      onCanFrame!(frame.bus, frame.id, false, data);
    } catch (_) {}
  }

  void _handleCanfdFrame(mavlink_msg.MavlinkMessage message) {
    if (onCanFrame == null) return;
    try {
      final frame = message as ardupilotmega.CanfdFrame;
      final len = frame.len.clamp(0, 64);
      final data = frame.data.sublist(0, len).map((e) => e & 0xff).toList();
      onCanFrame!(frame.bus, frame.id, true, data);
    } catch (_) {}
  }

  /// 处理SERVO_OUTPUT_RAW消息
  void _handleServoOutputRaw(mavlink_msg.MavlinkMessage message) {
    try {
      // 支持两种方言
      dynamic servoOutput;
      if (message is ardupilotmega.ServoOutputRaw) {
        servoOutput = message;
      } else if (message is common.ServoOutputRaw) {
        servoOutput = message;
      } else {
        return;
      }

      if (servoOutput != null) {
        // 提取16个舵机输出值
        final servoOutputs = <int>[];
        servoOutputs.add(servoOutput.servo1Raw);
        servoOutputs.add(servoOutput.servo2Raw);
        servoOutputs.add(servoOutput.servo3Raw);
        servoOutputs.add(servoOutput.servo4Raw);
        servoOutputs.add(servoOutput.servo5Raw);
        servoOutputs.add(servoOutput.servo6Raw);
        servoOutputs.add(servoOutput.servo7Raw);
        servoOutputs.add(servoOutput.servo8Raw);
        servoOutputs.add(servoOutput.servo9Raw);
        servoOutputs.add(servoOutput.servo10Raw);
        servoOutputs.add(servoOutput.servo11Raw);
        servoOutputs.add(servoOutput.servo12Raw);
        servoOutputs.add(servoOutput.servo13Raw);
        servoOutputs.add(servoOutput.servo14Raw);
        servoOutputs.add(servoOutput.servo15Raw);
        servoOutputs.add(servoOutput.servo16Raw);

        // 更新舵机输出数据到telemetryData
        telemetryData.servoOutputs = servoOutputs;

        // 触发数据更新（舵机输出是实时数据，需要频繁更新，标记为关键数据以确保立即刷新）
        adapterListener.onDataUpdated?.call(true);
      }
    } catch (e, stackTrace) {
      debugPrint('❌ [官方库解析器] 处理SERVO_OUTPUT_RAW异常: $e');
      debugPrint('堆栈: $stackTrace');
    }
  }

  /// 处理STATUSTEXT消息
  void _handleStatusText(mavlink_msg.MavlinkMessage message) {
    try {
      // 支持两种方言
      dynamic status;
      if (message is ardupilotmega.Statustext) {
        status = message;
      } else if (message is common.Statustext) {
        status = message;
      } else {
        debugPrint('❌ [官方库解析器] STATUSTEXT消息类型不匹配: ${message.runtimeType}');
        return;
      }

      if (status != null) {
        // 将text转换为String（可能是List<int>或其他类型）
        // 修复：需要正确处理字节数组，使用UTF-8解码
        String textStr;
        if (status.text is String) {
          textStr = status.text as String;
        } else {
          // 如果是字节数组，使用UTF-8解码
          // 修复：找到第一个null字节的位置，只处理到那里（STATUSTEXT的text字段是固定长度，null字节是填充）
          final textBytes = status.text as List<int>;
          // 找到第一个null字节的位置
          int nullIndex = textBytes.indexOf(0);
          // 如果没有null字节，使用整个数组；否则只使用到第一个null字节
          final validBytes = nullIndex >= 0
              ? textBytes.sublist(0, nullIndex)
              : textBytes;

          if (validBytes.isEmpty) {
            textStr = '';
          } else {
            try {
              // 优先使用UTF-8解码（支持多字节字符）
              textStr = utf8.decode(validBytes, allowMalformed: true).trim();
            } catch (e) {
              // 如果UTF-8解码失败，尝试使用fromCharCodes（但只处理有效的ASCII字符）
              final asciiBytes = validBytes
                  .where((b) => b >= 0 && b <= 127)
                  .toList();
              if (asciiBytes.isNotEmpty) {
                textStr = String.fromCharCodes(asciiBytes).trim();
              } else {
                textStr = '';
              }
            }
          }

          // STATUSTEXT日志已关闭

          // 提取id和chunkSeq字段（用于多部分消息拼接）
          int id = 0;
          int chunkSeq = 0;
          try {
            // 获取id和chunkSeq字段（MAVLink 2.0扩展字段）
            // 这些字段在MAVLink 1.0中可能不存在，需要try-catch处理
            if (status is ardupilotmega.Statustext) {
              id = status.id;
              chunkSeq = status.chunkSeq;
            } else if (status is common.Statustext) {
              id = status.id;
              chunkSeq = status.chunkSeq;
            }
          } catch (e) {
            // 如果字段不存在（可能是MAVLink 1.0），使用默认值0
            id = 0;
            chunkSeq = 0;
          }

          // 传递给adapterListener（包含id和chunkSeq用于消息拼接）
          adapterListener.onStatusText(status.severity, textStr, id, chunkSeq);
        }
      }
    } catch (e) {
      // debugPrint('❌ [官方库解析器] 处理STATUSTEXT异常: $e');
      // debugPrint('堆栈: $stackTrace');
    }
  }

  /// 处理MAG_CAL_PROGRESS消息（罗盘校准进度）
  /// 参考：QGC APMSensorsComponentController.cc _handleMagCalProgress
  /// MAG_CAL_PROGRESS消息格式（5字节）：
  /// - compassId: uint8_t (偏移 0)
  /// - calMask: uint8_t (偏移 1)
  /// - calStatus: uint8_t (偏移 2)
  /// - attempt: uint8_t (偏移 3)
  /// - completionPct: uint8_t (偏移 4)
  void _handleMagCalProgress(
    mavlink_frame.MavlinkFrame frame,
    mavlink_msg.MavlinkMessage message,
  ) {
    try {
      debugPrint(
        '📊 [MAG_CAL_PROGRESS] ========== 开始处理MAG_CAL_PROGRESS消息 ==========',
      );
      debugPrint('📊 [MAG_CAL_PROGRESS] frame类型: ${frame.runtimeType}');
      debugPrint('📊 [MAG_CAL_PROGRESS] message类型: ${message.runtimeType}');
      debugPrint(
        '📊 [MAG_CAL_PROGRESS] onMagCalProgress回调: ${onMagCalProgress != null ? "已设置" : "未设置"}',
      );

      bool parsed = false;

      // 方法1: 尝试从ardupilotmega方言解析（如果可用）
      try {
        debugPrint('📊 [MAG_CAL_PROGRESS] 尝试方法1: 使用ardupilotmega方言解析');
        if (message is ardupilotmega.MagCalProgress) {
          final magCalProgress = message;
          final compassId = magCalProgress.compassId;
          final calMask = magCalProgress.calMask;
          final calStatus = magCalProgress.calStatus;
          final attempt = magCalProgress.attempt;
          final completionPct = magCalProgress.completionPct;

          debugPrint(
            '📊 [MAG_CAL_PROGRESS] ✅ ardupilotmega方言解析成功: compassId=$compassId, calMask=$calMask, calStatus=$calStatus, attempt=$attempt, completionPct=$completionPct%',
          );

          // 调用回调
          if (onMagCalProgress != null) {
            debugPrint('📊 [MAG_CAL_PROGRESS] 调用onMagCalProgress回调...');
            onMagCalProgress!(
              compassId,
              calMask,
              calStatus,
              attempt,
              completionPct,
            );
            debugPrint('📊 [MAG_CAL_PROGRESS] onMagCalProgress回调已调用');
          } else {
            debugPrint('⚠️ [MAG_CAL_PROGRESS] onMagCalProgress回调未设置，无法传递进度数据');
          }
          parsed = true;
        } else {
          debugPrint(
            '⚠️ [MAG_CAL_PROGRESS] 消息不是ardupilotmega.MagCalProgress类型: ${message.runtimeType}',
          );
          // 尝试动态访问（兼容性回退）
          final msgDynamic = (message as dynamic);
          if (msgDynamic.compassId != null) {
            final compassId = msgDynamic.compassId as int;
            final calMask = msgDynamic.calMask as int;
            final calStatus = msgDynamic.calStatus as int;
            final attempt = msgDynamic.attempt as int;
            final completionPct = msgDynamic.completionPct as int;

            debugPrint(
              '📊 [MAG_CAL_PROGRESS] ✅ 动态解析成功: compassId=$compassId, calMask=$calMask, calStatus=$calStatus, attempt=$attempt, completionPct=$completionPct%',
            );

            if (onMagCalProgress != null) {
              onMagCalProgress!(
                compassId,
                calMask,
                calStatus,
                attempt,
                completionPct,
              );
            }
            parsed = true;
          }
        }
      } catch (e, stackTrace) {
        debugPrint('⚠️ [MAG_CAL_PROGRESS] 方法1（ardupilotmega方言）失败: $e');
        debugPrint('📊 [MAG_CAL_PROGRESS] 堆栈: $stackTrace');
        debugPrint('📊 [MAG_CAL_PROGRESS] 尝试方法2: 手动解析');
      }

      // 方法2: 如果动态解析失败，尝试手动解析
      if (!parsed) {
        try {
          debugPrint('📊 [MAG_CAL_PROGRESS] 尝试方法2: 手动解析（从frame.payload读取）');
          // 尝试从frame中获取payload数据
          final frameDynamic = (frame as dynamic);
          debugPrint(
            '📊 [MAG_CAL_PROGRESS] frameDynamic类型: ${frameDynamic.runtimeType}',
          );

          if (frameDynamic.payload != null) {
            final payload = frameDynamic.payload as Uint8List;
            debugPrint('📊 [MAG_CAL_PROGRESS] payload长度: ${payload.length}字节');
            debugPrint(
              '📊 [MAG_CAL_PROGRESS] payload内容(hex): ${payload.take(10).map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ')}',
            );

            if (payload.length >= 5) {
              final compassId = payload[0] & 0xFF;
              final calMask = payload[1] & 0xFF;
              final calStatus = payload[2] & 0xFF;
              final attempt = payload[3] & 0xFF;
              final completionPct = payload[4] & 0xFF;

              debugPrint(
                '📊 [MAG_CAL_PROGRESS] ✅ 手动解析成功: compassId=$compassId, calMask=$calMask, calStatus=$calStatus, attempt=$attempt, completionPct=$completionPct%',
              );

              // 调用回调
              if (onMagCalProgress != null) {
                debugPrint('📊 [MAG_CAL_PROGRESS] 调用onMagCalProgress回调...');
                onMagCalProgress!(
                  compassId,
                  calMask,
                  calStatus,
                  attempt,
                  completionPct,
                );
                debugPrint('📊 [MAG_CAL_PROGRESS] onMagCalProgress回调已调用');
              } else {
                debugPrint(
                  '⚠️ [MAG_CAL_PROGRESS] onMagCalProgress回调未设置，无法传递进度数据',
                );
              }
              parsed = true;
            } else {
              debugPrint(
                '⚠️ [MAG_CAL_PROGRESS] payload长度不足: ${payload.length}字节，需要5字节',
              );
            }
          } else {
            debugPrint('⚠️ [MAG_CAL_PROGRESS] frame.payload为null，无法手动解析');
            // 尝试其他方式获取payload
            try {
              final messageDynamic = (message as dynamic);
              debugPrint('📊 [MAG_CAL_PROGRESS] 尝试从message对象获取数据...');
              debugPrint(
                '📊 [MAG_CAL_PROGRESS] message对象属性: ${messageDynamic.toString()}',
              );
            } catch (e) {
              debugPrint('⚠️ [MAG_CAL_PROGRESS] 无法从message对象获取数据: $e');
            }
          }
        } catch (e, stackTrace) {
          debugPrint('⚠️ [MAG_CAL_PROGRESS] 方法2（手动解析）失败: $e');
          debugPrint('📊 [MAG_CAL_PROGRESS] 堆栈: $stackTrace');
        }
      }

      // 如果两种方法都失败，记录警告
      if (!parsed) {
        debugPrint('❌ [MAG_CAL_PROGRESS] ❌❌❌ 所有解析方法都失败，无法获取进度信息 ❌❌❌');
        debugPrint('❌ [MAG_CAL_PROGRESS] 请检查消息格式是否正确');
      } else {
        debugPrint('📊 [MAG_CAL_PROGRESS] ========== 处理完成 ==========');
      }
    } catch (e, stackTrace) {
      debugPrint('❌ [官方库解析器] 处理MAG_CAL_PROGRESS异常: $e');
      debugPrint('堆栈: $stackTrace');
    }
  }

  /// 处理MAG_CAL_REPORT消息（罗盘校准报告）
  /// 参考：QGC APMSensorsComponentController.cc _handleMagCalReport
  void _handleMagCalReport(mavlink_msg.MavlinkMessage message) {
    try {
      // 尝试从ardupilotmega方言解析（如果可用）
      try {
        // 尝试动态导入ardupilotmega方言
        final ardupilotmega = (message as dynamic);
        if (ardupilotmega.compassId != null) {
          final compassId = ardupilotmega.compassId as int;
          final calMask = ardupilotmega.calMask as int;
          final calStatus = ardupilotmega.calStatus as int;
          final fitness = ardupilotmega.fitness as double;
          final ofsX = ardupilotmega.ofsX as double;
          final ofsY = ardupilotmega.ofsY as double;
          final ofsZ = ardupilotmega.ofsZ as double;
          // 解析autosaved字段：0=需要发送MAV_CMD_DO_ACCEPT_MAG_CAL, 1=已自动保存到参数
          final autosaved =
              (ardupilotmega.autosaved as int?) ?? 1; // 默认为1（已自动保存）

          // debugPrint('📊 [MAG_CAL_REPORT] compassId=$compassId, calMask=$calMask, calStatus=$calStatus, fitness=$fitness, ofs=($ofsX, $ofsY, $ofsZ), autosaved=$autosaved'); // 已关闭：与telemetry_provider中的日志重复

          // 调用回调
          if (onMagCalReport != null) {
            onMagCalReport!(
              compassId,
              calMask,
              calStatus,
              fitness,
              ofsX,
              ofsY,
              ofsZ,
              autosaved,
            );
          }
        }
      } catch (e) {
        // 如果动态访问失败，尝试手动解析消息
        debugPrint('⚠️ [MAG_CAL_REPORT] 动态解析失败，尝试手动解析: $e');
        // 注意：手动解析需要知道消息的字节布局，这里先记录日志
        debugPrint('📊 [MAG_CAL_REPORT] 收到消息，但无法解析（可能需要使用ardupilotmega方言）');
      }
    } catch (e, stackTrace) {
      debugPrint('❌ [官方库解析器] 处理MAG_CAL_REPORT异常: $e');
      debugPrint('堆栈: $stackTrace');
    }
  }

  /// 处理SCALED_IMU消息（参考QGC实现）
  /// SCALED_IMU包含磁力计数据（xmag, ymag, zmag），单位是mgauss（毫高斯）
  void _handleScaledImu(mavlink_msg.MavlinkMessage message) {
    try {
      // 支持两种方言
      dynamic imu;
      if (message is ardupilotmega.ScaledImu) {
        imu = message;
      } else if (message is common.ScaledImu) {
        imu = message;
      } else {
        return;
      }

      if (imu != null) {
        // SCALED_IMU的磁力计数据单位是mgauss（毫高斯），需要转换为gauss（高斯）
        // 1 gauss = 1000 mgauss
        final xmag = imu.xmag / 1000.0; // 转换为gauss
        final ymag = imu.ymag / 1000.0; // 转换为gauss
        final zmag = imu.zmag / 1000.0; // 转换为gauss

        // 更新遥测数据
        telemetryData.imuXmag = xmag;
        telemetryData.imuYmag = ymag;
        telemetryData.imuZmag = zmag;

        // 同时更新加速度计和陀螺仪数据（如果需要）
        // SCALED_IMU的加速度单位是mG（毫G），需要转换为m/s²
        // 1 G = 9.80665 m/s²，所以 1 mG = 0.00980665 m/s²
        telemetryData.imuXacc = imu.xacc * 0.00980665; // mG转换为m/s²
        telemetryData.imuYacc = imu.yacc * 0.00980665;
        telemetryData.imuZacc = imu.zacc * 0.00980665;

        // SCALED_IMU的陀螺仪单位是mrad/s（毫弧度/秒），需要转换为rad/s
        telemetryData.imuXgyro = imu.xgyro / 1000.0; // mrad/s转换为rad/s
        telemetryData.imuYgyro = imu.ygyro / 1000.0;
        telemetryData.imuZgyro = imu.zgyro / 1000.0;

        // 触发UI更新（HEARTBEAT不是关键数据，使用节流）
        adapterListener.onDataUpdated?.call(false);
      }
    } catch (e, stackTrace) {
      debugPrint('❌ [官方库解析器] 处理SCALED_IMU异常: $e');
      debugPrint('堆栈: $stackTrace');
    }
  }

  /// 处理RAW_IMU消息（参考QGC实现）
  /// RAW_IMU包含原始磁力计数据（xmag, ymag, zmag），单位是原始值（需要根据传感器规格转换）
  void _handleRawImu(mavlink_msg.MavlinkMessage message) {
    try {
      // 支持两种方言
      dynamic imu;
      if (message is ardupilotmega.RawImu) {
        imu = message;
      } else if (message is common.RawImu) {
        imu = message;
      } else {
        return;
      }

      if (imu != null) {
        // RAW_IMU的磁力计数据是原始值，通常需要根据传感器规格转换
        // 对于大多数磁力计，原始值需要除以一个缩放因子才能得到gauss
        // 这里假设使用常见的缩放因子（具体值取决于传感器）
        // 注意：RAW_IMU通常不直接用于显示，优先使用SCALED_IMU或HIGHRES_IMU
        // 但如果只有RAW_IMU可用，我们可以使用一个通用的缩放因子
        // 对于大多数HMC5883L等常见磁力计，缩放因子约为1090（LSB/gauss）
        const double rawToGaussScale = 1090.0; // 常见磁力计的缩放因子

        final xmag = imu.xmag / rawToGaussScale; // 转换为gauss
        final ymag = imu.ymag / rawToGaussScale; // 转换为gauss
        final zmag = imu.zmag / rawToGaussScale; // 转换为gauss

        // 更新遥测数据（只有在SCALED_IMU或HIGHRES_IMU不可用时才使用RAW_IMU）
        // 这里我们总是更新，但SCALED_IMU和HIGHRES_IMU会覆盖这些值
        telemetryData.imuXmag = xmag;
        telemetryData.imuYmag = ymag;
        telemetryData.imuZmag = zmag;

        // 触发UI更新（HEARTBEAT不是关键数据，使用节流）
        adapterListener.onDataUpdated?.call(false);
      }
    } catch (e, stackTrace) {
      debugPrint('❌ [官方库解析器] 处理RAW_IMU异常: $e');
      debugPrint('堆栈: $stackTrace');
    }
  }

  /// 处理HIGHRES_IMU消息（参考QGC实现）
  /// HIGHRES_IMU包含高精度磁力计数据（xmag, ymag, zmag），单位是gauss（高斯）
  void _handleHighresImu(mavlink_msg.MavlinkMessage message) {
    try {
      // 支持两种方言
      dynamic imu;
      if (message is ardupilotmega.HighresImu) {
        imu = message;
      } else if (message is common.HighresImu) {
        imu = message;
      } else {
        return;
      }

      if (imu != null) {
        // HIGHRES_IMU的磁力计数据单位已经是gauss，直接使用
        final xmag = imu.xmag;
        final ymag = imu.ymag;
        final zmag = imu.zmag;

        // 更新遥测数据（HIGHRES_IMU优先级最高，会覆盖其他IMU消息的数据）
        telemetryData.imuXmag = xmag;
        telemetryData.imuYmag = ymag;
        telemetryData.imuZmag = zmag;

        // 同时更新加速度计和陀螺仪数据
        // HIGHRES_IMU的加速度单位是m/s²，直接使用
        telemetryData.imuXacc = imu.xacc;
        telemetryData.imuYacc = imu.yacc;
        telemetryData.imuZacc = imu.zacc;

        // HIGHRES_IMU的陀螺仪单位是rad/s，直接使用
        telemetryData.imuXgyro = imu.xgyro;
        telemetryData.imuYgyro = imu.ygyro;
        telemetryData.imuZgyro = imu.zgyro;

        // 触发UI更新（HEARTBEAT不是关键数据，使用节流）
        adapterListener.onDataUpdated?.call(false);
      }
    } catch (e, stackTrace) {
      debugPrint('❌ [官方库解析器] 处理HIGHRES_IMU异常: $e');
      debugPrint('堆栈: $stackTrace');
    }
  }

  /// 处理MISSION_REQUEST_LIST消息（消息ID=43）
  void _handleMissionRequestList(mavlink_msg.MavlinkMessage message) {
    try {
      dynamic missionRequestList;
      if (message is common.MissionRequestList) {
        missionRequestList = message;
      } else if (message is ardupilotmega.MissionRequestList) {
        missionRequestList = message;
      } else {
        return;
      }

      if (missionRequestList != null) {
        debugPrint('📋 [MISSION_REQUEST_LIST] 收到任务列表请求');
      }
    } catch (e) {
      debugPrint('❌ [官方库解析器] 处理MISSION_REQUEST_LIST异常: $e');
    }
  }

  /// 处理MISSION_COUNT消息（消息ID=44）
  void _handleMissionCount(mavlink_msg.MavlinkMessage message) {
    try {
      debugPrint(
        '📋 [MISSION_COUNT] _handleMissionCount被调用，message类型: ${message.runtimeType}',
      );
      dynamic missionCount;
      if (message is common.MissionCount) {
        missionCount = message;
        debugPrint('📋 [MISSION_COUNT] 消息类型是common.MissionCount');
      } else if (message is ardupilotmega.MissionCount) {
        missionCount = message;
        debugPrint('📋 [MISSION_COUNT] 消息类型是ardupilotmega.MissionCount');
      } else {
        debugPrint(
          '⚠️ [MISSION_COUNT] 消息类型不匹配: ${message.runtimeType}，既不是common.MissionCount也不是ardupilotmega.MissionCount',
        );
        // 尝试从动态类型获取count字段
        try {
          final dynamicCount = (message as dynamic).count;
          if (dynamicCount != null) {
            debugPrint('✅ [MISSION_COUNT] 通过动态访问获取count: $dynamicCount');
            adapterListener.onMissionCount(dynamicCount, 0);
            return;
          }
        } catch (e) {
          debugPrint('❌ [MISSION_COUNT] 无法通过动态访问获取count: $e');
        }
        return;
      }

      if (missionCount != null) {
        final count = missionCount.count;
        final targetSystem = missionCount.targetSystem;
        final targetComponent = missionCount.targetComponent;
        final missionType = missionCount.missionType;
        debugPrint(
          '📋 [MISSION_COUNT] 收到任务数量: count=$count, targetSystem=$targetSystem, targetComponent=$targetComponent, missionType=$missionType',
        );
        adapterListener.onMissionCount(count, missionType);
      } else {
        debugPrint('❌ [MISSION_COUNT] missionCount为null');
      }
    } catch (e, stackTrace) {
      debugPrint('❌ [官方库解析器] 处理MISSION_COUNT异常: $e');
      debugPrint('堆栈: $stackTrace');
    }
  }

  /// 处理MISSION_ITEM_INT消息（消息ID=73）
  /// Handle legacy MAVLink 1 MISSION_ITEM (msg 39). The adapter normalizes
  /// its float-coordinate payload to the same representation as msg 73.
  void _handleMissionItem(mavlink_msg.MavlinkMessage message) {
    try {
      final dynamic item = message;
      double number(dynamic value) =>
          value is num ? value.toDouble() : double.tryParse('$value') ?? 0.0;
      int integer(dynamic value) {
        if (value is int) return value;
        if (value is num) return value.toInt();
        try {
          final dynamic enumValue = (value as dynamic).value;
          if (enumValue is num) return enumValue.toInt();
        } catch (_) {}
        return int.tryParse('$value') ?? 0;
      }

      final payload = ByteData(37);
      payload.setFloat32(0, number(item.param1), Endian.little);
      payload.setFloat32(4, number(item.param2), Endian.little);
      payload.setFloat32(8, number(item.param3), Endian.little);
      payload.setFloat32(12, number(item.param4), Endian.little);
      payload.setFloat32(16, number(item.x), Endian.little);
      payload.setFloat32(20, number(item.y), Endian.little);
      payload.setFloat32(24, number(item.z), Endian.little);
      payload.setUint16(28, integer(item.seq), Endian.little);
      payload.setUint16(30, integer(item.command), Endian.little);
      payload.setUint8(32, integer(item.targetSystem));
      payload.setUint8(33, integer(item.targetComponent));
      payload.setUint8(34, integer(item.frame));
      payload.setUint8(35, integer(item.current));
      payload.setUint8(36, integer(item.autocontinue));
      adapterListener.onMissionItem(payload.buffer.asUint8List().toList());
    } catch (e) {
      debugPrint('❌ [MISSION_ITEM] 处理 legacy MISSION_ITEM 异常: $e');
    }
  }

  void _handleMissionItemInt(mavlink_msg.MavlinkMessage message) {
    try {
      dynamic missionItemInt;
      if (message is common.MissionItemInt) {
        missionItemInt = message;
      } else if (message is ardupilotmega.MissionItemInt) {
        missionItemInt = message;
      } else {
        return;
      }

      if (missionItemInt != null) {
        debugPrint(
          '📋 [MISSION_ITEM_INT] 收到任务项: seq=${missionItemInt.seq}, command=${missionItemInt.command}, x=${missionItemInt.x}, y=${missionItemInt.y}, z=${missionItemInt.z}',
        );

        // 手动构造原始字节数据
        try {
          // 处理frame字段：可能是int或枚举
          int frameValue;
          if (missionItemInt.frame is int) {
            frameValue = missionItemInt.frame as int;
          } else {
            try {
              frameValue = (missionItemInt.frame as dynamic).value as int;
            } catch (e) {
              frameValue = missionItemInt.frame as int;
            }
          }

          // 处理command字段：可能是int或枚举
          int commandValue;
          if (missionItemInt.command is int) {
            commandValue = missionItemInt.command as int;
          } else {
            try {
              commandValue = (missionItemInt.command as dynamic).value as int;
            } catch (e) {
              commandValue = missionItemInt.command as int;
            }
          }

          // 处理missionType字段：可能是int或枚举
          int missionTypeValue;
          if (missionItemInt.missionType is int) {
            missionTypeValue = missionItemInt.missionType as int;
          } else {
            try {
              missionTypeValue =
                  (missionItemInt.missionType as dynamic).value as int;
            } catch (e) {
              missionTypeValue = missionItemInt.missionType as int;
            }
          }

          final byteData = ByteData(37);
          byteData.setUint16(0, missionItemInt.seq, Endian.little);
          byteData.setUint8(2, frameValue);
          byteData.setUint16(3, commandValue, Endian.little);
          byteData.setUint8(5, missionItemInt.current);
          byteData.setUint8(6, missionItemInt.autocontinue);
          byteData.setFloat32(7, missionItemInt.param1, Endian.little);
          byteData.setFloat32(11, missionItemInt.param2, Endian.little);
          byteData.setFloat32(15, missionItemInt.param3, Endian.little);
          byteData.setFloat32(19, missionItemInt.param4, Endian.little);
          byteData.setInt32(23, missionItemInt.x, Endian.little);
          byteData.setInt32(27, missionItemInt.y, Endian.little);
          byteData.setFloat32(31, missionItemInt.z.toDouble(), Endian.little);
          byteData.setUint8(35, missionTypeValue);

          adapterListener.onMissionItemtInt(
            byteData.buffer.asUint8List().toList(),
          );
        } catch (e) {
          debugPrint('❌ [MISSION_ITEM_INT] 构造字节数据失败: $e');
        }
      }
    } catch (e) {
      debugPrint('❌ [官方库解析器] 处理MISSION_ITEM_INT异常: $e');
    }
  }

  /// 处理 MISSION_REQUEST 消息（消息ID=40，MAVLink 1.0）
  /// 与 Mission Planner 一致：飞控常回复 #40 而非 #51，需正确解析 seq 并转交 MissionService。
  void _handleMissionRequest(mavlink_msg.MavlinkMessage message) {
    try {
      int? seq;
      if (message is common.MissionRequest) {
        seq = message.seq;
      } else if (message is ardupilotmega.MissionRequest) {
        seq = message.seq;
      } else {
        try {
          seq = (message as dynamic).seq as int?;
        } catch (_) {}
      }
      if (seq != null) {
        debugPrint(
          '📋 [MISSION_REQUEST #40] seq=$seq，调用onMissionRequestInt（与 MP 一致）',
        );
        adapterListener.onMissionRequestInt(seq);
      } else {
        debugPrint(
          '⚠️ [MISSION_REQUEST #40] 无法获取seq，message类型: ${message.runtimeType}',
        );
      }
    } catch (e) {
      debugPrint('❌ [MISSION_REQUEST #40] 处理异常: $e');
    }
  }

  /// 处理MISSION_REQUEST_INT消息（消息ID=51）
  void _handleMissionRequestInt(mavlink_msg.MavlinkMessage message) {
    try {
      debugPrint(
        '📋 [MISSION_REQUEST_INT] _handleMissionRequestInt被调用，message类型: ${message.runtimeType}',
      );
      dynamic missionRequestInt;
      if (message is common.MissionRequestInt) {
        missionRequestInt = message;
        debugPrint('📋 [MISSION_REQUEST_INT] 消息类型是common.MissionRequestInt');
      } else if (message is ardupilotmega.MissionRequestInt) {
        missionRequestInt = message;
        debugPrint(
          '📋 [MISSION_REQUEST_INT] 消息类型是ardupilotmega.MissionRequestInt',
        );
      } else {
        debugPrint(
          '⚠️ [MISSION_REQUEST_INT] 消息类型不匹配: ${message.runtimeType}，既不是common.MissionRequestInt也不是ardupilotmega.MissionRequestInt',
        );
        debugPrint('⚠️ [MISSION_REQUEST_INT] 消息可能无法解析，尝试获取seq字段...');
        // 尝试从动态类型获取seq字段
        try {
          final dynamicSeq = (message as dynamic).seq;
          if (dynamicSeq != null) {
            debugPrint('✅ [MISSION_REQUEST_INT] 通过动态访问获取seq: $dynamicSeq');
            adapterListener.onMissionRequestInt(dynamicSeq);
            return;
          }
        } catch (e) {
          debugPrint('❌ [MISSION_REQUEST_INT] 无法通过动态访问获取seq: $e');
        }
        return;
      }

      if (missionRequestInt != null) {
        final seq = missionRequestInt.seq;
        // 检查target_system（参考MP的实现，放宽对target_component的检查）
        // MP检查：request.target_system != gcssysid (255) || request.target_component != MAV_COMP_ID_MISSIONPLANNER (190)
        // 按照MP的逻辑，严格检查target_system和target_component
        final targetSystem = missionRequestInt.targetSystem;
        final targetComponent = missionRequestInt.targetComponent;
        const int gcsSystemId = 255; // 地面站系统ID
        const int gcsComponentId =
            190; // 地面站组件ID (MAV_COMP_ID_MISSIONPLANNER)，与MP一致

        debugPrint(
          '📋 [MISSION_REQUEST_INT] 收到任务项请求: seq=$seq, targetSystem=$targetSystem, targetComponent=$targetComponent',
        );
        debugPrint(
          '   期望target: systemId=$gcsSystemId, componentId=$gcsComponentId',
        );

        // 放宽检查：如果target不匹配，记录警告但继续处理（某些飞控可能发送不同的target）
        if (targetSystem != gcsSystemId || targetComponent != gcsComponentId) {
          debugPrint(
            '⚠️ [MISSION_REQUEST_INT] target不匹配: systemId=$targetSystem (期望$gcsSystemId), componentId=$targetComponent (期望$gcsComponentId)',
          );
          debugPrint('   ℹ️ 但继续处理（某些飞控可能发送不同的target值）');
          // 不return，继续处理
        } else {
          debugPrint('✅ [MISSION_REQUEST_INT] target匹配');
        }

        debugPrint('✅ [MISSION_REQUEST_INT] 处理请求: seq=$seq');
        var missionTypeValue = 0;
        try {
          final mt = missionRequestInt.missionType;
          if (mt is int) {
            missionTypeValue = mt;
          } else {
            missionTypeValue = (mt as dynamic).value as int;
          }
        } catch (_) {}
        adapterListener.onMissionRequestInt(seq, missionTypeValue);
      } else {
        debugPrint('❌ [MISSION_REQUEST_INT] missionRequestInt为null');
      }
    } catch (e, stackTrace) {
      debugPrint('❌ [官方库解析器] 处理MISSION_REQUEST_INT异常: $e');
      debugPrint('堆栈: $stackTrace');
    }
  }

  /// 处理MISSION_ACK消息（消息ID=47）
  void _handleMissionAck(mavlink_msg.MavlinkMessage message) {
    try {
      dynamic missionAck;
      if (message is common.MissionAck) {
        missionAck = message;
      } else if (message is ardupilotmega.MissionAck) {
        missionAck = message;
      } else {
        return;
      }

      if (missionAck != null) {
        // 获取targetSystem和targetComponent字段
        int targetSystemValue;
        if (missionAck.targetSystem is int) {
          targetSystemValue = missionAck.targetSystem as int;
        } else {
          targetSystemValue =
              (missionAck.targetSystem as dynamic).value as int? ?? 0;
        }

        int targetComponentValue;
        if (missionAck.targetComponent is int) {
          targetComponentValue = missionAck.targetComponent as int;
        } else {
          targetComponentValue =
              (missionAck.targetComponent as dynamic).value as int? ?? 0;
        }

        // 处理type字段：可能是int或枚举
        int typeValue;
        if (missionAck.type is int) {
          typeValue = missionAck.type as int;
        } else {
          // 尝试获取枚举值
          try {
            typeValue = (missionAck.type as dynamic).value as int;
          } catch (e) {
            // 如果失败，尝试直接转换
            typeValue = missionAck.type as int;
          }
        }

        // 处理missionType字段：可能是int或枚举
        int missionTypeValue;
        if (missionAck.missionType is int) {
          missionTypeValue = missionAck.missionType as int;
        } else {
          // 尝试获取枚举值
          try {
            missionTypeValue = (missionAck.missionType as dynamic).value as int;
          } catch (e) {
            // 如果失败，尝试直接转换
            missionTypeValue = missionAck.missionType as int;
          }
        }

        debugPrint(
          '📋 [MISSION_ACK] 收到任务确认: type=$typeValue, missionType=$missionTypeValue, targetSystem=$targetSystemValue, targetComponent=$targetComponentValue',
        );

        // 构造完整的原始字节数据（按照MAVLink定义顺序：target_system, target_component, type, mission_type）
        final ackBytes = <int>[
          targetSystemValue,
          targetComponentValue,
          typeValue,
          missionTypeValue,
        ];
        adapterListener.onMissionAccepted(ackBytes);
      }
    } catch (e) {
      debugPrint('❌ [官方库解析器] 处理MISSION_ACK异常: $e');
    }
  }

  /// 处理MISSION_CURRENT消息（消息ID=42）
  void _handleMissionCurrent(mavlink_msg.MavlinkMessage message) {
    try {
      dynamic missionCurrent;
      if (message is common.MissionCurrent) {
        missionCurrent = message;
      } else if (message is ardupilotmega.MissionCurrent) {
        missionCurrent = message;
      } else {
        return;
      }

      if (missionCurrent != null) {
        final seq = missionCurrent.seq;
        // 关闭日志输出
        // debugPrint('📋 [MISSION_CURRENT] 当前任务序号: $seq');
        adapterListener.onMissionCurrent(seq);
      }
    } catch (e) {
      debugPrint('❌ [官方库解析器] 处理MISSION_CURRENT异常: $e');
    }
  }

  void _handleTerrainRequest(
    mavlink_frame.MavlinkFrame frame,
    mavlink_msg.MavlinkMessage message,
  ) {
    try {
      common.TerrainRequest? terrainRequest;
      if (message is common.TerrainRequest) {
        terrainRequest = message;
      } else if (message is ardupilotmega.TerrainRequest) {
        terrainRequest = common.TerrainRequest(
          mask: message.mask,
          lat: message.lat,
          lon: message.lon,
          gridSpacing: message.gridSpacing,
        );
      }
      if (terrainRequest == null) return;
      final raw = terrainRequest.serialize().buffer.asUint8List().toList();
      adapterListener.onTerrainRequest(frame.systemId, frame.componentId, raw);
    } catch (e) {
      debugPrint('❌ [官方库解析器] 处理TERRAIN_REQUEST异常: $e');
    }
  }

  void _handleTerrainReport(
    mavlink_frame.MavlinkFrame frame,
    mavlink_msg.MavlinkMessage message,
  ) {
    try {
      common.TerrainReport? terrainReport;
      if (message is common.TerrainReport) {
        terrainReport = message;
      } else if (message is ardupilotmega.TerrainReport) {
        terrainReport = common.TerrainReport(
          lat: message.lat,
          lon: message.lon,
          terrainHeight: message.terrainHeight,
          currentHeight: message.currentHeight,
          spacing: message.spacing,
          pending: message.pending,
          loaded: message.loaded,
        );
      }
      if (terrainReport == null) return;
      final raw = terrainReport.serialize().buffer.asUint8List().toList();
      adapterListener.onTerrainReport(frame.systemId, frame.componentId, raw);
    } catch (e) {
      debugPrint('❌ [官方库解析器] 处理TERRAIN_REPORT异常: $e');
    }
  }

  void _handleVibration(mavlink_msg.MavlinkMessage message) {
    final vp = vibrationProvider;
    if (vp == null) return;
    try {
      common.Vibration? vib;
      if (message is common.Vibration) {
        vib = message;
      } else if (message is ardupilotmega.Vibration) {
        vib = common.Vibration(
          timeUsec: message.timeUsec,
          vibrationX: message.vibrationX,
          vibrationY: message.vibrationY,
          vibrationZ: message.vibrationZ,
          clipping0: message.clipping0,
          clipping1: message.clipping1,
          clipping2: message.clipping2,
        );
      }
      if (vib == null) return;
      vp.updateFromMessage(
        x: vib.vibrationX,
        y: vib.vibrationY,
        z: vib.vibrationZ,
        clip0: vib.clipping0,
        clip1: vib.clipping1,
        clip2: vib.clipping2,
      );
    } catch (e) {
      debugPrint('❌ [官方库解析器] 处理VIBRATION异常: $e');
    }
  }

  void _notifyInspector(
    int systemId,
    int componentId,
    int messageId,
    mavlink_msg.MavlinkMessage message,
  ) {
    final insp = inspectorService;
    if (insp == null || !insp.enabled) return;
    try {
      final payload = message.serialize().buffer.asUint8List();
      insp.onMessage(
        systemId: systemId,
        componentId: componentId,
        messageId: messageId,
        payload: payload,
        timestampMs: DateTime.now().millisecondsSinceEpoch.toDouble(),
      );
    } catch (_) {}
  }

  /// 处理LOG_ENTRY消息（日志条目信息）
  /// 兼容 common 与 ardupilotmega 方言，避免切换方言后类型不匹配丢弃
  void _handleLogEntry(mavlink_msg.MavlinkMessage message) {
    try {
      dynamic logEntry;
      if (message is common.LogEntry) {
        logEntry = message;
      } else if (message is ardupilotmega.LogEntry) {
        logEntry = message;
      } else {
        debugPrint('⚠️ [官方库解析器] LOG_ENTRY消息类型不匹配: ${message.runtimeType}');
        return;
      }

      if (logEntry != null) {
        final id = logEntry.id;
        final numLogs = logEntry.numLogs;
        final lastLogNum = logEntry.lastLogNum;
        final timeUtc = logEntry.timeUtc;
        final size = logEntry.size;

        if (kDebugMode) {
          debugPrint(
            '📋 [LOG_ENTRY] 收到日志条目: id=$id, numLogs=$numLogs, lastLogNum=$lastLogNum, timeUtc=$timeUtc, size=$size',
          );
        }
        adapterListener.onLogEntry(id, numLogs, lastLogNum, timeUtc, size);
      }
    } catch (e) {
      debugPrint('❌ [官方库解析器] 处理LOG_ENTRY异常: $e');
    }
  }

  /// 处理LOG_DATA消息（日志数据块）
  /// 兼容 common 与 ardupilotmega 方言
  void _handleLogData(mavlink_msg.MavlinkMessage message) {
    try {
      dynamic logData;
      if (message is common.LogData) {
        logData = message;
      } else if (message is ardupilotmega.LogData) {
        logData = message;
      } else {
        debugPrint('⚠️ [官方库解析器] LOG_DATA消息类型不匹配: ${message.runtimeType}');
        return;
      }

      if (logData != null) {
        final id = logData.id;
        final ofs = logData.ofs;
        final count = logData.count;
        final data = logData.data;

        // 将数据转换为 List<int>（dart_mavlink 可能返回 List<dynamic>，必须显式转为 List<int>）
        final List<int> dataList = data is List<int>
            ? data
            : List<int>.from(
                data.map((b) => b is int ? b : (b as num).toInt()),
              );

        // 只在下载时打印详细日志，避免频繁输出
        // debugPrint('📦 [LOG_DATA] 收到日志数据: id=$id, offset=$ofs, count=$count, dataLength=${dataList.length}');
        adapterListener.onLogData(id, ofs, count, dataList);
      }
    } catch (e) {
      debugPrint('❌ [官方库解析器] 处理LOG_DATA异常: $e');
    }
  }

  /// 处理FILE_TRANSFER_PROTOCOL消息
  /// 参考Mission Planner: MAVFtp.cs
  void _handleFileTransferProtocol(
    mavlink_msg.MavlinkMessage message,
    int systemId,
    int componentId,
  ) {
    try {
      // 支持两种方言
      dynamic ftpMessage;
      if (message is common.FileTransferProtocol) {
        ftpMessage = message;
      } else {
        // 尝试动态访问
        final dynamic msg = message;
        if (msg.payload != null) {
          ftpMessage = message;
        } else {
          debugPrint('⚠️ [官方库解析器] FILE_TRANSFER_PROTOCOL: 无法识别消息类型');
          return;
        }
      }

      if (ftpMessage != null) {
        // 提取payload
        final payload = ftpMessage.payload;
        if (payload != null) {
          final Uint8List ftpPayload = payload is Uint8List
              ? payload
              : Uint8List.fromList(List<int>.from(payload));
          debugPrint(
            '📥 [官方库解析器] FILE_TRANSFER_PROTOCOL: 收到FTP响应, payload长度=${ftpPayload.length} bytes',
          );

          adapterListener.onFileTransferProtocol(ftpPayload);
        }
      }
    } catch (e) {
      debugPrint('❌ [官方库解析器] 处理FILE_TRANSFER_PROTOCOL异常: $e');
    }
  }

  /// 启动解析统计报告定时器（每10秒报告一次）
  void startParseStatsReport() {
    _parseStatsReportTimer?.cancel();
    _parseStatsReportTimer = Timer.periodic(const Duration(seconds: 10), (
      timer,
    ) {
      if (_parseStatsStartTime != null) {
        final elapsed = DateTime.now().difference(_parseStatsStartTime!);
        if (elapsed.inSeconds > 0) {
          final dataPacketFreq = _totalDataPackets / elapsed.inSeconds;
          final parsedMessageFreq = _totalParsedMessages / elapsed.inSeconds;
          final attitudeFreq = _attitudeMessageCount / elapsed.inSeconds;
          final parseRatio = _totalDataPackets > 0
              ? (_totalParsedMessages / _totalDataPackets * 100)
              : 0.0;

          debugPrint(
            '📊 [解析统计] 数据包接收: ${dataPacketFreq.toStringAsFixed(2)}Hz, '
            '消息解析: ${parsedMessageFreq.toStringAsFixed(2)}Hz, '
            'ATTITUDE: ${attitudeFreq.toStringAsFixed(2)}Hz',
          );
          debugPrint(
            '   总数据包: $_totalDataPackets, 成功解析: $_totalParsedMessages, '
            'ATTITUDE消息: $_attitudeMessageCount, 解析率: ${parseRatio.toStringAsFixed(1)}%',
          );

          // 如果解析率过低，发出警告
          if (parseRatio < 50.0 && _totalDataPackets > 100) {
            debugPrint(
              '⚠️ [解析统计] 解析率过低 (${parseRatio.toStringAsFixed(1)}%)，可能存在数据丢失或分包问题！',
            );
          }

          // 如果ATTITUDE消息频率远低于数据包接收频率，发出警告
          if (dataPacketFreq > 0 && attitudeFreq > 0) {
            final attitudeRatio = (attitudeFreq / dataPacketFreq * 100);
            if (attitudeRatio < 10.0 && dataPacketFreq > 10.0) {
              debugPrint(
                '⚠️ [解析统计] ATTITUDE消息占比过低 (${attitudeRatio.toStringAsFixed(1)}%)，可能飞控发送频率低或消息被过滤',
              );
            }
          }
        }
      }
    });
  }

  /// 释放解析器持有的一切后台资源。
  ///
  /// 每个连接会 new 一个 `MavlinkOfficialParser`（`telemetry_provider.dart:300`），
  /// 它自己起了一个 10s 的统计定时器（`_parseStatsReportTimer`）。之前连接断开时
  /// 只是把解析器从 Map 里 remove，定时器会一直跑下去——每断连一次多一个，
  /// 既吃 CPU，又会在回调里访问已经没人用的统计对象。
  void dispose() {
    stopParseStatsReport();
    adapterListener?.dispose();
  }

  /// 停止解析统计报告
  void stopParseStatsReport() {
    _parseStatsReportTimer?.cancel();
    _parseStatsReportTimer = null;
    _totalDataPackets = 0;
    _totalParsedMessages = 0;
    _attitudeMessageCount = 0;
    _incompletePackets = 0;
    _parseStatsStartTime = null;
    _mainUiMessageCounts.clear();
  }
}

/// 临时监听器（仅用于初始化）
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
  void onGPSData2(List<dynamic> list, bool addToEnd) {}
  @override
  void onVBATData(double voltage) {}
  void onCellVoltageData(double voltage) {}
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
  void onCrsfLqData(int lq) {}
  void onCrsfRfData(int rf) {}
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
  @override
  void onCourseOverGround(double courseDeg) {}
  @override
  void onFlyModeData(bool armed, bool heading, FlyMode? firstFlightMode) {}
  @override
  void onFlyModeData2(
    bool armed,
    bool heading,
    FlyMode? firstFlightMode,
    FlyMode? secondFlightMode,
  ) {}
  @override
  void onAirSpeed(double speed) {}
  @override
  void onSuccessDecode() {}
  @override
  void onFileTransferProtocol(Uint8List payload) {}
  @override
  void onMissionRequestInt(int seq) {}
  @override
  void onMissionItemtInt(List<int> rawData) {}
  @override
  void onCapacityData(double data) {}
  @override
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
    double latitude,
    double longitude,
    double altitude,
    List<int> rawData,
  ) {}

  @override
  void onLogEntry(int id, int numLogs, int lastLogNum, int timeUtc, int size) {}

  @override
  void onLogData(int id, int ofs, int count, List<int> data) {}

}
