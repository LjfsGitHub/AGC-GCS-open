import 'dart:convert';

import '../../services/storage_service.dart';
import 'rtk_models.dart';

class RtkSettingsStore {
  static const String _kSourceConfig = 'rtk_source_config_v2';
  static const String _kInjectMode = 'rtk_inject_mode_v2';
  static const String _kReceiverType = 'rtk_receiver_type_v2';
  static const String _kAutoConfigEnabled = 'rtk_autoconfig_enabled_v2';
  static const String _kRtcmMessageEnabled = 'rtk_rtcm_message_enabled_v2';
  static const String _kSurveyDur = 'rtk_survey_dur_v2';
  static const String _kSurveyAcc = 'rtk_survey_acc_v2';
  static const String _kAckRetry = 'rtk_autoconfig_ack_retry_v1';
  static const String _kAckTimeoutMs = 'rtk_autoconfig_ack_timeout_ms_v1';

  final StorageService _storage;
  RtkSettingsStore(this._storage);

  Future<void> init() => _storage.init();

  RtkSourceConfig loadSourceConfig() {
    final raw = _storage.getString(_kSourceConfig);
    if (raw == null || raw.isEmpty) {
      return const RtkSourceConfig(type: RtkDataSourceType.ntrip);
    }
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return RtkSourceConfig.fromJson(map);
    } catch (_) {
      return const RtkSourceConfig(type: RtkDataSourceType.ntrip);
    }
  }

  Future<void> saveSourceConfig(RtkSourceConfig value) async {
    await _storage.setString(_kSourceConfig, jsonEncode(value.toJson()));
  }

  RtkInjectMode loadInjectMode() {
    final raw = _storage.getString(_kInjectMode);
    return RtkInjectMode.values.firstWhere(
      (e) => e.name == raw,
      orElse: () => RtkInjectMode.gpsRtcmData,
    );
  }

  Future<void> saveInjectMode(RtkInjectMode mode) async {
    await _storage.setString(_kInjectMode, mode.name);
  }

  RtkReceiverType loadReceiverType() {
    final raw = _storage.getString(_kReceiverType);
    return RtkReceiverType.values.firstWhere(
      (e) => e.name == raw,
      orElse: () => RtkReceiverType.ublox,
    );
  }

  Future<void> saveReceiverType(RtkReceiverType type) async {
    await _storage.setString(_kReceiverType, type.name);
  }

  bool loadAutoConfigEnabled() => _storage.getBool(_kAutoConfigEnabled, false);
  Future<void> saveAutoConfigEnabled(bool value) =>
      _storage.setBool(_kAutoConfigEnabled, value);

  bool loadRtcmMessageEnabled() => _storage.getBool(_kRtcmMessageEnabled, true);
  Future<void> saveRtcmMessageEnabled(bool value) =>
      _storage.setBool(_kRtcmMessageEnabled, value);

  int loadSurveyDuration() => _storage.getInt(_kSurveyDur, 60);
  Future<void> saveSurveyDuration(int value) =>
      _storage.setInt(_kSurveyDur, value);

  double loadSurveyAccuracy() => _storage.getDouble(_kSurveyAcc, 2.0);
  Future<void> saveSurveyAccuracy(double value) =>
      _storage.setDouble(_kSurveyAcc, value);

  int loadAckRetryCount() => _storage.getInt(_kAckRetry, 2);
  Future<void> saveAckRetryCount(int value) =>
      _storage.setInt(_kAckRetry, value.clamp(0, 10));

  int loadAckTimeoutMs() => _storage.getInt(_kAckTimeoutMs, 1200);
  Future<void> saveAckTimeoutMs(int value) =>
      _storage.setInt(_kAckTimeoutMs, value.clamp(200, 10000));
}
