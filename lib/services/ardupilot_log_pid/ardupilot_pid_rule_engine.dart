import 'dart:math' as math;

import 'ardupilot_pid_log_extractor.dart';
import 'ardupilot_pid_response_analyzer.dart';
import 'ardupilot_pid_tune_models.dart';

/// 基于指标的保守规则，生成基准 PID 建议（非全局最优）
class ArdupilotPidRuleEngine {
  ArdupilotPidRuleEngine._();

  static Map<String, double> suggest(
    ArdupilotPidExtractResult ctx,
    ArdupilotPidIntermediate mid,
  ) {
    final current = ArdupilotPidResponseAnalyzer.pidSubsetFromParms(
        ctx.parms, ctx.isCopter);
    return suggestForSubset(mid, current);
  }

  /// 对任意当前 PID 子集（如 QuadPlane 固定翼或 Q 模式一套）套用同一套指标缩放规则。
  static Map<String, double> suggestForSubset(
    ArdupilotPidIntermediate mid,
    Map<String, double> current,
  ) {
    if (current.isEmpty) {
      return {};
    }

    final axes = [mid.rollMetrics, mid.pitchMetrics, mid.yawMetrics];
    var worstOsc = 0.0;
    var worstRms = 0.0;
    for (final a in axes) {
      if (a.highBandEnergyRatio > worstOsc) worstOsc = a.highBandEnergyRatio;
      if (a.rmsErrorDegS > worstRms) worstRms = a.rmsErrorDegS;
    }

    var fP = 1.0;
    var fI = 1.0;
    var fD = 1.0;
    var fFf = 1.0;

    if (worstOsc > 0.38) {
      fD *= 0.85;
      fP *= 0.92;
      fFf *= 0.97;
    } else if (worstOsc > 0.28) {
      fD *= 0.92;
      fP *= 0.96;
    }

    if (worstRms > 35) {
      fP *= 1.08;
      fI *= 1.05;
    } else if (worstRms > 22) {
      fP *= 1.04;
      fI *= 1.02;
    } else if (worstRms < 3.5 && worstOsc < 0.18) {
      fP *= 1.03;
    }

    fP = fP.clamp(0.88, 1.12);
    fI = fI.clamp(0.9, 1.12);
    fD = fD.clamp(0.75, 1.08);
    fFf = fFf.clamp(0.92, 1.06);

    final out = <String, double>{};
    for (final e in current.entries) {
      final k = e.key;
      final v = e.value;
      if (k.endsWith('_P')) {
        out[k] = _clampParam(k, v * fP);
      } else if (k.endsWith('_I')) {
        out[k] = _clampParam(k, v * fI);
      } else if (k.endsWith('_D')) {
        out[k] = _clampParam(k, v * fD);
      } else if (k.endsWith('_FF')) {
        out[k] = _clampParam(k, v * fFf);
      } else if (k.endsWith('_IMAX')) {
        out[k] = _clampParam(k, v * math.sqrt(fI));
      } else {
        out[k] = v;
      }
    }
    return out;
  }

  static double _clampParam(String name, double x) {
    if (name.contains('YAW') && name.endsWith('_D')) {
      return x.clamp(0.0, 0.05);
    }
    if (name.endsWith('_D')) {
      return x.clamp(0.0, 0.04);
    }
    if (name.endsWith('_P')) {
      return x.clamp(0.01, 0.45);
    }
    if (name.endsWith('_I')) {
      return x.clamp(0.0, 3.0);
    }
    if (name.endsWith('_FF')) {
      return x.clamp(0.0, 2.0);
    }
    if (name.endsWith('_IMAX')) {
      return x.clamp(0.0, 10.0);
    }
    return x;
  }

  static Map<String, double> mergeWithAi(
    Map<String, double> ruleSuggested,
    Map<String, double> current,
    ArdupilotPidAiTuneResponse? ai,
  ) {
    if (ai == null || ai.suggestedParams.isEmpty) {
      return Map<String, double>.from(ruleSuggested);
    }
    final out = <String, double>{};
    for (final e in ruleSuggested.entries) {
      final k = e.key;
      final ruleV = e.value;
      final aiV = ai.suggestedParams[k];
      if (aiV == null || !aiV.isFinite) {
        out[k] = ruleV;
        continue;
      }
      final lo = ruleV * 0.85;
      final hi = ruleV * 1.15;
      final blended = ruleV * 0.72 + aiV * 0.28;
      final cur = current[k] ?? ruleV;
      final lowB = cur.abs() < 1e-12 ? ruleV * 0.5 : cur * 0.5;
      final highB = cur.abs() < 1e-12 ? ruleV * 1.5 : cur * 1.8;
      var m = blended.clamp(lo, hi).clamp(lowB, highB);
      m = _clampParam(k, m);
      out[k] = m;
    }
    return out;
  }
}
