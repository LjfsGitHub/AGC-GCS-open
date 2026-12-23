import 'package:flutter/foundation.dart';

/// 实时 VIBRATION (241) 数据。
class VibrationProvider extends ChangeNotifier {
  double? vibrationX;
  double? vibrationY;
  double? vibrationZ;
  int clipping0 = 0;
  int clipping1 = 0;
  int clipping2 = 0;
  DateTime? lastUpdateAt;

  bool get hasData =>
      vibrationX != null && vibrationY != null && vibrationZ != null;

  void updateFromMessage({
    required double x,
    required double y,
    required double z,
    required int clip0,
    required int clip1,
    required int clip2,
  }) {
    vibrationX = x;
    vibrationY = y;
    vibrationZ = z;
    clipping0 = clip0;
    clipping1 = clip1;
    clipping2 = clip2;
    lastUpdateAt = DateTime.now();
    notifyListeners();
  }

  void reset() {
    vibrationX = null;
    vibrationY = null;
    vibrationZ = null;
    clipping0 = 0;
    clipping1 = 0;
    clipping2 = 0;
    lastUpdateAt = null;
    notifyListeners();
  }
}
