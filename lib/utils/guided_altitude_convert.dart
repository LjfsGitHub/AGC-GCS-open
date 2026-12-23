import '../models/mission_alt_mode.dart';

/// GUIDED 高度 frame 换算（多旋翼实际下发相对 HOME）。
class GuidedAltitudeConvert {
  GuidedAltitudeConvert._();

  /// 将用户输入高度转为相对 HOME 高度（米），供 Copter DO_REPOSITION / SET_POSITION。
  static double toRelativeHomeM({
    required double altM,
    required GuidedAltFrame frame,
    required double homeMslM,
    double? terrainMslAtTargetM,
  }) {
    switch (frame) {
      case GuidedAltFrame.absolute:
        return altM - homeMslM;
      case GuidedAltFrame.relative:
        return altM;
      case GuidedAltFrame.terrain:
        if (terrainMslAtTargetM != null) {
          return altM + terrainMslAtTargetM - homeMslM;
        }
        return altM;
    }
  }
}
