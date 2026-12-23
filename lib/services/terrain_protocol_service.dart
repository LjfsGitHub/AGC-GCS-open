import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:dart_mavlink/dialects/common.dart' as common;
import '../models/mission.dart';
import '../protocol/mavlink_adapter_listener.dart';
import '../protocol/mavlink_command_builder.dart';
import '../services/sitl_launcher_service.dart';
import '../services/connection_service.dart';
import '../services/srtm_elevation_service.dart';
import '../services/terrain_grid_math.dart';

/// GCS 端 MAVLink Terrain Protocol 服务：响应 TERRAIN_REQUEST、处理 TERRAIN_REPORT、发送 TERRAIN_CHECK。
class TerrainProtocolService extends ChangeNotifier {
  TerrainProtocolService(this._connectionService);

  final ConnectionService _connectionService;
  final SrtmElevationService _srtm = SrtmElevationService();

  bool Function()? isTerrainEnabled;
  int Function()? getTerrainSpacing;
  Map<String, double> Function()? getParameters;

  int _pending = 0;
  int _loaded = 0;
  int _spacing = 0;
  bool _active = false;
  bool _justCompleted = false;
  bool _userDismissed = false;
  bool _seenPendingThisCycle = false;
  Timer? _completeHideTimer;
  String? _lastError;

  bool _handlingRequest = false;
  final Map<String, Completer<common.TerrainReport>> _checkWaiters = {};

  static const Duration _dataSendInterval = Duration(milliseconds: 30);
  static const Duration _checkTimeout = Duration(seconds: 5);

  bool get isActive => _active;
  bool get justCompleted => _justCompleted;
  String? get lastError => _lastError;

  int get pending => _pending;
  int get loaded => _loaded;
  int get spacing => _spacing;

  double get progress {
    final total = _loaded + _pending;
    if (total <= 0) return _justCompleted ? 1.0 : 0.0;
    return (_loaded / total).clamp(0.0, 1.0);
  }

  bool get shouldShowProgress =>
      !_userDismissed && (_active || _justCompleted || _handlingRequest);

  /// 用户手动关闭地形进度提示。
  void dismissProgress() {
    _userDismissed = true;
    _justCompleted = false;
    _active = false;
    _completeHideTimer?.cancel();
    notifyListeners();
  }

  void connectToAdapterListener(MavlinkAdapterListener adapterListener) {
    adapterListener.onTerrainRequestCallback = (systemId, componentId, raw) {
      unawaited(_handleTerrainRequest(systemId, componentId, raw));
    };
    adapterListener.onTerrainReportCallback = (systemId, componentId, raw) {
      _handleTerrainReport(systemId, componentId, raw);
    };
  }

  Future<void> _handleTerrainRequest(
    int systemId,
    int componentId,
    List<int> raw,
  ) async {
    if (SitlLauncherService.instance.isRunning) return;
    if (!_connectionService.isConnected) return;
    if (isTerrainEnabled != null && !isTerrainEnabled!()) return;

    try {
      final request = common.TerrainRequest.parse(
        Uint8List.fromList(raw).buffer.asByteData(),
      );
      final spacing = request.gridSpacing > 0
          ? request.gridSpacing
          : (getTerrainSpacing?.call() ?? 100);
      final refLat = TerrainGridMath.degE7ToDeg(request.lat);
      final refLon = TerrainGridMath.degE7ToDeg(request.lon);
      final bits = TerrainGridMath.setBitsFromMask(request.mask);

      if (bits.isEmpty) return;

      _handlingRequest = true;
      _active = true;
      _justCompleted = false;
      _userDismissed = false;
      _seenPendingThisCycle = true;
      _lastError = null;
      notifyListeners();

      debugPrint(
          '🗻 [TerrainProtocol] TERRAIN_REQUEST: ${bits.length} blocks, spacing=${spacing}m, ref=($refLat,$refLon)');

      for (final gridBit in bits) {
        final samplePoints = TerrainGridMath.blockSamplePoints(
          refLatDeg: refLat,
          refLonDeg: refLon,
          gridBit: gridBit,
          gridSpacingM: spacing,
        );
        final elevations =
            await _srtm.getBlockElevationsInt16(samplePoints);

        final terrainData = common.TerrainData(
          lat: request.lat,
          lon: request.lon,
          gridSpacing: spacing,
          data: elevations,
          gridbit: gridBit,
        );

        await MavlinkCommandBuilder.sendMavlinkMessage(
          _connectionService,
          terrainData,
        );
        await Future<void>.delayed(_dataSendInterval);
      }
    } catch (e, st) {
      _lastError = e.toString();
      debugPrint('🗻 [TerrainProtocol] TERRAIN_REQUEST 处理失败: $e\n$st');
    } finally {
      _handlingRequest = false;
      if (!_userDismissed && _seenPendingThisCycle && !_justCompleted) {
        _seenPendingThisCycle = false;
        _markCompleted();
      }
      notifyListeners();
    }
  }

  void _handleTerrainReport(
    int systemId,
    int componentId,
    List<int> raw,
  ) {
    try {
      final report = common.TerrainReport.parse(
        Uint8List.fromList(raw).buffer.asByteData(),
      );
      _pending = report.pending;
      _loaded = report.loaded;
      _spacing = report.spacing;
      if (report.pending > 0) {
        _seenPendingThisCycle = true;
        _userDismissed = false;
      }
      _active = _pending > 0 || _handlingRequest;

      // 仅在本次加载周期内 pending 从有到无时显示「完成」，避免周期性 REPORT 反复弹出
      if (_pending == 0 &&
          _spacing > 0 &&
          !_handlingRequest &&
          _seenPendingThisCycle &&
          !_justCompleted) {
        _seenPendingThisCycle = false;
        _markCompleted();
      }

      final lat = TerrainGridMath.degE7ToDeg(report.lat);
      final lon = TerrainGridMath.degE7ToDeg(report.lon);
      final key = _checkKey(lat, lon);
      _checkWaiters.remove(key)?.complete(report);

      notifyListeners();
    } catch (e) {
      debugPrint('🗻 [TerrainProtocol] TERRAIN_REPORT 解析失败: $e');
    }
  }

  void _markCompleted() {
    _justCompleted = true;
    _active = false;
    _completeHideTimer?.cancel();
    _completeHideTimer = Timer(const Duration(seconds: 3), () {
      _justCompleted = false;
      notifyListeners();
    });
    notifyListeners();
  }

  Future<bool> sendTerrainCheck(double latDeg, double lonDeg) async {
    if (!_connectionService.isConnected) return false;
    final check = common.TerrainCheck(
      lat: TerrainGridMath.degToDegE7(latDeg),
      lon: TerrainGridMath.degToDegE7(lonDeg),
    );
    return MavlinkCommandBuilder.sendMavlinkMessage(_connectionService, check);
  }

  Future<bool> checkMissionTerrain(Mission mission) async {
    if (!_connectionService.isConnected) return false;

    final params = getParameters?.call() ?? {};
    final terrainEnable = params['TERRAIN_ENABLE'] ?? 0;
    if (terrainEnable < 1) {
      return true;
    }

    final terrainFollow = params['TERRAIN_FOLLOW'] ?? 0;
    final rtlAltType = params['RTL_ALT_TYPE'] ?? 0;
    final needsTerrain = mission.items.any((i) => i.frame == 10) ||
        terrainFollow >= 1 ||
        rtlAltType >= 1;

    if (!needsTerrain) return true;

    final waypoints = mission.items
        .map((i) => (lat: i.latitude, lon: i.longitude, frame: i.frame))
        .toList();
    final checkPoints = TerrainGridMath.missionCheckPoints(
      waypoints: waypoints,
      fullMissionBounds: terrainFollow >= 1 || rtlAltType >= 1,
      gridSpacingM: (getTerrainSpacing?.call() ?? 100),
    );

    if (checkPoints.isEmpty) return true;

    debugPrint(
        '🗻 [TerrainProtocol] 任务地形校验: ${checkPoints.length} 个点');

    for (var i = 0; i < checkPoints.length; i++) {
      final p = checkPoints[i];
      final ok = await _waitTerrainCheck(p.lat, p.lon);
      if (!ok) {
        _lastError = 'terrain_check_failed';
        notifyListeners();
        debugPrint(
            '🗻 [TerrainProtocol] 校验失败 @ (${p.lat}, ${p.lon})');
        return false;
      }
    }
    return true;
  }

  Future<bool> _waitTerrainCheck(double lat, double lon) async {
    final key = _checkKey(lat, lon);
    final completer = Completer<common.TerrainReport>();
    _checkWaiters[key] = completer;

    final sent = await sendTerrainCheck(lat, lon);
    if (!sent) {
      _checkWaiters.remove(key);
      return false;
    }

    try {
      final report = await completer.future.timeout(_checkTimeout);
      return report.spacing > 0;
    } on TimeoutException {
      _checkWaiters.remove(key);
      return false;
    }
  }

  String _checkKey(double lat, double lon) =>
      '${lat.toStringAsFixed(4)},${lon.toStringAsFixed(4)}';

  void reset() {
    _pending = 0;
    _loaded = 0;
    _spacing = 0;
    _active = false;
    _justCompleted = false;
    _userDismissed = false;
    _seenPendingThisCycle = false;
    _handlingRequest = false;
    _lastError = null;
    _checkWaiters.clear();
    _completeHideTimer?.cancel();
    notifyListeners();
  }

  @override
  void dispose() {
    _completeHideTimer?.cancel();
    super.dispose();
  }
}

/// 任务是否依赖地形数据。
bool missionNeedsTerrainData(
  Mission mission,
  Map<String, double> parameters, {
  int? autopilotType,
}) {
  final ap = autopilotType ?? 0;
  if (ap == 12 /* MAV_AUTOPILOT_PX4 */) {
    // PX4 无 TERRAIN_ENABLE/TERRAIN_FOLLOW 等 AP 参数；地形跟随使用 EKF2/GF_* 不同机制。
    // 目前返回 false，避免误触发地形预检（PX4 上传任务不依赖此门控）。
    return false;
  }
  final terrainEnable = parameters['TERRAIN_ENABLE'] ?? 0;
  if (terrainEnable < 1) return false;
  if (mission.items.any((i) => i.frame == 10)) return true;
  if ((parameters['TERRAIN_FOLLOW'] ?? 0) >= 1) return true;
  if ((parameters['RTL_ALT_TYPE'] ?? 0) >= 1) return true;
  return false;
}
