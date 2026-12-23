import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../providers/telemetry_provider.dart';
import '../../services/storage_service.dart';
import 'uom_client.dart';
import 'uom_config.dart';
import 'uom_flight_checklist.dart';
import 'uom_packet_encoder.dart';
import 'uom_report_export_service.dart';
import 'uom_report_scheduler.dart';
import 'uom_retry_queue.dart';
import 'uom_rid_mapper.dart';
import 'uom_runtime_state.dart';
import 'uom_sm3_signer.dart';
import 'uom_testcase_profile.dart';
import '../../utils/app_text.dart';

class UomReportController extends ChangeNotifier {
  final StorageService _storageService = StorageService();
  UomConfig _config = UomConfig.defaultValue();
  UomTestcaseProfile _testcaseProfile = UomTestcaseProfile.defaultValue();
  UomRuntimeState _runtime = UomRuntimeState.initial();
  final UomReportExportService _exportService = UomReportExportService();
  bool _initialized = false;
  TelemetryProvider? _telemetryProvider;
  UomReportScheduler? _scheduler;

  UomConfig get config => _config;
  UomTestcaseProfile get testcaseProfile => _testcaseProfile;
  UomRuntimeState get runtime => _runtime;
  bool get isInitialized => _initialized;
  String get flightChecklistMarkdownPreview => UomFlightChecklist.toMarkdown();

  Future<void> init() async {
    if (_initialized) return;
    await _storageService.init();
    _config = _storageService.loadUomConfig();
    _testcaseProfile = _storageService.loadUomTestcaseProfile();
    _initialized = true;
    notifyListeners();
  }

  void bindTelemetry(TelemetryProvider provider) {
    if (identical(_telemetryProvider, provider)) return;
    _telemetryProvider = provider;
    _ensureScheduler();
  }

  Future<void> saveConfig(UomConfig config) async {
    _config = config;
    await _storageService.saveUomConfig(config);
    notifyListeners();
  }

  Future<void> saveTestcaseProfile(UomTestcaseProfile profile) async {
    _testcaseProfile = profile;
    await _storageService.saveUomTestcaseProfile(profile);
    notifyListeners();
  }

  Future<bool> startReporting() async {
    await init();
    _ensureScheduler();
    if (_scheduler == null || !_config.isValid) {
      _runtime = _runtime.copyWith(lastError: AppText.ui('UOM配置未完成或遥测未初始化'));
      notifyListeners();
      return false;
    }
    await _scheduler!.start(_config, _onRuntimeUpdate);
    return true;
  }

  Future<void> stopReporting() async {
    await _scheduler?.stop();
    _runtime = _runtime.copyWith(isRunning: false);
    notifyListeners();
  }

  Future<String?> exportJointReportJson() async {
    await init();
    try {
      final path = await _exportService.exportJson(
        config: _config,
        profile: _testcaseProfile,
        runtime: _runtime,
      );
      _runtime = _runtime.copyWith(lastReportPath: path);
      notifyListeners();
      return path;
    } catch (_) {
      return null;
    }
  }

  Future<String?> exportJointReportMarkdown() async {
    await init();
    try {
      final path = await _exportService.exportMarkdown(
        config: _config,
        profile: _testcaseProfile,
        runtime: _runtime,
      );
      _runtime = _runtime.copyWith(lastReportPath: path);
      notifyListeners();
      return path;
    } catch (_) {
      return null;
    }
  }

  Future<String?> exportFlightChecklistMarkdown() async {
    try {
      final path = await _exportService.exportChecklistMarkdown();
      _runtime = _runtime.copyWith(lastReportPath: path);
      notifyListeners();
      return path;
    } catch (_) {
      return null;
    }
  }

  void _onRuntimeUpdate(UomRuntimeState state) {
    _runtime = state;
    notifyListeners();
  }

  void _ensureScheduler() {
    if (_scheduler != null || _telemetryProvider == null) return;
    _scheduler = UomReportScheduler(
      telemetryProvider: _telemetryProvider!,
      client: UomClient(),
      mapper: UomRidMapper(),
      encoder: UomPacketEncoder(),
      signer: UomSm3Signer(),
      queue: UomRetryQueue(_storageService),
    );
  }

  @override
  void dispose() {
    unawaited(_scheduler?.stop());
    super.dispose();
  }
}
