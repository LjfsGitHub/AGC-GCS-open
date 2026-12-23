/// 任务上传期间的全局闩。
/// 避免 TelemetryProvider 自动 MISSION 下载与规划页上传抢同一套任务协议。
class MissionProtocolGuard {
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
