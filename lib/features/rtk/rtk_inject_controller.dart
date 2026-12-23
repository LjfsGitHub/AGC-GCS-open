import 'dart:async';

import 'package:dart_mavlink/dialects/ardupilotmega.dart' as apm;
import 'package:flutter/foundation.dart';

import '../../protocol/mavlink_command_builder.dart';
import '../../services/connection_service.dart';
import '../../services/rtcm/gps_rtcm_injector.dart';
import 'base_station/base_station_repository.dart';
import 'correction_parser_hub.dart';
import 'receiver_profiles/receiver_profile_service.dart';
import 'rtk_models.dart';
import 'rtk_settings_store.dart';
import 'sources/rtk_correction_source.dart';
import 'sources/rtk_source_factory.dart';
import '../../utils/app_text.dart';

class RtkInjectController extends ChangeNotifier {
  RtkInjectController(
    this._connectionService,
    this._settingsStore,
    this._baseRepo,
  );

  final ConnectionService _connectionService;
  final RtkSettingsStore _settingsStore;
  final BaseStationRepository _baseRepo;
  final ReceiverProfileService _profileService = ReceiverProfileService();
  final CorrectionParserHub _parser = CorrectionParserHub();
  final RtkRuntimeStats stats = RtkRuntimeStats();

  RtkSourceConfig sourceConfig =
      const RtkSourceConfig(type: RtkDataSourceType.ntrip);
  RtkInjectMode injectMode = RtkInjectMode.gpsRtcmData;
  RtkReceiverType receiverType = RtkReceiverType.ublox;
  bool autoConfigEnabled = false;
  bool rtcmMessageEnabled = true;
  int surveyDurationSec = 60;
  double surveyAccuracyM = 2.0;
  int ackRetryCount = 2;
  int ackTimeoutMs = 1200;
  String? lastError;
  String? lastProfileSummary;
  String? lastProfileActionHint;
  List<ReceiverProfileFailure> lastProfileFailures = const <ReceiverProfileFailure>[];
  bool isRunning = false;

  BasePosition? currentBase;
  List<BasePosition> basePositions = <BasePosition>[];

  RtkCorrectionSource? _source;
  StreamSubscription<Uint8List>? _sourceSub;
  Timer? _bpsTimer;
  int _bytesInSec = 0;
  int _bytesOutSec = 0;
  int _injectSeq = 0;
  Future<void> _sendTail = Future<void>.value();
  bool _isDisposed = false;

  void _notifyIfActive() {
    if (_isDisposed) return;
    notifyListeners();
  }

  Future<void> init() async {
    await _settingsStore.init();
    await _baseRepo.init();
    sourceConfig = _settingsStore.loadSourceConfig();
    injectMode = _settingsStore.loadInjectMode();
    receiverType = _settingsStore.loadReceiverType();
    autoConfigEnabled = _settingsStore.loadAutoConfigEnabled();
    rtcmMessageEnabled = _settingsStore.loadRtcmMessageEnabled();
    surveyDurationSec = _settingsStore.loadSurveyDuration();
    surveyAccuracyM = _settingsStore.loadSurveyAccuracy();
    ackRetryCount = _settingsStore.loadAckRetryCount();
    ackTimeoutMs = _settingsStore.loadAckTimeoutMs();
    currentBase = _baseRepo.loadCurrent();
    basePositions = _baseRepo.loadAll();
    _notifyIfActive();
  }

  Future<void> updateSourceConfig(RtkSourceConfig value) async {
    sourceConfig = value;
    await _settingsStore.saveSourceConfig(value);
    _notifyIfActive();
  }

  Future<void> setInjectMode(RtkInjectMode value) async {
    injectMode = value;
    rtcmMessageEnabled = value == RtkInjectMode.gpsRtcmData;
    await _settingsStore.saveInjectMode(value);
    await _settingsStore.saveRtcmMessageEnabled(rtcmMessageEnabled);
    _notifyIfActive();
  }

  Future<void> setReceiverType(RtkReceiverType value) async {
    receiverType = value;
    await _settingsStore.saveReceiverType(value);
    _notifyIfActive();
  }

  Future<void> setAutoConfigEnabled(bool value) async {
    autoConfigEnabled = value;
    await _settingsStore.saveAutoConfigEnabled(value);
    _notifyIfActive();
  }

  Future<void> setSurveyDuration(int value) async {
    surveyDurationSec = value.clamp(30, 86400);
    await _settingsStore.saveSurveyDuration(surveyDurationSec);
    _notifyIfActive();
  }

  Future<void> setSurveyAccuracy(double value) async {
    surveyAccuracyM = value.clamp(0.1, 50.0);
    await _settingsStore.saveSurveyAccuracy(surveyAccuracyM);
    _notifyIfActive();
  }

  Future<void> setAckRetryCount(int value) async {
    ackRetryCount = value.clamp(0, 10);
    await _settingsStore.saveAckRetryCount(ackRetryCount);
    _notifyIfActive();
  }

  Future<void> setAckTimeoutMs(int value) async {
    ackTimeoutMs = value.clamp(200, 10000);
    await _settingsStore.saveAckTimeoutMs(ackTimeoutMs);
    _notifyIfActive();
  }

  Future<void> applyReceiverProfile({required bool fixedBase}) async {
    final source = _source;
    if (source == null) {
      throw StateError('请先连接 RTK 数据源');
    }
    final result = await _profileService.applyProfile(
      type: receiverType,
      source: source,
      fixedBase: fixedBase,
      surveyDurationSec: surveyDurationSec,
      surveyAccuracyM: surveyAccuracyM,
      ackRetryCount: ackRetryCount,
      ackTimeoutMs: ackTimeoutMs,
    );
    lastProfileSummary = result.summary;
    lastProfileFailures = result.failures;
    lastProfileActionHint = _buildActionHint(result.failures);
    if (!result.success) {
      final detail = result.failedCommands.isEmpty
          ? ''
          : '${AppText.ui('（失败项: ')}${result.failedCommands.take(3).join(", ")}${'）'}';
      lastError = '${AppText.ui('自动配置部分失败：')}${result.summary}${detail}';
    }
    _notifyIfActive();
  }

  String? _buildActionHint(List<ReceiverProfileFailure> failed) {
    if (failed.isEmpty) return null;
    final hasTimeout = failed.any((e) => e.reason == ReceiverProfileFailureReason.ackTimeout);
    final hasNack = failed.any((e) => e.reason == ReceiverProfileFailureReason.ackNack);
    final text = failed.map((e) => e.commandLabel).join(' ');
    if (hasTimeout || text.contains('UBX')) {
      return AppText.ui('建议：检查串口波特率/线缆、电平与 u-blox 是否在配置端口；必要时提高 ACK 超时或重试次数。');
    }
    if (hasNack) {
      return AppText.ui('建议：设备已返回 NACK，请检查接收机固件与命令兼容性、当前模式是否允许该配置。');
    }
    if (text.contains('Septentrio')) {
      return AppText.ui('建议：确认接收机命令口与输出口一致，并检查 COM 端口权限和回显设置。');
    }
    if (text.contains('Unicore')) {
      return AppText.ui('建议：确认 UM982 命令格式与固件版本匹配，并检查串口是否被其他程序占用。');
    }
    return AppText.ui('建议：检查连接稳定性与设备机型选择是否正确。');
  }

  Future<void> start({
    required ({double lat, double lon, double alt})? missionHome,
    required ({double lat, double lon, double alt})? telemetryHome,
  }) async {
    await stop();
    lastError = null;
    _injectSeq = 0;
    _parser.clear();
    stats
      ..bytesFromSource = 0
      ..bytesToVehicle = 0
      ..bpsIn = 0
      ..bpsOut = 0
      ..rtcmFrames = 0
      ..ubxFrames = 0
      ..sbpFrames = 0
      ..nmeaFrames = 0
      ..otherFrames = 0
      ..rtcmTypeCounts.clear();
    _bytesInSec = 0;
    _bytesOutSec = 0;
    _sendTail = Future<void>.value();

    final source = RtkSourceFactory.create(sourceConfig.type);
    try {
      await source.start(sourceConfig);
      final gga = _resolveGga(
        sourceConfig.ggaSource,
        missionHome: missionHome,
        telemetryHome: telemetryHome,
      );
      source.updateGgaPosition(gga.lat, gga.lon, gga.alt);
      _source = source;
      _sourceSub = source.stream.listen(
        (chunk) {
          _bytesInSec += chunk.length;
          _parser.feed(
            chunk,
            stats,
            onRtcm: (frame, _) {
              _sendTail = _sendTail.then((_) => _injectRtcm(frame));
            },
            onBasePosition: (base) {
              currentBase = base;
              unawaited(_baseRepo.saveCurrent(base));
              unawaited(_baseRepo.upsert(base));
              basePositions = _baseRepo.loadAll();
            },
          );
          _notifyIfActive();
        },
        onError: (Object e) {
          lastError = e.toString();
          _notifyIfActive();
        },
      );
      isRunning = true;
      _bpsTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (_isDisposed) return;
        stats.bpsIn = _bytesInSec;
        stats.bpsOut = _bytesOutSec;
        _bytesInSec = 0;
        _bytesOutSec = 0;
        _notifyIfActive();
      });
      if (autoConfigEnabled) {
        unawaited(applyReceiverProfile(fixedBase: currentBase != null));
      }
    } catch (e) {
      lastError = e.toString();
      await stop();
    }
    _notifyIfActive();
  }

  Future<void> _injectRtcm(Uint8List frame) async {
    if (!_connectionService.isConnected) return;
    _bytesOutSec += frame.length;
    stats.bytesToVehicle += frame.length;
    try {
      if (injectMode == RtkInjectMode.gpsRtcmData) {
        final (packets, next) = GpsRtcmInjector.buildRtcmPackets(
          data: frame,
          length: frame.length,
          injectSeqNo: _injectSeq,
        );
        _injectSeq = next;
        final useV1 =
            _connectionService.detectedProtocol == ProtocolType.mavlink;
        for (final p in packets) {
          await MavlinkCommandBuilder.sendMavlinkMessage(
            _connectionService,
            p,
            useV1: useV1,
          );
        }
      } else {
        const chunk = 110;
        var offset = 0;
        final useV1 = _connectionService.detectedProtocol == ProtocolType.mavlink;
        while (offset < frame.length) {
          final len = (frame.length - offset) > chunk ? chunk : (frame.length - offset);
          final payload = List<int>.filled(chunk, 0);
          for (var i = 0; i < len; i++) {
            payload[i] = frame[offset + i];
          }
          // TODO: pass autopilotType from TelemetryProvider to choose dialect (PX4 prefers common.GpsRtcmData)
          final msg = apm.GpsInjectData(targetSystem: 1, targetComponent: 1, len: len, data: payload);
          await MavlinkCommandBuilder.sendMavlinkMessage(
            _connectionService,
            msg,
            useV1: useV1,
          );
          offset += len;
        }
      }
    } catch (e) {
      lastError = e.toString();
    }
  }

  bool _isFresh(DateTime? ts, int ttlSec) {
    if (ts == null) return false;
    return DateTime.now().difference(ts).inSeconds <= ttlSec;
  }

  bool get gpsRtcmHealthy => _isFresh(stats.gpsRtcmLastSeenAt, 5);
  bool get glonassRtcmHealthy => _isFresh(stats.glonassRtcmLastSeenAt, 5);
  bool get galileoRtcmHealthy => _isFresh(stats.galileoRtcmLastSeenAt, 5);
  bool get beidouRtcmHealthy => _isFresh(stats.beidouRtcmLastSeenAt, 5);
  bool get baseRtcmHealthy => _isFresh(stats.baseRtcmLastSeenAt, 20);

  ({double lat, double lon, double alt}) _resolveGga(
    RtkGgaSource source, {
    required ({double lat, double lon, double alt})? missionHome,
    required ({double lat, double lon, double alt})? telemetryHome,
  }) {
    switch (source) {
      case RtkGgaSource.manual:
        return (
          lat: sourceConfig.manualLat,
          lon: sourceConfig.manualLon,
          alt: sourceConfig.manualAlt,
        );
      case RtkGgaSource.telemetryHome:
        if (telemetryHome != null) return telemetryHome;
        break;
      case RtkGgaSource.missionPlanningHome:
        if (missionHome != null) return missionHome;
        break;
    }
    final h = telemetryHome ?? missionHome;
    if (h != null) return h;
    return (lat: 0, lon: 0, alt: 0);
  }

  Future<void> saveBasePosition(BasePosition p) async {
    await _baseRepo.upsert(p);
    await _baseRepo.saveCurrent(p);
    currentBase = p;
    basePositions = _baseRepo.loadAll();
    _notifyIfActive();
  }

  Future<void> removeBasePosition(String name) async {
    await _baseRepo.removeByName(name);
    basePositions = _baseRepo.loadAll();
    if (currentBase?.name == name) {
      currentBase = null;
    }
    _notifyIfActive();
  }

  Future<void> stop() async {
    await _sourceSub?.cancel();
    _sourceSub = null;
    await _source?.stop();
    _source = null;
    _bpsTimer?.cancel();
    _bpsTimer = null;
    isRunning = false;
    _parser.clear();
    _notifyIfActive();
  }

  @override
  void dispose() {
    _isDisposed = true;
    unawaited(stop());
    super.dispose();
  }
}
