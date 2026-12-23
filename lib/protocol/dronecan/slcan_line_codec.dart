/// Lawicel / CANable 类 SLCAN 文本行：扩展帧接收 `R` + 8 位十六进制 ID + 1 位 DLC + 数据。
/// 与常见 USB-CAN 适配器输出对齐；DroneCAN 在总线上使用扩展 ID。
({int id29, List<int> data8})? slcanDecodeRxLine(String rawLine) {
  final s = rawLine.trim();
  if (s.length < 10 || s[0] != 'R') return null;
  try {
    final id = int.parse(s.substring(1, 9), radix: 16) & 0x1FFFFFFF;
    final dlc = int.parse(s[9], radix: 16);
    if (dlc < 0 || dlc > 8) return null;
    final hex = s.length > 10 ? s.substring(10) : '';
    if (hex.length != dlc * 2) return null;
    final data = <int>[];
    for (var i = 0; i < hex.length; i += 2) {
      data.add(int.parse(hex.substring(i, i + 2), radix: 16));
    }
    while (data.length < 8) {
      data.add(0);
    }
    return (id29: id, data8: data.sublist(0, 8));
  } catch (_) {
    return null;
  }
}

/// 组播/二进制帧：4 字节小端 CAN ID（低 29 位有效）+ 1 字节 DLC + 最多 8 字节数据（总长 5+dlc）。
({int id29, List<int> data8})? slcanTryDecodeBinaryCan(List<int> bytes) {
  if (bytes.length < 5) return null;
  final dlc = bytes[4] & 0xff;
  if (dlc > 8 || bytes.length < 5 + dlc) return null;
  final id =
      (bytes[0] | (bytes[1] << 8) | (bytes[2] << 16) | (bytes[3] << 24)) &
          0x1FFFFFFF;
  final payload = bytes.sublist(5, 5 + dlc).toList();
  while (payload.length < 8) {
    payload.add(0);
  }
  return (id29: id, data8: payload.sublist(0, 8));
}

/// Lawicel 扩展帧发送：`T` + 8 位 hex ID + 1 位 hex DLC + 数据十六进制。
String slcanBuildTxExtendedLine(int id29, List<int> data) {
  final id = id29 & 0x1FFFFFFF;
  final dlc = data.length.clamp(0, 8);
  final idHex = id.toRadixString(16).toUpperCase().padLeft(8, '0');
  final sb = StringBuffer('T$idHex${dlc.toRadixString(16).toUpperCase()}');
  for (var i = 0; i < dlc; i++) {
    sb.write(data[i].toRadixString(16).toUpperCase().padLeft(2, '0'));
  }
  sb.write('\r');
  return sb.toString();
}
