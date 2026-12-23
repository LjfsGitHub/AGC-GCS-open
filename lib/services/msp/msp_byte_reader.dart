import 'dart:typed_data';

class MspByteReader {
  final ByteData _data;
  final int _length;
  int offset = 0;

  MspByteReader(Uint8List bytes)
      : _data = ByteData.sublistView(bytes),
        _length = bytes.length;

  int get remaining => _length - offset;
  int get byteLength => _length;

  int readU8() {
    final v = _data.getUint8(offset);
    offset += 1;
    return v;
  }

  int readI8() {
    final v = _data.getInt8(offset);
    offset += 1;
    return v;
  }

  int readU16() {
    final v = _data.getUint16(offset, Endian.little);
    offset += 2;
    return v;
  }

  int readI16() {
    final v = _data.getInt16(offset, Endian.little);
    offset += 2;
    return v;
  }

  int readU32() {
    final v = _data.getUint32(offset, Endian.little);
    offset += 4;
    return v;
  }

  int readI32() {
    final v = _data.getInt32(offset, Endian.little);
    offset += 4;
    return v;
  }

  double readF32() {
    final v = _data.getFloat32(offset, Endian.little);
    offset += 4;
    return v;
  }

  /// 读取以 \\0 结尾的 ASCII/UTF-8 字符串（INAV 多为 ASCII）。
  String readString() {
    final bytes = <int>[];
    while (offset < _length) {
      final b = _data.getUint8(offset++);
      if (b == 0) break;
      bytes.add(b);
    }
    return String.fromCharCodes(bytes);
  }
}
