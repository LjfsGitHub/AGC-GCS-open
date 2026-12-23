/// 飞控 DataFlash 日志（LOG_DATA）传输期间的全局闩。
/// 独立文件避免 MissionService ↔ FlightLogDownloadService ↔ TelemetryProvider 循环 import。
class FlightLogTransferGuard {
  static int _active = 0;
  static bool get isActive => _active > 0;

  static void begin() {
    _active++;
  }

  static void end() {
    _active--;
    if (_active < 0) _active = 0;
  }
}
