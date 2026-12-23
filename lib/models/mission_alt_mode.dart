/// 任务规划高度模式（对标 Mission Planner [FlightPlanner.altmode]）。
enum MissionAltMode {
  /// MAV_FRAME_GLOBAL_RELATIVE_ALT (3)
  relative,

  /// MAV_FRAME_GLOBAL (0)
  absolute,

  /// MAV_FRAME_GLOBAL_TERRAIN_ALT (10)
  terrain,
}

extension MissionAltModeX on MissionAltMode {
  int get mavlinkFrame {
    switch (this) {
      case MissionAltMode.relative:
        return 3;
      case MissionAltMode.absolute:
        return 0;
      case MissionAltMode.terrain:
        return 10;
    }
  }

  static MissionAltMode fromIndex(int index) {
    if (index < 0 || index >= MissionAltMode.values.length) {
      return MissionAltMode.relative;
    }
    return MissionAltMode.values[index];
  }

  static MissionAltMode fromMavlinkFrame(int frame) {
    switch (frame) {
      case 0:
        return MissionAltMode.absolute;
      case 10:
        return MissionAltMode.terrain;
      case 3:
      case 6:
      default:
        return MissionAltMode.relative;
    }
  }
}

/// GUIDED 引导高度 frame（对标 MP AltInputBox）。
enum GuidedAltFrame {
  absolute,
  relative,
  terrain,
}

extension GuidedAltFrameX on GuidedAltFrame {
  int get mavlinkFrame {
    switch (this) {
      case GuidedAltFrame.absolute:
        return 0;
      case GuidedAltFrame.relative:
        return 3;
      case GuidedAltFrame.terrain:
        return 10;
    }
  }

  static GuidedAltFrame fromIndex(int index) {
    if (index < 0 || index >= GuidedAltFrame.values.length) {
      return GuidedAltFrame.relative;
    }
    return GuidedAltFrame.values[index];
  }

  static GuidedAltFrame fromMavlinkFrame(int frame) {
    switch (frame) {
      case 0:
        return GuidedAltFrame.absolute;
      case 10:
        return GuidedAltFrame.terrain;
      case 3:
      case 6:
      default:
        return GuidedAltFrame.relative;
    }
  }
}
