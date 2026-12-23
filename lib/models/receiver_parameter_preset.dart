/// 接收机快速设置参数辅助（ArduPilot SERIAL PROTOCOL=23 = RCIN）
class ReceiverParameterPreset {
  static const int rcinProtocol = 23;
  static const int serialProtocolNone = -1;

  /// 查找除 keepPort 外配置为 RCIN 的串口
  static List<int> findOtherRcinPorts(
    Map<String, dynamic> parameters,
    int keepPort,
  ) {
    final ports = <int>[];
    for (final key in parameters.keys) {
      final match = RegExp(r'^SERIAL(\d+)_PROTOCOL$').firstMatch(key.toString());
      if (match != null) {
        final port = int.tryParse(match.group(1)!);
        final val = parameters[key];
        if (port != null &&
            port != keepPort &&
            val != null &&
            val.toInt() == rcinProtocol) {
          ports.add(port);
        }
      }
    }
    ports.sort();
    return ports;
  }

  /// 将除 keepPort 外的 RCIN 串口设为 None（-1）
  static Map<String, double> clearOtherRcinPorts(
    Map<String, double> existingParams,
    int keepPort,
  ) {
    final result = <String, double>{};
    for (final key in existingParams.keys) {
      final match = RegExp(r'^SERIAL(\d+)_PROTOCOL$').firstMatch(key);
      if (match != null) {
        final port = int.tryParse(match.group(1)!);
        if (port != null &&
            port != keepPort &&
            existingParams[key]!.toInt() == rcinProtocol) {
          result[key] = serialProtocolNone.toDouble();
        }
      }
    }
    return result;
  }
}
