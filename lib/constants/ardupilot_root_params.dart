/// ArduPilot 根参数集合
///
/// 这些参数必须先行设置并重启飞控后，才能使相关子参数在飞控参数树中出现。
/// 例如：Q_ENABLE 设为 1 后需重启，Q_* 参数才会可用。
const Set<String> ardupilotRootParameters = {
  'Q_ENABLE',
  'CAN_P1_DRIVER',
  'CAN_P2_DRIVER',
  'EK3_ENABLE',
  'GPS_TYPE',
  // ArduPilot 4.5+ 把 GPS_TYPE 更名为 GPS1_TYPE / GPS2_TYPE。
  // 2026-11-16 用 AET-405-Mini（ArduPlane V4.7.1）实测：参数表里只有
  // GPS1_TYPE/GPS2_TYPE，没有 GPS_TYPE，只列 GPS_TYPE 会导致根参数检测失效。
  'GPS1_TYPE',
  'GPS2_TYPE',
  'BATT_MONITOR',
  'ARSPD_TYPE',
};
