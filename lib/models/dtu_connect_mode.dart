/// 4G 模块连接模式。
enum DtuCloudConnectMode {
  /// MAVLink 数传 + GPS（:5003）
  telemetry,

  /// 仅定位器：REST 轮询 GPS，不建立 MAVLink
  locatorOnly,
}

extension DtuCloudConnectModeStorage on DtuCloudConnectMode {
  String get storageValue =>
      this == DtuCloudConnectMode.locatorOnly ? 'locatorOnly' : 'telemetry';

  static DtuCloudConnectMode fromStorage(String? raw) {
    if (raw == 'locatorOnly') return DtuCloudConnectMode.locatorOnly;
    return DtuCloudConnectMode.telemetry;
  }
}
