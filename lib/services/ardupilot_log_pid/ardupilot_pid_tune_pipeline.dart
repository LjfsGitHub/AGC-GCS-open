import 'dart:io';

import 'ardupilot_pid_ai_parm_whitelist.dart';
import 'ardupilot_pid_ai_tune_service.dart';
import 'ardupilot_pid_log_extractor.dart';
import 'ardupilot_pid_response_analyzer.dart';
import 'ardupilot_pid_rule_engine.dart';
import 'ardupilot_pid_tune_models.dart';
import '../../utils/app_text.dart';

/// [result] 为分析 UI 数据；[extract] 供缓存以避免重复全文件扫描（扩展日志需另扫）。
typedef ArdupilotPidTuneRunOutcome = ({
  ArdupilotPidTuneAnalysisResult result,
  ArdupilotPidExtractResult extract,
});

/// 一键：解析日志 → 指标 → 规则 →（可选）AI 融合
class ArdupilotPidTunePipeline {
  ArdupilotPidTunePipeline._();

  static Future<ArdupilotPidExtractResult> _resolveExtract(
    File binFile, {
    required ArdupilotPidExtractResult? cachedExtract,
    required bool includeExtendedLogForAi,
  }) async {
    final needFresh = cachedExtract == null ||
        (includeExtendedLogForAi &&
            (cachedExtract.flightContextSummary == null ||
                cachedExtract.flightContextSummary!.isEmpty));
    if (!needFresh) {
      return cachedExtract;
    }
    return ArdupilotPidLogExtractor.extractFromFile(
      binFile,
      collectFlightContext: includeExtendedLogForAi,
    );
  }

  static Map<String, double> _planeFinalFromMerged(Map<String, double> merged) {
    final o = <String, double>{};
    for (final e in merged.entries) {
      final k = e.key;
      if (k.startsWith('RLL_RATE_') ||
          k.startsWith('PTCH_RATE_') ||
          k.startsWith('YAW_RATE_')) {
        o[k] = e.value;
      }
    }
    return o;
  }

  static Map<String, double> _qFinalFromMerged(Map<String, double> merged) {
    final o = <String, double>{};
    for (final e in merged.entries) {
      if (e.key.startsWith('Q_A_RAT_')) {
        o[e.key] = e.value;
      }
    }
    return o;
  }

  /// [useAi] 为 true 时将请求云端（需登录 token）；[cachedExtract] 可省略二次 PARM/RATE 扫描。
  /// [includeFullParmsForAi] / [includeExtendedLogForAi] 仅在 [useAi] 为 true 时生效。
  static Future<ArdupilotPidTuneRunOutcome> run(
    File binFile, {
    bool useAi = false,
    ArdupilotPidExtractResult? cachedExtract,
    bool includeFullParmsForAi = false,
    bool includeExtendedLogForAi = false,
  }) async {
    final ext = await _resolveExtract(
      binFile,
      cachedExtract: cachedExtract,
      includeExtendedLogForAi: includeExtendedLogForAi,
    );
    final mid = ArdupilotPidResponseAnalyzer.buildIntermediate(ext);
    if (mid == null) {
      return (
        result: _composeWithoutIntermediate(ext),
        extract: ext,
      );
    }

    if (ext.isQuadplaneDualRatePid) {
      final r = await _runQuadplane(
        ext,
        mid,
        useAi: useAi,
        includeFullParmsForAi: includeFullParmsForAi,
        includeExtendedLogForAi: includeExtendedLogForAi,
      );
      return (result: r, extract: ext);
    }

    final rule = ArdupilotPidRuleEngine.suggest(ext, mid);
    final current = ArdupilotPidResponseAnalyzer.pidSubsetFromParms(
        ext.parms, ext.isCopter);

    ArdupilotPidAiTuneResponse? ai;
    var mergeNotes = AppText.ui('已Apply本地规则引擎。');
    String? rationale;
    double? confidence;
    final aiWarn = <String>[];

    ArdupilotPidAiWorkflowResult? workflow;
    if (useAi) {
      final metrics = {
        'sample_hz': mid.sampleHz,
        'roll': _axisMap(mid.rollMetrics),
        'pitch': _axisMap(mid.pitchMetrics),
        'yaw': _axisMap(mid.yawMetrics),
      };
      final whitelist = ArdupilotPidAiParmWhitelist.buildSummary(
        ext.parms,
        isCopter: ext.isCopter,
        isQuadplaneDualRatePid: ext.isQuadplaneDualRatePid,
      );
      final allPayload = includeFullParmsForAi
          ? ArdupilotPidAiTuneService.buildAllParmsPayload(ext.parms)
          : null;
      final fc = includeExtendedLogForAi ? ext.flightContextSummary : null;
      final localScan = _localScan(ext, mid);
      if (rule.isNotEmpty) {
        ai = await ArdupilotPidAiTuneService.requestSuggestions(
          metricsJson: metrics,
          currentPidParams: current,
          ruleSuggestedParams: rule,
          isCopter: ext.isCopter,
          parmWhitelistSummary: whitelist,
          allParmsPayload: allPayload,
          flightContext: fc,
        );
        if (ai != null) {
          rationale = ai.rationale;
          confidence = ai.confidence;
          aiWarn.addAll(ai.warnings);
          mergeNotes = '${AppText.ui('规则基准 + AI 融合（置信度 ')}${ai.confidence.toStringAsFixed(2)}${'）。'}';
        } else {
          mergeNotes = AppText.ui('AI 未返回有效 JSON，已仅使用规则结果。');
        }
      }
      workflow = await ArdupilotPidAiTuneService.requestWorkflowAnalysis(
        metricsJson: metrics,
        currentPidParams: current,
        ruleSuggestedParams: rule,
        isCopter: ext.isCopter,
        parmWhitelistSummary: whitelist,
        allParmsPayload: allPayload,
        flightContext: fc,
        localScan: localScan,
      );
      if (workflow == null) {
        aiWarn.add(AppText.ui('工作流分析未返回有效 JSON，已使用本地规则矩阵。'));
      }
    }

    final merged = ArdupilotPidRuleEngine.mergeWithAi(rule, current, ai);

    final extra = <String>[];
    if (current.isEmpty) {
      extra.add(
          AppText.ui('日志中未找到可识别的 rate PID 参数（如 ATC_RAT_* 或 RLL_RATE_*），无法给出数值建议；图表仍可参考。'));
    }

    return (
      result: ArdupilotPidResponseAnalyzer.compose(
        ext,
        mid,
        rule,
        merged.isEmpty ? rule : merged,
        mergeNotes: mergeNotes,
        aiRationale: rationale,
        aiConfidence: confidence,
        aiRawWarnings: aiWarn,
        extraWarnings: extra,
        aiWorkflow: workflow,
      ),
      extract: ext,
    );
  }

  /// 无 RATE 绑图数据时仍返回结果（图表为空）
  static ArdupilotPidTuneAnalysisResult _composeWithoutIntermediate(
      ArdupilotPidExtractResult ext) {
    final empty = ArdupilotPidIntermediate(
      sampleHz: 0,
      rollSeries: ArdupilotPidAxisSeries(
          name: 'Roll',
          timeS: const [],
          target: const [],
          actual: const [],
          error: const []),
      pitchSeries: ArdupilotPidAxisSeries(
          name: 'Pitch',
          timeS: const [],
          target: const [],
          actual: const [],
          error: const []),
      yawSeries: ArdupilotPidAxisSeries(
          name: 'Yaw',
          timeS: const [],
          target: const [],
          actual: const [],
          error: const []),
      rollSpectrum:
          ArdupilotPidSpectrum(frequenciesHz: const [], magnitudes: const []),
      pitchSpectrum:
          ArdupilotPidSpectrum(frequenciesHz: const [], magnitudes: const []),
      yawSpectrum:
          ArdupilotPidSpectrum(frequenciesHz: const [], magnitudes: const []),
      rollMetrics: ArdupilotPidAxisMetrics(
          axis: 'Roll',
          sampleHz: 0,
          rmsErrorDegS: 0,
          peakErrorDegS: 0,
          meanAbsOutputProxy: 0,
          dominantHz: 0,
          highBandEnergyRatio: 0),
      pitchMetrics: ArdupilotPidAxisMetrics(
          axis: 'Pitch',
          sampleHz: 0,
          rmsErrorDegS: 0,
          peakErrorDegS: 0,
          meanAbsOutputProxy: 0,
          dominantHz: 0,
          highBandEnergyRatio: 0),
      yawMetrics: ArdupilotPidAxisMetrics(
          axis: 'Yaw',
          sampleHz: 0,
          rmsErrorDegS: 0,
          peakErrorDegS: 0,
          meanAbsOutputProxy: 0,
          dominantHz: 0,
          highBandEnergyRatio: 0),
    );

    if (ext.isQuadplaneDualRatePid) {
      final cp =
          ArdupilotPidResponseAnalyzer.pidSubsetFromParms(ext.parms, false);
      final cq = ArdupilotPidResponseAnalyzer.pidSubsetQRate(ext.parms);
      final comb = {...cp, ...cq};
      final tables = ArdupilotQuadplanePidTables(
        currentPlane: cp,
        currentQ: cq,
        rulePlane: const {},
        ruleQ: const {},
        finalPlane: Map<String, double>.from(cp),
        finalQ: Map<String, double>.from(cq),
      );
      return ArdupilotPidResponseAnalyzer.compose(
        ext,
        empty,
        comb,
        comb,
        currentPidSubsetOverride: comb,
        mergeNotes: AppText.ui('无足够 RATE 采样，无法生成规则/AI 建议；以下为日志中的当前 PID 子集。'),
        extraWarnings: [
          if (ext.rateSamples.isEmpty)
            AppText.ui('无 RATE 采样：无法绘制曲线（请确认 ArduPilot 日志与 LOG_BITMASK；固定翼纯平飞常无 RATE）。')
          else
            '${AppText.ui('RATE 条数 ')}${ext.rateSamples.length}${AppText.ui(' 仍不足以绑图（内部下限约 10 条），请换更长或更高日志率的 .bin / .tlog。')}',
        ],
        quadplanePidTables: tables,
      );
    }

    final cur = ArdupilotPidResponseAnalyzer.pidSubsetFromParms(
        ext.parms, ext.isCopter);
    return ArdupilotPidResponseAnalyzer.compose(
      ext,
      empty,
      cur,
      cur,
      extraWarnings: [
        if (ext.rateSamples.isEmpty)
          AppText.ui('无 RATE 采样：无法绘制曲线（请确认 ArduPilot 日志与 LOG_BITMASK；固定翼纯平飞常无 RATE）。')
        else
          '${AppText.ui('RATE 条数 ')}${ext.rateSamples.length}${AppText.ui(' 仍不足以绑图（内部下限约 10 条），请换更长或更高日志率的 .bin / .tlog。')}',
      ],
    );
  }

  static Future<ArdupilotPidTuneAnalysisResult> _runQuadplane(
    ArdupilotPidExtractResult ext,
    ArdupilotPidIntermediate mid, {
    required bool useAi,
    required bool includeFullParmsForAi,
    required bool includeExtendedLogForAi,
  }) async {
    final currentPlane =
        ArdupilotPidResponseAnalyzer.pidSubsetFromParms(ext.parms, false);
    final currentQ = ArdupilotPidResponseAnalyzer.pidSubsetQRate(ext.parms);
    final rulePlane =
        ArdupilotPidRuleEngine.suggestForSubset(mid, currentPlane);
    final ruleQ = ArdupilotPidRuleEngine.suggestForSubset(mid, currentQ);
    final ruleCombined = <String, double>{...rulePlane, ...ruleQ};
    final currentCombined = <String, double>{...currentPlane, ...currentQ};

    ArdupilotPidAiTuneResponse? ai;
    var mergeNotes = AppText.ui('垂起固定翼：已对固定翼角速率环与 Q 模式（Q_A_RAT）分别给出规则建议。');
    String? rationale;
    double? confidence;
    final aiWarn = <String>[];
    ArdupilotPidAiWorkflowResult? workflow;

    if (useAi) {
      final metrics = {
        'sample_hz': mid.sampleHz,
        'roll': _axisMap(mid.rollMetrics),
        'pitch': _axisMap(mid.pitchMetrics),
        'yaw': _axisMap(mid.yawMetrics),
      };
      final whitelist = ArdupilotPidAiParmWhitelist.buildSummary(
        ext.parms,
        isCopter: false,
        isQuadplaneDualRatePid: true,
      );
      final allPayload = includeFullParmsForAi
          ? ArdupilotPidAiTuneService.buildAllParmsPayload(ext.parms)
          : null;
      final fc = includeExtendedLogForAi ? ext.flightContextSummary : null;
      if (ruleCombined.isNotEmpty) {
        ai = await ArdupilotPidAiTuneService.requestSuggestions(
          metricsJson: metrics,
          currentPidParams: currentCombined,
          ruleSuggestedParams: ruleCombined,
          isCopter: false,
          vehicleHint: 'ArduPlane-QuadPlane',
          parmWhitelistSummary: whitelist,
          allParmsPayload: allPayload,
          flightContext: fc,
        );
        if (ai != null) {
          rationale = ai.rationale;
          confidence = ai.confidence;
          aiWarn.addAll(ai.warnings);
          mergeNotes =
              '${AppText.ui('垂起固定翼：固定翼与 Q 模式两套 PID 已分别与规则对齐，并与 AI 融合（置信度 ')}${ai.confidence.toStringAsFixed(2)}${'）。'}';
        } else {
          mergeNotes = AppText.ui('垂起固定翼：AI 未返回有效 JSON，两套 PID 均为规则结果。');
        }
      }
      workflow = await ArdupilotPidAiTuneService.requestWorkflowAnalysis(
        metricsJson: metrics,
        currentPidParams: currentCombined,
        ruleSuggestedParams: ruleCombined,
        isCopter: false,
        vehicleHint: 'ArduPlane-QuadPlane',
        parmWhitelistSummary: whitelist,
        allParmsPayload: allPayload,
        flightContext: fc,
        localScan: _localScan(ext, mid),
      );
      if (workflow == null) {
        aiWarn.add(AppText.ui('工作流分析未返回有效 JSON，已使用本地规则矩阵。'));
      }
    }

    final mergedCombined =
        ArdupilotPidRuleEngine.mergeWithAi(ruleCombined, currentCombined, ai);
    final merged = mergedCombined.isNotEmpty ? mergedCombined : ruleCombined;
    var finalPlane = _planeFinalFromMerged(merged);
    var finalQ = _qFinalFromMerged(merged);
    if (finalPlane.isEmpty) {
      finalPlane = Map<String, double>.from(currentPlane);
    }
    if (finalQ.isEmpty) {
      finalQ = Map<String, double>.from(currentQ);
    }
    final finalCombined =
        mergedCombined.isNotEmpty ? mergedCombined : ruleCombined;

    final tables = ArdupilotQuadplanePidTables(
      currentPlane: currentPlane,
      currentQ: currentQ,
      rulePlane: rulePlane,
      ruleQ: ruleQ,
      finalPlane: finalPlane,
      finalQ: finalQ,
    );

    final extra = <String>[];
    if (currentPlane.isEmpty && currentQ.isEmpty) {
      extra.add(
          AppText.ui('垂起机型：未在日志中找到 RLL_RATE_/PTCH_RATE_ 与 Q_A_RAT_* 调参项，无法给出数值建议；图表仍可参考。'));
    }

    return ArdupilotPidResponseAnalyzer.compose(
      ext,
      mid,
      ruleCombined,
      finalCombined,
      currentPidSubsetOverride: currentCombined,
      mergeNotes: mergeNotes,
      aiRationale: rationale,
      aiConfidence: confidence,
      aiRawWarnings: aiWarn,
      extraWarnings: extra,
      quadplanePidTables: tables,
      aiWorkflow: workflow,
    );
  }

  static Map<String, dynamic> _localScan(
    ArdupilotPidExtractResult ext,
    ArdupilotPidIntermediate mid,
  ) {
    final axes = [mid.rollMetrics, mid.pitchMetrics, mid.yawMetrics];
    final worst = [...axes]
      ..sort((a, b) => b.rmsErrorDegS.compareTo(a.rmsErrorDegS));
    return <String, dynamic>{
      'rate_samples': ext.rateSamples.length,
      'parm_count': ext.parms.length,
      'rate_from_att_proxy': ext.rateFromAttProxy,
      'is_quadplane': ext.isQuadplaneDualRatePid,
      'worst_axis': worst.first.axis,
      'worst_rms_degps': worst.first.rmsErrorDegS,
      'high_band_axes': [
        for (final m in axes)
          if (m.highBandEnergyRatio >= 0.10) m.axis,
      ],
    };
  }

  static Map<String, dynamic> _axisMap(ArdupilotPidAxisMetrics m) => {
        'rms_error_degps': m.rmsErrorDegS,
        'peak_error_degps': m.peakErrorDegS,
        'mean_abs_err': m.meanAbsOutputProxy,
        'dominant_hz': m.dominantHz,
        'high_band_ratio': m.highBandEnergyRatio,
      };
}
