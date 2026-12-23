import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/services/ardupilot_packed_params.dart';

void main() {
  group('ArduPilotPackedParamFile', () {
    test('decodes all supported value types', () {
      final bytes = _file([
        _entry('I8', 1, -8),
        _entry('I16', 2, -1600),
        _entry('I32', 3, -320000),
        _entry('FLOAT', 4, 12.5),
      ]);

      final values = ArduPilotPackedParamFile.decode(bytes);

      expect(values.map((e) => e.value), [-8, -1600, -320000, 12.5]);
      expect(values.map((e) => e.mavParamType), [2, 4, 6, 9]);
    });

    test('decodes explicit and implicit defaults', () {
      final bytes = _file([
        _entry('A', 2, 8),
        _entry('B', 2, 9, defaultValue: 3),
      ], withDefaults: true);

      final values = ArduPilotPackedParamFile.decode(bytes);

      expect(values[0].defaultValue, 8);
      expect(values[1].defaultValue, 3);
    });

    test('decodes prefix-compressed names and padding', () {
      final bytes = _file([
        _entry('SERVO1_MIN', 2, 1000),
        [0, 0, ..._entry('SERVO1_MAX', 2, 2000, previous: 'SERVO1_MIN')],
      ]);

      final values = ArduPilotPackedParamFile.decode(bytes);

      expect(values.map((e) => e.name), ['SERVO1_MIN', 'SERVO1_MAX']);
    });

    test('rejects a truncated value', () {
      final bytes = _file([_entry('VALUE', 3, 12)]);
      expect(
        () =>
            ArduPilotPackedParamFile.decode(bytes.sublist(0, bytes.length - 1)),
        throwsFormatException,
      );
    });

    test('rejects an invalid magic', () {
      final bytes = _file([_entry('VALUE', 1, 1)]);
      bytes[0] = 0;
      expect(
        () => ArduPilotPackedParamFile.decode(bytes),
        throwsFormatException,
      );
    });

    test('rejects a parameter count mismatch', () {
      final bytes = _file([_entry('VALUE', 1, 1)]);
      ByteData.sublistView(bytes).setUint16(2, 2, Endian.little);
      expect(
        () => ArduPilotPackedParamFile.decode(bytes),
        throwsFormatException,
      );
    });

    test('MAVFTP 缓冲区尾部补 0 不算损坏，仍可整份解码', () {
      // Burst 按 open 返回的 fileSize 分配缓冲区，虚拟文件实际更短时尾部是 0。
      // 这类填充必须能正常解码，否则每次都会误判失败、白白回退逐条拉参。
      final base = _file([_entry('A', 1, 1), _entry('B', 1, 2)]);
      final bytes = Uint8List.fromList([...base, 0, 0, 0, 0]);
      final values = ArduPilotPackedParamFile.decode(bytes);
      expect(values.map((e) => e.value), [1, 2]);
    });

    test('中间整块丢包填 0 必须拒绝，绝不显示半份参数', () {
      // 飞控参数显示错值比加载慢更危险：宁可回退逐条拉参，也不能把
      // 0 填充当成参数值显示出来。
      final bytes = _file([_entry('AAA', 1, 1), _entry('BBB', 1, 2)]);
      final secondEntryOffset = 6 + _entry('AAA', 1, 1).length;
      bytes.setRange(
        secondEntryOffset,
        bytes.length,
        List<int>.filled(bytes.length - secondEntryOffset, 0),
      );
      expect(
        () => ArduPilotPackedParamFile.decode(bytes),
        throwsFormatException,
      );
    });
  });
}

Uint8List _file(
  List<List<int>> entries, {
  bool withDefaults = false,
}) {
  final count = entries.length;
  final builder = BytesBuilder(copy: false);
  final header = Uint8List(6);
  final data = ByteData.sublistView(header);
  data.setUint16(0, withDefaults ? 0x671c : 0x671b, Endian.little);
  data.setUint16(2, count, Endian.little);
  data.setUint16(4, count, Endian.little);
  builder.add(header);
  for (final entry in entries) {
    builder.add(entry);
  }
  return builder.takeBytes();
}

List<int> _entry(
  String name,
  int type,
  num value, {
  num? defaultValue,
  String previous = '',
}) {
  var common = 0;
  while (common < name.length &&
      common < previous.length &&
      common < 15 &&
      name.codeUnitAt(common) == previous.codeUnitAt(common)) {
    common++;
  }
  final suffix = name.substring(common);
  final flags = defaultValue == null ? 0 : 1;
  return [
    type | (flags << 4),
    common | ((suffix.length - 1) << 4),
    ...ascii.encode(suffix),
    ..._value(type, value),
    if (defaultValue != null) ..._value(type, defaultValue),
  ];
}

List<int> _value(int type, num value) {
  final length = type == 1 ? 1 : (type == 2 ? 2 : 4);
  final bytes = Uint8List(length);
  final data = ByteData.sublistView(bytes);
  switch (type) {
    case 1:
      data.setInt8(0, value.toInt());
      break;
    case 2:
      data.setInt16(0, value.toInt(), Endian.little);
      break;
    case 3:
      data.setInt32(0, value.toInt(), Endian.little);
      break;
    case 4:
      data.setFloat32(0, value.toDouble(), Endian.little);
      break;
  }
  return bytes;
}
