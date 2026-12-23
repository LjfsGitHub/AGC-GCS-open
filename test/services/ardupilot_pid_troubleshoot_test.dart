import 'package:agc_flutter/services/ardupilot_log_pid/ardupilot_pid_troubleshoot.dart';
import 'package:agc_flutter/services/ardupilot_log_pid/ardupilot_pid_tune_models.dart';
import 'package:flutter_test/flutter_test.dart';

ArdupilotPidAxisMetrics _m({
  required String axis,
  required double rms,
  required double peak,
  double high = 0.02,
}) {
  return ArdupilotPidAxisMetrics(
    axis: axis,
    sampleHz: 300,
    rmsErrorDegS: rms,
    peakErrorDegS: peak,
    meanAbsOutputProxy: 1,
    dominantHz: 4,
    highBandEnergyRatio: high,
  );
}

ArdupilotPidAxisSeries _emptySeries(String name) {
  return ArdupilotPidAxisSeries(
    name: name,
    timeS: const [0, 1],
    target: const [0, 0],
    actual: const [0, 0],
    error: const [0, 0],
  );
}

ArdupilotPidSpectrum _emptySpec() {
  return ArdupilotPidSpectrum(
    frequenciesHz: const [0, 1],
    magnitudes: const [0, 0],
  );
}

void main() {
  test('builds support finding for worst yaw RMS and copies report', () {
    final r = ArdupilotPidTuneAnalysisResult(
      isCopter: false,
      isQuadplaneDualRatePid: true,
      parmCount: 1474,
      rateSampleCount: 51270,
      warnings: const [],
      rollSeries: _emptySeries('roll'),
      pitchSeries: _emptySeries('pitch'),
      yawSeries: _emptySeries('yaw'),
      rollSpectrum: _emptySpec(),
      pitchSpectrum: _emptySpec(),
      yawSpectrum: _emptySpec(),
      rollMetrics: _m(axis: 'Roll', rms: 6, peak: 20),
      pitchMetrics: _m(axis: 'Pitch', rms: 16.4, peak: 418),
      yawMetrics: _m(axis: 'Yaw', rms: 35.6, peak: 142),
      currentPidSubset: const {'PTCH_RATE_P': 0.04},
      ruleSuggestedPid: const {'PTCH_RATE_P': 0.0432},
      finalSuggestedPid: const {'PTCH_RATE_P': 0.0432},
      mergeNotes: '',
      aiRationale: '俯仰略欠阻尼',
    );
    final report = ArdupilotPidTroubleshoot.build(r, zh: true);
    expect(report.vehicle, contains('垂起'));
    expect(report.items.any((e) => e.title.contains('Yaw') && e.verdict == PidTsVerdict.support),
        isTrue);
    expect(report.paramDeltas.single.name, 'PTCH_RATE_P');
    expect(report.toPlainText(zh: true), contains('假设矩阵'));
    expect(report.toPlainText(zh: true), contains('俯仰略欠阻尼'));
  });

  test('parses Tencent workflow JSON and prefers it on the report', () {
    const raw = '''
```json
{"direct_cause":"直接原因是偏航角速率失跟，导致垂起航向发散",
"one_line":"直接原因是偏航角速率失跟，导致垂起航向发散",
"outcome":"loss_of_control","primary_id":"yaw",
"causal_chain":["偏航RMS 35","阻尼不足","航向发散"],
"overview":"垂起，RATE充足",
"timeline":["解锁后偏航RMS升高"],
"mechanism":"偏航阻尼不足",
"hypotheses":[
  {"id":"yaw","title":"偏航失跟","verdict":"support","evidence":"RMS 35","action":"先查 yaw D","score":0.82},
  {"id":"vibe","title":"高频振动","verdict":"exclude","evidence":"高带能量低","action":"无需加滤波","score":0.12},
  {"id":"sample","title":"样本不足","verdict":"排除","evidence":"5万点","action":"可评估","score":0.1},
  {"id":"spike","title":"俯仰尖峰","verdict":"weak","evidence":"峰值418","action":"看模式切换","score":0.4}
],
"excluded":["IMU损坏"],
"suggestions":["只改偏航一组"],
"confidence":0.73}
```
''';
    final wf = ArdupilotPidAiWorkflowResult.tryParse(raw);
    expect(wf, isNotNull);
    expect(wf!.verdictLine, contains('偏航角速率失跟'));
    expect(wf.outcome, 'loss_of_control');
    expect(wf.primaryId, 'yaw');
    expect(wf.hypotheses.length, 4);
    expect(wf.hypotheses.first.verdict, 'support');
    expect(wf.hypotheses[2].verdict, 'exclude');
    expect(wf.confidence, closeTo(0.73, 1e-9));

    final r = ArdupilotPidTuneAnalysisResult(
      isCopter: false,
      isQuadplaneDualRatePid: true,
      parmCount: 1474,
      rateSampleCount: 51270,
      warnings: const [],
      rollSeries: _emptySeries('roll'),
      pitchSeries: _emptySeries('pitch'),
      yawSeries: _emptySeries('yaw'),
      rollSpectrum: _emptySpec(),
      pitchSpectrum: _emptySpec(),
      yawSpectrum: _emptySpec(),
      rollMetrics: _m(axis: 'Roll', rms: 6, peak: 20),
      pitchMetrics: _m(axis: 'Pitch', rms: 16.4, peak: 418),
      yawMetrics: _m(axis: 'Yaw', rms: 35.6, peak: 142),
      currentPidSubset: const {'PTCH_RATE_P': 0.04},
      ruleSuggestedPid: const {'PTCH_RATE_P': 0.0432},
      finalSuggestedPid: const {'PTCH_RATE_P': 0.0432},
      mergeNotes: '',
      aiWorkflow: wf,
    );
    final report = ArdupilotPidTroubleshoot.build(r, zh: true);
    expect(report.usedAiWorkflow, isTrue);
    expect(report.summary, contains('偏航角速率失跟'));
    expect(report.items.first.title, '偏航失跟');
    expect(report.localItems, isNotEmpty);
    expect(report.toPlainText(zh: true), contains('最终结论'));
  });

  test('parses nested workflow key from combined AI JSON', () {
    const raw =
        '{"suggested_params":{"PTCH_RATE_P":0.04},"rationale":"ok","confidence":0.5,'
        '"workflow":{"one_line":"ok","hypotheses":['
        '{"title":"A","verdict":"weak","score":0.5},'
        '{"title":"B","verdict":"support","score":0.7},'
        '{"title":"C","verdict":"exclude","score":0.2},'
        '{"title":"D","verdict":"weak","score":0.4}]}}';
    final wf = ArdupilotPidAiWorkflowResult.tryParse(raw);
    expect(wf, isNotNull);
    expect(wf!.hypotheses.length, 4);
    expect(wf.oneLine, 'ok');
  });
}
