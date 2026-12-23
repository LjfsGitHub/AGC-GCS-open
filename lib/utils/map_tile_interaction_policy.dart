/// 主地图手势状态：拖动/缩放期间减少瓦片磁盘读写，避免松手时读盘洪峰卡顿。
class MapTileInteractionPolicy {
  MapTileInteractionPolicy._();

  static bool _userGestureActive = false;
  static final List<void Function()> _gestureEndedListeners = [];
  static final List<void Function(bool active)> _gestureChangedListeners = [];

  static bool get userGestureActive => _userGestureActive;

  /// 为 true 时瓦片加载优先内存，磁盘读/写推迟到手势结束。
  static bool get deferDiskTileIo => _userGestureActive;

  static void addGestureEndedListener(void Function() listener) {
    if (!_gestureEndedListeners.contains(listener)) {
      _gestureEndedListeners.add(listener);
    }
  }

  static void removeGestureEndedListener(void Function() listener) {
    _gestureEndedListeners.remove(listener);
  }

  static void addGestureChangedListener(void Function(bool active) listener) {
    if (!_gestureChangedListeners.contains(listener)) {
      _gestureChangedListeners.add(listener);
    }
  }

  static void removeGestureChangedListener(void Function(bool active) listener) {
    _gestureChangedListeners.remove(listener);
  }

  static void setUserGestureActive(bool active) {
    if (_userGestureActive == active) return;
    _userGestureActive = active;
    for (final listener
        in List<void Function(bool)>.from(_gestureChangedListeners)) {
      listener(active);
    }
    if (!active) {
      for (final listener in List<void Function()>.from(_gestureEndedListeners)) {
        listener();
      }
    }
  }
}
