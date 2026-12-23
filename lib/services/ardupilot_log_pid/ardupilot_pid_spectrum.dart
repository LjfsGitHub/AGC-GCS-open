import 'dart:math' as math;

/// 简易频谱（固定长度朴素 DFT，用于趋势图与高频能量比）
class ArdupilotPidSpectrumUtil {
  ArdupilotPidSpectrumUtil._();

  static ({List<double> hz, List<double> mag}) magnitudeSpectrum(
    List<double> signal,
    double sampleHz, {
    int targetPoints = 512,
  }) {
    // 短时序列仍给粗略频谱；与 buildIntermediate 最低采样数对齐
    if (signal.length < 8 || sampleHz <= 1) {
      return (hz: <double>[], mag: <double>[]);
    }
    final cap = targetPoints.clamp(256, 1024);
    final x = List<double>.generate(cap, (i) {
      if (signal.length == 1) return signal[0];
      final idx = (i * (signal.length - 1) / (cap - 1))
          .floor()
          .clamp(0, signal.length - 1);
      return signal[idx];
    });
    final n = x.length;
    final mean = x.reduce((a, b) => a + b) / n;
    for (var i = 0; i < n; i++) {
      x[i] -= mean;
    }
    final win = List<double>.generate(n, (i) {
      if (n <= 1) return 1.0;
      return 0.5 * (1 - math.cos(2 * math.pi * i / (n - 1)));
    });
    var winSum = 0.0;
    for (var i = 0; i < n; i++) {
      x[i] *= win[i];
      winSum += win[i];
    }
    final winNorm = (winSum / n).clamp(0.05, 1.0);
    final half = n ~/ 2;
    final mag = List<double>.filled(half, 0);
    final hz = List<double>.filled(half, 0);
    for (var k = 0; k < half; k++) {
      double re = 0, im = 0;
      for (var t = 0; t < n; t++) {
        final ang = -2 * math.pi * k * t / n;
        re += x[t] * math.cos(ang);
        im += x[t] * math.sin(ang);
      }
      mag[k] = math.sqrt(re * re + im * im) / (n * winNorm);
      hz[k] = k * sampleHz / n;
    }
    return (hz: hz, mag: mag);
  }
}
