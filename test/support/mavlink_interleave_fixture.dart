import 'dart:math';

/// 将多个 MAVLink 来源的完整帧按确定性顺序混合到同一字节流。
class MavlinkInterleaveFixture {
  const MavlinkInterleaveFixture._();

  static List<int> roundRobin(List<List<List<int>>> framesBySource) {
    final output = <int>[];
    final maxFrames = framesBySource.fold<int>(
      0,
      (maxValue, frames) => max(maxValue, frames.length),
    );
    for (var frameIndex = 0; frameIndex < maxFrames; frameIndex++) {
      for (final sourceFrames in framesBySource) {
        if (frameIndex < sourceFrames.length) {
          output.addAll(sourceFrames[frameIndex]);
        }
      }
    }
    return output;
  }

  static List<int> seeded(
    List<List<int>> frames, {
    int seed = 0x5A17,
  }) {
    final shuffled = List<List<int>>.from(frames);
    shuffled.shuffle(Random(seed));
    return [for (final frame in shuffled) ...frame];
  }
}
