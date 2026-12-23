/// PX4 custom_mode 位域（对齐 QGC px4_custom_mode.h / PX4CustomMode::Mode）。
library;

/// PX4 主模式（main_mode，位于 custom_mode 字节 2）。
abstract final class Px4MainMode {
  static const int manual = 1;
  static const int altCtl = 2;
  static const int posCtl = 3;
  static const int auto = 4;
  static const int acro = 5;
  static const int offboard = 6;
  static const int stabilized = 7;
  static const int rattitude = 8;
  static const int simple = 9;
}

/// AUTO 子模式（sub_mode，位于字节 3）。
abstract final class Px4SubModeAuto {
  static const int ready = 1;
  static const int takeoff = 2;
  static const int loiter = 3;
  static const int mission = 4;
  static const int rtl = 5;
  static const int land = 6;
  static const int rtgs = 7;
  static const int followTarget = 8;
  static const int precland = 9;
}

/// POSCTL 子模式。
abstract final class Px4SubModePosCtl {
  static const int posctl = 0;
  static const int orbit = 1;
}

/// 完整 custom_mode uint32 常量（与 QGC PX4CustomMode::Mode 一致）。
abstract final class Px4CustomMode {
  static const int manual = Px4MainMode.manual << 16;
  static const int stabilized = Px4MainMode.stabilized << 16;
  static const int acro = Px4MainMode.acro << 16;
  static const int rattitude = Px4MainMode.rattitude << 16;
  static const int altCtl = Px4MainMode.altCtl << 16;
  static const int offboard = Px4MainMode.offboard << 16;
  static const int simple = Px4MainMode.simple << 16;

  static const int posCtlPosctl =
      (Px4MainMode.posCtl << 16) | (Px4SubModePosCtl.posctl << 24);
  static const int posCtlOrbit =
      (Px4MainMode.posCtl << 16) | (Px4SubModePosCtl.orbit << 24);

  static const int autoLoiter =
      (Px4MainMode.auto << 16) | (Px4SubModeAuto.loiter << 24);
  static const int autoMission =
      (Px4MainMode.auto << 16) | (Px4SubModeAuto.mission << 24);
  static const int autoRtl =
      (Px4MainMode.auto << 16) | (Px4SubModeAuto.rtl << 24);
  static const int autoLand =
      (Px4MainMode.auto << 16) | (Px4SubModeAuto.land << 24);
  static const int autoFollowTarget =
      (Px4MainMode.auto << 16) | (Px4SubModeAuto.followTarget << 24);
  static const int autoPrecland =
      (Px4MainMode.auto << 16) | (Px4SubModeAuto.precland << 24);
  static const int autoReady =
      (Px4MainMode.auto << 16) | (Px4SubModeAuto.ready << 24);
  static const int autoRtgs =
      (Px4MainMode.auto << 16) | (Px4SubModeAuto.rtgs << 24);
  static const int autoTakeoff =
      (Px4MainMode.auto << 16) | (Px4SubModeAuto.takeoff << 24);

  static int mainModeFromCustom(int customMode) =>
      (customMode >> 16) & 0xFF;

  static int subModeFromCustom(int customMode) =>
      (customMode >> 24) & 0xFF;
}
