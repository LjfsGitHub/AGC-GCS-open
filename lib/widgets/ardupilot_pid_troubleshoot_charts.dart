import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../services/ardupilot_log_pid/ardupilot_pid_troubleshoot.dart';
import '../services/ardupilot_log_pid/ardupilot_pid_tune_models.dart';
import '../theme/agc_tokens.dart';
import '../utils/app_text.dart';

/// 问题排查页：三轴指标、假设矩阵得分、判定分布、参数变化。
class ArdupilotPidTroubleshootCharts extends StatelessWidget {
  const ArdupilotPidTroubleshootCharts({
    super.key,
    required this.result,
    required this.report,
    required this.zh,
  });

  final ArdupilotPidTuneAnalysisResult result;
  final PidTroubleshootReport report;
  final bool zh;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionTitle(zh ? '三轴跟踪误差' : 'Axis tracking error', scheme),
        const SizedBox(height: 8),
        _chartCard(
          scheme,
          height: 196,
          child: _AxisGroupedBarChart(result: result, zh: zh),
        ),
        const SizedBox(height: 14),
        _sectionTitle(zh ? '假设矩阵得分' : 'Hypothesis scores', scheme),
        const SizedBox(height: 8),
        _HypothesisScoreBars(report: report, zh: zh),
        const SizedBox(height: 14),
        _sectionTitle(zh ? '判定分布' : 'Verdict mix', scheme),
        const SizedBox(height: 8),
        _chartCard(
          scheme,
          height: 168,
          child: _VerdictPieChart(items: report.items, zh: zh),
        ),
        if (report.paramDeltas.isNotEmpty) ...[
          const SizedBox(height: 14),
          _sectionTitle(zh ? '建议参数变化率' : 'Suggested param change', scheme),
          const SizedBox(height: 8),
          _chartCard(
            scheme,
            height: 200,
            child: _ParamDeltaBarChart(deltas: report.paramDeltas),
          ),
        ],
      ],
    );
  }

  Widget _sectionTitle(String text, ColorScheme scheme) {
    return Text(
      text,
      style: TextStyle(fontWeight: FontWeight.w600, color: scheme.onSurface),
    );
  }

  Widget _chartCard(ColorScheme scheme, {required double height, required Widget child}) {
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 12, 12, 8),
        child: SizedBox(height: height, child: child),
      ),
    );
  }
}

class _AxisGroupedBarChart extends StatelessWidget {
  const _AxisGroupedBarChart({required this.result, required this.zh});

  final ArdupilotPidTuneAnalysisResult result;
  final bool zh;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final axes = [result.rollMetrics, result.pitchMetrics, result.yawMetrics];
    const labels = ['Roll', 'Pitch', 'Yaw'];
    final rmsColor = scheme.primary;
    final peakColor = AgcStatus.warning;
    var maxY = 1.0;
    for (final m in axes) {
      if (m.rmsErrorDegS > maxY) maxY = m.rmsErrorDegS;
      if (m.peakErrorDegS / 10 > maxY) maxY = m.peakErrorDegS / 10;
    }
    maxY = (maxY * 1.2).clamp(1.0, 1e6);

    return Column(
      children: [
        Expanded(
          child: BarChart(
            BarChartData(
              maxY: maxY,
              barGroups: [
                for (var i = 0; i < axes.length; i++)
                  BarChartGroupData(
                    x: i,
                    barsSpace: 4,
                    barRods: [
                      BarChartRodData(
                        toY: axes[i].rmsErrorDegS,
                        width: 10,
                        color: rmsColor,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(3),
                        ),
                      ),
                      BarChartRodData(
                        toY: axes[i].peakErrorDegS / 10,
                        width: 10,
                        color: peakColor,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(3),
                        ),
                      ),
                    ],
                  ),
              ],
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                getDrawingHorizontalLine: (_) => FlLine(
                  color: scheme.outlineVariant.withValues(alpha: 0.35),
                  strokeWidth: 1,
                ),
              ),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                topTitles:
                    const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                rightTitles:
                    const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 36,
                    getTitlesWidget: (v, _) => Text(
                      v.toStringAsFixed(0),
                      style: TextStyle(
                        fontSize: AgcType.micro,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    getTitlesWidget: (v, _) {
                      final i = v.toInt();
                      if (i < 0 || i >= labels.length) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          labels[i],
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 14,
          children: [
            _legendDot(rmsColor, zh ? 'RMS °/s' : 'RMS deg/s'),
            _legendDot(peakColor, zh ? '峰值 ÷10 °/s' : 'Peak /10 deg/s'),
          ],
        ),
      ],
    );
  }
}

class _HypothesisScoreBars extends StatelessWidget {
  const _HypothesisScoreBars({required this.report, required this.zh});

  final PidTroubleshootReport report;
  final bool zh;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final items = report.items;
    if (items.isEmpty) {
      return Text(
        zh ? '暂无假设' : 'No hypotheses',
        style: TextStyle(color: scheme.onSurfaceVariant),
      );
    }
    final scores = <double>[];
    for (var i = 0; i < items.length; i++) {
      final it = items[i];
      double? fromAi;
      final wf = report.workflow;
      if (wf != null && i < wf.hypotheses.length) {
        fromAi = wf.hypotheses[i].score;
      }
      scores.add(fromAi ?? _scoreFromVerdict(it.verdict));
    }

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        child: Column(
          children: [
            for (var i = 0; i < items.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _scoreRow(
                  scheme,
                  title: items[i].title,
                  score: scores[i],
                  color: _verdictColor(items[i].verdict),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _scoreRow(
    ColorScheme scheme, {
    required String title,
    required double score,
    required Color color,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: AgcType.bodySmall,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${(score * 100).toStringAsFixed(0)}%',
              style: TextStyle(
                fontSize: AgcType.bodySmall,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: score.clamp(0.0, 1.0),
            minHeight: 8,
            color: color,
            backgroundColor: scheme.outlineVariant.withValues(alpha: 0.35),
          ),
        ),
      ],
    );
  }
}

class _VerdictPieChart extends StatelessWidget {
  const _VerdictPieChart({required this.items, required this.zh});

  final List<PidTroubleshootItem> items;
  final bool zh;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    var support = 0, weak = 0, exclude = 0;
    for (final it in items) {
      switch (it.verdict) {
        case PidTsVerdict.support:
          support++;
          break;
        case PidTsVerdict.weak:
          weak++;
          break;
        case PidTsVerdict.exclude:
          exclude++;
          break;
      }
    }
    final total = support + weak + exclude;
    if (total == 0) {
      return Center(
        child: Text(zh ? AppText.tr('暂无判定', 'No verdict yet') : 'No verdicts',
            style: TextStyle(color: scheme.onSurfaceVariant)),
      );
    }

    PieChartSectionData section(int n, Color c, String label) {
      if (n <= 0) {
        return PieChartSectionData(value: 0, color: c, radius: 0, title: '');
      }
      return PieChartSectionData(
        value: n.toDouble(),
        color: c,
        radius: 46,
        title: '$label $n',
        titleStyle: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      );
    }

    return Row(
      children: [
        Expanded(
          child: PieChart(
            PieChartData(
              sectionsSpace: 2,
              centerSpaceRadius: 28,
              sections: [
                section(support, AgcStatus.warning, zh ? '支持' : 'S'),
                section(weak, scheme.tertiary, zh ? '弱' : 'W'),
                section(exclude, AgcStatus.success, zh ? '排除' : 'E'),
              ],
            ),
          ),
        ),
        Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _legendDot(AgcStatus.warning, zh ? '支持 $support' : 'Support $support'),
            const SizedBox(height: 6),
            _legendDot(scheme.tertiary, zh ? '弱支持 $weak' : 'Weak $weak'),
            const SizedBox(height: 6),
            _legendDot(AgcStatus.success, zh ? '排除 $exclude' : 'Exclude $exclude'),
          ],
        ),
        const SizedBox(width: 8),
      ],
    );
  }
}

class _ParamDeltaBarChart extends StatelessWidget {
  const _ParamDeltaBarChart({required this.deltas});

  final List<PidParamDelta> deltas;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rows = [...deltas]..sort((a, b) => b.pct.abs().compareTo(a.pct.abs()));
    final top = rows.take(8).toList();
    var maxAbs = 1.0;
    for (final d in top) {
      if (d.pct.abs() > maxAbs) maxAbs = d.pct.abs();
    }
    maxAbs *= 1.2;

    return BarChart(
      BarChartData(
        minY: -maxAbs,
        maxY: maxAbs,
        barGroups: [
          for (var i = 0; i < top.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: top[i].pct,
                  width: 12,
                  color: top[i].pct >= 0 ? AgcStatus.warning : AgcStatus.info,
                  borderRadius: BorderRadius.circular(3),
                ),
              ],
            ),
        ],
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (v) => FlLine(
            color: v == 0
                ? scheme.onSurface.withValues(alpha: 0.35)
                : scheme.outlineVariant.withValues(alpha: 0.3),
            strokeWidth: v == 0 ? 1.2 : 1,
          ),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 36,
              getTitlesWidget: (v, _) => Text(
                '${v.toStringAsFixed(0)}%',
                style: TextStyle(fontSize: AgcType.micro, color: scheme.onSurfaceVariant),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 42,
              getTitlesWidget: (v, _) {
                final i = v.toInt();
                if (i < 0 || i >= top.length) return const SizedBox.shrink();
                final name = top[i].name;
                final short = name.length > 10 ? '${name.substring(0, 9)}…' : name;
                return Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Transform.rotate(
                    angle: -0.6,
                    child: Text(
                      short,
                      style: TextStyle(
                        fontSize: 9,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

Widget _legendDot(Color color, String label) {
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Text(label, style: TextStyle(fontSize: 11, color: color)),
    ],
  );
}

Color _verdictColor(PidTsVerdict v) {
  switch (v) {
    case PidTsVerdict.support:
      return AgcStatus.warning;
    case PidTsVerdict.weak:
      return AgcStatus.info;
    case PidTsVerdict.exclude:
      return AgcStatus.success;
  }
}

double _scoreFromVerdict(PidTsVerdict v) {
  switch (v) {
    case PidTsVerdict.support:
      return 0.8;
    case PidTsVerdict.weak:
      return 0.45;
    case PidTsVerdict.exclude:
      return 0.15;
  }
}
