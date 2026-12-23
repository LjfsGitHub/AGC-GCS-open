import 'dart:math' as math;

import 'ardupilot_pid_log_extractor.dart';
import 'ardupilot_pid_spectrum.dart';
import 'ardupilot_pid_tune_models.dart';

/// 中间计算结果（序列 + 频谱 + 指标）
class ArdupilotPidIntermediate {
  ArdupilotPidIntermediate({
    required this.sampleHz,
    required this.rollSeries,
    required this.pitchSeries,
    required this.yawSeries,
    required this.rollSpectrum,
    required this.pitchSpectrum,
    required this.yawSpectrum,
    required this.rollMetrics,
    required this.pitchMetrics,
    required this.yawMetrics,
  });

  final double sampleHz;
  final ArdupilotPidAxisSeries rollSeries;
  final ArdupilotPidAxisSeries pitchSeries;
  final ArdupilotPidAxisSeries yawSeries;
  final ArdupilotPidSpectrum rollSpectrum;
  final ArdupilotPidSpectrum pitchSpectrum;
  final ArdupilotPidSpectrum yawSpectrum;
  final ArdupilotPidAxisMetrics rollMetrics;
  final ArdupilotPidAxisMetrics pitchMetrics;
  final ArdupilotPidAxisMetrics yawMetrics;
}

/// 从提取结果生成绑图序列、频谱与指标
class ArdupilotPidResponseAnalyzer {
  ArdupilotPidResponseAnalyzer._();

  static const int _maxChartPoints = 1400;

  static Map<String, double> pidSubsetFromParms(
      Map<String, double> parms, bool copter) {
    final out = <String, double>{};
    for (final e in parms.entries) {
      final k = e.key;
      if (copter) {
        if (k.startsWith('ATC_RAT_RLL_') ||
            k.startsWith('ATC_RAT_PIT_') ||
            k.startsWith('ATC_RAT_YAW_')) {
          if (k.endsWith('_P') ||
              k.endsWith('_I') ||
              k.endsWith('_D') ||
              k.endsWith('_FF') ||
              k.endsWith('_IMAX')) {
            out[k] = e.value;
          }
        }
      } else {
        if (k.startsWith('RLL_RATE_') ||
            k.startsWith('PTCH_RATE_') ||
            k.startsWith('YAW_RATE_')) {
          if (k.endsWith('_P') ||
              k.endsWith('_I') ||
              k.endsWith('_D') ||
              k.endsWith('_FF')) {
            out[k] = e.value;
          }
        }
      }
    }
    return out;
  }

  /// QuadPlane / 垂起 在 Q 模式下使用的多旋翼式角速率环（`Q_A_RAT_*`）。
  static Map<String, double> pidSubsetQRate(Map<String, double> parms) {
    final out = <String, double>{};
    for (final e in parms.entries) {
      final k = e.key;
      if (k.startsWith('Q_A_RAT_RLL_') ||
          k.startsWith('Q_A_RAT_PIT_') ||
          k.startsWith('Q_A_RAT_YAW_')) {
        if (k.endsWith('_P') ||
            k.endsWith('_I') ||
            k.endsWith('_D') ||
            k.endsWith('_FF') ||
            k.endsWith('_IMAX')) {
          out[k] = e.value;
        }
      }
    }
    return out;
  }

  static ArdupilotPidIntermediate? buildIntermediate(
      ArdupilotPidExtractResult ctx) {
    final rates = ctx.rateSamples;
    // 短日志或低日志率时仍尽量出图（原 32 门槛易误杀）
    if (rates.length < 10) return null;

    final t0 = rates.first.timeUs.toDouble();
    final t1 = rates.last.timeUs.toDouble();
    final span = ((t1 - t0) / 1e6).clamp(1e-6, 1e9);
    final fs = rates.length / span;

    ArdupilotPidAxisSeries buildSeries(
      String name,
      double Function(ArdupilotRateSample) tgt,
      double Function(ArdupilotRateSample) act,
    ) {
      final step = math.max(1, (rates.length / _maxChartPoints).ceil());
      final timeS = <double>[];
      final tList = <double>[];
      final aList = <double>[];
      final eList = <double>[];
      for (var i = 0; i < rates.length; i += step) {
        final s = rates[i];
        timeS.add((s.timeUs - t0) / 1e6);
        final tt = tgt(s);
        final aa = act(s);
        tList.add(tt);
        aList.add(aa);
        eList.add(tt - aa);
      }
      return ArdupilotPidAxisSeries(
        name: name,
        timeS: timeS,
        target: tList,
        actual: aList,
        error: eList,
      );
    }

    final rollS = buildSeries('Roll', (s) => s.desRoll, (s) => s.roll);
    final pitchS = buildSeries('Pitch', (s) => s.desPitch, (s) => s.pitch);
    final yawS = buildSeries('Yaw', (s) => s.desYaw, (s) => s.yaw);

    ArdupilotPidAxisMetrics metricsFor(String axis, List<double> err) {
      if (err.isEmpty) {
        return ArdupilotPidAxisMetrics(
          axis: axis,
          sampleHz: fs,
          rmsErrorDegS: 0,
          peakErrorDegS: 0,
          meanAbsOutputProxy: 0,
          dominantHz: 0,
          highBandEnergyRatio: 0,
        );
      }
      final mean = err.reduce((a, b) => a + b) / err.length;
      var rms = 0.0;
      var peak = 0.0;
      for (final v in err) {
        final d = v - mean;
        rms += d * d;
        final ad = v.abs();
        if (ad > peak) peak = ad;
      }
      rms = math.sqrt(rms / err.length);
      final meanAbsErr =
          err.map((e) => e.abs()).reduce((a, b) => a + b) / err.length;

      final fsEff = err.length / span;
      final spec = ArdupilotPidSpectrumUtil.magnitudeSpectrum(err, fsEff);
      var domK = 0;
      var domMag = 0.0;
      var lowE = 1e-12;
      var highE = 0.0;
      for (var k = 2; k < spec.mag.length; k++) {
        final f = spec.hz[k];
        final m = spec.mag[k];
        if (m > domMag && f > 0.5) {
          domMag = m;
          domK = k;
        }
        if (f < 15) {
          lowE += m;
        } else if (f < 80) {
          highE += m;
        }
      }
      final domHz = spec.hz.isEmpty ? 0.0 : spec.hz[domK];
      final ratio = highE / (lowE + highE);

      return ArdupilotPidAxisMetrics(
        axis: axis,
        sampleHz: fs,
        rmsErrorDegS: rms,
        peakErrorDegS: peak,
        meanAbsOutputProxy: meanAbsErr,
        dominantHz: domHz,
        highBandEnergyRatio: ratio.clamp(0.0, 1.0),
      );
    }

    final rollM = metricsFor('Roll', rollS.error);
    final pitchM = metricsFor('Pitch', pitchS.error);
    final yawM = metricsFor('Yaw', yawS.error);

    ArdupilotPidSpectrum specFromErr(List<double> err) {
      final fsEff = err.length / span;
      final r = ArdupilotPidSpectrumUtil.magnitudeSpectrum(err, fsEff);
      return ArdupilotPidSpectrum(frequenciesHz: r.hz, magnitudes: r.mag);
    }

    return ArdupilotPidIntermediate(
      sampleHz: fs,
      rollSeries: rollS,
      pitchSeries: pitchS,
      yawSeries: yawS,
      rollSpectrum: specFromErr(rollS.error),
      pitchSpectrum: specFromErr(pitchS.error),
      yawSpectrum: specFromErr(yawS.error),
      rollMetrics: rollM,
      pitchMetrics: pitchM,
      yawMetrics: yawM,
    );
  }

  static ArdupilotPidTuneAnalysisResult compose(
    ArdupilotPidExtractResult ctx,
    ArdupilotPidIntermediate mid,
    Map<String, double> ruleSuggestedPid,
    Map<String, double> finalSuggestedPid, {
    String mergeNotes = '',
    String? aiRationale,
    double? aiConfidence,
    List<String> aiRawWarnings = const [],
    List<String> extraWarnings = const [],
    ArdupilotQuadplanePidTables? quadplanePidTables,
    Map<String, double>? currentPidSubsetOverride,
    ArdupilotPidAiWorkflowResult? aiWorkflow,
  }) {
    final warnings = List<String>.from(ctx.warnings)..addAll(extraWarnings);
    final current =
        currentPidSubsetOverride ?? pidSubsetFromParms(ctx.parms, ctx.isCopter);
    return ArdupilotPidTuneAnalysisResult(
      isCopter: ctx.isCopter,
      isQuadplaneDualRatePid: ctx.isQuadplaneDualRatePid,
      quadplanePidTables: quadplanePidTables,
      parmCount: ctx.parms.length,
      rateSampleCount: ctx.rateSamples.length,
      rateFromAttProxy: ctx.rateFromAttProxy,
      warnings: warnings,
      rollSeries: mid.rollSeries,
      pitchSeries: mid.pitchSeries,
      yawSeries: mid.yawSeries,
      rollSpectrum: mid.rollSpectrum,
      pitchSpectrum: mid.pitchSpectrum,
      yawSpectrum: mid.yawSpectrum,
      rollMetrics: mid.rollMetrics,
      pitchMetrics: mid.pitchMetrics,
      yawMetrics: mid.yawMetrics,
      currentPidSubset: current,
      ruleSuggestedPid: Map<String, double>.from(ruleSuggestedPid),
      finalSuggestedPid: Map<String, double>.from(finalSuggestedPid),
      mergeNotes: mergeNotes,
      aiRationale: aiRationale,
      aiConfidence: aiConfidence,
      aiRawWarnings: aiRawWarnings,
      aiWorkflow: aiWorkflow,
    );
  }
}
