/// 附近 Remote ID 硬件扫描路径（Android 可组合；其他平台仅蓝牙有效）。
enum RidScanTransportMode {
  /// 仅 BLE OpenDroneID
  bleOnly(0),

  /// 仅 Wi‑Fi（Beacon / NaN），仅 Android
  wifiOnly(1),

  /// 蓝牙 + Wi‑Fi（默认）
  both(2);

  const RidScanTransportMode(this.storageInt);
  final int storageInt;

  static RidScanTransportMode fromStorageInt(int v) {
    switch (v) {
      case 0:
        return RidScanTransportMode.bleOnly;
      case 1:
        return RidScanTransportMode.wifiOnly;
      default:
        return RidScanTransportMode.both;
    }
  }
}
