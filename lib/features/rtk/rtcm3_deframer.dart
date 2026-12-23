import 'dart:typed_data';

/// 从字节流中提取完整 RTCM3 帧（0xD3 起始，10 位长度 + 数据 + 24 位 CRC）。
/// 与 Mission Planner `rtcm3.Read` 的“产出完整包”语义对齐，供 NTRIP 二进制流使用。
class Rtcm3Deframer {
  final List<int> _buf = [];

  /// 喂入字节；每解析出一帧调用 [onFrame]（含帧头与 CRC）。
  void feed(List<int> chunk, void Function(Uint8List frame) onFrame) {
    _buf.addAll(chunk);
    while (_tryExtract(onFrame)) {}
  }

  void clear() => _buf.clear();

  bool _tryExtract(void Function(Uint8List frame) onFrame) {
    while (_buf.isNotEmpty && _buf[0] != 0xD3) {
      _buf.removeAt(0);
    }
    if (_buf.length < 6) return false;

    final len = ((_buf[1] & 0x03) << 8) | _buf[2];
    if (len < 0 || len > 1023) {
      _buf.removeAt(0);
      return true;
    }
    final total = len + 6;
    if (_buf.length < total) return false;

    onFrame(Uint8List.fromList(_buf.sublist(0, total)));
    _buf.removeRange(0, total);
    return true;
  }
}
