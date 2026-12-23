class InavStatus {
  final int cycleTimeUs;
  final int i2cError;
  final int activeSensors;
  final int cpuLoad;
  final int profile;
  final int batteryProfile;
  final int mixerProfile;
  final int armingFlags; // u32

  const InavStatus({
    required this.cycleTimeUs,
    required this.i2cError,
    required this.activeSensors,
    required this.cpuLoad,
    required this.profile,
    required this.batteryProfile,
    required this.mixerProfile,
    required this.armingFlags,
  });
}

class InavAnalog {
  final bool batteryFullWhenPluggedIn;
  final bool useCapacityThresholds;
  final int batteryState;
  final int cellCount;
  final double voltageV;
  final double currentA;
  final double powerW;
  final int mAhDrawn;
  final int mWhDrawn;
  final int remainingCapacity;
  final int batteryPercent;
  final int rssi; // 0-1023

  const InavAnalog({
    required this.batteryFullWhenPluggedIn,
    required this.useCapacityThresholds,
    required this.batteryState,
    required this.cellCount,
    required this.voltageV,
    required this.currentA,
    required this.powerW,
    required this.mAhDrawn,
    required this.mWhDrawn,
    required this.remainingCapacity,
    required this.batteryPercent,
    required this.rssi,
  });
}

class InavAttitude {
  /// degrees
  final double rollDeg;

  /// degrees
  final double pitchDeg;

  /// degrees
  final double yawDeg;

  const InavAttitude({
    required this.rollDeg,
    required this.pitchDeg,
    required this.yawDeg,
  });
}

class InavRawGps {
  final int fixType; // 0 none, 1 2D, 2 3D (typical)
  final int numSat;
  final int latE7;
  final int lonE7;
  final int altCm;
  final int speedCmS;
  final int groundCourseCdeg;
  final int hdop;

  const InavRawGps({
    required this.fixType,
    required this.numSat,
    required this.latE7,
    required this.lonE7,
    this.altCm = 0,
    this.speedCmS = 0,
    this.groundCourseCdeg = 0,
    this.hdop = 0,
  });

  double get latDeg => latE7 / 10000000.0;
  double get lonDeg => lonE7 / 10000000.0;
  double get altM => altCm / 100.0;
  double get speedMS => speedCmS / 100.0;
}

/// GPS 统计（MSP_GPSSTATISTICS 166）
class InavGpsStatistics {
  final int messageDt; // ms
  final int errors;
  final int timeouts;
  final int packetCount;
  final int hdop;
  final int eph;
  final int epv;

  /// u-blox 硬件版本（`MSP_GPSSTATISTICS` 第 20 字节，固件在 payload>=21 时提供）。
  /// 官方 `MSPHelper.js:237-240` 用它做 GPS 型号自动识别（`0x48/0x49/0x4A`）。
  final int hwVersion;

  const InavGpsStatistics({
    required this.messageDt,
    required this.errors,
    required this.timeouts,
    required this.packetCount,
    required this.hdop,
    required this.eph,
    required this.epv,
    this.hwVersion = 0,
  });

  double get messageRateHz => messageDt > 0 ? 1000.0 / messageDt : 0;
}

/// 返航相关（MSP_COMP_GPS 107）
class InavCompGps {
  /// 单位是**米**，不是厘米：`MSP_COMP_GPS` 直接回 `sbufWriteU16(dst, GPS_distanceToHome)`
  /// （官方镜像 `inav/src/main/fc/fc_msp.c:1056`），而固件里 `GPS_distanceToHome` 就是米 ——
  /// `osd.c:2109` 用它时还要 `* 100` 才换到厘米。官方配置器同样按米显示
  /// （`tabs/gps.js:486`：`distanceToHome + ' m'`）。
  final int distanceToHomeM;
  final int directionToHomeCdeg;
  final int update;

  const InavCompGps({
    required this.distanceToHomeM,
    required this.directionToHomeCdeg,
    required this.update,
  });
}
