import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:dart_mavlink/dialects/common.dart' as common;

import '../models/geofence_plan.dart';
import '../models/mission_item.dart';
import '../protocol/mavlink_adapter_listener.dart';
import '../protocol/mavlink_command_builder.dart';
import '../protocol/mavlink_envelope.dart';
import '../services/connection_service.dart';
import '../services/mavlink_network.dart';
import '../services/mission_service.dart';
import '../utils/geofence_mission_codec.dart';
import '../utils/mavlink_common_cmd_constants.dart' as m;
import '../utils/app_text.dart';

/// ArduPilot 电子围栏上传/下载（`MAV_MISSION_TYPE_FENCE`）。
///
/// 通过包装 [MavlinkAdapterListener] 回调与 [MissionService] 共存，按 `missionType` 分流。
class GeofenceService {
  GeofenceService(this._connectionService);

  final ConnectionService _connectionService;

  int _targetSystem = 0;
  int _targetComponent = 0;
  String? _targetConnectionId;

  MissionTransferState _uploadState = MissionTransferState.idle;
  MissionTransferState _downloadState = MissionTransferState.idle;

  List<MissionItem>? _uploadItems;
  int _uploadSeq = -1;
  bool _uploadStarted = false;
  Timer? _uploadTimeoutTimer;

  List<MissionItem> _downloadItems = [];
  int _downloadExpected = 0;
  int _downloadSeq = 0;
  Timer? _downloadTimeout;

  Function(MissionTransferState)? onUploadStateChanged;
  Function(MissionTransferState)? onDownloadStateChanged;
  Function(GeofencePlan plan)? onGeofenceDownloaded;
  Function(String message)? onError;

  MissionTransferState get uploadState => _uploadState;
  MissionTransferState get downloadState => _downloadState;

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
        '⏸️ [GeofenceService] 围栏传输期间忽略目标切换 '
        '$_targetSystem/$_targetComponent → $systemId/$componentId',
      );
      return;
    }
    _targetSystem = systemId;
    _targetComponent = componentId;
    _targetConnectionId = resolvedConnectionId;
  }

  bool _adapterAttached = false;

  bool _isExpectedSource(MavlinkAdapterListener listener) {
    final envelope = listener.currentEnvelope;
    return envelope != null &&
        envelope.sourceSystem == _targetSystem &&
        envelope.sourceComponent == _targetComponent &&
        envelope.linkScope == (_targetConnectionId ?? MavlinkLinkScope.primary);
  }

  /// 在 [MissionService.connectToAdapterListener] 之后调用，包装现有回调。
  void attachToAdapter(
      MavlinkAdapterListener listener, MissionService mission) {
    if (_adapterAttached) return;
    _adapterAttached = true;

    final origRequest = listener.onMissionRequestIntCallback;
    listener.onMissionRequestIntCallback = (seq, missionType) {
      if (!_isExpectedSource(listener)) return;
      // 围栏上传进行中：无论 missionType 是否为 1（解析层常默认为 0），均响应
      if (_uploadState == MissionTransferState.sending &&
          _uploadItems != null) {
        unawaited(_handleUploadRequest(seq));
        return;
      }
      origRequest?.call(seq, missionType);
    };

    final origCount = listener.onMissionCountCallback;
    listener.onMissionCountCallback = (count, missionType) {
      if (!_isExpectedSource(listener)) return;
      if (missionType == m.mavMissionTypeFence) {
        _handleDownloadCount(count);
        return;
      }
      origCount?.call(count, missionType);
    };

    final origItem = listener.onMissionItemtIntCallback;
    listener.onMissionItemtIntCallback = (raw) {
      if (!_isExpectedSource(listener)) return;
      if (_downloadState == MissionTransferState.receiving) {
        final item = _parseMissionItem(raw);
        if (item != null && item.missionType == m.mavMissionTypeFence) {
          _handleDownloadItem(item);
          return;
        }
      }
      origItem?.call(raw);
    };

    final origAck = listener.onMissionAcceptedCallback;
    listener.onMissionAcceptedCallback = (raw) {
      if (!_isExpectedSource(listener)) return;
      if (_uploadState == MissionTransferState.sending &&
          _uploadItems != null) {
        final ack = _parseMissionAck(raw);
        if (ack != null && _ackBelongsToFenceUpload(ack.$2)) {
          unawaited(_handleUploadAck(ack.$1));
          return;
        }
      }
      origAck?.call(raw);
    };
  }

  /// 若 TelemetryProvider 重连任务服务导致回调被覆盖，可重新绑定。
  void reattachToAdapter(
      MavlinkAdapterListener listener, MissionService mission) {
    _adapterAttached = false;
    attachToAdapter(listener, mission);
  }

  bool _ackBelongsToFenceUpload(int missionType) {
    return missionType == m.mavMissionTypeFence || missionType == 0;
  }

  MissionItem? _parseMissionItem(List<int> raw) {
    if (raw.length < 37) return null;
    try {
      final bd = ByteData.sublistView(Uint8List.fromList(raw));
      return MissionItem(
        seq: bd.getUint16(0, Endian.little),
        frame: bd.getUint8(2),
        command: bd.getUint16(3, Endian.little),
        param1: bd.getFloat32(7, Endian.little),
        param2: bd.getFloat32(11, Endian.little),
        param3: bd.getFloat32(15, Endian.little),
        param4: bd.getFloat32(19, Endian.little),
        x: bd.getInt32(23, Endian.little),
        y: bd.getInt32(27, Endian.little),
        z: bd.getFloat32(31, Endian.little),
        autocontinue: bd.getUint8(6),
        missionType: bd.getUint8(35),
      );
    } catch (e) {
      debugPrint('❌ [GeofenceService] 解析 MISSION_ITEM_INT: $e');
      return null;
    }
  }

  (int type, int missionType)? _parseMissionAck(List<int> raw) {
    if (raw.length < 3) return null;
    try {
      final bd = ByteData.sublistView(Uint8List.fromList(raw));
      final type = bd.getUint8(2);
      final missionType = raw.length > 3 ? bd.getUint8(3) : 0;
      return (type, missionType);
    } catch (_) {
      return null;
    }
  }

  void _setUpload(MissionTransferState s) {
    _uploadState = s;
    onUploadStateChanged?.call(s);
    if (s != MissionTransferState.sending) {
      _uploadTimeoutTimer?.cancel();
      _uploadTimeoutTimer = null;
    }
  }

  void _setDownload(MissionTransferState s) {
    _downloadState = s;
    onDownloadStateChanged?.call(s);
  }

  void _resetUploadSession() {
    _uploadItems = null;
    _uploadSeq = -1;
    _uploadStarted = false;
    _uploadTimeoutTimer?.cancel();
    _uploadTimeoutTimer = null;
  }

  void _completeUploadSuccess() {
    _setUpload(MissionTransferState.completed);
    _resetUploadSession();
    debugPrint('✅ [GeofenceService] 围栏上传成功');
  }

  void _failUpload(String message) {
    _setUpload(MissionTransferState.failed);
    onError?.call(message);
    _resetUploadSession();
  }

  void _armUploadTimeout() {
    _uploadTimeoutTimer?.cancel();
    _uploadTimeoutTimer = Timer(const Duration(seconds: 45), () {
      if (_uploadState == MissionTransferState.sending) {
        _failUpload(AppText.ui('围栏上传超时，请确认已连接飞控并重试'));
      }
    });
  }

  Future<bool> uploadGeofence(GeofencePlan plan) async {
    if (!_connectionService.isConnected) {
      onError?.call(AppText.ui('未连接到飞控'));
      return false;
    }
    final items = geofencePlanToMissionItems(plan);
    if (items.isEmpty) {
      onError?.call(AppText.ui('围栏至少需要 3 个顶点'));
      return false;
    }

    _uploadItems = items;
    _uploadSeq = -1;
    _uploadStarted = false;
    _setUpload(MissionTransferState.sending);
    _armUploadTimeout();

    // 先清除旧围栏，避免飞控拒绝覆盖
    await MavlinkCommandBuilder.clearAllMissions(
      _connectionService,
      _targetSystem,
      _targetComponent,
      missionType: m.mavMissionTypeFence,
    );
    await Future<void>.delayed(const Duration(milliseconds: 400));

    final ok = await MavlinkCommandBuilder.uploadMissionCount(
      _connectionService,
      _targetSystem,
      _targetComponent,
      items.length,
      m.mavMissionTypeFence,
    );
    if (!ok) {
      _failUpload(AppText.ui('发送围栏数量失败'));
      return false;
    }
    debugPrint(
      '📤 [GeofenceService] 已发送 MISSION_COUNT=${items.length} (fence)',
    );
    return true;
  }

  Future<void> _handleUploadRequest(int seq) async {
    final items = _uploadItems;
    if (items == null || _uploadState != MissionTransferState.sending) return;

    if (!_uploadStarted && (seq == 0 || seq == 1)) {
      _uploadStarted = true;
      debugPrint('📥 [GeofenceService] 开始发送围栏项 (req seq=$seq)');
    }

    if (seq < 0 || seq >= items.length) {
      _failUpload('${AppText.ui('围栏序号超出范围: ')}${seq}');
      return;
    }

    _uploadSeq = seq;
    final item = items[seq];

    final ok = await MavlinkCommandBuilder.uploadMissionItem(
      _connectionService,
      _targetSystem,
      _targetComponent,
      seq,
      item.command,
      item.param1,
      item.param2,
      item.param3,
      item.param4,
      item.frame,
      item.autocontinue,
      m.mavMissionTypeFence,
      item.x,
      item.y,
      item.z,
    );
    if (!ok) {
      _failUpload('${AppText.ui('发送围栏顶点失败 seq=')}${seq}');
    } else {
      debugPrint('📤 [GeofenceService] 已发送围栏顶点 seq=$seq/${items.length}');
    }
  }

  Future<void> _handleUploadAck(int type) async {
    if (_uploadState != MissionTransferState.sending || _uploadItems == null) {
      return;
    }

    final total = _uploadItems!.length;
    debugPrint(
      '📋 [GeofenceService] MISSION_ACK type=$type, started=$_uploadStarted, seq=$_uploadSeq/$total',
    );

    // MISSION_COUNT 之后、首个 MISSION_REQUEST_INT 之前：type=15/1 很常见，继续等待
    if (!_uploadStarted) {
      if (type == common.mavMissionAccepted ||
          type == common.mavMissionOperationCancelled ||
          type == common.mavMissionError ||
          type == common.mavMissionInvalidSequence) {
        debugPrint(
          'ℹ️ [GeofenceService] 等待 MISSION_REQUEST_INT（ACK type=$type）',
        );
        return;
      }
    }

    if (type == common.mavMissionAccepted) {
      _completeUploadSuccess();
      return;
    }

    if (type == common.mavMissionOperationCancelled ||
        type == common.mavMissionError) {
      if (_uploadStarted && _uploadSeq >= total - 1) {
        _completeUploadSuccess();
        return;
      }
      if (!_uploadStarted) {
        return;
      }
    }

    _failUpload('${AppText.ui('围栏上传被拒绝 (ACK type=')}${type}${')'}');
  }

  Future<bool> downloadGeofence() async {
    if (!_connectionService.isConnected) {
      onError?.call(AppText.ui('未连接到飞控'));
      return false;
    }
    _downloadItems = [];
    _downloadExpected = 0;
    _downloadSeq = 0;
    _setDownload(MissionTransferState.requesting);

    final ok = await MavlinkCommandBuilder.requestMissionList(
      _connectionService,
      _targetSystem,
      _targetComponent,
      missionType: m.mavMissionTypeFence,
    );
    if (!ok) {
      _setDownload(MissionTransferState.failed);
      onError?.call(AppText.ui('请求围栏列表失败'));
      return false;
    }

    _downloadTimeout?.cancel();
    _downloadTimeout = Timer(const Duration(seconds: 15), () {
      if (_downloadState == MissionTransferState.requesting ||
          _downloadState == MissionTransferState.receiving) {
        _setDownload(MissionTransferState.failed);
        onError?.call(AppText.ui('下载围栏超时'));
      }
    });
    return true;
  }

  void _handleDownloadCount(int count) {
    if (_downloadState != MissionTransferState.requesting) return;
    _downloadTimeout?.cancel();
    if (count == 0) {
      _setDownload(MissionTransferState.completed);
      onGeofenceDownloaded?.call(const GeofencePlan());
      return;
    }
    _downloadExpected = count;
    _downloadSeq = 0;
    _setDownload(MissionTransferState.receiving);
    _requestNextDownloadItem();
  }

  void _requestNextDownloadItem() {
    if (_downloadSeq >= _downloadExpected) {
      _finishDownload();
      return;
    }
    unawaited(
      MavlinkCommandBuilder.requestMissionItem(
        _connectionService,
        _targetSystem,
        _targetComponent,
        _downloadSeq,
        m.mavMissionTypeFence,
      ),
    );
  }

  void _handleDownloadItem(MissionItem item) {
    if (_downloadState != MissionTransferState.receiving) return;
    if (item.seq != _downloadSeq) {
      _downloadSeq = item.seq;
    }
    _downloadItems.add(item);
    _downloadSeq++;
    _requestNextDownloadItem();
  }

  void _finishDownload() {
    _setDownload(MissionTransferState.completed);
    final plan = geofencePlanFromMissionItems(_downloadItems);
    onGeofenceDownloaded?.call(plan);
    debugPrint(
      '✅ [GeofenceService] 围栏下载完成: ${plan.polygons.length} 个多边形',
    );
  }

  /// 清除飞控上的围栏任务（`MISSION_CLEAR_ALL` + `MAV_MISSION_TYPE_FENCE`）。
  Future<bool> clearGeofenceOnFc() async {
    if (!_connectionService.isConnected) {
      onError?.call(AppText.ui('未连接到飞控'));
      return false;
    }
    return MavlinkCommandBuilder.clearAllMissions(
      _connectionService,
      _targetSystem,
      _targetComponent,
      missionType: m.mavMissionTypeFence,
    );
  }

  /// 上传成功后可选：写入 ArduPilot 围栏启用参数。
  static Future<bool> enableArduPilotGeofenceParams(
    ConnectionService cs,
    int targetSystem,
    int targetComponent, {
    bool enableFence = true,
    bool enablePolygonType = true,
    int? fenceAction,
  }) async {
    if (!cs.isConnected) return false;
    const paramType = 9; // MAV_PARAM_TYPE_REAL32
    var ok = true;
    if (enableFence) {
      ok = await MavlinkCommandBuilder.setParam(cs, targetSystem,
              targetComponent, 'FENCE_ENABLE', 1, paramType) &&
          ok;
    }
    if (enablePolygonType) {
      ok = await MavlinkCommandBuilder.setParam(
              cs, targetSystem, targetComponent, 'FENCE_TYPE', 4, paramType) &&
          ok;
    }
    if (fenceAction != null) {
      ok = await MavlinkCommandBuilder.setParam(
              cs,
              targetSystem,
              targetComponent,
              'FENCE_ACTION',
              fenceAction.toDouble(),
              paramType) &&
          ok;
    }
    return ok;
  }

  /// 清除飞控围栏后关闭 ArduPilot 围栏：`DO_FENCE_ENABLE(0)` + `FENCE_ENABLE=0` + `FENCE_TYPE=0`。
  static Future<bool> disableArduPilotGeofenceParams(
    ConnectionService cs,
    int targetSystem,
    int targetComponent, {
    int? fenceEnableParamType,
    int? fenceTypeParamType,
  }) async {
    if (!cs.isConnected) return false;

    var ok = true;

    // ArduPilot：运行时关闭围栏（与 Mission Planner 一致）
    try {
      final cmd = MavlinkCommandBuilder.buildCommandLong(
        targetSystem,
        targetComponent,
        m.mavCmdDoFenceEnable,
        0, // 0=disable
        0,
        0,
        0,
        0,
        0,
        0,
      );
      ok = await cs.sendData(cmd) && ok;
      debugPrint('📤 [GeofenceService] 已发送 DO_FENCE_ENABLE(0)');
    } catch (e) {
      debugPrint('❌ [GeofenceService] DO_FENCE_ENABLE 发送失败: $e');
      ok = false;
    }

    const fallbackType = 2; // MAV_PARAM_TYPE_INT16（ArduPilot 围栏参数常用整型）
    final enableType = fenceEnableParamType ?? fallbackType;
    final typeType = fenceTypeParamType ?? fallbackType;

    ok = await MavlinkCommandBuilder.setParam(
          cs,
          targetSystem,
          targetComponent,
          'FENCE_ENABLE',
          0,
          enableType,
        ) &&
        ok;
    ok = await MavlinkCommandBuilder.setParam(
          cs,
          targetSystem,
          targetComponent,
          'FENCE_TYPE',
          0,
          typeType,
        ) &&
        ok;

    if (ok) {
      debugPrint('✅ [GeofenceService] 已关闭 FENCE_ENABLE / FENCE_TYPE');
    }
    return ok;
  }
}
