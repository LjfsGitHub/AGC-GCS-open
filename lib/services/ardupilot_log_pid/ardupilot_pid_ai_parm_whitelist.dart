/// 供 AI 参考的 PARM 白名单（档位 A）：机型/滤波/空速等与角速率环相关的少量键，非全量参数表。
class ArdupilotPidAiParmWhitelist {
  ArdupilotPidAiParmWhitelist._();

  static const List<String> _common = [
    'FRAME_CLASS',
    'FRAME_TYPE',
    'AUTOTUNE_AXES',
    'AUTOTUNE_LEVEL',
    'INS_GYRO_FILTER',
    'INS_ACCEL_FILTER',
    'SCHED_LOOP_RATE',
    'ATC_INPUT_TC',
    'ATC_RAT_RLL_FILT',
    'ATC_RAT_PIT_FILT',
    'ATC_RAT_YAW_FILT',
  ];

  static const List<String> _copterExtra = [
    'ATC_THR_MIX_MIN',
    'ATC_THR_MIX_MAX',
    'ATC_ANG_RLL_P',
    'ATC_ANG_PIT_P',
    'ATC_ANG_YAW_P',
  ];

  static const List<String> _planeExtra = [
    'ARSPD_ENABLE',
    'AIRSPEED_MIN',
    'AIRSPEED_MAX',
    'ARSPD_FBW_MIN',
    'ARSPD_FBW_MAX',
    'SCALING_SPEED',
    'TRIM_THROTTLE',
    'PTCH_TRIM_DEG',
    'ROLL_LIMIT_DEG',
    'PTCH_LIM_MAX_DEG',
    'PTCH_LIM_MIN_DEG',
    'STAB_PITCH_DOWN',
    'KFF_RDDRMIX',
    'RLL2SRV_RMAX',
    'PTCH2SRV_RMAX',
  ];

  static const List<String> _quadplaneExtra = [
    'Q_ENABLE',
    'Q_FRAME_CLASS',
    'Q_FRAME_TYPE',
    'Q_A_RAT_RLL_P',
    'Q_A_RAT_PIT_P',
    'Q_A_RAT_YAW_P',
  ];

  /// 从日志末态 PARM 中抽取白名单子集（缺失键不出现）。
  static Map<String, double> buildSummary(
    Map<String, double> parms, {
    required bool isCopter,
    required bool isQuadplaneDualRatePid,
  }) {
    final keys = <String>{..._common};
    if (isCopter) {
      keys.addAll(_copterExtra);
    } else {
      keys.addAll(_planeExtra);
    }
    if (isQuadplaneDualRatePid) {
      keys.addAll(_quadplaneExtra);
    }
    final out = <String, double>{};
    for (final k in keys) {
      final v = parms[k];
      if (v != null) {
        out[k] = v;
      }
    }
    return out;
  }
}
