import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../models/rid_detected_aircraft.dart';
import '../models/rid_scan_transport_mode.dart';
import '../opendroneid/rid_packed_decoder.dart';
import 'rid_ble_scan_service.dart';
import 'rid_observation_merge_service.dart';
import 'rid_wifi_scan_bridge.dart';
import 'remote_id_prefs.dart';
import 'storage_service.dart';

/// Apply级附近 Remote ID 扫描：附近远程 ID 页与「主地图叠加」共享同一合并结果与硬件扫描。
///
/// BLE 扫描仅在 `flutter_blue_plus` 支持的移动平台（Android / iOS）尝试；Wi‑Fi（Beacon / NaN）被动接收仅在 Android 启用。
///
/// 引用计数：`scannerSessionCount`（页面开始搜索）与持久化的地图叠加开关任一为真则保持扫描。
class RidNearbyScanController extends ChangeNotifier {
  RidNearbyScanController({StorageService? storage})
      : _storage = storage ?? StorageService() {
    _merge.addListener(_forwardMerge);
    unawaited(_loadPrefs());
  }

  static const Duration _kProximityPollInterval = Duration(seconds: 3);
  static const Duration _kStaleSweepInterval = Duration(seconds: 2);

  /// 距离内报警：与 GNSS 轮询定时器独立，周期性播放提示音直至离开范围。
  static const Duration _kProximityAlarmLoopInterval =
      Duration(milliseconds: 950);

  final RidObservationMergeService _merge = RidObservationMergeService();
  final StorageService _storage;

  RidObservationMergeService get merge => _merge;

  int _scannerSessionCount = 0;
  bool _mapOverlayEnabled = false;
  bool _hardwareRunning = false;
  RidScanTransportMode _transportMode = RidScanTransportMode.both;

  bool _proximityAlertEnabled = false;
  double _proximityAlertRadiusM = 300;
  Timer? _proximityPollTimer;
  Timer? _proximityAlarmLoopTimer;
  Timer? _staleSweepTimer;

  bool get mapOverlayEnabled => _mapOverlayEnabled;

  /// 近距离报警：任意已解码航空器与 **本机 GNSS** 水平距离小于 [proximityAlertRadiusMeters] 时 **持续循环** 播放系统提示音，直至离开该距离。
  bool get proximityAlertEnabled => _proximityAlertEnabled;

  /// 报警距离阈值（米），范围 [10, 10000]。
  double get proximityAlertRadiusMeters => _proximityAlertRadiusM;

  /// 当前扫描路径；非 Android 下始终为 [RidScanTransportMode.bleOnly]。
  RidScanTransportMode get scanTransportMode =>
      Platform.isAndroid ? _transportMode : RidScanTransportMode.bleOnly;

  bool get _shouldRunHardware => _scannerSessionCount > 0 || _mapOverlayEnabled;

  void _forwardMerge() => notifyListeners();

  Future<void> _loadPrefs() async {
    try {
      await _storage.init();
      _mapOverlayEnabled =
          _storage.getBool(RemoteIdPrefsKeys.ridMapOverlayEnabled, false);
      final raw = _storage.getInt(RemoteIdPrefsKeys.ridNearbyScanTransport, 2);
      _transportMode = RidScanTransportMode.fromStorageInt(raw);
      if (!Platform.isAndroid) {
        _transportMode = RidScanTransportMode.bleOnly;
      }
      _proximityAlertEnabled =
          _storage.getBool(RemoteIdPrefsKeys.ridProximityAlertEnabled, false);
      _proximityAlertRadiusM = _storage
          .getDouble(RemoteIdPrefsKeys.ridProximityAlertRadiusM, 300.0)
          .clamp(10.0, 10000.0);
      notifyListeners();
      await _syncHardware();
    } catch (_) {}
  }

  /// 切换扫描路径（仅 Android 下 Wi‑Fi 相关选项有效）；会清空当前合并列表并重启硬件扫描。
  Future<void> setScanTransportMode(RidScanTransportMode mode) async {
    final next = Platform.isAndroid ? mode : RidScanTransportMode.bleOnly;
    if (_transportMode == next) return;
    _transportMode = next;
    notifyListeners();
    try {
      await _storage.init();
      await _storage.setInt(
        RemoteIdPrefsKeys.ridNearbyScanTransport,
        next.storageInt,
      );
    } catch (_) {}
    _merge.clear();
    if (_hardwareRunning) {
      await _stopHardware();
      await _syncHardware();
    }
    _syncProximityPoll();
  }

  /// 附近远程 ID 页开始搜索时调用（与 [releaseScannerSession] 成对）。
  Future<void> attachScannerSession() async {
    _scannerSessionCount++;
    await _syncHardware();
  }

  Future<void> releaseScannerSession() async {
    if (_scannerSessionCount > 0) {
      _scannerSessionCount--;
    }
    await _syncHardware();
  }

  Future<void> setMapOverlayEnabled(bool enabled) async {
    if (_mapOverlayEnabled == enabled) return;
    _mapOverlayEnabled = enabled;
    notifyListeners();
    try {
      await _storage.init();
      await _storage.setBool(RemoteIdPrefsKeys.ridMapOverlayEnabled, enabled);
    } catch (_) {}
    await _syncHardware();
  }

  Future<void> setProximityAlertEnabled(bool enabled) async {
    if (_proximityAlertEnabled == enabled) return;
    _proximityAlertEnabled = enabled;
    notifyListeners();
    try {
      await _storage.init();
      await _storage.setBool(
        RemoteIdPrefsKeys.ridProximityAlertEnabled,
        enabled,
      );
    } catch (_) {}
    _syncProximityPoll();
  }

  Future<void> setProximityAlertRadiusMeters(double meters) async {
    final next = meters.clamp(10.0, 10000.0);
    if (_proximityAlertRadiusM == next) return;
    _proximityAlertRadiusM = next;
    notifyListeners();
    try {
      await _storage.init();
      await _storage.setDouble(
        RemoteIdPrefsKeys.ridProximityAlertRadiusM,
        next,
      );
    } catch (_) {}
  }

  Future<void> _syncHardware() async {
    if (_shouldRunHardware) {
      if (!_hardwareRunning) {
        await _startHardware();
      }
    } else {
      if (_hardwareRunning) {
        await _stopHardware();
      }
    }
    _syncStaleSweep();
    _syncProximityPoll();
  }

  /// 飞控蓝牙扫描占用 BLE 适配器后，若 RID 扫描仍应运行则恢复硬件。
  Future<void> resyncHardwareAfterExternalBleScan() => _syncHardware();

  void _syncStaleSweep() {
    if (!_shouldRunHardware) {
      _staleSweepTimer?.cancel();
      _staleSweepTimer = null;
      return;
    }
    if (_staleSweepTimer != null) return;
    _staleSweepTimer = Timer.periodic(_kStaleSweepInterval, (_) {
      _merge.pruneStale();
    });
  }

  void _syncProximityPoll() {
    final want = _proximityAlertEnabled && _shouldRunHardware;
    if (!want) {
      _proximityPollTimer?.cancel();
      _proximityPollTimer = null;
      _stopProximityAlarmLoop();
      return;
    }
    if (_proximityPollTimer != null) return;
    _proximityPollTimer = Timer.periodic(_kProximityPollInterval, (_) {
      unawaited(_evaluateProximityAlarm());
    });
  }

  /// 上次成功拿到的本机位置。geolocator 在 Windows 上每次调用都会新建
  /// WinRT Geolocator 对象，3 秒一次地调等于持续制造原生对象；这里做 10 秒
  /// 缓存（告警判定用 10 秒内的位置完全够用），把调用频次降到 1/3。
  Position? _cachedGnssPosition;
  DateTime? _cachedGnssAt;
  static const Duration _kGnssCacheTtl = Duration(seconds: 10);

  Future<Position?> _readGnssPosition() async {
    final cached = _cachedGnssPosition;
    final cachedAt = _cachedGnssAt;
    if (cached != null &&
        cachedAt != null &&
        DateTime.now().difference(cachedAt) < _kGnssCacheTtl) {
      return cached;
    }
    try {
      final serviceOn = await Geolocator.isLocationServiceEnabled();
      if (!serviceOn) return null;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm != LocationPermission.always &&
          perm != LocationPermission.whileInUse) {
        return null;
      }
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) {
        _cachedGnssPosition = last;
        _cachedGnssAt = DateTime.now();
        return last;
      }
      final current = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.medium,
        timeLimit: const Duration(seconds: 3),
      );
      _cachedGnssPosition = current;
      _cachedGnssAt = DateTime.now();
      return current;
    } catch (_) {
      return null;
    }
  }

  Future<void> _evaluateProximityAlarm() async {
    if (!_proximityAlertEnabled || !_shouldRunHardware) return;
    final threshold = _proximityAlertRadiusM;
    if (threshold <= 0) return;

    final pos = await _readGnssPosition();
    if (pos == null) {
      _stopProximityAlarmLoop();
      return;
    }

    final my = LatLng(pos.latitude, pos.longitude);
    double? bestM;
    for (final a in _merge.aircraft) {
      final ll = a.wgs84ForMapDisplay;
      if (ll.$1 == 0.0 && ll.$2 == 0.0) continue;
      final m = const Distance().as(
        LengthUnit.Meter,
        my,
        LatLng(ll.$1, ll.$2),
      );
      if (!m.isFinite || m < 0) continue;
      bestM = bestM == null ? m : math.min(bestM, m);
    }

    if (bestM == null) {
      _stopProximityAlarmLoop();
      return;
    }

    if (bestM >= threshold) {
      _stopProximityAlarmLoop();
      return;
    }

    _ensureProximityAlarmLoop();
  }

  void _ensureProximityAlarmLoop() {
    if (_proximityAlarmLoopTimer != null) return;
    _playProximityFeedback();
    _proximityAlarmLoopTimer =
        Timer.periodic(_kProximityAlarmLoopInterval, (_) {
      _playProximityFeedback();
    });
  }

  void _stopProximityAlarmLoop() {
    _proximityAlarmLoopTimer?.cancel();
    _proximityAlarmLoopTimer = null;
  }

  void _playProximityFeedback() {
    try {
      SystemSound.play(SystemSoundType.alert);
      HapticFeedback.heavyImpact();
    } catch (_) {}
  }

  Future<void> _startHardware() async {
    final wantBle = RidBleScanService.bleScanPlatformSupported &&
        (Platform.isAndroid
            ? (_transportMode != RidScanTransportMode.wifiOnly)
            : true);
    final wantWifi = Platform.isAndroid &&
        RidWifiScanBridge.instance.supported &&
        (_transportMode != RidScanTransportMode.bleOnly);

    if (!wantBle && !wantWifi) {
      _hardwareRunning = true;
      return;
    }

    if (wantBle) {
      RidBleScanService.instance.onAircraft = (a) {
        _merge.ingest(a);
      };
      await RidBleScanService.instance.start();
    }

    if (wantWifi) {
      RidWifiScanBridge.instance.onPayload = (map) {
        final bytes = map['bytes'];
        final bssid = map['bssid'] as String? ?? '';
        final rssi = (map['rssi'] as num?)?.toInt() ?? 0;
        final transport = map['transport'] as String? ?? 'beacon';
        if (bytes is List) {
          final u8 = Uint8List.fromList(bytes.cast<int>());
          final src = transport == 'nan'
              ? RidObservationSource.wifiNan
              : RidObservationSource.wifiBeacon;
          final a = RidPackedDecoder.instance.decodeWifiVendorPayload(
            u8,
            bssid: bssid,
            rssi: rssi,
            receivedAt: DateTime.now(),
            source: src,
          );
          if (a != null) {
            _merge.ingest(a);
          }
        }
      };
      await RidWifiScanBridge.instance.start();
    }
    _hardwareRunning = true;
  }

  Future<void> _stopHardware() async {
    RidBleScanService.instance.onAircraft = null;
    await RidBleScanService.instance.stop();
    RidWifiScanBridge.instance.onPayload = null;
    if (Platform.isAndroid) {
      await RidWifiScanBridge.instance.stop();
    }
    _hardwareRunning = false;
  }

  @override
  void dispose() {
    _proximityPollTimer?.cancel();
    _proximityPollTimer = null;
    _staleSweepTimer?.cancel();
    _staleSweepTimer = null;
    _stopProximityAlarmLoop();
    _merge.removeListener(_forwardMerge);
    unawaited(_stopHardware());
    _merge.dispose();
    super.dispose();
  }
}
