import 'dart:async';
import 'dart:collection';

import 'package:flutter/widgets.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../models/dtu_connect_mode.dart';
import '../models/dtu_speed_session.dart';
import '../models/map_marker_type.dart';
import '../models/telemetry_data.dart';
import '../providers/telemetry_provider.dart';
import '../services/connection_service.dart';
import '../services/dtu_cloud_api_service.dart';
import '../services/dtu_gps_service.dart';
import '../services/dtu_speed_session_store.dart';
import '../services/dtu_tracking_stats_service.dart';
import '../services/location_service.dart';
import '../services/storage_service.dart';
import '../utils/fc_gps_validity.dart';
import '../utils/app_text.dart';

/// 停止测速后的结果（用于上传确认弹窗）。
class SpeedTestStopResult {
  final String imei;
  final double maxSpeedKmh;
  final Duration? duration;
  final String localId;

  const SpeedTestStopResult({
    required this.imei,
    required this.maxSpeedKmh,
    this.duration,
    required this.localId,
  });
}

/// 实时图表采样点。
class DtuTelemetrySample {
  final DateTime at;
  final double altitudeM;
  final double speedKmh;
  final double batteryPct;
  final double voltageV;
  final double signalPct;
  final double satelliteCount;

  const DtuTelemetrySample({
    required this.at,
    this.altitudeM = 0,
    this.speedKmh = 0,
    this.batteryPct = 0,
    this.voltageV = 0,
    this.signalPct = 0,
    this.satelliteCount = 0,
  });
}

/// 4G 追踪页统一状态（地图信息面板 / 图表 / 统计）。
class DtuTrackingProvider extends ChangeNotifier {
  DtuTrackingProvider() {
    _dtuGpsListener = () {
      final imei = selectedImei;
      if (imei != null) {
        _onDtuFix(_dtuGps.fixForImei(imei));
      } else {
        _onDtuFix(_dtuGps.fixNotifier.value);
      }
    };
    _dtuGps.fixesNotifier.addListener(_dtuGpsListener!);
    _loadSavedImei();
  }

  final ConnectionService _connectionService = ConnectionService();
  final DtuCloudApiService _dtuApi = DtuCloudApiService();
  final DtuGpsService _dtuGps = DtuGpsService();
  final DtuTrackingStatsService _statsService = DtuTrackingStatsService();
  final DtuSpeedSessionStore _sessionStore = DtuSpeedSessionStore();
  final StorageService _storage = StorageService();
  final ListQueue<DtuTelemetrySample> _samples = ListQueue();
  static const int _maxSamples = 120;
  static const int _chartWindowSec = 60;

  VoidCallback? _dtuGpsListener;
  TelemetryProvider? _telemetryProvider;
  Timer? _pollTimer;
  Timer? _phoneTimer;
  Timer? _connectionUiTimer;
  int _sessionGeneration = 0;
  bool _lastConnectionUiConnected = false;
  bool _loadBindingsInFlight = false;
  bool _pollCloudInFlight = false;
  bool _phoneLocationInFlight = false;
  bool _telemetryStatsInFlight = false;
  DateTime? _lastFcTelemetryAt;
  DateTime? _lastTelemetryUiNotifyAt;
  DateTime? _lastTelemetryStatsAt;

  List<DtuImeiBinding> bindings = [];
  String? selectedImei;
  DtuCloudConnectMode connectMode = DtuCloudConnectMode.telemetry;
  bool loadingBindings = false;
  Object? bindingsError;

  DtuImeiStatus? status;
  DtuModuleTelemetry? moduleTelemetry;
  DtuTrackingStats stats = DtuTrackingStats(statsDate: DateTime.now());

  double? phoneLat;
  double? phoneLon;
  double? distanceToDeviceM;

  MapMarkerType markerType = MapMarkerType.fixedWing;

  bool showInfoPanel = true;
  bool showChart = true;

  /// 被控端：是否有远程方占用本机 IMEI 数传。
  bool hostRemoteActive = false;
  int? hostRemoteGuestId;
  bool hostRemoteAlertPending = false;
  bool hostRemoteBannerVisible = false;

  /// 测速会话：开始后持续采样，停止时记录该时段极速。
  bool speedTestActive = false;
  DateTime? speedTestStartedAt;
  double speedTestLiveMaxKmh = 0;
  double speedTestLastMaxKmh = 0;
  Duration? speedTestLastDuration;

  bool get isLocatorMode => connectMode == DtuCloudConnectMode.locatorOnly;

  bool get isConnected {
    if (isLocatorMode) return _connectionService.isDtuLocatorActive;
    return _connectionService.isConnected &&
        _connectionService.currentType == ConnectionType.dtuCloud;
  }

  bool isImeiLocatorConnected(String imei) =>
      _connectionService.isDtuLocatorImeiConnected(imei);

  bool get isSelectedImeiLocatorConnected {
    final imei = selectedImei;
    return imei != null && isImeiLocatorConnected(imei);
  }

  List<String> get connectedLocatorImeis =>
      _connectionService.dtuLocatorImeis.toList();

  bool get isTelemetryRich =>
      isConnected && !isLocatorMode && _telemetryProvider != null;

  /// 控制端：正在远程协助他人。
  bool get isRemoteControlActive =>
      _connectionService.isDtuCloudAssistActive &&
      _connectionService.isConnected;

  void notifyConnectionUiChanged() => notifyListeners();

  /// 消费一次性被控端远程告警（用于弹窗，仅触发一次直至远程结束）。
  bool consumeHostRemoteAlert() {
    if (!hostRemoteAlertPending) return false;
    hostRemoteAlertPending = false;
    return true;
  }

  void dismissHostRemoteBanner() {
    hostRemoteBannerVisible = false;
    notifyListeners();
  }

  DtuImeiBinding? get selectedBinding {
    final imei = selectedImei;
    if (imei == null) return null;
    for (final b in bindings) {
      if (b.imei == imei) return b;
    }
    return null;
  }

  String get deviceDisplayName {
    final b = selectedBinding;
    if (b != null && b.alias.isNotEmpty) return b.alias;
    return selectedImei ?? '';
  }

  List<DtuTelemetrySample> get recentSamples => List.unmodifiable(_samples);

  int get chartWindowSec => _chartWindowSec;

  Future<void> _loadSavedImei() async {
    await _storage.init();
    _dtuApi.init();
    final saved = _storage.loadDtuCloudSettings();
    selectedImei = (saved['imei'] as String?)?.trim();
    if ((selectedImei ?? '').length != 15) selectedImei = null;
    connectMode = DtuCloudConnectModeStorage.fromStorage(
      saved['mode'] as String?,
    );
    _loadMarkerType();
    notifyListeners();
  }

  void bindTelemetryProvider(BuildContext context) {
    final tp = context.read<TelemetryProvider>();
    if (_telemetryProvider == tp) return;
    _telemetryProvider?.removeListener(_onTelemetryUpdated);
    _telemetryProvider = tp;
    _telemetryProvider!.addListener(_onTelemetryUpdated);
  }

  void unbindTelemetryProvider() {
    _telemetryProvider?.removeListener(_onTelemetryUpdated);
    _telemetryProvider = null;
  }

  Future<void> startSession() async {
    final generation = ++_sessionGeneration;
    _startConnectionUiTimer();
    await loadBindings();
    if (generation != _sessionGeneration) return;
    _startPollTimer();
    _startPhoneLocationTimer();
    if (selectedImei != null) {
      await _refreshModuleTelemetry();
      if (generation != _sessionGeneration) return;
      stats = await _statsService.refreshTodayFromTrack(selectedImei!);
      if (generation != _sessionGeneration) return;
      notifyListeners();
    }
  }

  void stopSession() {
    _sessionGeneration++;
    _pollTimer?.cancel();
    _pollTimer = null;
    _phoneTimer?.cancel();
    _phoneTimer = null;
    _connectionUiTimer?.cancel();
    _connectionUiTimer = null;
  }

  void _startConnectionUiTimer() {
    _connectionUiTimer?.cancel();
    _lastConnectionUiConnected = isConnected;
    _connectionUiTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      final now = isConnected;
      if (now != _lastConnectionUiConnected) {
        _lastConnectionUiConnected = now;
        notifyListeners();
      }
    });
  }

  @override
  void dispose() {
    stopSession();
    if (_dtuGpsListener != null) {
      _dtuGps.fixesNotifier.removeListener(_dtuGpsListener!);
    }
    unbindTelemetryProvider();
    super.dispose();
  }

  void _startPollTimer() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      unawaited(_pollCloud());
    });
    unawaited(_pollCloud());
  }

  void _startPhoneLocationTimer() {
    _phoneTimer?.cancel();
    _phoneTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      unawaited(_updatePhoneLocation());
    });
    unawaited(_updatePhoneLocation());
  }

  Future<void> loadBindings() async {
    if (_loadBindingsInFlight) return;
    final generation = _sessionGeneration;
    _loadBindingsInFlight = true;
    loadingBindings = true;
    bindingsError = null;
    notifyListeners();
    try {
      bindings = await _dtuApi.listBindings();
      if (generation != _sessionGeneration) return;
      if (selectedImei == null ||
          !bindings.any((b) => b.imei == selectedImei)) {
        selectedImei = bindings.isNotEmpty ? bindings.first.imei : null;
      }
      _loadMarkerType();
      loadingBindings = false;
      bindingsError = null;
    } catch (e) {
      loadingBindings = false;
      bindingsError = e;
    } finally {
      _loadBindingsInFlight = false;
    }
    if (generation != _sessionGeneration) return;
    notifyListeners();
  }

  void selectImei(String? imei) {
    selectedImei = imei;
    _loadMarkerType();
    notifyListeners();
    if (imei != null) {
      unawaited(_pollCloud());
      unawaited(_statsService.refreshTodayFromTrack(imei).then((s) {
        stats = s;
        notifyListeners();
      }));
    }
  }

  void setConnectMode(DtuCloudConnectMode mode) {
    connectMode = mode;
    notifyListeners();
  }

  void setShowInfoPanel(bool v) {
    showInfoPanel = v;
    notifyListeners();
  }

  void setShowChart(bool v) {
    showChart = v;
    notifyListeners();
  }

  void startSpeedTest() {
    speedTestActive = true;
    speedTestStartedAt = DateTime.now();
    speedTestLiveMaxKmh = 0;
    notifyListeners();
  }

  /// 停止测速；若有有效极速则写入本地待上传列表（不自动上传排行）。
  Future<SpeedTestStopResult?> stopSpeedTest() async {
    if (!speedTestActive) return null;
    speedTestActive = false;
    speedTestLastMaxKmh = speedTestLiveMaxKmh;
    speedTestLastDuration = speedTestStartedAt != null
        ? DateTime.now().difference(speedTestStartedAt!)
        : null;
    speedTestStartedAt = null;
    SpeedTestStopResult? result;
    final imei = selectedImei;
    if (imei != null && imei.length == 15 && speedTestLastMaxKmh > 0) {
      stats = await _statsService.commitSessionMaxSpeed(
        imei,
        speedTestLastMaxKmh,
      );
      final pending = await _sessionStore.addPending(
        imei: imei,
        maxSpeedKmh: speedTestLastMaxKmh,
        duration: speedTestLastDuration,
      );
      result = SpeedTestStopResult(
        imei: imei,
        maxSpeedKmh: speedTestLastMaxKmh,
        duration: speedTestLastDuration,
        localId: pending.localId,
      );
    }
    notifyListeners();
    return result;
  }

  Future<DtuSpeedReport> uploadSpeedSessionToRankings({
    required String imei,
    required double maxSpeedKmh,
    String? pendingLocalId,
  }) async {
    await _storage.init();
    final user = _storage.getUserInfo();
    final report = await _dtuApi.reportSpeedSession(
      imei: imei,
      maxSpeedKmh: maxSpeedKmh,
      nickname: user?['nickname']?.toString() ?? '',
      avatarUrl: user?['avatar_url']?.toString() ?? '',
    );
    if (pendingLocalId != null && pendingLocalId.isNotEmpty) {
      await _sessionStore.removePending(pendingLocalId);
    }
    return report;
  }

  Future<void> deleteCloudSpeedReport(int reportId) async {
    await _dtuApi.deleteSpeedReport(reportId);
  }

  Future<void> deletePendingSpeedSession(String localId) async {
    await _sessionStore.removePending(localId);
  }

  Future<List<DtuSpeedSession>> listPendingSpeedSessions() =>
      _sessionStore.listPending();

  Future<({List<DtuSpeedReport> items, int total})> listMySpeedReports({
    int limit = 50,
    int offset = 0,
  }) =>
      _dtuApi.listMySpeedReports(limit: limit, offset: offset);

  void _trackSpeedTest(double speedKmh) {
    if (!speedTestActive || !speedKmh.isFinite || speedKmh < 0) return;
    if (speedKmh > speedTestLiveMaxKmh) {
      speedTestLiveMaxKmh = speedKmh;
      notifyListeners();
    }
  }

  Future<void> setMarkerType(MapMarkerType type) async {
    markerType = type;
    await _storage.init();
    final imei = selectedImei;
    if (imei != null && imei.length == 15) {
      await _storage.setInt(type.storageKeyForImei(imei), type.index);
    }
    await _storage.setInt(MapMarkerTypeStorage.globalKey, type.index);
    notifyListeners();
  }

  void _loadMarkerType() {
    final imei = selectedImei;
    int index = -1;
    if (imei != null && imei.length == 15) {
      final key = MapMarkerType.fixedWing.storageKeyForImei(imei);
      if (_storage.containsKey(key)) {
        index = _storage.getInt(key, 0);
      }
    }
    if (index < 0) {
      if (_storage.containsKey(MapMarkerTypeStorage.globalKey)) {
        index = _storage.getInt(MapMarkerTypeStorage.globalKey, 0);
      } else {
        index = _storage.getInt('aircraft_icon_type', 0);
        index = MapMarkerType.fromLegacyAircraftIconIndex(index).index;
      }
    }
    markerType = MapMarkerType.fromIndex(index);
  }

  Future<void> _pollCloud() async {
    if (_pollCloudInFlight) return;
    final generation = _sessionGeneration;
    final imei = selectedImei;
    if (imei == null || imei.length != 15) return;
    _pollCloudInFlight = true;
    try {
      status = await _dtuApi.getStatus(imei);
      if (generation != _sessionGeneration) return;
      await _refreshModuleTelemetry();
      if (generation != _sessionGeneration) return;
      await _pollHostRemoteAssist(imei);
      if (generation != _sessionGeneration) return;
      _updateDistance();
      notifyListeners();
    } catch (_) {
    } finally {
      _pollCloudInFlight = false;
    }
  }

  Future<void> _pollHostRemoteAssist(String imei) async {
    if (_connectionService.isDtuCloudAssistActive) {
      if (hostRemoteActive) {
        hostRemoteActive = false;
        hostRemoteGuestId = null;
        hostRemoteBannerVisible = false;
        hostRemoteAlertPending = false;
      }
      return;
    }
    try {
      final st = await _dtuApi.getAssistStatus(imei);
      // 仅当协助方真实在线时提示；勿把机主自己的 4G 连接误判为远程协助。
      final active = st.remoteConnected;
      final guestId =
          st.remoteConnected && st.lastGuestId > 0 ? st.lastGuestId : null;
      if (active && !hostRemoteActive) {
        hostRemoteAlertPending = true;
        hostRemoteBannerVisible = true;
      }
      if (!active) {
        hostRemoteBannerVisible = false;
        hostRemoteAlertPending = false;
      }
      hostRemoteActive = active;
      hostRemoteGuestId = guestId;
    } catch (_) {
      hostRemoteActive = false;
      hostRemoteGuestId = null;
    }
  }

  Future<void> revokeHostRemoteSession() async {
    final imei = selectedImei;
    if (imei == null || imei.length != 15) return;
    try {
      await _dtuApi.revokeAssistSession(imei);
      hostRemoteActive = false;
      hostRemoteGuestId = null;
      hostRemoteBannerVisible = false;
      hostRemoteAlertPending = false;
      notifyListeners();
    } catch (_) {
      rethrow;
    }
  }

  Future<void> _refreshModuleTelemetry() async {
    final imei = selectedImei;
    if (imei == null) return;
    try {
      moduleTelemetry = await _dtuApi.getTelemetry(imei);
    } catch (_) {}
  }

  void _onDtuFix(DtuGpsFix? fix) {
    if (fix == null) return;
    if (prefersFcGps()) {
      _updateDistance();
      return;
    }
    final imei = selectedImei;
    if (imei == null) return;
    final speed = _computeGpsSpeedKmh(fix);
    unawaited(_statsService
        .updateFromFix(
      imei: imei,
      lat: fix.lat,
      lon: fix.lon,
      at: fix.updatedAt,
      speedKmh: speed,
    )
        .then((s) {
      stats = s;
      notifyListeners();
    }));
    _pushSample(
      speedKmh: speed ?? 0,
      altitudeM: 0,
      batteryPct: _moduleBatteryPct(),
      voltageV: _moduleVoltageV(),
      signalPct: _csqToPercent(moduleTelemetry?.csq),
      satelliteCount: 0,
    );
    _trackSpeedTest(speed ?? 0);
    _updateDistance();
    notifyListeners();
  }

  void _onTelemetryUpdated() {
    final tp = _telemetryProvider;
    if (tp == null || isLocatorMode) return;
    final t = tp.telemetryData;
    if (!isConnected) return;
    final speed = t.speedKmh;
    final imei = selectedImei;
    if (isFcGpsCoordinateValid(t.latitude, t.longitude)) {
      _lastFcTelemetryAt = DateTime.now();
    }
    if (imei != null && isFcGpsFixValid(t)) {
      final now = DateTime.now();
      final lastStatsAt = _lastTelemetryStatsAt;
      if (!_telemetryStatsInFlight &&
          (lastStatsAt == null ||
              now.difference(lastStatsAt) >= const Duration(seconds: 1))) {
        _telemetryStatsInFlight = true;
        _lastTelemetryStatsAt = now;
        unawaited(_statsService
            .updateFromFix(
          imei: imei,
          lat: t.latitude,
          lon: t.longitude,
          at: now,
          speedKmh: speed,
        )
            .then((s) {
          stats = s;
          notifyListeners();
        }).whenComplete(() {
          _telemetryStatsInFlight = false;
        }));
      }
    }
    _pushSample(
      speedKmh: speed,
      altitudeM: t.relativeAltitudeM,
      batteryPct: t.batteryRemaining.toDouble(),
      voltageV: t.voltage,
      signalPct: _telemetrySignalPct(t),
      satelliteCount: t.satellitesVisible.toDouble(),
    );
    _trackSpeedTest(speed);
    _updateDistance();
    final now = DateTime.now();
    final lastUiAt = _lastTelemetryUiNotifyAt;
    if (lastUiAt != null &&
        now.difference(lastUiAt) < const Duration(milliseconds: 250)) {
      return;
    }
    _lastTelemetryUiNotifyAt = now;
    notifyListeners();
  }

  double? _lastFixLat;
  double? _lastFixLon;
  DateTime? _lastFixAt;

  double? _computeGpsSpeedKmh(DtuGpsFix fix) {
    final prevLat = _lastFixLat;
    final prevLon = _lastFixLon;
    final prevAt = _lastFixAt;
    _lastFixLat = fix.lat;
    _lastFixLon = fix.lon;
    _lastFixAt = fix.updatedAt;
    if (prevLat == null || prevLon == null || prevAt == null) return null;
    const dist = Distance();
    final meters = dist.as(
      LengthUnit.Meter,
      LatLng(prevLat, prevLon),
      LatLng(fix.lat, fix.lon),
    );
    final sec = fix.updatedAt.difference(prevAt).inSeconds;
    if (sec <= 0 || meters > 5000) return null;
    return (meters / sec) * 3.6;
  }

  void _pushSample({
    required double speedKmh,
    required double altitudeM,
    required double batteryPct,
    required double voltageV,
    required double signalPct,
    required double satelliteCount,
  }) {
    _samples.addLast(DtuTelemetrySample(
      at: DateTime.now(),
      speedKmh: speedKmh,
      altitudeM: altitudeM,
      batteryPct: batteryPct,
      voltageV: voltageV,
      signalPct: signalPct,
      satelliteCount: satelliteCount,
    ));
    while (_samples.length > _maxSamples) {
      _samples.removeFirst();
    }
  }

  Future<void> _updatePhoneLocation() async {
    if (_phoneLocationInFlight) return;
    _phoneLocationInFlight = true;
    try {
      final pos = await LocationService().getPhoneLocation();
      if (pos == null) return;
      phoneLat = pos.latitude;
      phoneLon = pos.longitude;
      _updateDistance();
      notifyListeners();
    } finally {
      _phoneLocationInFlight = false;
    }
  }

  void _updateDistance() {
    final plat = phoneLat;
    final plon = phoneLon;
    if (plat == null || plon == null) {
      distanceToDeviceM = null;
      return;
    }
    final device = resolveDevicePosition();
    if (device == null) {
      distanceToDeviceM = null;
      return;
    }
    const dist = Distance();
    distanceToDeviceM = dist.as(
      LengthUnit.Meter,
      LatLng(plat, plon),
      LatLng(device.$1, device.$2),
    );
  }

  /// 数传模式优先飞控 GPS（更新快）；定位模式与补盲用模块 GPS。
  bool prefersFcGps() {
    if (isLocatorMode || !isConnected) return false;
    final tp = _telemetryProvider;
    if (tp == null) return false;
    return isFcGpsFixValid(tp.telemetryData);
  }

  /// 地图/距离用：飞控 GPS 有效时优先飞控，否则模块。
  String currentGpsSourceLabel() {
    if (prefersFcGps()) return AppText.ui('飞控GPS');
    if (_dtuGps.fixNotifier.value != null ||
        (status?.lat != null && status?.lon != null)) {
      return AppText.ui('模块定位');
    }
    return isTelemetryRich ? '飞控GPS' : AppText.ui('卫星定位');
  }

  /// 飞控区「定位类型」：仅反映飞控 GPS 状态。
  String fcGpsFixTypeLabel() {
    if (isLocatorMode || !isConnected) return AppText.ui('未连接');
    if (!isTelemetryRich) return AppText.ui('无遥测');
    final t = _telemetryProvider!.telemetryData;
    if (t.satellitesVisible <= 0) return AppText.ui('无GPS');
    switch (t.gpsFixType) {
      case 2:
        return AppText.ui('2D定位');
      case 3:
        return AppText.ui('3D定位');
      case 4:
        return 'DGPS';
      case 5:
        return AppText.ui('RTK浮点');
      case 6:
        return AppText.ui('RTK固定');
      default:
        return t.gpsFixType >= 2 ? '已定位' : AppText.ui('无锁定');
    }
  }

  /// 模块区「定位类型」。
  String moduleGpsSourceLabel() {
    final mod = resolveModulePosition();
    if (mod == null) return '-';
    return AppText.ui('模块定位');
  }

  /// 飞控 MAVLink 坐标（信息面板飞控区，与地图优先级无关）。
  (double, double)? resolveFcPosition() {
    if (isLocatorMode || !isConnected || !isTelemetryRich) return null;
    final t = _telemetryProvider!.telemetryData;
    if (!isFcGpsCoordinateValid(t.latitude, t.longitude)) return null;
    return (t.latitude, t.longitude);
  }

  /// 4G 模块 / 云 API 坐标（信息面板模块区）。
  (double, double)? resolveModulePosition() {
    final imei = selectedImei;
    if (imei != null) {
      final fix = _dtuGps.fixForImei(imei);
      if (fix != null) return (fix.lat, fix.lon);
    }
    final fix = _dtuGps.fixNotifier.value;
    if (fix != null) return (fix.lat, fix.lon);
    final s = status;
    if (s?.lat != null && s?.lon != null) return (s!.lat!, s.lon!);
    return null;
  }

  DateTime? fcLastUpdateTime() => _lastFcTelemetryAt;

  DateTime? moduleLastUpdateTime() {
    final fix = _dtuGps.fixNotifier.value;
    if (fix != null) return fix.updatedAt;
    return status?.gpsUpdatedAt;
  }

  /// 返回设备 WGS84 (lat, lon)；数传模式飞控优先，否则模块/云 GPS。
  (double, double)? resolveDevicePosition() {
    if (prefersFcGps()) {
      final t = _telemetryProvider!.telemetryData;
      return (t.latitude, t.longitude);
    }
    final fix = _dtuGps.fixNotifier.value;
    if (fix != null) return (fix.lat, fix.lon);
    final s = status;
    if (s?.lat != null && s?.lon != null) return (s!.lat!, s.lon!);
    final tp = _telemetryProvider;
    if (tp != null && !isLocatorMode) {
      final t = tp.telemetryData;
      if (isFcGpsFixValid(t)) {
        return (t.latitude, t.longitude);
      }
    }
    return null;
  }

  double currentSpeedKmh() {
    if (isTelemetryRich) {
      return _telemetryProvider!.telemetryData.speedKmh;
    }
    final samples = _samples.toList();
    if (samples.isNotEmpty) return samples.last.speedKmh;
    return 0;
  }

  double currentAltitudeM() {
    if (isTelemetryRich) {
      return _telemetryProvider!.telemetryData.relativeAltitudeM;
    }
    return 0;
  }

  double currentBatteryPct() {
    if (isTelemetryRich) {
      return _telemetryProvider!.telemetryData.batteryRemaining.toDouble();
    }
    return _moduleBatteryPct();
  }

  double currentVoltageV() {
    if (isTelemetryRich) {
      return _telemetryProvider!.telemetryData.voltage;
    }
    return _moduleVoltageV();
  }

  double currentSignalPct() {
    if (isTelemetryRich) {
      return _telemetrySignalPct(_telemetryProvider!.telemetryData);
    }
    return _csqToPercent(moduleTelemetry?.csq);
  }

  int currentSatellites() {
    if (isTelemetryRich) {
      return _telemetryProvider!.telemetryData.satellitesVisible;
    }
    return 0;
  }

  /// 地图标记等：优先飞控有效 GPS 时间，否则模块。
  DateTime? lastUpdateTime() {
    if (prefersFcGps()) return _lastFcTelemetryAt;
    final fix = _dtuGps.fixNotifier.value;
    if (fix != null) return fix.updatedAt;
    return status?.gpsUpdatedAt ?? status?.lastSeenAt;
  }

  double _moduleBatteryPct() {
    final mv = moduleTelemetry?.vbatMv;
    if (mv == null || mv <= 0) return 0;
    const minMv = 3300;
    const maxMv = 4200;
    return ((mv - minMv) * 100 / (maxMv - minMv)).clamp(0, 100);
  }

  double _moduleVoltageV() {
    final mv = moduleTelemetry?.vbatMv;
    if (mv == null || mv <= 0) return 0;
    return mv / 1000.0;
  }

  /// 4G 模块电池电压（始终来自模块遥测，与飞控电压无关）。
  double dtuModuleVoltageV() => _moduleVoltageV();

  /// 4G 模块电池余量（由模块 vbat 按 3.3V–4.2V 映射）。
  double dtuModuleBatteryPct() => _moduleBatteryPct();

  /// 4G 模块 CSQ 原始值（0/99 表示无效）。
  int? dtuModuleCsq() {
    final csq = moduleTelemetry?.csq;
    if (csq == null || csq <= 0 || csq == 99) return null;
    return csq;
  }

  /// 4G 模块信号强度百分比（由 CSQ 换算）。
  double dtuModuleSignalPct() => _csqToPercent(moduleTelemetry?.csq);

  static double _csqToPercent(int? csq) {
    if (csq == null || csq <= 0) return 0;
    if (csq == 99) return 0;
    return (csq / 31.0 * 100).clamp(0, 100);
  }

  static double _telemetrySignalPct(TelemetryData t) {
    if (t.lq > 0) return t.lq.toDouble().clamp(0, 100);
    if (t.rssi != 0) {
      return ((t.rssi + 120) / 120.0 * 100).clamp(0, 100);
    }
    if (t.linkQualityGcs > 0) {
      return t.linkQualityGcs.toDouble().clamp(0, 100);
    }
    return 0;
  }
}

/// 读取全局/IMEI 标记类型（供 GroundStationScreen 使用）。
MapMarkerType loadMapMarkerTypeForImei(String? imei) {
  final storage = StorageService();
  int index = -1;
  if (imei != null && imei.length == 15) {
    final key = MapMarkerType.fixedWing.storageKeyForImei(imei);
    if (storage.containsKey(key)) {
      index = storage.getInt(key, 0);
    }
  }
  if (index < 0) {
    if (storage.containsKey(MapMarkerTypeStorage.globalKey)) {
      index = storage.getInt(MapMarkerTypeStorage.globalKey, 0);
    } else {
      index = MapMarkerType.fromLegacyAircraftIconIndex(
        storage.getInt('aircraft_icon_type', 0),
      ).index;
    }
  }
  return MapMarkerType.fromIndex(index);
}
