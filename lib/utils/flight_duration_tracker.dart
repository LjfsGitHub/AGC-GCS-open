/// 解锁期间累计飞行时长（上锁暂停；再次解锁时清零，对应当次飞行）。
class FlightDurationTracker {
  DateTime? _armedSince;
  Duration _accumulated = Duration.zero;
  bool _wasArmed = false;

  /// 同步解锁状态；[isArmed] 为 true 时开始/继续计时，false 时暂停。
  void syncArmed(bool isArmed) {
    if (isArmed && !_wasArmed) {
      _accumulated = Duration.zero;
      _armedSince = DateTime.now();
    } else if (!isArmed && _wasArmed) {
      _accumulated += _elapsedSinceArmed();
      _armedSince = null;
    }
    _wasArmed = isArmed;
  }

  Duration _elapsedSinceArmed() {
    final since = _armedSince;
    if (since == null) return Duration.zero;
    return DateTime.now().difference(since);
  }

  /// 当前应显示的飞行时长（解锁中实时增长）。
  Duration get current {
    if (_armedSince != null) {
      return _accumulated + _elapsedSinceArmed();
    }
    return _accumulated;
  }

  int get totalSeconds => current.inSeconds;

  void reset() {
    _armedSince = null;
    _accumulated = Duration.zero;
    _wasArmed = false;
  }

  /// `mm:ss` 或 `hh:mm:ss`（超过 1 小时）。
  static String format(Duration duration) {
    final totalSec = duration.inSeconds.clamp(0, 359999);
    final h = totalSec ~/ 3600;
    final m = (totalSec % 3600) ~/ 60;
    final s = totalSec % 60;
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:'
          '${m.toString().padLeft(2, '0')}:'
          '${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }
}
