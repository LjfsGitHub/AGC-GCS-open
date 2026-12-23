import 'dart:convert';

/// 单条 RATE 日志采样（角速率环）
class ArdupilotRateSample {
  ArdupilotRateSample({
    required this.timeUs,
    required this.roll,
    required this.pitch,
    required this.yaw,
    required this.desRoll,
    required this.desPitch,
    required this.desYaw,
  });

  final int timeUs;
  final double roll;
  final double pitch;
  final double yaw;
  final double desRoll;
  final double desPitch;
  final double desYaw;
}

/// 单轴时域序列（已降采样，用于绑图）
class ArdupilotPidAxisSeries {
  ArdupilotPidAxisSeries({
    required this.name,
    required this.timeS,
    required this.target,
    required this.actual,
    required this.error,
  });

  final String name;
  final List<double> timeS;
  final List<double> target;
  final List<double> actual;
  final List<double> error;
}

/// 单轴频谱（Hz, 线性幅度，任意归一化）
class ArdupilotPidSpectrum {
  ArdupilotPidSpectrum({required this.frequenciesHz, required this.magnitudes});

  final List<double> frequenciesHz;
  final List<double> magnitudes;
}

/// 单轴分析指标
class ArdupilotPidAxisMetrics {
  ArdupilotPidAxisMetrics({
    required this.axis,
    required this.sampleHz,
    required this.rmsErrorDegS,
    required this.peakErrorDegS,
    required this.meanAbsOutputProxy,
    required this.dominantHz,
    required this.highBandEnergyRatio,
  });

  final String axis;
  final double sampleHz;
  final double rmsErrorDegS;
  final double peakErrorDegS;
  final double meanAbsOutputProxy;
  final double dominantHz;

  /// 约 15Hz 以上能量占全带比例（粗振荡指示）
  final double highBandEnergyRatio;
}

/// 垂起固定翼（QuadPlane）两套角速率环：固定翼 `RLL_RATE_*` / `PTCH_RATE_*` / `YAW_RATE_*` 与 Q 模式 `Q_A_RAT_*`。
class ArdupilotQuadplanePidTables {
  ArdupilotQuadplanePidTables({
    required this.currentPlane,
    required this.currentQ,
    required this.rulePlane,
    required this.ruleQ,
    required this.finalPlane,
    required this.finalQ,
  });

  final Map<String, double> currentPlane;
  final Map<String, double> currentQ;
  final Map<String, double> rulePlane;
  final Map<String, double> ruleQ;
  final Map<String, double> finalPlane;
  final Map<String, double> finalQ;
}

/// 完整分析结果（图表 + 指标 + 建议参）
class ArdupilotPidTuneAnalysisResult {
  ArdupilotPidTuneAnalysisResult({
    required this.isCopter,
    this.isQuadplaneDualRatePid = false,
    this.quadplanePidTables,
    required this.parmCount,
    required this.rateSampleCount,
    required this.warnings,
    required this.rollSeries,
    required this.pitchSeries,
    required this.yawSeries,
    required this.rollSpectrum,
    required this.pitchSpectrum,
    required this.yawSpectrum,
    required this.rollMetrics,
    required this.pitchMetrics,
    required this.yawMetrics,
    required this.currentPidSubset,
    required this.ruleSuggestedPid,
    required this.finalSuggestedPid,
    required this.mergeNotes,
    this.aiRationale,
    this.aiConfidence,
    this.aiRawWarnings = const [],
    this.aiWorkflow,
    this.rateFromAttProxy = false,
  });

  final bool isCopter;

  /// 日志 PARM 中同时存在固定翼角速率环与 Q 模式 `Q_A_RAT_*` 时置位；参数页分两套表展示。
  final bool isQuadplaneDualRatePid;
  final ArdupilotQuadplanePidTables? quadplanePidTables;
  final int parmCount;
  final int rateSampleCount;
  final List<String> warnings;

  final ArdupilotPidAxisSeries rollSeries;
  final ArdupilotPidAxisSeries pitchSeries;
  final ArdupilotPidAxisSeries yawSeries;

  final ArdupilotPidSpectrum rollSpectrum;
  final ArdupilotPidSpectrum pitchSpectrum;
  final ArdupilotPidSpectrum yawSpectrum;

  final ArdupilotPidAxisMetrics rollMetrics;
  final ArdupilotPidAxisMetrics pitchMetrics;
  final ArdupilotPidAxisMetrics yawMetrics;

  /// 与调参相关的当前参数子集
  final Map<String, double> currentPidSubset;

  /// 规则引擎基准
  final Map<String, double> ruleSuggestedPid;

  /// 融合后展示与导出
  final Map<String, double> finalSuggestedPid;
  final String mergeNotes;

  final String? aiRationale;
  final double? aiConfidence;
  final List<String> aiRawWarnings;

  /// 腾讯元器按「概况→假设矩阵→中文结论」工作流返回的结构化排查结果。
  final ArdupilotPidAiWorkflowResult? aiWorkflow;

  /// 无足够 [RATE] 时，由 ATT/CTUN 数值微分得到的近似角速率（与飞控 RATE 项不等价）。
  final bool rateFromAttProxy;

  /// 导出 Mission Planner 风格 .param 文本（建议值，含垂起双套全部键）
  String toParamFileBody() {
    final buf = StringBuffer();
    for (final e in finalSuggestedPid.entries) {
      buf.writeln('${e.key},${e.value}');
    }
    return buf.toString();
  }
}

/// AI 返回结构
class ArdupilotPidAiTuneResponse {
  ArdupilotPidAiTuneResponse({
    required this.suggestedParams,
    required this.rationale,
    required this.confidence,
    required this.warnings,
  });

  final Map<String, double> suggestedParams;
  final String rationale;
  final double confidence;
  final List<String> warnings;

  static ArdupilotPidAiTuneResponse? tryParse(String content) {
    final s = extractFirstJsonObject(content);
    if (s == null) return null;
    try {
      final dynamic decoded = _decodeJsonLenient(s);
      if (decoded is! Map) return null;
      final map = decoded.cast<String, dynamic>();
      final raw = map['suggested_params'] ?? map['suggestedParams'];
      if (raw is! Map) return null;
      final params = <String, double>{};
      raw.forEach((k, v) {
        final name = k.toString();
        final d = _toDouble(v);
        if (d != null && name.isNotEmpty) {
          params[name] = d;
        }
      });
      final rationale = (map['rationale'] ?? map['reason'] ?? '').toString();
      final conf = _toDouble(map['confidence']) ?? 0.5;
      final w = <String>[];
      final ww = map['warnings'];
      if (ww is List) {
        for (final x in ww) {
          w.add(x.toString());
        }
      }
      return ArdupilotPidAiTuneResponse(
        suggestedParams: params,
        rationale: rationale,
        confidence: conf.clamp(0.0, 1.0),
        warnings: w,
      );
    } catch (_) {
      return null;
    }
  }

  static dynamic _decodeJsonLenient(String s) => jsonDecode(s);
}

/// 腾讯元器工作流排查：假设矩阵 + 中文结论（供图表展示）
class ArdupilotPidAiHypothesis {
  const ArdupilotPidAiHypothesis({
    required this.id,
    required this.title,
    required this.verdict,
    required this.evidence,
    required this.action,
    required this.score,
  });

  final String id;
  final String title;

  /// `support` / `weak` / `exclude`
  final String verdict;
  final String evidence;
  final String action;

  /// 0~1，越大越支持该假设
  final double score;
}

class ArdupilotPidAiWorkflowResult {
  const ArdupilotPidAiWorkflowResult({
    required this.oneLine,
    required this.overview,
    required this.timeline,
    required this.mechanism,
    required this.hypotheses,
    required this.excluded,
    required this.suggestions,
    required this.confidence,
    this.directCause = '',
    this.outcome = '',
    this.causalChain = const [],
    this.primaryId = '',
  });

  final String oneLine;
  final String overview;
  final List<String> timeline;
  final String mechanism;
  final List<ArdupilotPidAiHypothesis> hypotheses;
  final List<String> excluded;
  final List<String> suggestions;
  final double confidence;
  final String directCause;
  final String outcome;
  final List<String> causalChain;
  final String primaryId;

  String get verdictLine {
    final cause = directCause.isNotEmpty ? directCause : oneLine;
    return cause.trim();
  }

  static ArdupilotPidAiWorkflowResult? tryParse(String content) {
    final s = extractFirstJsonObject(content);
    if (s == null) return null;
    try {
      final dynamic decoded = jsonDecode(s);
      if (decoded is! Map) return null;
      final root = decoded.cast<String, dynamic>();
      final map = root['workflow'] is Map
          ? (root['workflow'] as Map).cast<String, dynamic>()
          : root;
      final hyRaw = map['hypotheses'] ?? map['hypothesis'];
      if (hyRaw is! List || hyRaw.isEmpty) return null;
      final hy = <ArdupilotPidAiHypothesis>[];
      for (var i = 0; i < hyRaw.length; i++) {
        final item = hyRaw[i];
        if (item is! Map) continue;
        final m = item.cast<String, dynamic>();
        final title = (m['title'] ?? m['name'] ?? '').toString().trim();
        if (title.isEmpty) continue;
        final verdict = _normalizeVerdict(
          (m['verdict'] ?? m['status'] ?? 'weak').toString(),
        );
        var score = _toDouble(m['score'] ?? m['evidence_score']) ??
            _scoreFromVerdict(verdict);
        score = score.clamp(0.0, 1.0);
        hy.add(ArdupilotPidAiHypothesis(
          id: (m['id'] ?? 'h$i').toString(),
          title: title,
          verdict: verdict,
          evidence: (m['evidence'] ?? m['reason'] ?? '').toString(),
          action: (m['action'] ?? m['suggestion'] ?? '').toString(),
          score: score,
        ));
      }
      if (hy.isEmpty) return null;
      final oneLine = (map['one_line'] ?? map['oneLine'] ?? map['summary'] ?? '')
          .toString()
          .trim();
      final direct = (map['direct_cause'] ??
              map['directCause'] ??
              map['root_cause'] ??
              '')
          .toString()
          .trim();
      return ArdupilotPidAiWorkflowResult(
        oneLine: oneLine,
        overview: (map['overview'] ?? '').toString().trim(),
        timeline: _stringList(map['timeline']),
        mechanism:
            (map['mechanism'] ?? map['root_cause'] ?? '').toString().trim(),
        hypotheses: hy,
        excluded: _stringList(map['excluded']),
        suggestions: _stringList(map['suggestions'] ?? map['next_checks']),
        confidence: (_toDouble(map['confidence']) ?? 0.5).clamp(0.0, 1.0),
        directCause: direct.isNotEmpty ? direct : oneLine,
        outcome: (map['outcome'] ?? '').toString().trim(),
        causalChain: _stringList(map['causal_chain'] ?? map['causalChain']),
        primaryId: (map['primary_id'] ?? map['primaryId'] ?? '').toString(),
      );
    } catch (_) {
      return null;
    }
  }

  static String _normalizeVerdict(String raw) {
    final s = raw.trim().toLowerCase();
    if (s.contains('exclude') || s.contains('排除')) return 'exclude';
    if (s.contains('support') ||
        (s.contains('支持') && !s.contains('弱'))) {
      return 'support';
    }
    if (s.contains('weak') || s.contains('弱')) return 'weak';
    return 'weak';
  }

  static double _scoreFromVerdict(String verdict) {
    switch (verdict) {
      case 'support':
        return 0.8;
      case 'exclude':
        return 0.15;
      default:
        return 0.45;
    }
  }

  static List<String> _stringList(dynamic v) {
    if (v is! List) return const [];
    return v
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }
}

/// 从模型回复中抽出第一段 JSON 对象（容忍 Markdown 代码块）。
String? extractFirstJsonObject(String content) {
  var s = content.trim();
  final fence = RegExp(r'```(?:json)?\s*([\s\S]*?)```', multiLine: true);
  final m = fence.firstMatch(s);
  if (m != null) {
    s = m.group(1)!.trim();
  }
  final start = s.indexOf('{');
  final end = s.lastIndexOf('}');
  if (start < 0 || end <= start) return null;
  return s.substring(start, end + 1);
}

double? _toDouble(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString());
}
