import '../../utils/app_text.dart';
import 'ardupilot_pid_tune_models.dart';

enum PidTsVerdict { support, weak, exclude }

class PidTroubleshootItem {
  const PidTroubleshootItem({
    required this.title,
    required this.verdict,
    required this.evidence,
    required this.action,
  });

  final String title;
  final PidTsVerdict verdict;
  final String evidence;
  final String action;
}

class PidParamDelta {
  const PidParamDelta({
    required this.name,
    required this.from,
    required this.to,
  });

  final String name;
  final double from;
  final double to;

  double get pct => from.abs() < 1e-9 ? 0 : (to - from) / from.abs() * 100;
}

/// 把现有 PID 日志分析结果整理成「问题排查」报告。
class PidTroubleshootReport {
  const PidTroubleshootReport({
    required this.vehicle,
    required this.summary,
    required this.items,
    required this.nextChecks,
    required this.paramDeltas,
    this.aiRationale,
    this.aiConfidence,
    this.aiWarnings = const [],
    this.dataWarnings = const [],
    this.workflow,
    this.localItems = const [],
  });

  final String vehicle;
  final String summary;
  final List<PidTroubleshootItem> items;
  final List<String> nextChecks;
  final List<PidParamDelta> paramDeltas;
  final String? aiRationale;
  final double? aiConfidence;
  final List<String> aiWarnings;
  final List<String> dataWarnings;
  final ArdupilotPidAiWorkflowResult? workflow;
  final List<PidTroubleshootItem> localItems;

  bool get usedAiWorkflow => workflow != null && workflow!.hypotheses.isNotEmpty;

  String toPlainText({required bool zh}) {
    final buf = StringBuffer();
    buf.writeln(zh ? 'PID 日志问题排查' : 'PID log troubleshooting');
    buf.writeln(vehicle);
    buf.writeln(summary);
    buf.writeln('');
    buf.writeln(zh ? '假设矩阵' : 'Hypothesis matrix');
    for (final it in items) {
      buf.writeln(
        '- [${_verdictLabel(it.verdict, zh)}] ${it.title}: ${it.evidence} → ${it.action}',
      );
    }
    if (nextChecks.isNotEmpty) {
      buf.writeln('');
      buf.writeln(zh ? '建议检查' : 'Next checks');
      for (final c in nextChecks) {
        buf.writeln('- $c');
      }
    }
    if (paramDeltas.isNotEmpty) {
      buf.writeln('');
      buf.writeln(zh ? '参数变动' : 'Parameter deltas');
      for (final d in paramDeltas) {
        buf.writeln(
          '- ${d.name}: ${d.from.toStringAsFixed(5)} → ${d.to.toStringAsFixed(5)} (${d.pct.toStringAsFixed(1)}%)',
        );
      }
    }
    if (workflow != null) {
      buf.writeln('');
      buf.writeln(zh ? '最终结论' : 'Final verdict');
      if (workflow!.verdictLine.isNotEmpty) buf.writeln(workflow!.verdictLine);
      if (workflow!.outcome.isNotEmpty) {
        buf.writeln('${zh ? '后果' : 'Outcome'}${': '}${workflow!.outcome}');
      }
      if (workflow!.causalChain.isNotEmpty) {
        buf.writeln(zh ? '因果链' : 'Causal chain');
        for (final t in workflow!.causalChain) {
          buf.writeln('- $t');
        }
      }
      if (workflow!.mechanism.isNotEmpty) buf.writeln(workflow!.mechanism);
      if (workflow!.excluded.isNotEmpty) {
        buf.writeln(zh ? '已排除' : 'Excluded');
        for (final e in workflow!.excluded) {
          buf.writeln('- $e');
        }
      }
    } else if (aiRationale != null && aiRationale!.isNotEmpty) {
      buf.writeln('');
      buf.writeln(zh ? 'AI 说明' : 'AI notes');
      buf.writeln(aiRationale);
    }
    return buf.toString();
  }

  static String _verdictLabel(PidTsVerdict v, bool zh) {
    switch (v) {
      case PidTsVerdict.support:
        return zh ? '支持' : 'Support';
      case PidTsVerdict.weak:
        return zh ? '弱支持' : 'Weak';
      case PidTsVerdict.exclude:
        return zh ? '排除' : 'Exclude';
    }
  }
}

class ArdupilotPidTroubleshoot {
  static const int lowSamples = 400;
  static const double highBand = 0.10;
  static const double rmsWarn = 8.0;
  static const double rmsBad = 18.0;
  static const double peakRatio = 3.5;
  static const double peakMin = 22.0;

  static PidTroubleshootReport build(
    ArdupilotPidTuneAnalysisResult r, {
    required bool zh,
  }) {
    final vehicle = r.isQuadplaneDualRatePid
        ? (zh ? '垂起固定翼（固定翼 + Q 模式双套角速率 PID）' : 'QuadPlane (plane + Q rate PID)')
        : r.isCopter
            ? (zh ? '多旋翼' : 'Multicopter')
            : (zh ? '固定翼' : 'Fixed wing');

    final axes = [r.rollMetrics, r.pitchMetrics, r.yawMetrics];
    final worst = [...axes]
      ..sort((a, b) => b.rmsErrorDegS.compareTo(a.rmsErrorDegS));
    final items = <PidTroubleshootItem>[];
    final checks = <String>[];

    if (r.rateSampleCount < lowSamples) {
      items.add(PidTroubleshootItem(
        title: zh ? '样本不足' : 'Insufficient samples',
        verdict: PidTsVerdict.support,
        evidence: zh
            ? '${AppText.ui('有效 RATE 样本 ')}${r.rateSampleCount}${AppText.ui('，低于 ')}${lowSamples}'
            : '${r.rateSampleCount} RATE samples, below $lowSamples',
        action: zh
            ? AppText.ui('加长带机动的飞行段后再分析，当前结论仅供参考')
            : 'Re-fly a longer maneuvering segment before trusting the conclusion',
      ));
    } else {
      items.add(PidTroubleshootItem(
        title: zh ? '样本不足' : 'Insufficient samples',
        verdict: PidTsVerdict.exclude,
        evidence: zh
            ? '${AppText.ui('有效样本 ')}${r.rateSampleCount}${AppText.ui('（约 ')}${r.rollMetrics.sampleHz.toStringAsFixed(0)}${' Hz）'}'
            : '${r.rateSampleCount} samples (~${r.rollMetrics.sampleHz.toStringAsFixed(0)} Hz)',
        action: zh ? '数据量足够做跟踪评估' : 'Sample count is enough for tracking eval',
      ));
    }

    if (r.rateFromAttProxy) {
      items.add(PidTroubleshootItem(
        title: zh ? 'RATE 由姿态近似' : 'RATE from attitude proxy',
        verdict: PidTsVerdict.weak,
        evidence: zh
            ? AppText.ui('日志缺少足够 RATE，当前曲线由 ATT/CTUN 微分近似')
            : 'RATE is approximated from ATT/CTUN derivatives',
        action: zh
            ? AppText.ui('打开 DataFlash RATE 日志后再采一段，避免把近似误差当成振荡')
            : 'Enable DataFlash RATE and recapture before treating this as oscillation',
      ));
    }

    final worstM = worst.first;
    if (worstM.rmsErrorDegS >= 5) {
      items.add(PidTroubleshootItem(
        title: zh
            ? '${worstM.axis}${AppText.ui(' 轴跟踪误差最大')}'
            : '${worstM.axis} has the largest tracking error',
        verdict: worstM.rmsErrorDegS >= rmsBad
            ? PidTsVerdict.support
            : PidTsVerdict.weak,
        evidence: zh
            ? '${'RMS '}${worstM.rmsErrorDegS.toStringAsFixed(1)}${AppText.ui(' °/s，峰值 ')}${worstM.peakErrorDegS.toStringAsFixed(0)}${' °/s'}'
            : 'RMS ${worstM.rmsErrorDegS.toStringAsFixed(1)} deg/s, peak ${worstM.peakErrorDegS.toStringAsFixed(0)} deg/s',
        action: zh
            ? AppText.ui('先查该轴机械松动、滤波与阻尼；不要同时大改三轴')
            : 'Inspect that axis for slop, filtering and damping; do not retune all axes at once',
      ));
      checks.add(zh
          ? '${AppText.ui('检查 ')}${worstM.axis}${AppText.ui(' 轴舵机/电机安装、间隙与减振')}'
          : 'Check ${worstM.axis} linkage, slop and isolation');
    }

    for (final m in axes) {
      if (m.highBandEnergyRatio >= highBand) {
        items.add(PidTroubleshootItem(
          title: zh ? '${m.axis} 高频能量偏高' : '${m.axis} high-band energy',
          verdict: PidTsVerdict.support,
          evidence: zh
              ? '${AppText.ui('15Hz 以上能量占比 ')}${(m.highBandEnergyRatio * 100).toStringAsFixed(0)}${AppText.ui('%，主频 ')}${m.dominantHz.toStringAsFixed(1)}${' Hz'}'
              : '${(m.highBandEnergyRatio * 100).toStringAsFixed(0)}% energy above 15Hz, dominant ${m.dominantHz.toStringAsFixed(1)} Hz',
          action: zh
              ? AppText.ui('优先查振动/滤波（INS_GYRO_FILTER、FLTD），不要先加 D')
              : 'Check vibe/filtering first (INS_GYRO_FILTER, FLTD); do not raise D first',
        ));
        checks.add(zh
            ? '${AppText.ui('看 VIBE 与 ')}${m.axis}${AppText.ui(' 频谱是否对上螺旋桨/结构频率')}'
            : 'Compare VIBE and ${m.axis} spectrum to prop/airframe frequencies');
      }
    }

    for (final m in axes) {
      if (m.rmsErrorDegS < 0.5) continue;
      final pr = m.peakErrorDegS / m.rmsErrorDegS;
      if (m.peakErrorDegS >= peakMin && pr >= peakRatio) {
        items.add(PidTroubleshootItem(
          title: zh ? '${m.axis} 尖峰误差' : '${m.axis} peak spike',
          verdict: PidTsVerdict.weak,
          evidence: zh
              ? '${AppText.ui('峰值 ')}${m.peakErrorDegS.toStringAsFixed(0)}${AppText.ui(' °/s，约为 RMS 的 ')}${pr.toStringAsFixed(1)}${AppText.ui(' 倍')}'
              : 'Peak ${m.peakErrorDegS.toStringAsFixed(0)} deg/s, ${pr.toStringAsFixed(1)}× RMS',
          action: zh
              ? AppText.ui('更像模式切换或饱和，不要按持续振荡去加 D')
              : 'Looks like mode switch or saturation, not sustained oscillation',
        ));
      }
    }

    if (items.where((e) => e.verdict == PidTsVerdict.support).isEmpty) {
      items.add(PidTroubleshootItem(
        title: zh ? '未发现明确振荡/失跟' : 'No clear oscillation or lag',
        verdict: PidTsVerdict.weak,
        evidence: zh
            ? AppText.ui('三轴 RMS 均未达到强告警，或缺少足够 RATE')
            : 'No axis reached a strong RMS warning, or RATE is thin',
        action: zh
            ? AppText.ui('以当前规则建议为微调上限，先做短飞验证')
            : 'Treat rule suggestions as a small tweak and verify in a short flight',
      ));
    }

    final deltas = <PidParamDelta>[];
    r.finalSuggestedPid.forEach((name, to) {
      final from = r.currentPidSubset[name];
      if (from == null) return;
      if ((to - from).abs() < 1e-6) return;
      deltas.add(PidParamDelta(name: name, from: from, to: to));
    });
    deltas.sort((a, b) => a.name.compareTo(b.name));

    if (deltas.isNotEmpty) {
      checks.add(zh
          ? AppText.ui('只改变化率最大的 1～2 个参数，飞一段再复分析')
          : 'Change only the 1–2 largest deltas, then re-analyze');
    }

    final summary = zh
        ? '机型 $vehicle，${r.rateSampleCount} 点 RATE，${r.parmCount} 个参数。最差轴 ${worstM.axis} RMS ${worstM.rmsErrorDegS.toStringAsFixed(1)} °/s。'
        : '$vehicle, ${r.rateSampleCount} RATE samples, ${r.parmCount} params. Worst axis ${worstM.axis} RMS ${worstM.rmsErrorDegS.toStringAsFixed(1)} deg/s.';

    final wf = r.aiWorkflow;
    final aiItems = <PidTroubleshootItem>[];
    if (wf != null) {
      final ordered = [...wf.hypotheses];
      if (wf.primaryId.isNotEmpty) {
        ordered.sort((a, b) {
          if (a.id == wf.primaryId) return -1;
          if (b.id == wf.primaryId) return 1;
          return 0;
        });
      }
      for (final h in ordered) {
        aiItems.add(PidTroubleshootItem(
          title: h.title,
          verdict: _verdictFromAi(h.verdict),
          evidence: h.evidence,
          action: h.action,
        ));
      }
    }

    return PidTroubleshootReport(
      vehicle: vehicle,
      summary: (wf != null && wf.verdictLine.isNotEmpty) ? wf.verdictLine : summary,
      items: aiItems.isNotEmpty ? aiItems : items,
      nextChecks: (wf != null && wf.suggestions.isNotEmpty)
          ? wf.suggestions
          : checks,
      paramDeltas: deltas,
      aiRationale: wf?.mechanism.isNotEmpty == true ? wf!.mechanism : r.aiRationale,
      aiConfidence: wf?.confidence ?? r.aiConfidence,
      aiWarnings: r.aiRawWarnings,
      dataWarnings: r.warnings,
      workflow: wf,
      localItems: aiItems.isNotEmpty ? items : const [],
    );
  }

  static PidTsVerdict _verdictFromAi(String raw) {
    switch (raw) {
      case 'support':
        return PidTsVerdict.support;
      case 'exclude':
        return PidTsVerdict.exclude;
      default:
        return PidTsVerdict.weak;
    }
  }
}
