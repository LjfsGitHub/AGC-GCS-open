import 'dart:io';

import 'package:flutter/services.dart';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:open_file/open_file.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import 'package:agc_flutter/l10n/app_localizations.dart';

import '../providers/ai_feature_provider.dart';
import '../providers/telemetry_provider.dart';
import '../protocol/mavlink_command_builder.dart';
import '../services/ardupilot_log_pid/ardupilot_pid_log_extractor.dart';
import '../services/ardupilot_log_pid/ardupilot_pid_tune_models.dart';
import '../services/ardupilot_log_pid/ardupilot_pid_troubleshoot.dart';
import '../services/ardupilot_log_pid/ardupilot_pid_tune_pipeline.dart';
import '../services/connection_service.dart';
import '../services/storage_service.dart';
import '../theme/agc_tokens.dart';
import '../utils/custom_alert.dart';
import '../widgets/agc/agc_center_sheet.dart';
import '../widgets/ardupilot_pid_troubleshoot_charts.dart';
import '../utils/app_text.dart';

String _pidTuneTitle(BuildContext context) {
  return AppLocalizations.of(context)!.ardupilotPidTuneAnalysisTitle;
}

/// 飞行数据 → 日志 → PID tuning analysis（ArduPilot DataFlash）
class ArdupilotPidTuneAnalysisScreen extends StatefulWidget {
  const ArdupilotPidTuneAnalysisScreen({super.key, required this.logFile});

  final File logFile;

  @override
  State<ArdupilotPidTuneAnalysisScreen> createState() =>
      _ArdupilotPidTuneAnalysisScreenState();
}

class _ArdupilotPidTuneAnalysisScreenState
    extends State<ArdupilotPidTuneAnalysisScreen>
    with SingleTickerProviderStateMixin {
  static const String _kPrefFullParms = 'pid_tune_ai_send_full_parms';
  static const String _kPrefExtendedLog = 'pid_tune_ai_send_extended_log';

  late TabController _tabController;
  ArdupilotPidTuneAnalysisResult? _result;
  Object? _error;
  bool _loading = true;
  bool _reAnalyzing = false;
  bool _useAi = false;
  bool _sendFullParmsForAi = false;
  bool _sendExtendedLogForAi = false;
  bool _writingParams = false;
  ArdupilotPidExtractResult? _cachedExtract;

  /// 启发式评估阈值（仅 UI 提示，非硬诊断）。
  static const int _kPidEvalLowSamples = 400;
  static const double _kPidEvalHighBand = 0.10;
  static const double _kPidEvalRmsWarn = 8.0;
  static const double _kPidEvalRmsBad = 18.0;
  static const double _kPidEvalWorstRatio = 1.22;
  static const double _kPidEvalWorstMin = 5.0;
  static const double _kPidEvalPeakRatio = 3.5;
  static const double _kPidEvalPeakMin = 22.0;
  static const double _kPidEvalDomMinHz = 1.5;
  static const double _kPidEvalDomMaxHz = 48.0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final storage = StorageService();
    await storage.init();
    if (mounted) {
      setState(() {
        _sendFullParmsForAi = storage.getBool(_kPrefFullParms, false);
        _sendExtendedLogForAi = storage.getBool(_kPrefExtendedLog, false);
      });
    }
    await _loadInitialLocal();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  /// 首次进入：仅本地Rule与图表，不上传 AI。
  Future<void> _loadInitialLocal() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final out = await ArdupilotPidTunePipeline.run(
        widget.logFile,
        useAi: false,
        cachedExtract: null,
        includeFullParmsForAi: false,
        includeExtendedLogForAi: false,
      );
      if (mounted) {
        setState(() {
          _result = out.result;
          _cachedExtract = out.extract;
          _loading = false;
        });
      }
    } catch (e, st) {
      debugPrint('ArdupilotPidTuneAnalysis: $e\n$st');
      if (mounted) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  /// 用户点击「开始分析」或顶栏「Re-analyze」：按Current开关重新跑管线（可带 AI 与增强上下文）。
  Future<void> _runAnalysis() async {
    setState(() {
      _reAnalyzing = true;
      _error = null;
    });
    try {
      final out = await ArdupilotPidTunePipeline.run(
        widget.logFile,
        useAi: _useAi,
        cachedExtract: _cachedExtract,
        includeFullParmsForAi: _useAi && _sendFullParmsForAi,
        includeExtendedLogForAi: _useAi && _sendExtendedLogForAi,
      );
      if (mounted) {
        setState(() {
          _result = out.result;
          _cachedExtract = out.extract;
          _reAnalyzing = false;
        });
      }
    } catch (e, st) {
      debugPrint('ArdupilotPidTuneAnalysis: $e\n$st');
      if (mounted) {
        setState(() {
          _error = e;
          _reAnalyzing = false;
        });
      }
    }
  }

  Future<void> _showDataNotesSheet(
      BuildContext context, List<String> warnings) async {
    final scheme = Theme.of(context).colorScheme;
    await showAgcCenterSheet<void>(
      context: context,
      scrollable: false,
      builder: (ctx) {
        return SizedBox(
          height: agcCenterSheetMaxHeight(ctx),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              Text(
                AppLocalizations.of(context)!.ardupilotPidTuneDataNotes,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  color: Colors.orange.shade900,
                ),
              ),
              const SizedBox(height: 10),
              ...warnings.map(
                (w) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    '· $w',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.35,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _exportParam() async {
    final l10n = AppLocalizations.of(context)!;
    final r = _result;
    if (r == null || r.finalSuggestedPid.isEmpty) {
      CustomAlert.showError(context, l10n.pidNoSuggestedParametersForExport);
      return;
    }
    try {
      final dir = await getTemporaryDirectory();
      final name = 'pid_tune_${DateTime.now().millisecondsSinceEpoch}.param';
      final f = File('${dir.path}/$name');
      await f.writeAsString(r.toParamFileBody());
      await OpenFile.open(f.path);
      if (mounted) {
        CustomAlert.showSuccess(
            context, l10n.pidTemporaryFileCreatedAndOpenAttempted);
      }
    } catch (e) {
      if (mounted) {
        CustomAlert.showError(context, l10n.pidExportFailed('$e'));
      }
    }
  }

  bool get _canWriteToFc =>
      !_loading &&
      !_reAnalyzing &&
      !_writingParams &&
      _result != null &&
      _result!.finalSuggestedPid.isNotEmpty;

  /// 与飞控设置中写参逻辑一致：优先使用已缓存的 MAV Parameter类型，否则按名称/数值推断。
  int _resolveMavlinkParamType(
      String paramName, double paramValue, TelemetryProvider telemetry) {
    final existingType = telemetry.getParameterType(paramName);
    if (existingType != null && existingType > 0 && existingType <= 9) {
      return existingType;
    }
    var paramType = 9;
    if (paramName.contains('OSD1_')) {
      if (paramName.endsWith('_EN') ||
          paramName.endsWith('_X') ||
          paramName.endsWith('_Y')) {
        paramType = 2;
      } else if (paramValue == paramValue.roundToDouble()) {
        paramType = 2;
      }
    } else if (paramName.contains('_EN') || paramName.contains('_FUNCTION')) {
      paramType = 2;
    } else if (paramValue == paramValue.roundToDouble() &&
        paramValue.abs() < 32768) {
      paramType = 2;
    }
    return paramType;
  }

  Future<void> _saveParametersToEepromTwice() async {
    final conn = ConnectionService();
    if (!conn.isConnected || !mounted) return;
    final telemetry = context.read<TelemetryProvider>();
    final fc = telemetry.resolveMavlinkAutopilotCommandTarget();
    await MavlinkCommandBuilder.saveParametersToEeprom(conn, fc.$1, fc.$2);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    await MavlinkCommandBuilder.saveParametersToEeprom(conn, fc.$1, fc.$2);
  }

  Future<void> _promptWriteParamsToFc() async {
    final l10n = AppLocalizations.of(context)!;
    if (!_canWriteToFc) {
      CustomAlert.showError(context, l10n.pidNoWritableFinalSuggestions);
      return;
    }
    final telemetry = context.read<TelemetryProvider>();
    if (telemetry.isCrsfProtocol) {
      CustomAlert.showWarning(context, l10n.pidCrsfNotSupportParameterWrite);
      return;
    }
    if (!ConnectionService().isConnected) {
      CustomAlert.showError(
          context, l10n.pidFcNotConnectedConnectMavlinkFirst);
      return;
    }
    final entries = _result!.finalSuggestedPid.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final preview = entries
        .take(8)
        .map((e) => '${e.key}=${e.value.toStringAsFixed(5)}')
        .join('\n');
    final more =
        entries.length > 8 ? l10n.pidTotalItems(entries.length) : '';
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return AlertDialog(
          title: Text(l10n.pidConfirmWriteToFlightController),
          content: SingleChildScrollView(
            child: Text(
              l10n.pidWriteToFcRiskPrompt(entries.length, '$preview$more'),
              style: const TextStyle(height: 1.35),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l10n.cancel)),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.pidConfirmWrite),
            ),
          ],
        );
      },
    );
    if (ok != true || !mounted) return;
    await _writeParamsToFlightController(entries);
  }

  Future<void> _writeParamsToFlightController(
      List<MapEntry<String, double>> entries) async {
    final l10n = AppLocalizations.of(context)!;
    final telemetry = context.read<TelemetryProvider>();
    if (telemetry.isCrsfProtocol) {
      CustomAlert.showWarning(context, l10n.pidCrsfNotSupportParameterWrite);
      return;
    }
    final conn = ConnectionService();
    if (!conn.isConnected) {
      CustomAlert.showError(context, l10n.pidFcNotConnectedCannotWrite);
      return;
    }
    final fc = telemetry.resolveMavlinkAutopilotCommandTarget();
    final targetSystem = fc.$1;
    final targetComponent = fc.$2;

    setState(() => _writingParams = true);
    var okCount = 0;
    final failed = <String>[];
    try {
      for (final e in entries) {
        if (!mounted) break;
        final name = e.key;
        final rawVal = e.value;
        var paramType = _resolveMavlinkParamType(name, rawVal, telemetry);
        var valueToSend = rawVal;
        if (paramType >= 1 && paramType <= 6) {
          valueToSend = rawVal.roundToDouble();
        }
        final sent = await MavlinkCommandBuilder.setParam(
          conn,
          targetSystem,
          targetComponent,
          name,
          valueToSend,
          paramType,
        );
        if (sent) {
          okCount++;
          telemetry.updateParameter(name, valueToSend, paramType);
        } else {
          failed.add(name);
        }
        await Future<void>.delayed(const Duration(milliseconds: 55));
      }
      if (mounted && okCount > 0) {
        await _saveParametersToEepromTwice();
      }
    } finally {
      if (mounted) {
        setState(() => _writingParams = false);
      }
    }
    if (!mounted) return;
    if (failed.isEmpty) {
      CustomAlert.showSuccess(
          context,
          AppLocalizations.of(context)!
              .pidWriteSuccessAndSavedToFcStorage(okCount));
    } else {
      CustomAlert.showWarning(
        context,
        AppLocalizations.of(context)!.pidWritePartialFailure(
            okCount,
            failed.length,
            '${failed.take(6).join(", ")}${failed.length > 6 ? "…" : ""}'),
        duration: const Duration(seconds: 4),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final aiOn = context.watch<AIFeatureProvider>().isAiUnlocked;
    // 2026-11-30 G4-5：只订阅本页用到的两个 bool，遥测高频 notify 不再重建整页。
    final pidConnected = context.select<TelemetryProvider, bool>((p) => p.isConnected);
    final pidIsCrsf = context.select<TelemetryProvider, bool>((p) => p.isCrsfProtocol);
    final writeToFcReady = _canWriteToFc && pidConnected && !pidIsCrsf;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildCompactHeader(context, theme, scheme,
                aiOn: aiOn, writeToFcReady: writeToFcReady),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              '${AppLocalizations.of(context)!.loadFailed}: $_error',
                              style: TextStyle(color: scheme.error),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                      : _result == null
                          ? Center(
                              child: Text(
                                  AppLocalizations.of(context)!.pidNoData))
                          : Stack(
                              children: [
                                Column(
                                  children: [
                                    if (aiOn && _useAi)
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                            10, 4, 10, 0),
                                        child: Align(
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            AppLocalizations.of(context)!
                                                .ardupilotPidTuneAiPrivacyHint,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                                fontSize: AgcType.micro,
                                                height: 1.25,
                                                color: scheme.tertiary),
                                          ),
                                        ),
                                      ),
                                    if (_result!.warnings.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                            10, 4, 10, 4),
                                        child: Material(
                                          color: Colors.orange.shade50,
                                          borderRadius:
                                              BorderRadius.circular(AgcRadius.sm),
                                          child: InkWell(
                                            onTap: () => _showDataNotesSheet(
                                                context, _result!.warnings),
                                            borderRadius:
                                                BorderRadius.circular(AgcRadius.sm),
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 8),
                                              child: Row(
                                                children: [
                                                  Icon(Icons.info_outline,
                                                      size: 18,
                                                      color: Colors
                                                          .orange.shade800),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: Text(
                                                      AppLocalizations.of(
                                                              context)!
                                                          .ardupilotPidTuneDataNotesCountTap(
                                                              _result!.warnings
                                                                  .length),
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        fontSize: AgcType.bodySmall,
                                                        color: Colors
                                                            .orange.shade900,
                                                        height: 1.2,
                                                      ),
                                                    ),
                                                  ),
                                                  Icon(Icons.chevron_right,
                                                      size: 20,
                                                      color: Colors
                                                          .orange.shade800),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    Expanded(
                                      child: TabBarView(
                                        controller: _tabController,
                                        children: [
                                          _buildAxisTab(
                                            _result!.rollSeries,
                                            _result!.rollSpectrum,
                                            _result!.rollMetrics,
                                            attProxy: _result!.rateFromAttProxy,
                                          ),
                                          _buildAxisTab(
                                            _result!.pitchSeries,
                                            _result!.pitchSpectrum,
                                            _result!.pitchMetrics,
                                            attProxy: _result!.rateFromAttProxy,
                                          ),
                                          _buildAxisTab(
                                            _result!.yawSeries,
                                            _result!.yawSpectrum,
                                            _result!.yawMetrics,
                                            attProxy: _result!.rateFromAttProxy,
                                          ),
                                          _buildParamsTab(_result!),
                                          _buildTroubleshootTab(_result!),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                if (_reAnalyzing)
                                  Positioned.fill(
                                    child: ColoredBox(
                                      color: scheme.surface
                                          .withValues(alpha: 0.55),
                                      child: const Center(
                                          child: CircularProgressIndicator()),
                                    ),
                                  ),
                              ],
                            ),
            ),
          ],
        ),
      ),
    );
  }

  /// 基于 RATE 指标与日志规模的简要评估（启发式）。
  List<String> _collectPidLogEvalLines(
      AppLocalizations loc, ArdupilotPidTuneAnalysisResult r) {
    final lines = <String>[];
    final vehicle = r.isQuadplaneDualRatePid
        ? loc.ardupilotPidTuneEvalVehicleQuadplane
        : r.isCopter
            ? loc.ardupilotPidTuneEvalVehicleMulticopter
            : loc.ardupilotPidTuneEvalVehiclePlane;
    lines.add(loc.ardupilotPidTuneEvalVehicleLine(vehicle));
    final hz = r.rollMetrics.sampleHz;
    lines.add(loc.ardupilotPidTuneEvalRateSamples(
        '${r.rateSampleCount}', hz.toStringAsFixed(1)));
    lines.add(loc.ardupilotPidTuneEvalParmCount('${r.parmCount}'));
    if (r.rateSampleCount < _kPidEvalLowSamples) {
      lines.add(loc.ardupilotPidTuneEvalLowData);
    }
    final axesSorted = [r.rollMetrics, r.pitchMetrics, r.yawMetrics]
      ..sort((a, b) => b.rmsErrorDegS.compareTo(a.rmsErrorDegS));
    final worst = axesSorted.first;
    final second = axesSorted[1];
    if (worst.rmsErrorDegS >= _kPidEvalWorstMin &&
        (worst.rmsErrorDegS >= second.rmsErrorDegS * _kPidEvalWorstRatio ||
            second.rmsErrorDegS < 0.01)) {
      lines.add(loc.ardupilotPidTuneEvalAxisWorst(
          worst.axis, worst.rmsErrorDegS.toStringAsFixed(1)));
    }
    for (final m in [r.rollMetrics, r.pitchMetrics, r.yawMetrics]) {
      if (m.highBandEnergyRatio >= _kPidEvalHighBand) {
        lines.add(loc.ardupilotPidTuneEvalHighFreq(
            m.axis, (m.highBandEnergyRatio * 100).toStringAsFixed(0)));
      }
    }
    for (final m in [r.rollMetrics, r.pitchMetrics, r.yawMetrics]) {
      if (m.rmsErrorDegS >= _kPidEvalRmsBad) {
        lines.add(loc.ardupilotPidTuneEvalVeryLargeRms(
            m.axis, m.rmsErrorDegS.toStringAsFixed(1)));
      } else if (m.rmsErrorDegS >= _kPidEvalRmsWarn) {
        lines.add(loc.ardupilotPidTuneEvalLargeRms(
            m.axis, m.rmsErrorDegS.toStringAsFixed(1)));
      }
    }
    for (final m in [r.rollMetrics, r.pitchMetrics, r.yawMetrics]) {
      if (m.rmsErrorDegS < 0.5) continue;
      final pr = m.peakErrorDegS / m.rmsErrorDegS;
      if (m.peakErrorDegS >= _kPidEvalPeakMin && pr >= _kPidEvalPeakRatio) {
        lines.add(loc.ardupilotPidTuneEvalPeakSpike(
            m.axis, m.peakErrorDegS.toStringAsFixed(0), pr.toStringAsFixed(1)));
      }
    }
    var focus = r.rollMetrics;
    for (final m in [r.pitchMetrics, r.yawMetrics]) {
      if (m.rmsErrorDegS > focus.rmsErrorDegS) focus = m;
    }
    if (focus.rmsErrorDegS >= 4 &&
        focus.dominantHz >= _kPidEvalDomMinHz &&
        focus.dominantHz <= _kPidEvalDomMaxHz &&
        focus.highBandEnergyRatio < 0.12) {
      lines.add(loc.ardupilotPidTuneEvalDominant(
          focus.axis, focus.dominantHz.toStringAsFixed(1)));
    }
    return lines;
  }

  Widget _buildPidLogEvalCard(ColorScheme scheme, AppLocalizations loc,
      ArdupilotPidTuneAnalysisResult r) {
    final bullets = _collectPidLogEvalLines(loc, r);
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.insights_outlined, size: 20, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    loc.ardupilotPidTuneLogEvalTitle,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...bullets.map(
              (t) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '• $t',
                  style: TextStyle(
                      fontSize: AgcType.bodySmall, height: 1.35, color: scheme.onSurface),
                ),
              ),
            ),
            if (r.aiConfidence != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  loc.ardupilotPidTuneEvalAiConfidence(
                      '${(r.aiConfidence! * 100).toStringAsFixed(0)}%'),
                  style: TextStyle(
                      fontSize: AgcType.bodySmall,
                      color: scheme.tertiary,
                      fontWeight: FontWeight.w500),
                ),
              ),
            if (r.aiRawWarnings.isNotEmpty) ...[
              Text(
                loc.ardupilotPidTuneEvalAiWarningsTitle,
                style: TextStyle(
                    fontSize: AgcType.bodySmall,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant),
              ),
              ...r.aiRawWarnings.map(
                (w) => Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('• $w',
                      style: TextStyle(
                          fontSize: 11, color: scheme.onSurfaceVariant)),
                ),
              ),
            ],
            const SizedBox(height: 4),
            Text(
              loc.ardupilotPidTuneEvalFootnote,
              style: TextStyle(
                  fontSize: AgcType.micro, height: 1.3, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFinalVerdictCard(
    ColorScheme scheme,
    bool zh,
    PidTroubleshootReport report,
  ) {
    final wf = report.workflow!;
    final outcomeLabel = _outcomeLabel(wf.outcome, zh);
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: AgcStatus.warning.withValues(alpha: 0.14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AgcRadius.md),
        side: BorderSide(color: AgcStatus.warning.withValues(alpha: 0.45)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.gavel, size: 18, color: AgcStatus.warning),
                const SizedBox(width: 6),
                Text(
                  zh ? '最终结论' : 'Final verdict',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: AgcStatus.warning,
                  ),
                ),
                const Spacer(),
                if (outcomeLabel.isNotEmpty)
                  Text(
                    outcomeLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AgcStatus.warning,
                    ),
                  ),
                if (report.aiConfidence != null) ...[
                  const SizedBox(width: 8),
                  Text(
                    zh
                        ? '${AppText.ui('置信 ')}${(report.aiConfidence! * 100).toStringAsFixed(0)}${'%'}'
                        : '${(report.aiConfidence! * 100).toStringAsFixed(0)}%',
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            SelectableText(
              wf.verdictLine,
              style: TextStyle(
                fontSize: 15,
                height: 1.4,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
            if (wf.causalChain.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                zh ? '因果链' : 'Causal chain',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: AgcType.bodySmall,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              ...wf.causalChain.asMap().entries.map(
                (e) => Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    '${e.key + 1}. ${e.value}',
                    style: TextStyle(
                      fontSize: AgcType.bodySmall,
                      height: 1.35,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _outcomeLabel(String outcome, bool zh) {
    switch (outcome) {
      case 'crash':
        return zh ? '炸机' : 'Crash';
      case 'loss_of_control':
        return zh ? '失控' : 'Loss of control';
      case 'hard_landing':
        return zh ? '重着陆' : 'Hard landing';
      case 'oscillation':
        return zh ? '振荡' : 'Oscillation';
      case 'no_incident':
        return zh ? '未炸机' : 'No incident';
      case 'insufficient_data':
        return zh ? '证据不足仍裁定' : 'Thin evidence';
      default:
        return '';
    }
  }

  Widget _buildTroubleshootTab(ArdupilotPidTuneAnalysisResult r) {
    final scheme = Theme.of(context).colorScheme;
    final zh = Localizations.localeOf(context).languageCode.startsWith('zh');
    final report = ArdupilotPidTroubleshoot.build(r, zh: zh);
    Color verdictColor(PidTsVerdict v) {
      switch (v) {
        case PidTsVerdict.support:
          return AgcStatus.warning;
        case PidTsVerdict.weak:
          return scheme.tertiary;
        case PidTsVerdict.exclude:
          return AgcStatus.success;
      }
    }

    String verdictLabel(PidTsVerdict v) {
      switch (v) {
        case PidTsVerdict.support:
          return zh ? '支持' : 'Support';
        case PidTsVerdict.weak:
          return zh ? '弱支持' : 'Weak';
        case PidTsVerdict.exclude:
          return zh ? '排除' : 'Exclude';
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
      children: [
        Row(
          children: [
            Icon(Icons.troubleshoot, color: scheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                zh ? '问题排查' : 'Troubleshooting',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                  color: scheme.onSurface,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: () async {
                await Clipboard.setData(
                  ClipboardData(text: report.toPlainText(zh: zh)),
                );
                if (!mounted) return;
                CustomAlert.showSuccess(
                  context,
                  zh ? '排查报告已复制' : 'Report copied',
                );
              },
              icon: const Icon(Icons.copy, size: 16),
              label: Text(zh ? AppText.tr('复制报告', 'Copy report') : 'Copy'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (report.workflow != null &&
            report.workflow!.verdictLine.isNotEmpty)
          _buildFinalVerdictCard(scheme, zh, report)
        else
          Text(
            report.summary,
            style:
                TextStyle(fontSize: 13, height: 1.4, color: scheme.onSurface),
          ),
        const SizedBox(height: 12),
        ArdupilotPidTroubleshootCharts(result: r, report: report, zh: zh),
        if (report.workflow != null) ...[
          if (report.workflow!.overview.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              zh ? '飞行概况' : 'Overview',
              style: TextStyle(
                  fontWeight: FontWeight.w600, color: scheme.onSurface),
            ),
            const SizedBox(height: 4),
            SelectableText(
              report.workflow!.overview,
              style:
                  TextStyle(fontSize: 13, height: 1.4, color: scheme.onSurface),
            ),
          ],
          if (report.workflow!.timeline.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              zh ? '关键时间线' : 'Timeline',
              style: TextStyle(
                  fontWeight: FontWeight.w600, color: scheme.onSurface),
            ),
            const SizedBox(height: 4),
            ...report.workflow!.timeline.map(
              (t) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('• $t',
                    style: TextStyle(
                        fontSize: AgcType.bodySmall, height: 1.35, color: scheme.onSurface)),
              ),
            ),
          ],
          if (report.workflow!.mechanism.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              zh ? '机理说明' : 'Mechanism',
              style: TextStyle(
                  fontWeight: FontWeight.w600, color: scheme.primary),
            ),
            const SizedBox(height: 4),
            SelectableText(
              report.workflow!.mechanism,
              style:
                  TextStyle(fontSize: 13, height: 1.4, color: scheme.onSurface),
            ),
          ],
          if (report.workflow!.excluded.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              zh ? '已排除' : 'Excluded',
              style: TextStyle(
                  fontWeight: FontWeight.w600, color: scheme.onSurface),
            ),
            const SizedBox(height: 4),
            ...report.workflow!.excluded.map(
              (e) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('• $e',
                    style: TextStyle(
                        fontSize: AgcType.bodySmall, height: 1.35, color: scheme.onSurface)),
              ),
            ),
          ],
        ] else if (report.aiRationale != null &&
            report.aiRationale!.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            zh
                ? '${AppText.ui('AI 结论')}${report.aiConfidence == null ? '' : '（置信 ${(report.aiConfidence! * 100).toStringAsFixed(0)}%）'}'
                : 'AI notes${report.aiConfidence == null ? '' : ' (${(report.aiConfidence! * 100).toStringAsFixed(0)}%)'}',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: scheme.primary,
            ),
          ),
          const SizedBox(height: 4),
          SelectableText(
            report.aiRationale!,
            style: TextStyle(fontSize: 13, height: 1.4, color: scheme.onSurface),
          ),
        ],
        const SizedBox(height: 14),
        Text(
          zh ? '假设矩阵' : 'Hypothesis matrix',
          style: TextStyle(fontWeight: FontWeight.w600, color: scheme.onSurface),
        ),
        const SizedBox(height: 8),
        ...report.items.map(
          (it) => Card(
            margin: const EdgeInsets.only(bottom: 8),
            elevation: 0,
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: verdictColor(it.verdict).withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(AgcRadius.pill),
                        ),
                        child: Text(
                          verdictLabel(it.verdict),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: verdictColor(it.verdict),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          it.title,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(it.evidence,
                      style: TextStyle(
                          fontSize: AgcType.bodySmall, height: 1.35, color: scheme.onSurface)),
                  const SizedBox(height: 4),
                  Text(
                    it.action,
                    style: TextStyle(
                        fontSize: AgcType.bodySmall, height: 1.35, color: scheme.primary),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (report.nextChecks.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            zh ? '建议检查' : 'Next checks',
            style:
                TextStyle(fontWeight: FontWeight.w600, color: scheme.onSurface),
          ),
          const SizedBox(height: 6),
          ...report.nextChecks.map(
            (c) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('• $c',
                  style: TextStyle(
                      fontSize: AgcType.bodySmall, height: 1.35, color: scheme.onSurface)),
            ),
          ),
        ],
        if (report.paramDeltas.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            zh ? '建议改动的参数' : 'Suggested parameter changes',
            style:
                TextStyle(fontWeight: FontWeight.w600, color: scheme.onSurface),
          ),
          const SizedBox(height: 6),
          ...report.paramDeltas.map(
            (d) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '${d.name}: ${d.from.toStringAsFixed(5)} → ${d.to.toStringAsFixed(5)} (${d.pct >= 0 ? '+' : ''}${d.pct.toStringAsFixed(1)}%)',
                style: TextStyle(fontSize: AgcType.bodySmall, color: scheme.onSurface),
              ),
            ),
          ),
        ],
        if (report.dataWarnings.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            zh ? '数据备注' : 'Data notes',
            style: TextStyle(
                fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant),
          ),
          ...report.dataWarnings.map(
            (w) => Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('• $w',
                  style: TextStyle(
                      fontSize: AgcType.bodySmall, color: scheme.onSurfaceVariant)),
            ),
          ),
        ],
        if (report.localItems.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            zh ? '本地规则对照' : 'Local rule cross-check',
            style: TextStyle(
                fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 6),
          ...report.localItems.map(
            (it) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '• [${verdictLabel(it.verdict)}] ${it.title}',
                style: TextStyle(
                    fontSize: AgcType.bodySmall, height: 1.35, color: scheme.onSurfaceVariant),
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Text(
          zh
              ? AppText.ui('打开「使用 AI」再点开始分析，腾讯元器会按工作流（概况→假设矩阵→结论）出图。图表与结论不替代飞控手册。')
              : 'Enable Use AI and run analysis. The Tencent agent follows overview → matrix → conclusion and fills the charts. This is not a substitute for the vehicle manual.',
          style: TextStyle(fontSize: 11, height: 1.35, color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }

  Widget _buildAnalysisControlStrip(
      BuildContext context, ColorScheme scheme, bool aiOn) {
    if (_loading) return const SizedBox.shrink();
    final loc = AppLocalizations.of(context)!;
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final narrowAi = w < 560;
        return Material(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                FilledButton.tonalIcon(
                  onPressed: (_loading || _reAnalyzing) ? null : _runAnalysis,
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: Text(loc.ardupilotPidTuneStartAnalysis,
                      style: const TextStyle(fontSize: 13)),
                ),
                const SizedBox(width: 6),
                if (narrowAi)
                  TextButton(
                    onPressed: _reAnalyzing
                        ? null
                        : () => _showAiOptionsBottomSheet(context, scheme),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      loc.ardupilotPidTuneAdvancedAiTitle,
                      style: TextStyle(fontSize: 13, color: scheme.primary),
                    ),
                  )
                else
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _compactAiSwitch(
                            context,
                            scheme,
                            label: loc.ardupilotPidTuneUseAi,
                            tooltip:
                                '${loc.ardupilotPidTuneUseAi}\n${loc.ardupilotPidTuneAiPrivacyHint}',
                            value: _useAi,
                            onChanged: _reAnalyzing
                                ? null
                                : (v) {
                                    if (v && !aiOn) {
                                      CustomAlert.showError(
                                        context,
                                        loc.pidAiEnableRequiredHint,
                                      );
                                      return;
                                    }
                                    setState(() => _useAi = v);
                                  },
                          ),
                          const SizedBox(width: 10),
                          _compactAiSwitch(
                            context,
                            scheme,
                            label: loc.ardupilotPidTuneSendFullParms,
                            tooltip: loc.ardupilotPidTuneFullParmsSubtitle,
                            value: _sendFullParmsForAi,
                            onChanged: (!aiOn || !_useAi || _reAnalyzing)
                                ? null
                                : (v) async {
                                    final s = StorageService();
                                    await s.init();
                                    await s.setBool(_kPrefFullParms, v);
                                    if (mounted) {
                                      setState(() => _sendFullParmsForAi = v);
                                    }
                                  },
                          ),
                          const SizedBox(width: 10),
                          _compactAiSwitch(
                            context,
                            scheme,
                            label: loc.ardupilotPidTuneSendExtendedLog,
                            tooltip: loc.ardupilotPidTuneExtendedLogSubtitle,
                            value: _sendExtendedLogForAi,
                            onChanged: (!aiOn || !_useAi || _reAnalyzing)
                                ? null
                                : (v) async {
                                    final s = StorageService();
                                    await s.init();
                                    await s.setBool(_kPrefExtendedLog, v);
                                    if (mounted) {
                                      setState(() => _sendExtendedLogForAi = v);
                                    }
                                  },
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// 宽屏横向：短标题 + 开关，完整说明用 Tooltip。
  Widget _compactAiSwitch(
    BuildContext context,
    ColorScheme scheme, {
    required String label,
    required String tooltip,
    required bool value,
    required void Function(bool)? onChanged,
  }) {
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 400),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 100),
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: TextStyle(
                  fontSize: 11, height: 1.05, color: scheme.onSurface),
            ),
          ),
          Transform.scale(
            scale: 0.82,
            child: Switch.adaptive(
              value: value,
              onChanged: onChanged,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showAiOptionsBottomSheet(
      BuildContext context, ColorScheme scheme) async {
    final loc = AppLocalizations.of(context)!;
    await showAgcCenterSheet<void>(
      context: context,
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: StatefulBuilder(
            builder: (context, setModal) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    loc.ardupilotPidTuneAdvancedAiTitle,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ListenableBuilder(
                    listenable: context.read<AIFeatureProvider>(),
                    builder: (context, _) {
                      final unlocked =
                          context.read<AIFeatureProvider>().isAiUnlocked;
                      if (unlocked) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(
                          loc.pidAiPreviewHint,
                          style: TextStyle(
                              fontSize: AgcType.bodySmall,
                              height: 1.35,
                              color: scheme.tertiary),
                        ),
                      );
                    },
                  ),
                  SwitchListTile.adaptive(
                    dense: true,
                    title: Text(loc.ardupilotPidTuneUseAi),
                    value: _useAi,
                    onChanged: _reAnalyzing
                        ? null
                        : (v) {
                            if (v &&
                                !context
                                    .read<AIFeatureProvider>()
                                    .isAiUnlocked) {
                              CustomAlert.showError(
                                context,
                                loc.pidAiEnableRequiredHint,
                              );
                              return;
                            }
                            setState(() => _useAi = v);
                            setModal(() {});
                          },
                  ),
                  SwitchListTile.adaptive(
                    dense: true,
                    title: Text(loc.ardupilotPidTuneSendFullParms),
                    subtitle: Text(
                      loc.ardupilotPidTuneFullParmsSubtitle,
                      style: TextStyle(
                          fontSize: 11, color: scheme.onSurfaceVariant),
                    ),
                    value: _sendFullParmsForAi,
                    onChanged:
                        (!context.read<AIFeatureProvider>().isAiUnlocked ||
                                !_useAi ||
                                _reAnalyzing)
                            ? null
                            : (v) async {
                                final s = StorageService();
                                await s.init();
                                await s.setBool(_kPrefFullParms, v);
                                if (mounted) {
                                  setState(() => _sendFullParmsForAi = v);
                                  setModal(() {});
                                }
                              },
                  ),
                  SwitchListTile.adaptive(
                    dense: true,
                    title: Text(loc.ardupilotPidTuneSendExtendedLog),
                    subtitle: Text(
                      loc.ardupilotPidTuneExtendedLogSubtitle,
                      style: TextStyle(
                          fontSize: 11, color: scheme.onSurfaceVariant),
                    ),
                    value: _sendExtendedLogForAi,
                    onChanged:
                        (!context.read<AIFeatureProvider>().isAiUnlocked ||
                                !_useAi ||
                                _reAnalyzing)
                            ? null
                            : (v) async {
                                final s = StorageService();
                                await s.init();
                                await s.setBool(_kPrefExtendedLog, v);
                                if (mounted) {
                                  setState(() => _sendExtendedLogForAi = v);
                                  setModal(() {});
                                }
                              },
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  /// 略低于默认 TabBar，在保留可读性的前提下为图表多留垂直空间。
  static const double _kTabBarHeight = 34;

  Widget _buildCompactHeader(
    BuildContext context,
    ThemeData theme,
    ColorScheme scheme, {
    required bool aiOn,
    required bool writeToFcReady,
  }) {
    final narrow = MediaQuery.sizeOf(context).width < 520;
    final loc = AppLocalizations.of(context)!;

    Future<void> openMoreSheet() async {
      await showAgcCenterSheet<void>(
        context: context,
        builder: (ctx) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.refresh),
                title: Text(loc.ardupilotPidTuneReanalyze),
                enabled: !_loading && !_reAnalyzing && !_writingParams,
                onTap: () {
                  Navigator.pop(ctx);
                  _runAnalysis();
                },
              ),
              ListTile(
                leading: const Icon(Icons.save_alt),
                title: Text(loc.ardupilotPidTuneExportParam),
                enabled: !_loading && !_reAnalyzing && !_writingParams,
                onTap: () {
                  Navigator.pop(ctx);
                  _exportParam();
                },
              ),
              ListTile(
                leading: const Icon(Icons.cloud_upload_outlined),
                title: Text(loc.pidWriteToFc),
                enabled: writeToFcReady,
                onTap: () {
                  Navigator.pop(ctx);
                  _promptWriteParamsToFc();
                },
              ),
            ],
          );
        },
      );
    }

    return Material(
      color: scheme.surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 44,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(Icons.arrow_back),
                    tooltip:
                        MaterialLocalizations.of(context).backButtonTooltip,
                    style: IconButton.styleFrom(
                      foregroundColor: scheme.onSurface,
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      _pidTuneTitle(context),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  Tooltip(
                    message: AppLocalizations.of(context)!
                        .ardupilotPidTuneDisclaimer,
                    triggerMode: TooltipTriggerMode.longPress,
                    child: IconButton(
                      onPressed: () {},
                      icon: Icon(Icons.info_outline,
                          color: scheme.onSurfaceVariant, size: 21),
                      style: IconButton.styleFrom(
                        foregroundColor: scheme.onSurfaceVariant,
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ),
                  if (!narrow) ...[
                    IconButton(
                      onPressed: (_loading || _reAnalyzing || _writingParams)
                          ? null
                          : _runAnalysis,
                      icon: const Icon(Icons.refresh),
                      tooltip: loc.ardupilotPidTuneReanalyze,
                      style: IconButton.styleFrom(
                        foregroundColor: scheme.onSurface,
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                    IconButton(
                      onPressed: (_loading || _reAnalyzing || _writingParams)
                          ? null
                          : _exportParam,
                      icon: const Icon(Icons.save_alt),
                      tooltip: loc.ardupilotPidTuneExportParam,
                      style: IconButton.styleFrom(
                        foregroundColor: scheme.onSurface,
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                    IconButton(
                      onPressed: (!writeToFcReady || _writingParams)
                          ? null
                          : _promptWriteParamsToFc,
                      tooltip: loc.pidWriteToFc,
                      style: IconButton.styleFrom(
                        foregroundColor: scheme.onSurface,
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: _writingParams
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.cloud_upload_outlined),
                    ),
                  ] else
                    IconButton(
                      onPressed: openMoreSheet,
                      icon: const Icon(Icons.more_horiz),
                      tooltip: loc.pidMore,
                      style: IconButton.styleFrom(
                        foregroundColor: scheme.onSurface,
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                ],
              ),
            ),
          ),
          Divider(
              height: 1,
              thickness: 1,
              color: scheme.outlineVariant.withValues(alpha: 0.35)),
          _buildAnalysisControlStrip(context, scheme, aiOn),
          Divider(
              height: 1,
              thickness: 1,
              color: scheme.outlineVariant.withValues(alpha: 0.35)),
          SizedBox(
            height: _kTabBarHeight,
            child: TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              padding: const EdgeInsets.symmetric(horizontal: 2),
              indicatorSize: TabBarIndicatorSize.label,
              indicatorWeight: 2,
              labelPadding: const EdgeInsets.symmetric(horizontal: 8),
              labelStyle: theme.textTheme.labelLarge?.copyWith(
                fontSize: AgcType.bodySmall,
                fontWeight: FontWeight.w600,
              ),
              unselectedLabelStyle: theme.textTheme.labelLarge?.copyWith(
                fontSize: AgcType.bodySmall,
                fontWeight: FontWeight.normal,
              ),
              labelColor: scheme.primary,
              unselectedLabelColor: scheme.onSurfaceVariant,
              indicatorColor: scheme.primary,
              dividerColor: Colors.transparent,
              tabs: [
                Tab(text: loc.roll),
                Tab(text: loc.pitch),
                Tab(text: loc.yaw),
                Tab(text: loc.ardupilotPidTuneResultsTab),
                Tab(
                  text: Localizations.localeOf(context)
                          .languageCode
                          .startsWith('zh')
                      ? AppText.ui('问题排查')
                      : 'Troubleshoot',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAxisTab(
    ArdupilotPidAxisSeries series,
    ArdupilotPidSpectrum spec,
    ArdupilotPidAxisMetrics m, {
    bool attProxy = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final loc = AppLocalizations.of(context)!;
    final mq = MediaQuery.sizeOf(context);
    final shortScreen = mq.height < 560;
    final wideLayout = mq.width >= 900;
    final timeChartH = wideLayout
        ? (mq.height * 0.42).clamp(220.0, 420.0)
        : (mq.height * (shortScreen ? 0.19 : 0.21)).clamp(150.0, 248.0);
    final specChartH = wideLayout
        ? timeChartH
        : (mq.height * (shortScreen ? 0.16 : 0.17)).clamp(128.0, 210.0);
    final pad = mq.width < 400 ? 8.0 : (mq.width < 900 ? 10.0 : 16.0);

    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          loc.pidAxisSummary(m.rmsErrorDegS.toStringAsFixed(2),
              m.dominantHz.toStringAsFixed(1),
              (m.highBandEnergyRatio * 100).toStringAsFixed(0)),
          maxLines: wideLayout ? 1 : 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: mq.width < 400 ? 11 : 12),
        ),
        if (attProxy)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              loc.pidCurveApproximationHint,
              maxLines: wideLayout ? 1 : 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: scheme.tertiary, fontSize: AgcType.micro, height: 1.25),
            ),
          ),
      ],
    );

    final timeChart = SizedBox(
      height: timeChartH,
      child: series.timeS.isEmpty
          ? Center(child: Text(loc.pidNoTimeDomainData))
          : LineChart(_timeChartData(series, scheme)),
    );

    Widget buildSpectrumChart({required bool expandVertically}) {
      final chart = spec.frequenciesHz.isEmpty
          ? Center(child: Text(loc.pidNoFrequencyDomainData))
          : LineChart(_spectrumChartData(spec, scheme));
      if (expandVertically) {
        return Expanded(child: chart);
      }
      return SizedBox(height: specChartH, child: chart);
    }

    final spectrumBlockWide = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          loc.pidErrorPowerSpectrumRelative,
          style: TextStyle(
              color: scheme.onSurface,
              fontWeight: FontWeight.w600,
              fontSize: mq.width < 400 ? 13 : 14),
        ),
        SizedBox(height: shortScreen ? 6 : 8),
        buildSpectrumChart(expandVertically: true),
      ],
    );

    final spectrumBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          loc.pidErrorPowerSpectrumRelative,
          style: TextStyle(
              color: scheme.onSurface,
              fontWeight: FontWeight.w600,
              fontSize: mq.width < 400 ? 13 : 14),
        ),
        SizedBox(height: shortScreen ? 6 : 8),
        buildSpectrumChart(expandVertically: false),
      ],
    );

    return ListView(
      padding: EdgeInsets.fromLTRB(pad, pad, pad, pad + 8),
      children: [
        summary,
        SizedBox(height: shortScreen ? 6 : 8),
        if (wideLayout)
          SizedBox(
            height: timeChartH,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: timeChart),
                const SizedBox(width: 16),
                Expanded(child: spectrumBlockWide),
              ],
            ),
          )
        else ...[
          timeChart,
          SizedBox(height: shortScreen ? 10 : 14),
          spectrumBlock,
        ],
      ],
    );
  }

  LineChartData _timeChartData(ArdupilotPidAxisSeries s, ColorScheme scheme) {
    List<FlSpot> spots(List<double> y) {
      final out = <FlSpot>[];
      for (var i = 0; i < y.length && i < s.timeS.length; i++) {
        out.add(FlSpot(s.timeS[i], y[i]));
      }
      return out;
    }

    return LineChartData(
      gridData: const FlGridData(show: true, drawVerticalLine: false),
      titlesData: FlTitlesData(
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 22,
            getTitlesWidget: (v, _) => Text(
                '${v.toStringAsFixed(0)}${AppLocalizations.of(context)!.secondsUnit}',
                style: TextStyle(fontSize: 9, color: scheme.onSurfaceVariant)),
          ),
        ),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 36,
            getTitlesWidget: (v, _) => Text(v.toStringAsFixed(0),
                style: TextStyle(fontSize: 9, color: scheme.onSurfaceVariant)),
          ),
        ),
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles:
            const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      ),
      borderData: FlBorderData(show: true),
      lineBarsData: [
        LineChartBarData(
          spots: spots(s.target),
          isCurved: false,
          color: AgcStatus.info,
          barWidth: 1.2,
          dotData: const FlDotData(show: false),
        ),
        LineChartBarData(
          spots: spots(s.actual),
          isCurved: false,
          color: AgcStatus.warning,
          barWidth: 1.2,
          dotData: const FlDotData(show: false),
        ),
        LineChartBarData(
          spots: spots(s.error),
          isCurved: false,
          color: AgcStatus.success,
          barWidth: 1,
          dotData: const FlDotData(show: false),
        ),
      ],
    );
  }

  LineChartData _spectrumChartData(
      ArdupilotPidSpectrum spec, ColorScheme scheme) {
    final spots = <FlSpot>[];
    for (var i = 1; i < spec.frequenciesHz.length; i++) {
      spots.add(FlSpot(spec.frequenciesHz[i], spec.magnitudes[i]));
    }
    return LineChartData(
      gridData: const FlGridData(show: true, drawVerticalLine: false),
      titlesData: FlTitlesData(
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 22,
            getTitlesWidget: (v, _) => Text(
                '${v.toStringAsFixed(0)}${AppLocalizations.of(context)!.pidHertzUnit}',
                style: TextStyle(fontSize: 9, color: scheme.onSurfaceVariant)),
          ),
        ),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 32,
            getTitlesWidget: (v, _) => Text(v.toStringAsFixed(2),
                style: TextStyle(fontSize: 8, color: scheme.onSurfaceVariant)),
          ),
        ),
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles:
            const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      ),
      borderData: FlBorderData(show: true),
      lineBarsData: [
        LineChartBarData(
          spots: spots,
          isCurved: false,
          color: AgcSpaceColors.orbitalPurple,
          barWidth: 1.2,
          dotData: const FlDotData(show: false),
        ),
      ],
    );
  }

  Widget _buildParamsTab(ArdupilotPidTuneAnalysisResult r) {
    final scheme = Theme.of(context).colorScheme;
    final loc = AppLocalizations.of(context)!;
    final qp = r.quadplanePidTables;
    final wide = MediaQuery.sizeOf(context).width >= 1100;

    final evalCard = _buildPidLogEvalCard(scheme, loc, r);
    final tables = <Widget>[
      if (r.mergeNotes.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(r.mergeNotes,
              style: TextStyle(color: scheme.primary, fontSize: 13)),
        ),
      if (r.aiRationale != null && r.aiRationale!.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: SelectableText('${loc.pidAiNotes}: ${r.aiRationale}',
              style: const TextStyle(fontSize: AgcType.bodySmall)),
        ),
      Text(loc.pidLegendText,
          style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant)),
      const SizedBox(height: 12),
      if (qp != null) ...[
        _buildPidSubsetTable(
          scheme,
          title: loc.pidFixedWingRateLoopTitle,
          current: qp.currentPlane,
          rule: qp.rulePlane,
          finalMap: qp.finalPlane,
        ),
        _buildPidSubsetTable(
          scheme,
          title: loc.pidVtolQModeTitle,
          current: qp.currentQ,
          rule: qp.ruleQ,
          finalMap: qp.finalQ,
        ),
      ] else
        _buildPidSubsetTable(
          scheme,
          title: loc.ardupilotPidTunePidCompareSection,
          current: r.currentPidSubset,
          rule: r.ruleSuggestedPid,
          finalMap: r.finalSuggestedPid,
        ),
      if (r.warnings.isNotEmpty) ...[
        const SizedBox(height: 16),
        Text(
          loc.ardupilotPidTuneParseWarningsTitle,
          style: TextStyle(color: scheme.error, fontWeight: FontWeight.bold),
        ),
        ...r.warnings.map((w) => Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('• $w',
                  style: TextStyle(
                      color: scheme.onSurfaceVariant, fontSize: AgcType.bodySmall)),
            )),
      ],
    ];

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 4, child: evalCard),
              const SizedBox(width: 16),
              Expanded(flex: 6, child: Column(children: tables)),
            ],
          )
        else ...[
          evalCard,
          const SizedBox(height: 12),
          ...tables,
        ],
      ],
    );
  }

  Widget _buildPidSubsetTable(
    ColorScheme scheme, {
    required String title,
    required Map<String, double> current,
    required Map<String, double> rule,
    required Map<String, double> finalMap,
    bool hideSectionTitle = false,
  }) {
    final loc = AppLocalizations.of(context)!;
    final keySet = <String>{
      ...current.keys,
      ...rule.keys,
      ...finalMap.keys,
    };
    final keys = keySet.toList()..sort();
    if (keys.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Text(
          hideSectionTitle
              ? loc.pidNoParametersToDisplay
              : loc.pidNoParametersToDisplayInSection(title),
          style: TextStyle(fontSize: AgcType.bodySmall, color: scheme.onSurfaceVariant),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!hideSectionTitle) ...[
          Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
        ],
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columns: [
              DataColumn(label: Text(loc.parameterName)),
              DataColumn(label: Text(loc.ardupilotPidTuneCurrentValue)),
              DataColumn(label: Text(loc.pidRuleSuggestion)),
              DataColumn(label: Text(loc.pidFinalSuggestion)),
              DataColumn(label: Text(loc.ardupilotPidTuneChangePercent)),
            ],
            rows: keys.map((k) {
              final cur = current[k];
              final ru = rule[k];
              final finVal = finalMap[k] ?? ru ?? 0.0;
              final c = cur ?? finVal;
              final ch = c != 0 ? ((finVal - c) / c * 100) : 0.0;
              return DataRow(
                cells: [
                  DataCell(Text(k, style: const TextStyle(fontSize: 11))),
                  DataCell(Text(cur?.toStringAsFixed(5) ?? '-',
                      style: const TextStyle(fontSize: 11))),
                  DataCell(Text(ru?.toStringAsFixed(5) ?? '-',
                      style: const TextStyle(fontSize: 11))),
                  DataCell(Text(finVal.toStringAsFixed(5),
                      style: const TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w600))),
                  DataCell(Text('${ch.toStringAsFixed(1)}%',
                      style: const TextStyle(fontSize: 11))),
                ],
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}
