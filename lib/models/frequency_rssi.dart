/// 频率RSSI数据模型
/// 对应 Java 中的 FrequencyRssi 类
class FrequencyRssi {
  final int frequency; // 频率 (MHz)
  final int rssi; // 信号强度 (short, -32768 to 32767)
  final int sortNum; // 频道号 (0-46)

  FrequencyRssi({
    required this.frequency,
    required this.rssi,
    required this.sortNum,
  });

  @override
  String toString() {
    return 'FrequencyRssi{frequency=$frequency, rssi=$rssi, sortNum=$sortNum}';
  }
}
