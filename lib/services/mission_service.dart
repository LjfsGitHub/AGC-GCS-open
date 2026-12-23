import 'package:flutter/foundation.dart';
import 'dart:async';
import '../models/mission.dart';
import '../models/mission_item.dart';
import '../firmware/firmware_capabilities.dart';
import '../firmware/firmware_plugin_registry.dart';
import '../protocol/mavlink_command_builder.dart';
import '../protocol/mavlink_adapter_listener.dart';
import '../protocol/mavlink_envelope.dart';
import '../services/connection_service.dart';
import '../services/mavlink_network.dart';
import '../services/flight_log_transfer_guard.dart';
import '../services/mission_protocol_guard.dart';
import '../services/sitl_launcher_service.dart';
import '../protocol/mavlink_wire_version.dart';
import '../utils/mission_loiter_preview_geometry.dart';
import '../services/terrain_protocol_service.dart';
import 'package:dart_mavlink/dialects/common.dart' as common;
import '../utils/app_text.dart';

/// 与 HOME 平面距离小于此阈值（度）的连续 [MAV_CMD_NAV_WAYPOINT] 视为与插入的 seq=0 HOME 重复，上传前剥掉。
const double _kHomeWaypointDuplicateEpsDeg = 1e-5;

bool _isValidMissionWaypointFrame(int frame) =>
    frame == 0 || frame == 3 || frame == 6 || frame == 10;

List<MissionItem> _stripLeadingRedundantHomeWaypoints(
  List<MissionItem> items,
  double homeLat,
  double homeLon,
) {
  var n = 0;
  while (n < items.length) {
    final it = items[n];
    if (it.command != 16) break;
    final dLat = (it.latitude - homeLat).abs();
    final dLon = (it.longitude - homeLon).abs();
    if (dLat > _kHomeWaypointDuplicateEpsDeg ||
        dLon > _kHomeWaypointDuplicateEpsDeg) {
      break;
    }
    n++;
  }
  if (n == 0) return items;
  debugPrint(
    '📋 [MissionService] 剥掉与 HOME 平面重合的前 $n 个 NAV_WAYPOINT(16)，避免与本次插入的 seq=0 重复',
  );
  return items.sublist(n);
}

/// 去掉「任务里自带的飞控式 HOME」：仅 [seq==0 且 command==NAV_WAYPOINT(16) 且与本次 HOME 平面重合]。
/// 不可再用 `seq!=0` 一刀切——下载任务里 [seq==0 的起飞(22)] 等会被误删。
List<MissionItem> _stripEmbeddedMissionHomeForUpload(
  List<MissionItem> items,
  double homeLat,
  double homeLon,
) {
  return items.where((e) {
    if (e.seq != 0) return true;
    if (e.command != 16) return true;
    final dLat = (e.latitude - homeLat).abs();
    final dLon = (e.longitude - homeLon).abs();
    return dLat > _kHomeWaypointDuplicateEpsDeg ||
        dLon > _kHomeWaypointDuplicateEpsDeg;
  }).toList();
}

/// 下载后清洗：去掉「首段无效 0,0 普通航点」。
/// 仅处理非 HOME（seq!=0）的 NAV_WAYPOINT(16)，避免误删起飞/降落等命令。
List<MissionItem> _stripLeadingInvalidZeroWaypointsForDownload(
  List<MissionItem> items,
) {
  final leadingWaypointIndices = <int>[];
  for (var i = 0; i < items.length; i++) {
    final it = items[i];
    if (it.seq == 0) continue;
    leadingWaypointIndices.add(i);
  }

  var removeNonHomeCount = 0;
  while (removeNonHomeCount < leadingWaypointIndices.length) {
    final idx = leadingWaypointIndices[removeNonHomeCount];
    final it = items[idx];
    final isInvalidZeroWaypoint = it.command == 16 &&
        it.latitude.abs() < 1e-9 &&
        it.longitude.abs() < 1e-9;
    if (!isInvalidZeroWaypoint) break;
    removeNonHomeCount++;
  }

  if (removeNonHomeCount == 0) return items;

  final removeIndexSet =
      leadingWaypointIndices.take(removeNonHomeCount).toSet();
  debugPrint(
    '📋 [MissionService] 下载清洗：移除前导无效 0,0 普通航点 $removeNonHomeCount 个',
  );
  return [
    for (var i = 0; i < items.length; i++)
      if (!removeIndexSet.contains(i)) items[i],
  ];
}

/// 与 [MissionItem] 盘旋中心是否一致（度），用于上传/下载合并时防误配。
/// 容差约 ±20m 量级：飞控回读经纬度常有 1e-6～1e-5° 级舍入，过严会导致合并永不触发。
bool _loiterItemsSameAnchor(MissionItem a, MissionItem b) {
  const epsDeg = 2e-4;
  return (a.latitude - b.latitude).abs() <= epsDeg &&
      (a.longitude - b.longitude).abs() <= epsDeg;
}

/// 飞控回读的盘旋项是否**未带米级半径**（ArduPilot 常见：LOITER_TIME/TURNS 的 param3≈±1 仅表顺逆，或 0=机载默认）。
bool _fcLoiterRadiusLooksImplicit(MissionItem fc) {
  if (!MissionLoiterPreviewGeometry.isLoiterCommand(fc.command)) return false;
  if (MissionLoiterPreviewGeometry.isArduPilotLoiterMissionDirectionFlagOnly(
      fc)) {
    return true;
  }
  if (fc.param3.abs() < 1e-5) return true;
  return false;
}

/// 用上传时的符号意图（顺/逆）与半径模长合并到 param3。
double _loiterMergedParam3(MissionItem fc, double uploadedSigned) {
  final mag = uploadedSigned.abs();
  if (MissionLoiterPreviewGeometry.isArduPilotLoiterMissionDirectionFlagOnly(
      fc)) {
    return fc.param3 >= 0 ? mag : -mag;
  }
  if (fc.param3.abs() < 1e-5) return uploadedSigned;
  return fc.param3 >= 0 ? mag : -mag;
}

/// 任务管理器服务
/// 负责任务的上传、下载和验证
///
/// **职责说明**：任务列表 **seq=0** 的航点（常写作 NAV_WAYPOINT）与飞控 **HOME_POSITION / RTL 参考**
/// 在协议上不等价；上传 seq=0 不会自动更新机载 HOME，需额外发送 **MAV_CMD_DO_SET_HOME**（见 [syncHomeToFcAfterUpload]）。
///
/// **多实例与快照**：`TelemetryProvider` 与 `MissionPlanningEmbedded` 各创建一个 [MissionService]，
/// 但 `MavlinkAdapterListener` 的 MISSION 回调只会挂到最后一次 [connectToAdapterListener] 的实例上。
/// 盘旋半径合并快照因此使用 **静态** 存储，避免「上传在一个实例上成功、下载在另一个实例上解析」时快照丢失。
class MissionService {
  final ConnectionService _connectionService;

  /// 最后一次 **MISSION 上传成功** 的完整任务项（与发向飞控的 seq 一致）。静态：跨 [MissionService] 实例共享。
  static List<MissionItem>? _globalLastUploadedMissionSnapshotForLoiter;

  /// 上传 MISSION 成功后是否向飞控发送 DO_SET_HOME（与插入的 seq=0 使用相同经纬高）。
  bool syncHomeToFcAfterUpload = true;

  /// 最近一次 uploadMission 使用的 autopilotType，用于 _finalize 决策（PX4 不应 sync HOME）。
  int? _lastUploadAutopilotType;

  /// 下载任务若 seq=0 为 (0,0) 等无效时，用此回调取最近一次 **HOME_POSITION** 遥测（WGS84），供界面刷新。
  ({double lat, double lon, double alt})? Function()? telemetryHomeFallback;

  /// MAVLink 地形协议（任务上传前 TERRAIN_CHECK）
  TerrainProtocolService? terrainProtocolService;

  /// 地形校验进度 (current, total)
  Function(int current, int total)? onTerrainCheckProgress;

  // 任务上传/下载状态
  MissionTransferState _uploadState = MissionTransferState.idle;
  MissionTransferState _downloadState = MissionTransferState.idle;

  // 回调函数
  Function(MissionTransferState)? onUploadStateChanged;
  Function(MissionTransferState)? onDownloadStateChanged;
  Function(String)? onError;
  Function(Mission,
      {double? homeLatitude,
      double? homeLongitude,
      double? homeAltitude})? onMissionDownloaded;
  Function(int current, int total)? onDownloadProgress; // 下载进度回调 (当前数量, 总数量)
  Function(int current, int total)?
      onUploadProgress; // 上传进度回调 (已发送并被接受的任务项数, 总数量)

  // 上传相关
  Mission? _uploadingMission;
  Timer? _uploadTimeoutTimer;
  int _uploadCurrentSeq = -1; // 当前上传的任务项序号，-1表示尚未开始发送任务项
  bool _hasStartedSendingItems = false; // 是否已开始发送任务项（收到第一个MISSION_REQUEST_INT）
  bool _countAckReceived = false; // 是否已收到MISSION_COUNT的ACK（某些飞控会直接发送ACK）
  int _countAckType = -1; // 收到的MISSION_COUNT的ACK类型（用于判断是否为成功ACK）
  Completer<bool>? _itemAckCompleter; // 用于等待任务项的ACK或下一个请求
  bool _needsPartialUpdate = false; // 是否需要发送部分更新（当收到MAV_MISSION_ERROR时）

  // 下载相关
  Mission? _downloadingMission;
  int _downloadExpectedCount = 0;
  int _downloadCurrentSeq = 0;
  Timer? _downloadTimeoutTimer;
  int _downloadRetryCount = 0; // 下载重试计数

  // 目标系统ID和组件ID。航点/任务命令的 target 必须与链路上实际应答的 system_id 一致；
  // MLRS 等设备可能使用 50+ 的 system_id，应由 HEARTBEAT 解析结果驱动，勿写死为 1。
  int _targetSystem = 1;
  int _targetComponent = 1;
  String? _targetConnectionId;
  final Set<MavlinkAdapterListener> _attachedAdapters = {};
  bool get _hasValidTarget => _targetSystem > 0 && _targetComponent > 0;

  MissionService(this._connectionService);

  /// 连接到MAVLink适配器监听器（由外部调用）
  void connectToAdapterListener(MavlinkAdapterListener adapterListener) {
    if (!_attachedAdapters.add(adapterListener)) return;
    adapterListener.addMissionRequestListener((envelope, seq, missionType) {
      if (!_acceptSource(envelope)) return;
      handleMissionRequestInt(seq, missionType);
    });

    adapterListener.addMissionItemListener((envelope, rawData) {
      if (!_acceptSource(envelope)) return;
      _parseMissionItemInt(rawData);
    });

    adapterListener.addMissionAckListener((envelope, rawData) {
      if (!_acceptSource(envelope)) return;
      _parseMissionAck(rawData);
    });

    adapterListener.addMissionCountListener((envelope, count, missionType) {
      if (!_acceptSource(envelope)) return;
      handleMissionCount(count, missionType);
    });
  }

  bool _acceptSource(MavlinkEnvelope<Object> envelope) {
    if (envelope.sourceSystem != _targetSystem) return false;
    if (_targetComponent > 0 && envelope.sourceComponent != _targetComponent) {
      return false;
    }
    final expectedScope = _targetConnectionId ?? MavlinkLinkScope.primary;
    return envelope.linkScope == expectedScope;
  }

  /// 解析MISSION_ITEM_INT消息
  /// MISSION_ITEM_INT消息结构（37字节）：
  /// - seq: uint16_t (offset 0)
  /// - frame: uint8_t (offset 2)
  /// - command: uint16_t (offset 3)
  /// - current: uint8_t (offset 5)
  /// - autocontinue: uint8_t (offset 6)
  /// - param1: float (offset 7)
  /// - param2: float (offset 11)
  /// - param3: float (offset 15)
  /// - param4: float (offset 19)
  /// - x: int32_t (offset 23)
  /// - y: int32_t (offset 27)
  /// - z: float (offset 31)
  /// - mission_type: uint8_t (offset 35)
  void _parseMissionItemInt(List<int> rawData) {
    try {
      if (rawData.length < 37) {
        debugPrint(
            '❌ [MissionService] MISSION_ITEM_INT数据长度不足: ${rawData.length}字节，需要37字节');
        return;
      }

      final byteData = ByteData.sublistView(Uint8List.fromList(rawData));
      final seq = byteData.getUint16(0, Endian.little);
      final frame = byteData.getUint8(2);
      final command = byteData.getUint16(3, Endian.little);
      // current字段在offset 5，但我们不需要它
      final autocontinue = byteData.getUint8(6);
      final param1 = byteData.getFloat32(7, Endian.little);
      final param2 = byteData.getFloat32(11, Endian.little);
      final param3 = byteData.getFloat32(15, Endian.little);
      final param4 = byteData.getFloat32(19, Endian.little);
      final x = byteData.getInt32(23, Endian.little);
      final y = byteData.getInt32(27, Endian.little);
      final z = byteData.getFloat32(31, Endian.little);
      final missionType = byteData.getUint8(35);

      // 转换坐标：x是纬度*1e7，y是经度*1e7（与标准地理坐标相反）
      final latitude = x / 1e7;
      final longitude = y / 1e7;

      debugPrint(
          '📋 [MissionService] 解析MISSION_ITEM_INT: seq=$seq, command=$command');
      debugPrint('  原始值: x=$x (纬度*1e7), y=$y (经度*1e7), z=$z');
      debugPrint('  转换后: 纬度=$latitude, 经度=$longitude, 高度=$z');

      handleMissionItemInt(
        seq: seq,
        command: command,
        param1: param1,
        param2: param2,
        param3: param3,
        param4: param4,
        param5: 0.0, // MISSION_ITEM_INT没有param5-7
        param6: 0.0,
        param7: 0.0,
        frame: frame,
        autocontinue: autocontinue,
        missionType: missionType,
        x: x,
        y: y,
        z: z,
      );
    } catch (e, stackTrace) {
      debugPrint('❌ [MissionService] 解析MISSION_ITEM_INT失败: $e');
      debugPrint('堆栈: $stackTrace');
    }
  }

  /// 解析MISSION_ACK消息
  /// MISSION_ACK消息结构（根据MAVLink定义）：
  /// - target_system: uint8_t (offset 0)
  /// - target_component: uint8_t (offset 1)
  /// - type: uint8_t (offset 2) - MAV_MISSION_RESULT
  /// - mission_type: uint8_t (offset 3) - 仅在MAVLink 2.0中存在
  ///
  /// 注意：MAVLink 1.0中MISSION_ACK只有3字节，MAVLink 2.0中有4字节
  void _parseMissionAck(List<int> rawData) {
    try {
      // MAVLink 1.0: 3字节 (target_system, target_component, type)
      // MAVLink 2.0: 4字节 (target_system, target_component, type, mission_type)
      if (rawData.length < 3) {
        debugPrint(
            '❌ [MissionService] MISSION_ACK数据长度不足: ${rawData.length}字节，需要至少3字节');
        return;
      }

      final byteData = ByteData.sublistView(Uint8List.fromList(rawData));
      final targetSystem = byteData.getUint8(0);
      final targetComponent = byteData.getUint8(1);
      final type = byteData.getUint8(2);
      final missionType =
          rawData.length > 3 ? byteData.getUint8(3) : 0; // MAVLink 1.0中默认为0

      // 根据MAVLink协议，MISSION_ACK的target字段指向接收方（地面站），而不是发送方（飞控）
      // 标准：target_system=255（地面站），target_component=190 (MAV_COMP_ID_MISSIONPLANNER)
      // 兼容：target_system=0 表示广播，部分飞控/固件可能返回非标准target，放宽校验继续处理
      const int gcsSystemId = 255; // 地面站系统ID
      const int gcsComponentId = 190; // 地面站组件ID (MAV_COMP_ID_MISSIONPLANNER)

      // P0/P1: 放宽target校验，不匹配时记录警告但继续处理（参考MISSION_REQUEST_INT实现）
      if (targetSystem != gcsSystemId && targetSystem != 0) {
        debugPrint(
            '⚠️ [MissionService] MISSION_ACK的target_system不匹配: systemId=$targetSystem (期望255或0)，继续处理');
      }
      if (targetComponent != gcsComponentId) {
        debugPrint(
            'ℹ️ [MissionService] MISSION_ACK的target_component=$targetComponent (期望$gcsComponentId)，继续处理');
      }

      debugPrint(
          '📋 [MISSION_ACK] 收到任务确认: type=$type, missionType=$missionType, target_system=$targetSystem, target_component=$targetComponent');

      handleMissionAck(type, missionType);
    } catch (e) {
      debugPrint('❌ [MissionService] 解析MISSION_ACK失败: $e');
    }
  }

  /// 设置目标系统ID和组件ID。
  /// 兼容 MLRS 等 system_id 非 1 的链路：应由 HEARTBEAT 解析得到的 systemId/componentId 调用。
  void setTarget(
    int systemId,
    int componentId, {
    String? connectionId,
  }) {
    final resolvedConnectionId = connectionId ??
        MavlinkNetwork.instance.resolveConnectionId(systemId, componentId);
    final transferActive = _uploadState == MissionTransferState.sending ||
        _downloadState == MissionTransferState.requesting ||
        _downloadState == MissionTransferState.receiving;
    final targetChanged = systemId != _targetSystem ||
        componentId != _targetComponent ||
        resolvedConnectionId != _targetConnectionId;
    if (transferActive && targetChanged) {
      debugPrint(
        '⏸️ [MissionService] 任务传输期间忽略目标切换 '
        '$_targetSystem/$_targetComponent → $systemId/$componentId',
      );
      return;
    }
    _targetSystem = systemId;
    _targetComponent = componentId;
    _targetConnectionId = resolvedConnectionId;
  }

  /// 测试上传（只上传1个测试航点，无超时限制）
  /// 用于调试MISSION_COUNT响应问题
  /// 使用阳澄湖位置（31.4°N, 120.7°E）
  Future<bool> testUploadMission({
    double? homeLatitude,
    double? homeLongitude,
    double? homeAltitude,
  }) async {
    if (!_connectionService.isConnected) {
      _notifyError(AppText.ui('未连接到飞控'));
      return false;
    }
    if (!_hasValidTarget) {
      _notifyError(AppText.ui('尚未识别明确飞控目标，拒绝广播任务'));
      return false;
    }

    // 创建测试任务：HOME点和1个测试航点
    final testHomeLat = homeLatitude ?? 31.4;
    final testHomeLon = homeLongitude ?? 120.7;
    final testHomeAlt = homeAltitude ?? 0.0;

    // HOME点（seq=0）
    final homePoint = MissionItem(
      seq: 0,
      command: 16, // MAV_CMD_NAV_WAYPOINT
      param1: 0.0,
      param2: 0.0,
      param3: 0.0,
      param4: 0.0,
      frame: 0, // MAV_FRAME_GLOBAL
      autocontinue: 1,
      missionType: 0,
      x: (testHomeLat * 1e7).round(),
      y: (testHomeLon * 1e7).round(),
      z: testHomeAlt,
    );

    // 测试航点（seq=1，距离HOME点约100米，正北方向）
    final testWaypoint = MissionItem(
      seq: 1,
      command: 16, // MAV_CMD_NAV_WAYPOINT
      param1: 0.0,
      param2: 3.0, // 接受半径3米
      param3: 0.0,
      param4: 0.0,
      frame: 3, // MAV_FRAME_GLOBAL_RELATIVE_ALT
      autocontinue: 1,
      missionType: 0,
      x: ((testHomeLat + 0.001) * 1e7).round(), // 纬度增加0.001度（约100米）
      y: (testHomeLon * 1e7).round(),
      z: 100.0, // 相对高度100米
    );

    final testMission = Mission(items: [homePoint, testWaypoint]);

    _globalLastUploadedMissionSnapshotForLoiter = null;
    _uploadingMission = testMission;
    _uploadCurrentSeq = -1;
    _hasStartedSendingItems = false;
    _countAckReceived = false;
    _countAckType = -1;
    _needsPartialUpdate = false;
    _setUploadState(MissionTransferState.sending);
    onUploadProgress?.call(0, testMission.items.length);

    try {
      debugPrint('🧪 [MissionService] 开始测试上传: 只上传1个测试航点（共2个任务项，包含HOME点）');
      debugPrint('   HOME点: 纬度=$testHomeLat, 经度=$testHomeLon, 高度=$testHomeAlt');
      debugPrint(
          '   测试航点: 纬度=${testHomeLat + 0.001}, 经度=$testHomeLon, 高度=100.0m（正北100米）');

      // 发送MISSION_COUNT
      final wpTotal = testMission.items.length;
      debugPrint('📤 [MissionService] [测试模式] 准备发送MISSION_COUNT，任务项总数=$wpTotal');

      final success = await MavlinkCommandBuilder.uploadMissionCount(
        _connectionService,
        _targetSystem,
        _targetComponent,
        wpTotal,
        common.mavMissionTypeMission,
      );

      if (!success) {
        _setUploadState(MissionTransferState.failed);
        _notifyError(AppText.ui('发送测试任务数量失败，请检查连接状态'));
        return false;
      }

      debugPrint(
          '✅ [MissionService] [测试模式] MISSION_COUNT已发送 (count=$wpTotal)，等待飞控响应（无超时限制）...');
      debugPrint('   等待响应类型: MISSION_REQUEST_INT (期望seq=0) 或 MISSION_ACK');
      debugPrint('   ⏰ 测试模式：将一直等待，直到收到响应或手动取消');

      _countAckReceived = false;
      _countAckType = -1;
      DateTime startTime = DateTime.now();
      int waitIterations = 0;

      // 测试模式：无超时限制，一直等待
      while (true) {
        await Future.delayed(const Duration(milliseconds: 50));
        waitIterations++;

        // 每20次迭代（约1秒）记录一次等待状态
        if (waitIterations % 20 == 0) {
          final elapsed = DateTime.now().difference(startTime).inSeconds;
          debugPrint(
              '   ⏳ [测试模式] 已等待${elapsed}秒, ACK已收到: $_countAckReceived, 请求已收到: $_hasStartedSendingItems');
        }

        // 检查上传状态是否已失败
        if (_uploadState == MissionTransferState.failed) {
          final elapsed = DateTime.now().difference(startTime).inSeconds;
          debugPrint(
              '❌ [MissionService] [测试模式] 上传状态已变为failed（等待时间: ${elapsed}秒），停止等待');
          return false;
        }

        // 检查是否收到请求
        if (_hasStartedSendingItems) {
          final elapsed = DateTime.now().difference(startTime).inSeconds;
          debugPrint(
              '✅ [MissionService] [测试模式] 收到MISSION_REQUEST_INT，等待时间: ${elapsed}秒');
          // 继续正常的任务项上传流程
          break;
        }

        // 检查是否收到ACK（但没有收到请求）
        if (_countAckReceived) {
          final elapsed = DateTime.now().difference(startTime).inSeconds;
          debugPrint(
              '✅ [MissionService] [测试模式] 收到MISSION_ACK（等待时间: ${elapsed}秒）但未收到请求，继续等待请求...');
          _countAckReceived = false; // 重置标志，继续等待请求
          _countAckType = -1; // 重置ACK类型
        }
      }

      // 如果收到请求，继续正常的任务项上传流程（但这里为了简化测试，我们只发送MISSION_COUNT）
      // 实际上，正常的uploadMission方法会处理后续流程
      debugPrint('✅ [MissionService] [测试模式] 测试完成：已收到MISSION_REQUEST_INT响应');
      _setUploadState(MissionTransferState.completed);
      return true;
    } catch (e) {
      _setUploadState(MissionTransferState.failed);
      _notifyError('${AppText.ui('测试上传异常: ')}${e}');
      debugPrint('❌ [MissionService] [测试模式] 测试上传异常: $e');
      return false;
    }
  }

  /// 清除飞控上的任务（发送 MISSION_CLEAR_ALL）
  /// 返回是否成功发送命令，不等待 MISSION_ACK。
  Future<bool> clearMissionOnFc() async {
    if (!_connectionService.isConnected) {
      return false;
    }
    return MavlinkCommandBuilder.clearAllMissions(
      _connectionService,
      _targetSystem,
      _targetComponent,
    );
  }

  /// 上传任务到飞控
  ///
  /// 注意：根据MissionPlanner的逻辑，HOME点应该是飞控的HOME_POSITION（当前定位位置），
  /// 不是任务列表的一部分。上传时，HOME点会被插入到任务列表的第一个位置（索引0）。
  ///
  /// 当前实现假设任务列表的第一个点（索引0）是HOME点，frame会被强制修复为0（MAV_FRAME_GLOBAL）。
  ///
  /// 流程：
  /// 1. 验证和修复任务项（第一个点的frame修复为0）
  /// 2. 清除现有任务（如果存在）
  /// 3. 发送 MISSION_COUNT（包含HOME点的总数）
  /// 4. 等待 MISSION_REQUEST_INT(seq=0)
  /// 5. 发送 MISSION_ITEM_INT(seq=0) - HOME点
  /// 6. 重复步骤4-5直到所有任务项发送完成
  /// 7. 等待 MISSION_ACK
  /// 8. 若 [syncHomeToFcAfterUpload] 为 true，在收到最终成功 ACK 后发送 **MAV_CMD_DO_SET_HOME**，与 seq=0 坐标一致
  ///
  /// [homeLatitude] HOME点纬度（可选，如果不提供且任务列表不为空，使用第一个航点的纬度）
  /// [homeLongitude] HOME点经度（可选，如果不提供且任务列表不为空，使用第一个航点的经度）
  /// [homeAltitude] HOME点高度（可选，默认0.0）
  Future<bool> uploadMission(
    Mission mission, {
    double? homeLatitude,
    double? homeLongitude,
    double? homeAltitude,
    int? systemStatus, // HEARTBEAT消息中的system_status字段（可选）
    int? autopilotType,
  }) async {
    if (!_connectionService.isConnected) {
      _notifyError(AppText.ui('未连接到飞控'));
      return false;
    }
    if (!_hasValidTarget) {
      _notifyError(AppText.ui('尚未识别明确飞控目标，拒绝广播任务'));
      return false;
    }

    if (mission.items.isEmpty) {
      _notifyError(AppText.ui('任务为空，无法上传'));
      return false;
    }

    _lastUploadAutopilotType =
        autopilotType ?? FirmwarePluginRegistry.autopilotType;

    // 检查飞控状态（如果提供了systemStatus）
    // MAV_STATE_UNINIT (0) 表示飞控未初始化，通常是由于PreArm检查失败
    if (systemStatus != null && systemStatus == 0) {
      final warningMessage = AppText.ui('⚠️ 警告：飞控处于未初始化状态（MAV_STATE_UNINIT）。\n') +
          AppText.ui('这通常是由于PreArm检查失败导致，飞控可能会拒绝任务上传（返回MISSION_ACK type=15）。\n') +
          AppText.ui('建议：\n') +
          AppText.ui('1. 检查并完成加速度计校准\n') +
          AppText.ui('2. 检查并完成罗盘校准（确保罗盘健康）\n') +
          AppText.ui('3. 等待GPS定位\n') +
          AppText.ui('4. 检查其他PreArm检查项\n') +
          AppText.ui('5. 等待飞控进入就绪状态（system_status应该变为3=MAV_STATE_STANDBY或更高）');
      debugPrint('🚨 [MissionService] $warningMessage');
      // 记录警告但不阻止上传，因为某些情况下可能仍然可以上传
      // 如果需要阻止上传，可以取消下面的注释
      // _notifyError(warningMessage);
      // return false;
    }

    _globalLastUploadedMissionSnapshotForLoiter = null;
    cancelDownload();
    MissionProtocolGuard.begin();
    _uploadingMission = mission;
    _uploadCurrentSeq = -1; // 初始化为-1，表示尚未开始发送任务项
    _hasStartedSendingItems = false; // 重置标志
    _countAckReceived = false; // 重置标志
    _countAckType = -1; // 重置ACK类型
    _needsPartialUpdate = false; // 重置部分更新标志
    _setUploadState(MissionTransferState.sending);

    try {
      // 地形校验：SITL 本地仿真跳过（避免 TERRAIN_REQUEST 阻塞任务上传）
      if (terrainProtocolService != null &&
          !SitlLauncherService.instance.isRunning &&
          missionNeedsTerrainData(
            mission,
            terrainProtocolService!.getParameters?.call() ?? {},
            autopilotType: autopilotType,
          )) {
        debugPrint('🗻 [MissionService] 上传前地形校验...');
        final terrainOk =
            await terrainProtocolService!.checkMissionTerrain(mission);
        if (!terrainOk) {
          _notifyError(AppText.ui('地形数据未就绪，请在地形管理中预下载 SRTM 瓦片'));
          _setUploadState(MissionTransferState.failed);
          return false;
        }
        debugPrint('🗻 [MissionService] 地形校验通过');
      }

      // 步骤1: 发送任务数量
      debugPrint('📤 [MissionService] 开始上传任务: 任务项数量=${mission.items.length}');
      debugPrint('   目标系统: $_targetSystem, 目标组件: $_targetComponent');
      debugPrint('   连接状态: ${_connectionService.isConnected}');
      if (_targetSystem == 1 && _targetComponent == 1) {
        debugPrint(
            '   ℹ️ 目标为 1/1；若使用 MLRS 等 system_id 非 1 的链路，请确保已收到 HEARTBEAT 后再上传（或在上传前由调用方根据遥测 setTarget）');
      } else {
        debugPrint(
            '   ✅ [MissionService] 使用非默认任务目标: systemId=$_targetSystem, componentId=$_targetComponent');
      }
      if (systemStatus != null) {
        debugPrint(
            '   飞控状态: system_status=$systemStatus ${systemStatus == 0 ? "(MAV_STATE_UNINIT - 未初始化)" : systemStatus == 3 ? "(MAV_STATE_STANDBY - 就绪)" : ""}');
      }
      debugPrint('   🔍 诊断信息：');
      debugPrint('      - 当前目标系统ID: $_targetSystem');
      debugPrint('      - 当前目标组件ID: $_targetComponent');
      debugPrint('      - 注意：目标系统ID/组件ID应该从HEARTBEAT消息中获取并设置（通过setTarget方法）');
      debugPrint(
          '      - 如果systemId/componentId未正确设置，说明HEARTBEAT消息可能被过滤或未正确解析');
      debugPrint('      - 如果飞控没有响应MISSION_COUNT，可能的原因：');
      debugPrint(
          '        1. 目标系统ID/组件ID不匹配（飞控的systemId/componentId与$_targetSystem/$_targetComponent不一致）');
      debugPrint('        2. 飞控状态不允许接受任务（PreArm检查失败等）');
      debugPrint('        3. 消息格式问题或连接问题');
      debugPrint('        4. 飞控固件版本不支持MISSION_COUNT');
      debugPrint('        5. HEARTBEAT消息被过滤（检查日志中的"过滤异常设备ID"警告）');

      // 检查任务项数量限制（某些飞控可能有限制，如100个）
      if (mission.items.length > 100) {
        debugPrint(
            '⚠️ [MissionService] 警告: 任务项数量较多 (${mission.items.length}个)，某些飞控可能限制在100个以内');
      }

      // 根据MissionPlanner逻辑，任务列表不包含HOME点，需要在上传前插入HOME点
      // HOME点应该从飞控的HOME_POSITION获取，或使用当前GPS位置，或使用第一个航点的位置
      double finalHomeLatitude;
      double finalHomeLongitude;
      double finalHomeAltitude = homeAltitude ?? 0.0;

      // 确定HOME点坐标：
      // 1. 优先使用传入的坐标
      // 2. 如果没有传入且任务列表不为空，使用第一个航点的坐标
      // 3. 否则使用(0,0)（这会导致上传失败，需要提前检查）
      if (homeLatitude != null &&
          homeLongitude != null &&
          homeLatitude != 0.0 &&
          homeLongitude != 0.0) {
        finalHomeLatitude = homeLatitude;
        finalHomeLongitude = homeLongitude;
        debugPrint(
            '📋 [MissionService] 使用传入的HOME点坐标: 纬度=$finalHomeLatitude, 经度=$finalHomeLongitude');
      } else if (mission.items.isNotEmpty) {
        // 使用第一个航点的坐标作为HOME点
        finalHomeLatitude = mission.items.first.latitude;
        finalHomeLongitude = mission.items.first.longitude;
        if (finalHomeAltitude == 0.0 && mission.items.first.altitude > 0) {
          finalHomeAltitude = mission.items.first.altitude;
        }
        debugPrint(
            '📋 [MissionService] 使用第一个航点的坐标作为HOME点: 纬度=$finalHomeLatitude, 经度=$finalHomeLongitude, 高度=$finalHomeAltitude');
      } else {
        // 没有航点且没有传入坐标，使用(0,0)（会导致上传失败）
        finalHomeLatitude = 0.0;
        finalHomeLongitude = 0.0;
        debugPrint(
            '⚠️ [MissionService] 警告: 未提供HOME点坐标且任务列表为空，使用(0,0)（可能导致上传失败）');
      }

      // 验证HOME点坐标有效性
      if (finalHomeLatitude == 0.0 && finalHomeLongitude == 0.0) {
        _setUploadState(MissionTransferState.failed);
        _notifyError(AppText.ui('HOME点坐标无效（0,0），无法上传任务。请设置有效的HOME点坐标。'));
        debugPrint('❌ [MissionService] HOME点坐标无效（0,0），拒绝上传');
        return false;
      }

      if (finalHomeLatitude < -90 || finalHomeLatitude > 90) {
        _setUploadState(MissionTransferState.failed);
        _notifyError(AppText.ui('HOME点纬度超出范围（-90到90），无法上传任务。'));
        debugPrint('❌ [MissionService] HOME点纬度超出范围: $finalHomeLatitude');
        return false;
      }

      if (finalHomeLongitude < -180 || finalHomeLongitude > 180) {
        _setUploadState(MissionTransferState.failed);
        _notifyError(AppText.ui('HOME点经度超出范围（-180到180），无法上传任务。'));
        debugPrint('❌ [MissionService] HOME点经度超出范围: $finalHomeLongitude');
        return false;
      }

      // TODO: 暂时注释掉坐标转换代码，因为定位偏差太大
      // // HOME点坐标转换：地图使用GCJ-02，飞控使用WGS84
      // // 在发送给飞控前，将GCJ-02坐标转换为WGS84
      // final homeGcj02Lat = finalHomeLatitude;
      // final homeGcj02Lng = finalHomeLongitude;
      // final homeWgs84Coord = CoordinateConverter.gcj02ToWgs84(homeGcj02Lng, homeGcj02Lat);
      // final homeWgs84Lat = homeWgs84Coord.latitude;
      // final homeWgs84Lng = homeWgs84Coord.longitude;

      // 暂时直接使用原始坐标，不进行转换
      final homeWgs84Lat = finalHomeLatitude;
      final homeWgs84Lng = finalHomeLongitude;

      // debugPrint('🔄 [MissionService] HOME点坐标转换（发送前）:');
      // debugPrint('   GCJ-02: 纬度=${homeGcj02Lat.toStringAsFixed(6)}, 经度=${homeGcj02Lng.toStringAsFixed(6)}');
      debugPrint('🔄 [MissionService] HOME点坐标（发送前，未转换）:');
      debugPrint(
          '   纬度=${homeWgs84Lat.toStringAsFixed(6)}, 经度=${homeWgs84Lng.toStringAsFixed(6)}');

      // 下载再上传时，列表里常带飞控给的 seq=0 普通 HOME；此处会再插一条 HOME，不先剥会形成双 HOME。
      // 只剥「seq=0 + NAV_WAYPOINT + 与本次 HOME 同平面」，保留 seq=0 的起飞等非 16 命令。
      var itemsForUpload = _stripEmbeddedMissionHomeForUpload(
        mission.items,
        finalHomeLatitude,
        finalHomeLongitude,
      );
      if (itemsForUpload.length != mission.items.length) {
        debugPrint(
          '📋 [MissionService] 已剥离与 HOME 重合的 seq=0 普通航点（${mission.items.length - itemsForUpload.length} 项），改由本次上传统一写入 HOME',
        );
      }
      final beforeHomeColoc = itemsForUpload.length;
      itemsForUpload = _stripLeadingRedundantHomeWaypoints(
        itemsForUpload,
        finalHomeLatitude,
        finalHomeLongitude,
      );
      if (itemsForUpload.length < beforeHomeColoc) {
        debugPrint(
          '📋 [MissionService] 已去掉与 HOME 重合的连续普通航点 ${beforeHomeColoc - itemsForUpload.length} 个',
        );
      }
      if (itemsForUpload.isEmpty) {
        _setUploadState(MissionTransferState.failed);
        _notifyError(AppText.ui('剥离重复 HOME/与 HOME 重合的首航点后任务为空，无法上传。请至少保留一条有效航线点。'));
        debugPrint('❌ [MissionService] itemsForUpload 为空');
        return false;
      }

      final homePoint = MissionItem(
        seq: 0,
        command: 16, // MAV_CMD_NAV_WAYPOINT
        param1: 0.0,
        param2: 0.0,
        param3: 0.0,
        param4: 0.0,
        frame: 0, // MAV_FRAME_GLOBAL
        autocontinue: 1,
        missionType: 0,
        x: (homeWgs84Lat * 1e7).round(), // 直接使用原始坐标发送（纬度 * 1e7）
        y: (homeWgs84Lng * 1e7).round(), // 直接使用原始坐标发送（经度 * 1e7）
        z: finalHomeAltitude, // 高度
      );

      final ap = autopilotType ?? FirmwarePluginRegistry.autopilotType;
      final insertHome = ap == 0
          ? FirmwarePluginRegistry.current
              .supports(FirmwareCapability.insertMissionHomePoint)
          : ap == MavlinkCommandBuilder.MAV_AUTOPILOT_ARDUPILOTMEGA;

      final missionWithHome = insertHome
          ? Mission(items: [homePoint, ...itemsForUpload])
          : Mission(items: itemsForUpload);

      if (insertHome) {
        debugPrint(
            '📋 [MissionService] 已插入HOME点（seq=0），任务项总数=${missionWithHome.items.length}');
      } else {
        debugPrint(
            '📋 [MissionService] PX4/非AP固件：不插入HOME点，任务项总数=${missionWithHome.items.length}');
      }
      debugPrint(
          '   HOME点坐标: 纬度=${finalHomeLatitude.toStringAsFixed(6)}, 经度=${finalHomeLongitude.toStringAsFixed(6)}, 高度=${finalHomeAltitude.toStringAsFixed(1)}m');

      // 验证和修复任务项（现在包含HOME点）
      int waypointCount = 0;
      int invalidParamCount = 0;
      int fixedParamCount = 0;

      // 创建修复后的任务副本（修复param2=0的航点和序号不连续的问题）
      final fixedItems = <MissionItem>[];
      debugPrint('📋 [MissionService] 任务项详细列表（包含HOME点）:');
      int seqFixedCount = 0;
      for (var i = 0; i < missionWithHome.items.length; i++) {
        final item = missionWithHome.items[i];

        // 修复序号不连续的问题（确保序号从0开始连续递增）
        MissionItem itemWithFixedSeq = item;
        if (item.seq != i) {
          debugPrint(
              '⚠️ [MissionService] 警告: 任务项序号不匹配: 索引=$i, seq=${item.seq}，自动修复为$i');
          itemWithFixedSeq = item.copyWith(seq: i);
          seqFixedCount++;
        }

        // 统计航点数量
        if (item.command == 16) {
          waypointCount++;
        }

        debugPrint(
            '   任务项[$i]: seq=${itemWithFixedSeq.seq}, command=${itemWithFixedSeq.command}, frame=${itemWithFixedSeq.frame}');
        debugPrint(
            '      坐标: 纬度=${itemWithFixedSeq.latitude.toStringAsFixed(6)}, 经度=${itemWithFixedSeq.longitude.toStringAsFixed(6)}, 高度=${itemWithFixedSeq.altitude.toStringAsFixed(1)}m');
        debugPrint(
            '      原始值: x=${itemWithFixedSeq.x} (纬度*1e7), y=${itemWithFixedSeq.y} (经度*1e7), z=${itemWithFixedSeq.z}');
        debugPrint(
            '      参数: param1=${itemWithFixedSeq.param1}, param2=${itemWithFixedSeq.param2}, param3=${itemWithFixedSeq.param3}, param4=${itemWithFixedSeq.param4}');
        debugPrint(
            '      其他: autocontinue=${itemWithFixedSeq.autocontinue}, missionType=${itemWithFixedSeq.missionType}');

        // 检查坐标有效性
        if (itemWithFixedSeq.latitude < -90 || itemWithFixedSeq.latitude > 90) {
          debugPrint('      ⚠️ 警告: 纬度超出范围!');
        }
        if (itemWithFixedSeq.longitude < -180 ||
            itemWithFixedSeq.longitude > 180) {
          debugPrint('      ⚠️ 警告: 经度超出范围!');
        }
        // 检查坐标是否为0（HOME点除外）
        if (itemWithFixedSeq.x == 0 &&
            itemWithFixedSeq.y == 0 &&
            i != 0 &&
            itemWithFixedSeq.command != 20) {
          debugPrint('      ⚠️ 警告: 非HOME点的坐标为0!');
        }

        // 检查并修复MAV_CMD_NAV_WAYPOINT的参数（param2=接受半径，通常需要设置）
        MissionItem fixedItem = itemWithFixedSeq;
        bool itemFixed = false;

        // 修复param2=0的航点（HOME点除外，HOME点的param2可以是0）
        if (i > 0 &&
            itemWithFixedSeq.command == 16 &&
            itemWithFixedSeq.param2 == 0.0) {
          invalidParamCount++;
          debugPrint('      ⚠️ 警告: 航点的接受半径(param2)为0，自动修复为3.0米');
          fixedItem = fixedItem.copyWith(param2: 3.0);
          fixedParamCount++;
          itemFixed = true;
        }

        // 盘旋半径：不在上传前把 0 改成固定 80m——会覆盖用户意图，且 ArduPilot 允许 0 表示机载默认。
        // 地图/列表用 [MissionLoiterPreviewGeometry.radiusMeters] 做显示回退即可。

        // 修复 frame（AP：seq0=HOME 用 GLOBAL(0)，其余 REL_ALT(3)；PX4 无插入 HOME 时全部为 REL_ALT）
        final bool firstIsApHome = insertHome && i == 0;
        if (firstIsApHome) {
          if (fixedItem.frame != 0) {
            debugPrint(
                '      ⚠️ 警告: HOME点（索引0）的frame值=${fixedItem.frame}，自动修复为0 (MAV_FRAME_GLOBAL)');
            fixedItem = fixedItem.copyWith(frame: 0);
            itemFixed = true;
          }
        } else {
          if (!_isValidMissionWaypointFrame(fixedItem.frame)) {
            debugPrint(
                '      ⚠️ 警告: 任务项[$i]的frame值=${fixedItem.frame}，自动修复为3 (MAV_FRAME_GLOBAL_RELATIVE_ALT)');
            fixedItem = fixedItem.copyWith(frame: 3);
            itemFixed = true;
          }
        }

        // 修复autocontinue值（如果不是0或1，强制使用1）
        if (fixedItem.autocontinue != 0 && fixedItem.autocontinue != 1) {
          debugPrint(
              '      ⚠️ 警告: autocontinue值=${fixedItem.autocontinue}，自动修复为1');
          fixedItem = fixedItem.copyWith(autocontinue: 1);
          itemFixed = true;
        }

        // 验证并修复高度值（如果为负数或过大，可能需要修复）
        if (fixedItem.z < -1000 || fixedItem.z > 100000) {
          debugPrint('      ⚠️ 警告: 高度值异常: ${fixedItem.z}m，可能需要检查');
        }

        // 验证并修复坐标（确保在有效范围内）
        if (fixedItem.latitude < -90 || fixedItem.latitude > 90) {
          debugPrint('      ❌ 错误: 纬度超出范围: ${fixedItem.latitude}');
        }
        if (fixedItem.longitude < -180 || fixedItem.longitude > 180) {
          debugPrint('      ❌ 错误: 经度超出范围: ${fixedItem.longitude}');
        }

        if (itemFixed) {
          debugPrint('      ✅ 已修复任务项[$i]的参数');
        }

        // 输出修复后的frame值（特别是第一个点）
        if (i == 0) {
          debugPrint(
              '      🏠 HOME点最终frame值: ${fixedItem.frame} (应该是0=MAV_FRAME_GLOBAL)');
        } else {
          debugPrint(
              '      📍 任务项[$i]最终frame值: ${fixedItem.frame} (应该是3=MAV_FRAME_GLOBAL_RELATIVE_ALT)');
        }

        fixedItems.add(fixedItem);
      }

      if (seqFixedCount > 0) {
        debugPrint('✅ [MissionService] 已自动修复$seqFixedCount个任务项的序号，确保从0开始连续递增');
      }

      debugPrint(
          '📊 [MissionService] 任务统计: 总任务数=${missionWithHome.items.length}（包含HOME点），航点数=$waypointCount, 参数为0的航点数=$invalidParamCount, 已修复=$fixedParamCount');

      if (seqFixedCount > 0) {
        debugPrint('✅ [MissionService] 已自动修复$seqFixedCount个任务项的序号，确保从0开始连续递增');
      }

      if (invalidParamCount > 0) {
        debugPrint(
            '✅ [MissionService] 已自动修复$fixedParamCount个航点的接受半径(param2)从0设置为3.0米');
      }

      // 最终验证：确保所有任务项序号连续
      bool allSeqValid = true;
      for (var i = 0; i < fixedItems.length; i++) {
        if (fixedItems[i].seq != i) {
          debugPrint(
              '❌ [MissionService] 严重错误: 修复后任务项[$i]的序号仍不正确: seq=${fixedItems[i].seq}');
          allSeqValid = false;
        }
      }

      if (!allSeqValid) {
        _setUploadState(MissionTransferState.failed);
        _notifyError(AppText.ui('任务项序号验证失败，无法上传'));
        return false;
      }

      // 使用修复后的任务项创建新任务
      final fixedMission = Mission(items: fixedItems);
      _uploadingMission = fixedMission;
      onUploadProgress?.call(0, fixedMission.items.length);

      // 按照 MissionPlanner 逻辑：可选清除现有任务（某些飞控要求先清除才能上传新任务）
      // 注意：MP的mav_mission.upload方法不使用MISSION_CLEAR_ALL，而是直接发送MISSION_COUNT
      // MP的做法是：发送MISSION_COUNT后，飞控会自动清除旧任务并开始接收新任务
      // 如果我们发送MISSION_CLEAR_ALL，可能会收到type=15的ACK（如果飞控不支持或拒绝清除）
      // 为了与MP保持一致，我们应该跳过MISSION_CLEAR_ALL，直接发送MISSION_COUNT
      // debugPrint('📤 [MissionService] 可选清除现有任务（某些飞控要求先清除才能上传）...');
      // await MavlinkCommandBuilder.clearAllMissions(
      //   _connectionService,
      //   _targetSystem,
      //   _targetComponent,
      // );
      // MP 不等待清除 ACK，直接继续
      debugPrint(
          '📤 [MissionService] 按照MP逻辑：不发送MISSION_CLEAR_ALL，直接发送MISSION_COUNT（飞控会自动清除旧任务）');

      // 按照 MissionPlanner 的 setWPTotalAsync 逻辑发送 MISSION_COUNT
      // P3: 增加超时(1000ms)和重试(4次)，提高高延迟链路的兼容性
      debugPrint(
          '📤 [MissionService] 准备发送MISSION_COUNT，任务项总数=${fixedMission.items.length}（包含HOME点）');

      final wpTotal = fixedMission.items.length;
      bool countSent = false;
      int retries = 4;
      DateTime startTime = DateTime.now();
      final sitlLocal = SitlLauncherService.instance.isRunning;
      final missionCountTimeoutMs = sitlLocal ? 4000 : 1000;
      // SITL 跟链路实际帧版本走：已见到 0xFD 就发 MAVLink2（与下载/MP 一致）。
      // 只有纯 MAVLink1 链路才发 4 字节经典 MISSION_COUNT，避免再打 9 字节 v1 扩展包。
      final useV1 = sitlLocal &&
          _connectionService.effectiveMavlinkWireVersion !=
              MavlinkWireVersion.v2;

      while (!countSent && retries > 0) {
        // 发送 MISSION_COUNT
        final success = await MavlinkCommandBuilder.uploadMissionCount(
          _connectionService,
          _targetSystem,
          _targetComponent,
          wpTotal,
          common.mavMissionTypeMission,
          useV1: useV1,
        );

        if (!success) {
          _setUploadState(MissionTransferState.failed);
          _notifyError(AppText.ui('发送任务数量失败，请检查连接状态'));
          return false;
        }

        debugPrint(
            '✅ [MissionService] MISSION_COUNT已发送 (count=$wpTotal)，等待飞控响应...');
        debugPrint(
            '   等待响应类型: MISSION_REQUEST_INT (期望seq=0或1，参考MP实现) 或 MISSION_ACK (type=0)');
        debugPrint('   目标系统: $_targetSystem, 目标组件: $_targetComponent');
        startTime = DateTime.now();
        _countAckReceived = false; // 重置ACK接收标志
        _countAckType = -1; // 重置ACK类型

        // 等待 MISSION_REQUEST 或 MISSION_REQUEST_INT (seq=0 或 1) 或 MISSION_ACK
        int timeoutMs = missionCountTimeoutMs;
        int waitIterations = 0;
        while (
            DateTime.now().difference(startTime).inMilliseconds < timeoutMs) {
          await Future.delayed(const Duration(milliseconds: 50));
          waitIterations++;

          // 每5次迭代（约250ms）记录一次等待状态
          if (waitIterations % 5 == 0) {
            final elapsed = DateTime.now().difference(startTime).inMilliseconds;
            debugPrint(
                '   ⏳ [等待MISSION_COUNT响应] 已等待${elapsed}ms/${timeoutMs}ms, ACK已收到: $_countAckReceived, 请求已收到: $_hasStartedSendingItems');
          }

          // 检查上传状态是否已失败（handleMissionAck可能已经设置为failed，比如收到type=15的ACK）
          if (_uploadState == MissionTransferState.failed) {
            final elapsed = DateTime.now().difference(startTime).inMilliseconds;
            debugPrint(
                '❌ [MissionService] 上传状态已变为failed（等待时间: ${elapsed}ms，可能收到了type=15的ACK），停止等待MISSION_COUNT响应');
            return false;
          }

          // 检查是否收到请求（通过 _hasStartedSendingItems 标志）
          // 参考MP实现：接受seq=0或1的MISSION_REQUEST_INT
          if (_hasStartedSendingItems) {
            final elapsed = DateTime.now().difference(startTime).inMilliseconds;
            debugPrint(
                '✅ [MissionService] 收到MISSION_REQUEST_INT（参考MP实现：接受seq=0或1），等待时间: ${elapsed}ms');
            countSent = true;
            _countAckReceived = false;
            _countAckType = -1;
            break;
          }

          // 参考MP实现：如果收到MISSION_ACK（type=0），认为MISSION_COUNT已接受，继续等待MISSION_REQUEST_INT
          // MP代码：收到MISSION_ACK后直接返回，但我们的实现需要继续等待MISSION_REQUEST_INT
          if (_countAckReceived && _countAckType == common.mavMissionAccepted) {
            final elapsed = DateTime.now().difference(startTime).inMilliseconds;
            debugPrint(
                '✅ [MissionService] 收到MISSION_ACK（type=0，参考MP实现），MISSION_COUNT已接受，等待时间: ${elapsed}ms');
            debugPrint(
                '   ℹ️ 参考MP实现：收到MISSION_ACK后认为MISSION_COUNT已接受，继续等待MISSION_REQUEST_INT...');
            // 不立即返回，继续等待MISSION_REQUEST_INT（给飞控一些时间发送请求）
            // 但标记为已收到ACK，避免超时重试
            countSent = true;
            // 不清除_countAckReceived，让后续逻辑知道已收到ACK
          }
        }

        // 再次检查状态（可能收到了延迟的ACK，比如type=15）
        if (_uploadState == MissionTransferState.failed) {
          final elapsed = DateTime.now().difference(startTime).inMilliseconds;
          debugPrint(
              '❌ [MissionService] MISSION_COUNT超时后（等待时间: ${elapsed}ms），上传状态已变为failed（可能收到了type=15的ACK）');
          return false;
        }

        // 参考MP实现：如果已收到ACK（type=0）但未收到请求，认为COUNT已发送成功，继续等待请求
        // MP代码：收到MISSION_ACK后直接返回，但我们的实现需要继续等待MISSION_REQUEST_INT
        if (!countSent &&
            _countAckReceived &&
            _countAckType == common.mavMissionAccepted) {
          final elapsed = DateTime.now().difference(startTime).inMilliseconds;
          debugPrint(
              '✅ [MissionService] 已收到MISSION_COUNT的ACK（type=0，参考MP实现），等待时间: ${elapsed}ms');
          debugPrint(
              '   ℹ️ 参考MP实现：收到MISSION_ACK（type=0）后认为MISSION_COUNT已接受，继续等待MISSION_REQUEST_INT...');
          countSent = true; // 标记为已发送，避免重试MISSION_COUNT
          // 不清除_countAckReceived，让后续逻辑知道已收到ACK
        } else if (!countSent &&
            _countAckReceived &&
            _countAckType != common.mavMissionAccepted) {
          // 收到非成功的ACK，但按照MP逻辑继续等待（某些飞控可能先发送错误ACK，然后发送请求）
          final elapsed = DateTime.now().difference(startTime).inMilliseconds;
          debugPrint(
              '⚠️ [MissionService] 已收到MISSION_COUNT的ACK（type=$_countAckType），等待时间: ${elapsed}ms');
          debugPrint(
              '   ℹ️ 参考MP逻辑：即使收到非成功ACK，也继续等待MISSION_REQUEST_INT（某些飞控可能先发送错误ACK，然后发送请求）');
          countSent = true; // 标记为已发送，避免重试MISSION_COUNT
          // 不清除_countAckReceived，让后续逻辑知道已收到ACK
        } else if (!countSent && !_countAckReceived) {
          final elapsed = DateTime.now().difference(startTime).inMilliseconds;
          debugPrint(
              '⚠️ [MissionService] MISSION_COUNT超时（等待时间: ${elapsed}ms），未收到ACK也未收到请求');
          debugPrint('   ℹ️ 注意：如果飞控中的航点数量发生了变化，说明飞控可能收到了MISSION_COUNT并开始清除旧任务');
          debugPrint('   ℹ️ 但飞控没有响应MISSION_REQUEST_INT，可能的原因：');
          debugPrint('      1. 飞控状态不允许接受任务（PreArm检查失败等）');
          debugPrint('      2. 目标系统ID/组件ID不匹配');
          debugPrint('      3. 飞控固件版本问题');
          _countAckReceived = false;
          _countAckType = -1;
        } else {
          _countAckReceived = false;
          _countAckType = -1;
        }

        if (!countSent) {
          retries--;
          if (retries > 0) {
            debugPrint(
                '⚠️ [MissionService] MISSION_COUNT 超时，重试 (剩余 $retries 次)');
          } else {
            _setUploadState(MissionTransferState.failed);
            _notifyError(AppText.ui('上传超时：飞控未响应任务数量请求（已重试4次）'));
            debugPrint('❌ [MissionService] MISSION_COUNT 超时: 已重试4次');
            return false;
          }
        }
      }

      if (!countSent) {
        _setUploadState(MissionTransferState.failed);
        _notifyError(AppText.ui('发送任务数量失败'));
        return false;
      }

      debugPrint('✅ [MissionService] 任务数量已发送并收到响应，开始上传任务项...');
      debugPrint('📊 [MissionService] 上传任务详情:');
      debugPrint('   - 总任务数: ${fixedMission.items.length}（包含HOME点）');
      debugPrint(
          '   - HOME点坐标: 纬度=${finalHomeLatitude.toStringAsFixed(6)}, 经度=${finalHomeLongitude.toStringAsFixed(6)}, 高度=${finalHomeAltitude.toStringAsFixed(1)}m');
      debugPrint('   - HOME点frame: 0 (MAV_FRAME_GLOBAL)');
      debugPrint('   - HOME点command: 16 (MAV_CMD_NAV_WAYPOINT)');
      debugPrint('   - 航点数量: ${mission.items.length}');
      debugPrint('   - 目标系统: $_targetSystem, 目标组件: $_targetComponent');

      // 等待飞控请求任务项（通过消息监听器处理）
      // 这里返回true，实际的上传过程通过消息回调继续
      return true;
    } catch (e) {
      _setUploadState(MissionTransferState.failed);
      _notifyError('${AppText.ui('上传任务异常: ')}${e}');
      return false;
    }
  }

  /// 处理MISSION_REQUEST_INT或MISSION_REQUEST消息（由parser调用）
  /// 处理MISSION_REQUEST_INT（P3: 超时700ms，12次重试）
  Future<void> handleMissionRequestInt(int seq, int missionType) async {
    if (missionType == common.mavMissionTypeFence) {
      return;
    }
    debugPrint(
        '📥 [MissionService] handleMissionRequestInt被调用: seq=$seq, missionType=$missionType');
    debugPrint(
        '   当前上传状态: $_uploadState, 任务是否为空: ${_uploadingMission == null}');
    if (_uploadState != MissionTransferState.sending ||
        _uploadingMission == null) {
      debugPrint('⚠️ [MissionService] handleMissionRequestInt: 状态不匹配或任务为空');
      debugPrint(
          '   当前状态: $_uploadState, 任务是否为空: ${_uploadingMission == null}');
      return;
    }

    // 参考MP实现：接受seq=0或1的MISSION_REQUEST_INT作为MISSION_COUNT的响应
    // MP代码：if (request.seq == 0 || request.seq == 1)
    if (!_hasStartedSendingItems && (seq == 0 || seq == 1)) {
      debugPrint(
          '✅ [MissionService] 收到MISSION_REQUEST_INT（seq=$seq），参考MP实现：接受seq=0或1作为MISSION_COUNT的响应');
      _hasStartedSendingItems = true;
    }

    if (seq < 0 || seq >= _uploadingMission!.items.length) {
      _setUploadState(MissionTransferState.failed);
      _notifyError(
          '${AppText.ui('请求的任务序号超出范围: ')}${seq}${AppText.ui(' (总数: ')}${_uploadingMission!.items.length}${')'}');
      return;
    }

    // 标记已开始发送任务项（用于 MISSION_COUNT 响应检测）
    if (!_hasStartedSendingItems) {
      _hasStartedSendingItems = true;
    }

    // 如果收到下一个请求（seq > _uploadCurrentSeq），说明当前项已接受
    // 完成等待的 Completer（如果有）
    if (_itemAckCompleter != null && !_itemAckCompleter!.isCompleted) {
      if (seq > _uploadCurrentSeq) {
        // 收到下一个seq的请求，说明当前项已被接受
        debugPrint(
            '📋 [MissionService] 收到下一个请求 seq=$seq（当前seq=$_uploadCurrentSeq），完成当前项的ACK');
        _itemAckCompleter!.complete(true);
      } else if (seq == _uploadCurrentSeq) {
        // 收到相同seq的请求，可能是重传请求，完成当前的Completer
        debugPrint('📋 [MissionService] 收到相同seq=$seq的请求，完成当前项的ACK（可能是重传请求）');
        _itemAckCompleter!.complete(true);
      } else {
        // seq < _uploadCurrentSeq，这是异常的，不应该发生
        debugPrint(
            '⚠️ [MissionService] 收到seq=$seq的请求，但当前seq=$_uploadCurrentSeq（seq应该>=当前seq），忽略Completer');
      }
    }

    // 更新当前序号
    _uploadCurrentSeq = seq;

    var item = _uploadingMission!.items[seq];

    // TODO: 暂时注释掉坐标转换代码，因为定位偏差太大
    // // 坐标转换：地图使用GCJ-02，飞控使用WGS84
    // // 在发送给飞控前，将GCJ-02坐标转换为WGS84
    // final gcj02Lat = item.latitude;
    // final gcj02Lng = item.longitude;
    // final wgs84Coord = CoordinateConverter.gcj02ToWgs84(gcj02Lng, gcj02Lat);
    // final wgs84Lat = wgs84Coord.latitude;
    // final wgs84Lng = wgs84Coord.longitude;

    // 暂时直接使用原始坐标，不进行转换
    final wgs84Lat = item.latitude;
    final wgs84Lng = item.longitude;

    // debugPrint('🔄 [MissionService] 坐标转换（发送前）:');
    // debugPrint('   GCJ-02: 纬度=${gcj02Lat.toStringAsFixed(6)}, 经度=${gcj02Lng.toStringAsFixed(6)}');
    debugPrint('🔄 [MissionService] 坐标（发送前，未转换）:');
    debugPrint(
        '   纬度=${wgs84Lat.toStringAsFixed(6)}, 经度=${wgs84Lng.toStringAsFixed(6)}');

    // 更新item的坐标（直接使用原始坐标发送给飞控）
    item = item.copyWith(
      x: (wgs84Lat * 1e7).round(), // 纬度 * 1e7
      y: (wgs84Lng * 1e7).round(), // 经度 * 1e7
    );

    // 发送前最终验证和修复（确保所有参数都正确）
    bool itemNeedsFix = false;

    // 修复param2=0的航点（HOME点除外，HOME点的param2可以是0）
    if (seq > 0 && item.command == 16 && item.param2 == 0.0) {
      debugPrint('⚠️ [MissionService] 发送前修复: seq=$seq的param2=0，修复为3.0');
      item = item.copyWith(param2: 3.0);
      itemNeedsFix = true;
    }

    // 盘旋半径：发送原样（含 0=机载默认），不在此强制改为 80m。

    // 修复frame值（区分HOME点和其他点）
    if (seq == 0) {
      // HOME点必须使用MAV_FRAME_GLOBAL (0)
      if (item.frame != 0) {
        debugPrint(
            '⚠️ [MissionService] 发送前修复: seq=$seq的frame=${item.frame}，修复为0 (HOME点)');
        item = item.copyWith(frame: 0);
        itemNeedsFix = true;
      }
    } else {
      // 其他点使用MAV_FRAME_GLOBAL_RELATIVE_ALT (3)或已废弃的6
      if (!_isValidMissionWaypointFrame(item.frame)) {
        debugPrint(
            '⚠️ [MissionService] 发送前修复: seq=$seq的frame=${item.frame}，修复为3');
        item = item.copyWith(frame: 3);
        itemNeedsFix = true;
      }
    }

    // 修复autocontinue值（如果不是0或1，强制使用1）
    if (item.autocontinue != 0 && item.autocontinue != 1) {
      debugPrint(
          '⚠️ [MissionService] 发送前修复: seq=$seq的autocontinue=${item.autocontinue}，修复为1');
      item = item.copyWith(autocontinue: 1);
      itemNeedsFix = true;
    }

    // 如果修复了任务项，更新到任务中
    if (itemNeedsFix) {
      final fixedItems = List<MissionItem>.from(_uploadingMission!.items);
      fixedItems[seq] = item;
      _uploadingMission = Mission(items: fixedItems);
      debugPrint('✅ [MissionService] 已更新修复后的任务项到任务中');
    }

    final totalItems = _uploadingMission!.items.length;
    final isLastItem = seq == totalItems - 1;
    debugPrint(
        '📤 [MissionService] 发送任务项: seq=$seq/$totalItems ${isLastItem ? "(最后一个)" : ""}, command=${item.command}, 纬度=${item.latitude.toStringAsFixed(6)}, 经度=${item.longitude.toStringAsFixed(6)}, 高度=${item.altitude.toStringAsFixed(1)}m');

    // 参考MP的upload方法逻辑：如果之前收到MAV_MISSION_ERROR，先发送部分更新
    if (_needsPartialUpdate) {
      debugPrint(
          '📤 [MissionService] 发送部分更新 (参考MP逻辑): startIndex=$seq, endIndex=${_uploadingMission!.items.length}');
      final partialUpdateSuccess =
          await MavlinkCommandBuilder.uploadMissionWritePartialList(
        _connectionService,
        _targetSystem,
        _targetComponent,
        seq,
        _uploadingMission!.items.length,
        common.mavMissionTypeMission,
      );
      if (!partialUpdateSuccess) {
        debugPrint('⚠️ [MissionService] 发送部分更新失败，但继续尝试发送任务项...');
      }
      _needsPartialUpdate = false; // 清除标志
    }

    // P3: 超时 700ms，12次重试，提高高延迟链路兼容性
    int retries = 12;
    bool itemSent = false;

    while (!itemSent && retries > 0) {
      // 发送任务项
      debugPrint('📤 [MissionService] 准备发送任务项到uploadMissionItem:');
      debugPrint(
          '   item.x=${item.x} (期望纬度*1e7), item.y=${item.y} (期望经度*1e7), item.z=${item.z}');
      debugPrint(
          '   item.latitude=${item.latitude.toStringAsFixed(6)}, item.longitude=${item.longitude.toStringAsFixed(6)}');
      final success = await MavlinkCommandBuilder.uploadMissionItem(
        _connectionService,
        _targetSystem,
        _targetComponent,
        item.seq,
        item.command,
        item.param1,
        item.param2,
        item.param3,
        item.param4,
        item.frame,
        item.autocontinue,
        item.missionType,
        item.x,
        item.y,
        item.z,
      );

      if (!success) {
        _setUploadState(MissionTransferState.failed);
        _notifyError('${AppText.ui('发送任务项失败: seq=')}${seq}');
        return;
      }

      // 创建 Completer 等待响应（MISSION_ACK 或下一个 MISSION_REQUEST_INT）
      _itemAckCompleter = Completer<bool>();

      try {
        // 等待响应，超时：700ms
        final ackReceived = await _itemAckCompleter!.future.timeout(
          const Duration(milliseconds: 700),
          onTimeout: () {
            return false;
          },
        );

        if (ackReceived) {
          itemSent = true;
          onUploadProgress?.call(seq + 1, totalItems);
          debugPrint(
              '✅ [MissionService] 任务项 seq=$seq/$totalItems 已接受${isLastItem ? " (这是最后一个任务项，等待MISSION_ACK)" : ""}');
        } else {
          retries--;
          if (retries > 0) {
            debugPrint(
                '⚠️ [MissionService] 发送任务项 seq=$seq 超时，重试 (剩余 $retries 次)');
          } else {
            _setUploadState(MissionTransferState.failed);
            _notifyError('${AppText.ui('发送任务项超时: seq=')}${seq}${AppText.ui(' (已重试12次)')}');
            debugPrint('❌ [MissionService] 发送任务项超时: seq=$seq, 已重试12次');
            return;
          }
        }
      } catch (e) {
        debugPrint('❌ [MissionService] 等待任务项响应异常: $e');
        retries--;
        if (retries <= 0) {
          _setUploadState(MissionTransferState.failed);
          _notifyError('${AppText.ui('发送任务项失败: seq=')}${seq}');
          return;
        }
      } finally {
        _itemAckCompleter = null;
      }
    }
  }

  /// 处理MISSION_ACK消息（由parser调用）
  /// 按照 MissionPlanner 的逻辑处理
  void handleMissionAck(int type, int missionType) {
    // 如果状态不是sending，可能是：
    // 1. 已经是failed状态（可能是之前收到的type=15 ACK）
    // 2. 尚未开始上传（不应该发生）
    // 3. 已经完成（不应该收到ACK）
    // 对于failed状态，仍然需要处理（可能是延迟的MISSION_COUNT响应）
    if (_uploadState == MissionTransferState.completed ||
        _uploadState == MissionTransferState.idle) {
      debugPrint(
          '⚠️ [MissionService] handleMissionAck: 状态不匹配，当前状态=$_uploadState，忽略ACK');
      return;
    }

    // 如果是failed状态，记录日志但继续处理（可能是延迟的MISSION_COUNT响应）
    if (_uploadState == MissionTransferState.failed) {
      debugPrint(
          '⚠️ [MissionService] handleMissionAck: 当前状态为failed，但继续处理ACK（可能是延迟的MISSION_COUNT响应，type=$type）');
    }

    // 检查是否已经发送了所有任务项
    if (_uploadingMission == null) {
      debugPrint('⚠️ [MissionService] handleMissionAck: 任务为空，忽略此确认');
      return;
    }

    // 调试信息：输出当前上传进度
    final totalItems = _uploadingMission!.items.length;
    debugPrint(
        '📊 [MissionService] handleMissionAck: 当前上传进度: seq=$_uploadCurrentSeq, 总任务数=$totalItems, type=$type');

    // 如果还没有开始发送任务项（_hasStartedSendingItems 为 false），
    // 按照MP的setWPTotalAsync逻辑：在收到MISSION_REQUEST_INT之前，
    // 收到MISSION_ACK的处理逻辑：
    // 1. 如果type=0（成功），标记已收到ACK，继续等待MISSION_REQUEST_INT
    // 2. 如果type=15（操作被取消），说明飞控拒绝了任务，应该立即失败，不继续等待
    // 3. 其他type，按照MP逻辑继续等待MISSION_REQUEST_INT（某些飞控可能先发送错误ACK，然后发送请求）
    if (!_hasStartedSendingItems) {
      if (_uploadingMission != null) {
        // 关键修复：如果收到type=15（MAV_MISSION_OPERATION_CANCELLED），需要检查是否已经完成了上传
        // 某些飞控可能在完成上传后发送type=15，而不是type=0
        if (type == 15) {
          // MAV_MISSION_OPERATION_CANCELLED
          // 检查是否已经发送了所有任务项（可能飞控已经接收了任务，但发送了type=15的ACK）
          // 如果_uploadCurrentSeq >= 0，说明至少发送了一个任务项
          if (_uploadCurrentSeq >= 0 &&
              _uploadCurrentSeq >= _uploadingMission!.items.length - 1) {
            // 已经发送了所有任务项，可能是飞控的特殊行为，认为上传成功
            debugPrint(
                '⚠️ [MissionService] 收到MISSION_ACK type=15，但已发送所有任务项（最后seq=${_uploadCurrentSeq}），可能上传已成功');
            debugPrint('   继续等待MISSION_REQUEST_INT或检查上传状态...');
            // 不立即失败，继续等待或检查状态
            _countAckReceived = true;
            return;
          } else {
            // 还没有开始发送任务项，可能是真正的拒绝
            debugPrint(
                '❌ [MissionService] 收到MISSION_ACK（type=15）且尚未开始发送任务项，可能是飞控拒绝任务');
            debugPrint(
                '   但某些飞控可能在完成上传后发送type=15，继续等待MISSION_REQUEST_INT一段时间...');
            // 标记已收到ACK，但继续等待请求（给飞控一些时间）
            _countAckReceived = true;
            return;
          }
        }

        // 对于type=0（成功）或其他type，按照MP逻辑继续等待MISSION_REQUEST_INT
        debugPrint(
            '✅ [MissionService] 收到MISSION_ACK（type=$type）但尚未开始发送任务项，参考MP逻辑继续等待MISSION_REQUEST_INT...');
        if (type != common.mavMissionAccepted) {
          debugPrint(
              '⚠️ [MissionService] ACK类型不是成功（type=$type），但按照MP逻辑继续等待MISSION_REQUEST_INT');
        }
        // 标记已收到ACK，允许继续等待请求（不会因为超时重试MISSION_COUNT）
        _countAckReceived = true;
        _countAckType = type; // 记录ACK类型，用于判断是否为成功ACK
        // 不设置_hasStartedSendingItems，继续等待MISSION_REQUEST_INT
        return;
      } else {
        // 如果_uploadingMission为null，说明上传已经取消或完成，忽略这个ACK
        debugPrint(
            '⚠️ [MissionService] handleMissionAck: 收到ACK但任务为空，忽略（可能是MISSION_CLEAR_ALL的确认）');
        return;
      }
    }

    // 按照 MP 逻辑：收到 MISSION_ACK 时，如果 type != 0，返回错误
    // 如果 type == 0 且是最后一个任务项，上传成功
    final isLastItem = _uploadCurrentSeq == totalItems - 1;

    // 参考MP的upload方法逻辑：处理MAV_MISSION_ERROR (type=1或15)
    // MP会调用setWPPartialUpdateAsync，然后重新发送当前点
    if (type == 1 || type == 15) {
      // MAV_MISSION_ERROR 或 MAV_MISSION_OPERATION_CANCELLED
      if (_uploadCurrentSeq >= 0 && _uploadCurrentSeq < totalItems) {
        debugPrint(
            '⚠️ [MissionService] 收到MAV_MISSION_ERROR (type=$type)，参考MP逻辑发送部分更新并重试...');
        // 标记需要部分更新，将在handleMissionRequestInt的下次循环中处理
        _needsPartialUpdate = true;
        // 完成Completer为false，让handleMissionRequestInt的循环继续（触发重试）
        if (_itemAckCompleter != null && !_itemAckCompleter!.isCompleted) {
          _itemAckCompleter!.complete(false); // 返回false，触发重试
        }
        return; // 不继续处理，让重试逻辑处理
      }
    }

    // 参考MP的upload方法逻辑：处理MAV_MISSION_INVALID_SEQUENCE (type=13)
    // MP会获取请求的序号并调整循环变量
    if (type == 13) {
      // MAV_MISSION_INVALID_SEQUENCE
      debugPrint(
          '⚠️ [MissionService] 收到MAV_MISSION_INVALID_SEQUENCE (type=13)，参考MP逻辑...');
      // 注意：我们的实现中，序号由MISSION_REQUEST_INT提供，不需要额外获取
      // 只需要完成Completer，让handleMissionRequestInt继续处理
      if (_itemAckCompleter != null && !_itemAckCompleter!.isCompleted) {
        _itemAckCompleter!.complete(true); // 返回true，继续处理
      }
      return; // 不继续处理，让请求处理逻辑继续
    }

    // 如果有等待的 Completer，完成它
    if (_itemAckCompleter != null && !_itemAckCompleter!.isCompleted) {
      if (type == common.mavMissionAccepted) {
        _itemAckCompleter!.complete(true);
      } else {
        _itemAckCompleter!.complete(false);
      }
    }

    if (type == common.mavMissionAccepted) {
      if (isLastItem) {
        final homeItem =
            (_uploadingMission != null && _uploadingMission!.items.isNotEmpty)
                ? _uploadingMission!.items.first
                : null;
        unawaited(_finalizeUploadSuccess(missionType, homeItem));
      } else {
        // 不是最后一个任务项，收到 ACK 表示当前项已接受，继续等待下一个请求
        debugPrint('✅ [MissionService] 任务项 seq=$_uploadCurrentSeq 已接受，等待下一个请求');
      }
    } else {
      // 收到错误 ACK
      // 获取错误信息
      final errorMessage = _getMissionErrorDescription(type);

      // 构建详细的错误信息
      String detailedError = '${AppText.ui('任务上传被拒绝: ')}${errorMessage}${AppText.ui(' (错误代码: ')}${type}${')'}';

      // 添加诊断信息
      if (_uploadingMission != null) {
        final count = _uploadingMission!.items.length;
        detailedError += '${AppText.ui('\n任务项数量: ')}${count}';

        // 检查常见问题
        int param2ZeroCount = 0;
        int invalidFrameCount = 0;
        int invalidAutocontinueCount = 0;
        int invalidSeqCount = 0;

        for (var i = 0; i < _uploadingMission!.items.length; i++) {
          final item = _uploadingMission!.items[i];
          if (item.seq != i) invalidSeqCount++;
          if (item.command == 16 && item.param2 == 0.0) param2ZeroCount++;
          if (!_isValidMissionWaypointFrame(item.frame)) invalidFrameCount++;
          if (item.autocontinue != 0 && item.autocontinue != 1)
            invalidAutocontinueCount++;
        }

        if (count > 100) {
          detailedError += AppText.ui('\n⚠️ 任务项数量过多(>100)，某些飞控可能不支持');
        }
        if (param2ZeroCount > 0) {
          detailedError += '${AppText.ui('\n⚠️ 有')}${param2ZeroCount}${AppText.ui('个航点的接受半径(param2)为0')}';
        }
        if (invalidFrameCount > 0) {
          detailedError += '${AppText.ui('\n⚠️ 有')}${invalidFrameCount}${AppText.ui('个任务项的frame值不正确')}';
        }
        if (invalidAutocontinueCount > 0) {
          detailedError +=
              '${AppText.ui('\n⚠️ 有')}${invalidAutocontinueCount}${AppText.ui('个任务项的autocontinue值不正确')}';
        }
        if (invalidSeqCount > 0) {
          detailedError += '${AppText.ui('\n⚠️ 有')}${invalidSeqCount}${AppText.ui('个任务项的序号不连续')}';
        }
      }

      _setUploadState(MissionTransferState.failed);
      _notifyError(detailedError);

      debugPrint(
          '❌ [MissionService] 任务上传失败: type=$type, missionType=$missionType');
      debugPrint('   错误描述: $errorMessage');
      debugPrint(
          '   当前上传序号: $_uploadCurrentSeq, 总任务数: ${_uploadingMission?.items.length ?? 0}');

      // 输出已上传的任务项信息，帮助定位问题
      if (_uploadingMission != null) {
        debugPrint('   已上传的任务项信息:');
        for (var i = 0; i < _uploadingMission!.items.length; i++) {
          final item = _uploadingMission!.items[i];
          debugPrint(
              '      [$i] seq=${item.seq}, command=${item.command}, 纬度=${item.latitude.toStringAsFixed(6)}, 经度=${item.longitude.toStringAsFixed(6)}, 高度=${item.altitude.toStringAsFixed(1)}m, frame=${item.frame}');
          debugPrint(
              '          x=${item.x} (纬度*1e7), y=${item.y} (经度*1e7), z=${item.z}');
          debugPrint(
              '          param1=${item.param1}, param2=${item.param2}, param3=${item.param3}, param4=${item.param4}');
        }
      }

      // 根据错误类型提供具体建议
      switch (type) {
        case 1:
          debugPrint('   💡 通用错误建议:');
          debugPrint('      1. 检查飞控是否处于正确的模式（如GUIDED模式）');
          debugPrint('      2. 确认飞控固件版本是否支持任务上传');
          debugPrint('      3. 检查是否有其他任务正在执行');
          break;
        case 2:
          debugPrint('   💡 坐标系错误建议:');
          debugPrint(
              '      1. 检查frame值（0=绝对, 3/6=相对HOME, 10=相对地形）');
          debugPrint('      2. 确认飞控支持的坐标系类型');
          break;
        case 3:
          debugPrint('   💡 不支持的命令建议:');
          debugPrint('      1. 检查任务项的命令类型（command值）');
          debugPrint('      2. 确认飞控固件是否支持该命令');
          debugPrint('      3. 常见支持的命令: 16(航点), 20(返航), 21(降落), 22(起飞)');
          break;
        case 4:
          debugPrint('   💡 存储空间不足建议:');
          debugPrint('      1. 减少任务项数量');
          debugPrint('      2. 清除飞控中现有的任务');
          break;
        case 5:
        case 6:
        case 7:
        case 8:
        case 9:
        case 10:
        case 11:
        case 12:
          debugPrint('   💡 参数无效建议:');
          debugPrint('      1. 检查param${type - 4}的值是否在有效范围内');
          debugPrint('      2. 参考MAVLink命令文档确认参数要求');
          break;
        case 13:
          debugPrint('   💡 序列号无效建议:');
          debugPrint('      1. 检查任务项的seq值是否连续（0, 1, 2, ...）');
          debugPrint('      2. 确认任务项数量与MISSION_COUNT一致');
          break;
        case 15:
          debugPrint('   💡 type=15 可能的原因:');
          debugPrint('      1. 任务项数量过多（某些飞控限制在100个以内）');
          debugPrint('      2. 航点的接受半径(param2)为0，某些飞控要求必须设置（建议2-5米）');
          debugPrint('      3. 任务项的命令不被飞控支持');
          debugPrint('      4. 坐标超出飞控允许的范围');
          debugPrint('      5. 参数值无效或超出限制');
          debugPrint('      6. 坐标系(frame)不被支持（须为0/3/6/10）');
          debugPrint('      7. autocontinue值不正确（必须为0或1）');
          debugPrint('      8. 任务项序号不连续');
          debugPrint('      9. 飞控固件特定的限制');
          debugPrint('');
          if (_uploadingMission != null) {
            final count = _uploadingMission!.items.length;
            if (count > 100) {
              debugPrint('   🔍 诊断: 任务项数量=$count，超过常见限制(100个)');
              debugPrint('      建议: 尝试减少任务项数量到100个以内');
            }

            // 检查param2为0的航点数量
            int param2ZeroCount = 0;
            int invalidFrameCount = 0;
            int invalidAutocontinueCount = 0;
            int invalidSeqCount = 0;

            for (var i = 0; i < _uploadingMission!.items.length; i++) {
              final item = _uploadingMission!.items[i];

              // 检查序号
              if (item.seq != i) {
                invalidSeqCount++;
              }

              // 检查param2
              if (item.command == 16 && item.param2 == 0.0) {
                param2ZeroCount++;
              }

              // 检查frame
              if (!_isValidMissionWaypointFrame(item.frame)) {
                invalidFrameCount++;
              }

              // 检查autocontinue
              if (item.autocontinue != 0 && item.autocontinue != 1) {
                invalidAutocontinueCount++;
              }
            }

            if (invalidSeqCount > 0) {
              debugPrint('   🔍 诊断: 有$invalidSeqCount个任务项的序号不连续');
              debugPrint('      建议: 确保任务项序号从0开始连续递增（0, 1, 2, ...）');
            }

            if (param2ZeroCount > 0) {
              debugPrint('   🔍 诊断: 有$param2ZeroCount个航点的接受半径(param2)为0');
              debugPrint('      建议: 为航点设置接受半径(param2)，推荐值2-5米');
              debugPrint('      说明: param2是航点的接受半径（米），飞控到达此半径内即认为到达航点');
            }

            if (invalidFrameCount > 0) {
              debugPrint('   🔍 诊断: 有$invalidFrameCount个任务项的frame值不正确（须为0/3/6/10）');
              debugPrint(
                  '      建议: frame 0=绝对, 3/6=相对HOME, 10=相对地形');
            }

            if (invalidAutocontinueCount > 0) {
              debugPrint(
                  '   🔍 诊断: 有$invalidAutocontinueCount个任务项的autocontinue值不正确（不是0或1）');
              debugPrint('      建议: 确保所有任务项的autocontinue值为0或1');
            }

            // 输出前几个任务项的详细信息
            debugPrint('   📋 前5个任务项详细信息:');
            for (var i = 0; i < _uploadingMission!.items.length && i < 5; i++) {
              final item = _uploadingMission!.items[i];
              debugPrint(
                  '      [$i] seq=${item.seq}, command=${item.command}, frame=${item.frame}, autocontinue=${item.autocontinue}');
              debugPrint(
                  '          param1=${item.param1}, param2=${item.param2}, param3=${item.param3}, param4=${item.param4}');
              debugPrint(
                  '          坐标: 纬度=${item.latitude.toStringAsFixed(6)}, 经度=${item.longitude.toStringAsFixed(6)}, 高度=${item.altitude.toStringAsFixed(1)}m');
            }
          }
          debugPrint('   建议: 检查任务项数量、命令、坐标、参数、frame和autocontinue值');
          break;
        default:
          debugPrint('   💡 未知错误建议:');
          debugPrint('      1. 检查飞控日志获取更多信息');
          debugPrint('      2. 尝试重新连接飞控');
          debugPrint('      3. 检查任务项数据是否完整');
      }

      _uploadingMission = null;
      _globalLastUploadedMissionSnapshotForLoiter = null;
      _uploadCurrentSeq = -1;
      _hasStartedSendingItems = false;
      _needsPartialUpdate = false;
    }
  }

  /// 获取任务错误描述
  String _getMissionErrorDescription(int type) {
    switch (type) {
      case 0:
        return AppText.ui('任务已接受');
      case 1:
        return AppText.ui('通用错误/当前不接受任务命令');
      case 2:
        return AppText.ui('不支持的坐标系');
      case 3:
        return AppText.ui('不支持的命令');
      case 4:
        return AppText.ui('任务项超出存储空间');
      case 5:
        return AppText.ui('参数值无效');
      case 6:
        return AppText.ui('参数1无效');
      case 7:
        return AppText.ui('参数2无效');
      case 8:
        return AppText.ui('参数3无效');
      case 9:
        return AppText.ui('参数4无效');
      case 10:
        return AppText.ui('参数5无效');
      case 11:
        return AppText.ui('参数6无效');
      case 12:
        return AppText.ui('参数7无效');
      case 13:
        return AppText.ui('无效的序列号');
      case 14:
        return AppText.ui('任务被拒绝');
      case 15:
        return AppText.ui('操作被取消（飞控可能正在处理其他操作或状态不允许）');
      default:
        return '${AppText.ui('未知错误 (type=')}${type}${')'}';
    }
  }

  Future<void> _finalizeUploadSuccess(
      int missionType, MissionItem? seq0Item) async {
    final itemCount = _uploadingMission?.items.length ?? 0;
    await _sendMissionAck(common.mavMissionAccepted, missionType);
    _setUploadState(MissionTransferState.completed);
    debugPrint('✅ [MissionService] 任务上传成功: 共$itemCount个任务项');
    if (_uploadingMission != null) {
      _globalLastUploadedMissionSnapshotForLoiter =
          List<MissionItem>.from(_uploadingMission!.items);
    }
    _uploadingMission = null;
    _uploadCurrentSeq = -1;
    _hasStartedSendingItems = false;
    _needsPartialUpdate = false;

    final ap = _lastUploadAutopilotType ?? FirmwarePluginRegistry.autopilotType;
    if (ap == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4 ||
        !syncHomeToFcAfterUpload ||
        seq0Item == null) {
      if (ap == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
        debugPrint(
            'ℹ️ [MissionService] PX4 固件：seq=0 不是 HOME，跳过 DO_SET_HOME（PX4 使用 HOME_POSITION 遥测或上传不插 seq0）。');
      }
      return;
    }

    final lat = seq0Item.latitude;
    final lon = seq0Item.longitude;
    final alt = seq0Item.altitude;
    if (lat == 0.0 && lon == 0.0) {
      debugPrint('⚠️ [MissionService] seq=0 为 (0,0)，跳过 DO_SET_HOME');
      return;
    }
    final ok = await MavlinkCommandBuilder.sendSetHomeToLocation(
      _connectionService,
      _targetSystem,
      _targetComponent,
      lat,
      lon,
      alt,
    );
    if (!ok) {
      _notifyError(AppText.ui('任务已上传，但同步 HOME 到飞控（DO_SET_HOME）发送失败'));
    }
  }

  /// 下载全部 MISSION_ITEM 后：请求 HOME_POSITION，短时等待再回调，便于 seq=0 无效时用遥测回退。
  Future<void> _finalizeMissionDownload(Mission mission) async {
    try {
      await MavlinkCommandBuilder.sendRequestHomePosition(
        _connectionService,
        _targetSystem,
        _targetComponent,
      );
      await Future<void>.delayed(const Duration(milliseconds: 400));
    } catch (e) {
      debugPrint('⚠️ [MissionService] 请求 HOME_POSITION 或等待异常: $e');
    }

    var callbackMission = mission;
    final cleanedItems =
        _stripLeadingInvalidZeroWaypointsForDownload(mission.items);
    if (cleanedItems.length != mission.items.length) {
      callbackMission =
          Mission(items: cleanedItems).normalizePlanningSequences();
    }

    final items = callbackMission.items;
    double? hl;
    double? ho;
    double? ha;

    if (items.isNotEmpty && items[0].seq == 0) {
      final p = items[0];
      hl = p.latitude;
      ho = p.longitude;
      ha = p.altitude;
      debugPrint(
        '🏠 [MissionService] HOME点（seq=0）已下载: 纬度=${hl.toStringAsFixed(6)}, 经度=${ho.toStringAsFixed(6)}, 高度=${ha.toStringAsFixed(1)}m',
      );
      final seq0Valid = hl != 0.0 || ho != 0.0;
      if (!seq0Valid) {
        debugPrint(
            '📋 [MissionService] seq=0 坐标为 (0,0)，尝试使用最近 HOME_POSITION 遥测');
        final fb = telemetryHomeFallback?.call();
        if (fb != null && (fb.lat != 0.0 || fb.lon != 0.0)) {
          hl = fb.lat;
          ho = fb.lon;
          ha = fb.alt;
          debugPrint(
            '🏠 [MissionService] 已用遥测 HOME 回退: lat=${hl.toStringAsFixed(6)}, lon=${ho.toStringAsFixed(6)}, alt=${ha.toStringAsFixed(1)}',
          );
        } else {
          hl = null;
          ho = null;
          ha = null;
        }
      }
    } else {
      debugPrint(
        '⚠️ [MissionService] 任务首项不是 seq=0（seq=${items.isNotEmpty ? items[0].seq : "N/A"}）',
      );
      final fb = telemetryHomeFallback?.call();
      if (fb != null && (fb.lat != 0.0 || fb.lon != 0.0)) {
        hl = fb.lat;
        ho = fb.lon;
        ha = fb.alt;
        debugPrint(
          '🏠 [MissionService] 已用遥测 HOME: lat=${hl.toStringAsFixed(6)}, lon=${ho.toStringAsFixed(6)}, alt=${ha.toStringAsFixed(1)}',
        );
      }
    }

    final hasValidHome = hl != null && ho != null && (hl != 0.0 || ho != 0.0);

    if (hasValidHome) {
      debugPrint('📋 [MissionService] 传递下载任务与 HOME 供界面更新');
      onMissionDownloaded?.call(
        callbackMission,
        homeLatitude: hl,
        homeLongitude: ho,
        homeAltitude: ha ?? 0.0,
      );
    } else {
      onMissionDownloaded?.call(callbackMission);
    }
  }

  /// 发送MISSION_ACK（按照 MissionPlanner 逻辑，主动发送最终确认）
  Future<void> _sendMissionAck(int type, int missionType) async {
    try {
      final success = await MavlinkCommandBuilder.sendMissionAck(
        _connectionService,
        _targetSystem,
        _targetComponent,
        type,
        missionType,
      );
      if (success) {
        debugPrint('✅ [MissionService] 已发送最终MISSION_ACK (type=$type)');
      } else {
        debugPrint('⚠️ [MissionService] 发送最终MISSION_ACK失败');
      }
    } catch (e) {
      debugPrint('❌ [MissionService] 发送最终MISSION_ACK异常: $e');
    }
  }

  /// 下载任务从飞控
  /// 流程：
  /// 1. 发送 MISSION_REQUEST_LIST
  /// 2. 接收 MISSION_COUNT
  /// 3. 逐个请求 MISSION_ITEM_INT
  /// 4. 组装完整任务
  Future<bool> downloadMission() async {
    if (!_connectionService.isConnected) {
      _notifyError(AppText.ui('未连接到飞控'));
      return false;
    }
    if (!_hasValidTarget) {
      _notifyError(AppText.ui('尚未识别明确飞控目标，拒绝广播任务'));
      return false;
    }

    _downloadingMission = Mission.empty();
    _downloadExpectedCount = 0;
    _downloadCurrentSeq = 0;
    _downloadRetryCount = 0; // 重置重试计数
    _setDownloadState(MissionTransferState.requesting);

    try {
      // 步骤1: 请求任务列表
      final success = await MavlinkCommandBuilder.requestMissionList(
        _connectionService,
        _targetSystem,
        _targetComponent,
      );

      if (!success) {
        _setDownloadState(MissionTransferState.failed);
        _notifyError(AppText.ui('请求任务列表失败'));
        return false;
      }

      // 设置超时定时器（LOG_DATA 占满链路时 MISSION_COUNT 会迟到，见 FlightLogDownloadService）
      _downloadTimeoutTimer?.cancel();
      _downloadTimeoutTimer = Timer(const Duration(seconds: 15), () {
        if (_downloadState != MissionTransferState.requesting &&
            _downloadState != MissionTransferState.receiving) {
          return;
        }
        if (FlightLogTransferGuard.isActive) {
          debugPrint(
            'ℹ️ [MissionService] 航点列表等待中但飞控日志下载占用链路，延长 45s 再判定超时',
          );
          _downloadTimeoutTimer?.cancel();
          _downloadTimeoutTimer = Timer(const Duration(seconds: 45), () {
            if (_downloadState == MissionTransferState.requesting ||
                _downloadState == MissionTransferState.receiving) {
              _setDownloadState(MissionTransferState.failed);
              _notifyError(AppText.ui('下载超时'));
            }
          });
          return;
        }
        _setDownloadState(MissionTransferState.failed);
        _notifyError(AppText.ui('下载超时'));
      });

      return true;
    } catch (e) {
      _setDownloadState(MissionTransferState.failed);
      _notifyError('${AppText.ui('下载任务异常: ')}${e}');
      return false;
    }
  }

  /// 处理MISSION_COUNT消息（由parser调用）
  void handleMissionCount(int count, int missionType) {
    if (_downloadState != MissionTransferState.requesting) {
      return;
    }

    if (count == 0) {
      _setDownloadState(MissionTransferState.completed);
      onMissionDownloaded?.call(Mission.empty());
      return;
    }

    _downloadExpectedCount = count;
    _downloadCurrentSeq = 0;
    _setDownloadState(MissionTransferState.receiving);

    // 请求第一个任务项
    _requestNextMissionItem();
  }

  /// 请求下一个任务项
  void _requestNextMissionItem() {
    if (_downloadCurrentSeq >= _downloadExpectedCount) {
      _downloadTimeoutTimer?.cancel();
      _setDownloadState(MissionTransferState.completed);
      final mission = _downloadingMission;
      _downloadingMission = null;
      if (mission != null) {
        debugPrint(
            '✅ [MissionService] 任务下载完成: 共${mission.items.length}个任务项（包含HOME点）');
        unawaited(_finalizeMissionDownload(mission));
      }
      return;
    }

    debugPrint(
        '📤 [MissionService] 请求任务项: seq=$_downloadCurrentSeq, 期望总数=$_downloadExpectedCount');
    MavlinkCommandBuilder.requestMissionItem(
      _connectionService,
      _targetSystem,
      _targetComponent,
      _downloadCurrentSeq,
      common.mavMissionTypeMission,
    );

    // 更新超时定时器（增加到10秒，并支持重试）
    _downloadTimeoutTimer?.cancel();
    _downloadTimeoutTimer = Timer(const Duration(seconds: 10), () {
      if (_downloadState == MissionTransferState.receiving) {
        // 超时后重试，最多重试3次
        if (_downloadRetryCount < 3) {
          _downloadRetryCount++;
          debugPrint(
              '⚠️ [MissionService] 接收任务项超时，重试第$_downloadRetryCount次: seq=$_downloadCurrentSeq');
          // 重新请求当前任务项
          _requestNextMissionItem();
        } else {
          _downloadRetryCount = 0;
          _setDownloadState(MissionTransferState.failed);
          _notifyError('${AppText.ui('接收任务项超时: seq=')}${_downloadCurrentSeq}${AppText.ui(' (已重试3次)')}');
        }
      }
    });
  }

  /// 若飞控回读的盘旋半径为「隐式」而本次成功上传过显式米数，则恢复 param3（改善 ArduPilot 回读体验）。
  MissionItem _mergeLoiterRadiusIfUploadedImplicit(
      int seq, MissionItem downloaded) {
    final ap = _lastUploadAutopilotType ?? FirmwarePluginRegistry.autopilotType;
    if (ap == MavlinkCommandBuilder.MAV_AUTOPILOT_PX4) {
      // PX4 回读 loiter 通常 param2/param3 直接带真实半径（或用 DO_ORBIT），无需 AP 式的隐式±1 合并恢复。
      return downloaded;
    }
    final snap = _globalLastUploadedMissionSnapshotForLoiter;
    if (snap == null || seq < 0 || seq >= snap.length) return downloaded;
    final up = snap[seq];
    if (up.command != downloaded.command) return downloaded;
    if (!MissionLoiterPreviewGeometry.isLoiterCommand(downloaded.command)) {
      return downloaded;
    }
    if (!_loiterItemsSameAnchor(up, downloaded)) {
      if (kDebugMode) {
        debugPrint(
          '📋 [MissionService] seq=$seq 盘旋半径合并跳过：与上传快照坐标偏差过大 '
          '(Δlat=${(up.latitude - downloaded.latitude).abs()}, '
          'Δlon=${(up.longitude - downloaded.longitude).abs()})',
        );
      }
      return downloaded;
    }
    // 上传时 param3 表示 0 或「未写米数」：尊重飞控/默认，不强行覆盖
    if (up.param3.abs() <= 1.0 + 1e-6) return downloaded;
    if (!_fcLoiterRadiusLooksImplicit(downloaded)) return downloaded;

    final merged = _loiterMergedParam3(downloaded, up.param3);
    if ((merged - downloaded.param3).abs() < 1e-6) return downloaded;
    debugPrint(
      '📋 [MissionService] seq=$seq 盘旋项：飞控回读 param3 为隐式（±1/0），'
      '已用上次上传的半径 ${up.param3.abs().toStringAsFixed(1)}m 恢复显示',
    );
    return downloaded.copyWith(param3: merged);
  }

  /// 处理MISSION_ITEM_INT消息（由parser调用）
  void handleMissionItemInt({
    required int seq,
    required int command,
    required double param1,
    required double param2,
    required double param3,
    required double param4,
    required double param5,
    required double param6,
    required double param7,
    required int frame,
    required int autocontinue,
    required int missionType,
    required int x,
    required int y,
    required double z,
  }) {
    debugPrint(
        '📋 [MissionService] handleMissionItemInt被调用: seq=$seq, state=$_downloadState, currentSeq=$_downloadCurrentSeq');

    if (_downloadState != MissionTransferState.receiving) {
      debugPrint('⚠️ [MissionService] 状态不匹配: 期望receiving，实际=$_downloadState');
      return;
    }

    if (missionType != common.mavMissionTypeMission) {
      return;
    }

    if (seq != _downloadCurrentSeq) {
      debugPrint(
          '⚠️ [MissionService] 收到任务项序号不匹配: 期望=$_downloadCurrentSeq, 实际=$seq');
      // 如果序号不匹配，尝试使用实际序号
      _downloadCurrentSeq = seq;
    }

    // 创建任务项
    // 注意：在MAVLink MISSION_ITEM_INT中，x是纬度*1e7，y是经度*1e7（与标准地理坐标相反）
    // 飞控返回的是WGS84坐标，需要转换为GCJ-02才能在GCJ-02地图上正确显示
    final wgs84Lat = x / 1e7; // 纬度
    final wgs84Lng = y / 1e7; // 经度

    // TODO: 暂时注释掉坐标转换代码，因为定位偏差太大
    // // 坐标转换：飞控使用WGS84，地图使用GCJ-02
    // final gcj02Coord = CoordinateConverter.wgs84ToGcj02(wgs84Lng, wgs84Lat);
    // final gcj02Lat = gcj02Coord.latitude;
    // final gcj02Lng = gcj02Coord.longitude;

    // 暂时直接使用原始坐标，不进行转换
    final gcj02Lat = wgs84Lat;
    final gcj02Lng = wgs84Lng;

    debugPrint('🔄 [MissionService] 坐标转换（下载后）:');
    debugPrint(
        '   WGS84:  纬度=${wgs84Lat.toStringAsFixed(6)}, 经度=${wgs84Lng.toStringAsFixed(6)}');
    debugPrint(
        '   GCJ-02: 纬度=${gcj02Lat.toStringAsFixed(6)}, 经度=${gcj02Lng.toStringAsFixed(6)}');

    var item = MissionItem(
      seq: seq,
      command: command,
      param1: param1,
      param2: param2,
      param3: param3,
      param4: param4,
      param5: param5,
      param6: param6,
      param7: param7,
      frame: frame,
      autocontinue: autocontinue,
      missionType: missionType,
      x: (gcj02Lat * 1e7).round(), // 转换为GCJ-02后存储（纬度 * 1e7）
      y: (gcj02Lng * 1e7).round(), // 转换为GCJ-02后存储（经度 * 1e7）
      z: z,
    ).normalizeLegacyLoiterParams();

    item = _mergeLoiterRadiusIfUploadedImplicit(seq, item);

    // 不在此处把盘旋半径改成固定值。飞控回传 0 / AP 仅用 param3 表顺逆时，地图用 radiusMeters 回退。
    if (seq > 0 && MissionLoiterPreviewGeometry.isLoiterCommand(command)) {
      final wiredR = param3.abs();
      if (wiredR < 1.0) {
        debugPrint(
          '📋 [MissionService] seq=$seq 盘旋项 param3 无显式米数半径（或为机载默认/顺逆标志），已按原值保存；地图用预览回退',
        );
      }
    }

    // 添加到下载中的任务
    // 注意：第0个点通常是HOME点（返航点）
    if (_downloadingMission != null) {
      _downloadingMission = _downloadingMission!.addItem(item);

      // 通知下载进度
      final currentCount = _downloadingMission!.items.length;
      onDownloadProgress?.call(currentCount, _downloadExpectedCount);

      // 检查HOME点（第0个点）
      if (seq == 0) {
        if (item.latitude == 0.0 && item.longitude == 0.0) {
          debugPrint(
              '⚠️ [MissionService] HOME点坐标为0: seq=$seq, command=$command');
          debugPrint('   提示：HOME点坐标可能未设置，或需要使用HOME_POSITION消息获取');
        } else {
          debugPrint(
              '✅ [MissionService] HOME点已加载: seq=$seq, 经度=${item.longitude.toStringAsFixed(6)}, 纬度=${item.latitude.toStringAsFixed(6)}, 高度=${item.altitude.toStringAsFixed(1)}m');
        }
      } else {
        debugPrint(
            '✅ [MissionService] 任务项已添加: seq=$seq, 经度=${item.longitude.toStringAsFixed(6)}, 纬度=${item.latitude.toStringAsFixed(6)}, 高度=${item.altitude.toStringAsFixed(1)}m');
      }
      debugPrint('   当前总数: ${_downloadingMission!.items.length}');
    }

    // 取消当前超时定时器
    _downloadTimeoutTimer?.cancel();
    _downloadRetryCount = 0; // 重置重试计数（成功接收后）

    // 请求下一个任务项
    _downloadCurrentSeq++;
    _requestNextMissionItem();
  }

  /// 验证任务
  /// 检查任务项的有效性
  /// 注意：任务列表不包含HOME点，航点序号应该从1开始连续递增
  bool validateMission(Mission mission) {
    if (mission.items.isEmpty) {
      return true; // 空任务是有效的
    }

    // 过滤掉HOME点（seq=0），只验证实际航点
    final waypointItems = mission.items.where((item) => item.seq != 0).toList();

    if (waypointItems.isEmpty) {
      return true; // 只有HOME点，也是有效的
    }

    // 检查序号连续性
    // 航点序号应该从1开始（1, 2, 3, ...）
    for (int i = 0; i < waypointItems.length; i++) {
      final expectedSeq = i + 1; // 航点序号从1开始
      if (waypointItems[i].seq != expectedSeq) {
        _notifyError('${AppText.ui('任务项序号不连续: 期望=')}${expectedSeq}${AppText.ui(', 实际=')}${waypointItems[i].seq}');
        debugPrint('❌ [MissionService] 验证失败: 航点[$i]序号不连续');
        debugPrint('   期望序号: $expectedSeq');
        debugPrint('   实际序号: ${waypointItems[i].seq}');
        debugPrint('   任务项总数: ${mission.items.length}（包含HOME点）');
        debugPrint('   航点数量: ${waypointItems.length}（不含HOME点）');
        return false;
      }
    }

    // 检查是否有起飞点（对于固定翼）
    // 这里可以根据需要添加更多验证逻辑

    return true;
  }

  /// 设置上传状态
  void _setUploadState(MissionTransferState state) {
    if (_uploadState != state) {
      _uploadState = state;
      onUploadStateChanged?.call(state);
      if (state == MissionTransferState.completed ||
          state == MissionTransferState.failed ||
          state == MissionTransferState.idle) {
        MissionProtocolGuard.end();
      }
    }
  }

  /// 设置下载状态
  void _setDownloadState(MissionTransferState state) {
    if (_downloadState != state) {
      _downloadState = state;
      onDownloadStateChanged?.call(state);
    }
  }

  /// 通知错误
  void _notifyError(String message) {
    debugPrint('❌ [MissionService] $message');
    onError?.call(message);
  }

  /// 获取上传状态
  MissionTransferState get uploadState => _uploadState;

  /// 获取下载状态
  MissionTransferState get downloadState => _downloadState;

  /// 取消上传
  void cancelUpload() {
    _uploadTimeoutTimer?.cancel();
    _setUploadState(MissionTransferState.idle);
    _uploadingMission = null;
    _globalLastUploadedMissionSnapshotForLoiter = null;
    _uploadCurrentSeq = -1;
    _hasStartedSendingItems = false;
    _countAckReceived = false;
    _countAckType = -1;
    _needsPartialUpdate = false;
  }

  /// 取消下载
  void cancelDownload() {
    _downloadTimeoutTimer?.cancel();
    _setDownloadState(MissionTransferState.idle);
    _downloadingMission = null;
  }

  /// 清理资源
  void dispose() {
    _uploadTimeoutTimer?.cancel();
    _downloadTimeoutTimer?.cancel();
  }
}

/// 任务传输状态
enum MissionTransferState {
  idle, // 空闲
  requesting, // 请求中（下载）
  sending, // 发送中（上传）
  receiving, // 接收中（下载）
  completed, // 完成
  failed, // 失败
}
