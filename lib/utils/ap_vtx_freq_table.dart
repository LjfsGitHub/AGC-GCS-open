/// ArduPilot VTX 频段/频道频点与功率映射工具。
library;

/// AP `VTX_BAND` code 0–4 对应 5.8G 常用频段 A/B/E/Airwave/RaceBand。
class ApVtxFreqTable {
  ApVtxFreqTable._();

  /// [bandCode] AP VTX_BAND；[channel] 0–7 → CH1–CH8。
  static const List<List<int>> freqMhz58G = [
    [5865, 5845, 5825, 5805, 5785, 5765, 5745, 5725], // 0 Band A
    [5733, 5752, 5771, 5790, 5809, 5828, 5847, 5866], // 1 Band B
    [5705, 5685, 5665, 5645, 5885, 5905, 5925, 5945], // 2 Band E
    [5740, 5760, 5780, 5800, 5820, 5840, 5860, 5880], // 3 Airwave (Fatshark F)
    [5658, 5695, 5732, 5769, 5806, 5843, 5880, 5917], // 4 RaceBand
  ];

  static const List<String> bandLetters58G = ['A', 'B', 'E', 'F', 'R'];

  /// 常用功率档位 (mW)，UI 展示用。
  static const List<int> commonPowerMw = [25, 200, 400, 500, 800, 1000];

  static bool hasLocalFreqTable(int bandCode) =>
      bandCode >= 0 && bandCode < freqMhz58G.length;

  static int? frequencyMhz(int bandCode, int channel) {
    if (!hasLocalFreqTable(bandCode)) return null;
    final c = channel.clamp(0, 7);
    return freqMhz58G[bandCode][c];
  }

  static String labelForBandChannel(int bandCode, int channel) {
    final freq = frequencyMhz(bandCode, channel);
    if (freq == null) return 'CH${channel + 1}';
    final letter =
        bandLetters58G[bandCode.clamp(0, bandLetters58G.length - 1)];
    return '$letter${channel + 1} $freq MHz';
  }

  /// `VTX_POWER` 表示相对 [maxPowerMw] 的 1–1000 等级。
  static int powerMwToVtxParam(int mw, int maxPowerMw) {
    final max = maxPowerMw.clamp(25, 1000);
    return ((mw / max) * 1000).round().clamp(1, 1000);
  }

  static int powerMwFromVtxParam(double param, int maxPowerMw) {
    final max = maxPowerMw.clamp(25, 1000);
    return ((param / 1000) * max).round().clamp(25, max);
  }

  /// 将 [mw] 映射到最接近的常用档位标签。
  static String powerMwLabel(int mw) => '${mw} mW';

  static int nearestCommonPowerMw(int mw) {
    var best = commonPowerMw.first;
    var bestDiff = (mw - best).abs();
    for (final p in commonPowerMw) {
      final diff = (mw - p).abs();
      if (diff < bestDiff) {
        best = p;
        bestDiff = diff;
      }
    }
    return best;
  }
}
