class UomPacketEncoder {
  /// 版本 V1.X，X 范围 0~31（低 5 bit）。
  List<int> encode({
    required Map<int, List<int>> items,
    int versionMinor = 0,
  }) {
    final sortedIds = items.keys.toList()..sort();
    final content = <int>[];
    for (final id in sortedIds) {
      content.addAll(items[id] ?? const <int>[]);
    }
    final flags = _buildFlags(sortedIds);
    final payloadLen = content.length.clamp(1, 200);
    final versionByte = 0x20 | (versionMinor & 0x1F); // 001xxxxx
    return <int>[
      0xFF, // 数据类型
      versionByte,
      payloadLen,
      ...flags,
      ...content,
    ];
  }

  List<int> _buildFlags(List<int> ids) {
    final bytes = <int>[];
    for (int group = 0; group < 3; group += 1) {
      int value = 0;
      for (int offset = 0; offset < 7; offset += 1) {
        final id = group * 7 + offset + 1;
        if (ids.contains(id)) {
          value |= (0x80 >> offset);
        }
      }
      final hasNext = group < 2 && ids.any((int id) => id > (group + 1) * 7);
      if (hasNext) {
        value |= 0x01; // 扩展标志位
      }
      if (value != 0 || bytes.isNotEmpty || hasNext) {
        bytes.add(value);
      }
    }
    if (bytes.isEmpty) {
      return const <int>[0x00];
    }
    bytes[bytes.length - 1] &= 0xFE; // 最后一个扩展位必须为 0
    return bytes;
  }

  String toHexNoSpace(List<int> bytes, {bool upperCase = true}) {
    final b = StringBuffer();
    for (final v in bytes) {
      b.write(v.toRadixString(16).padLeft(2, '0'));
    }
    final s = b.toString();
    return upperCase ? s.toUpperCase() : s.toLowerCase();
  }
}
