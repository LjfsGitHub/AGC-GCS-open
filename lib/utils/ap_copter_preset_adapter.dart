import 'ap_firmware_version.dart';
import '../firmware/apm/ap_copter_47_parameter_profile.dart';

/// 将多轴机架「规范预设」适配为当前 ArduPilot 版本可写入的参数名与数值。
abstract final class ApCopterPresetAdapter {
  /// [canonical] 为内部规范值（ANGLE_MAX 用百分度 4500=45°，速度用 cm/s）。
  /// 若提供 [fcParameters]，仅保留飞控上已存在的参数名（避免写入无效名）。
  static Map<String, double> adapt({
    required Map<String, double> canonical,
    ApFirmwareVersion? version,
    Map<String, dynamic>? fcParameters,
  }) {
    var out = Map<String, double>.from(canonical);
    // ARMING_CHECK=0 表示关闭全部解锁检查；4.7 会映射成 ARMING_SKIPCHK=-1，
    // 即跳过当前及未来所有非强制检查。这属于高危险操作，预设适配不应代替
    // 用户做决定：直接丢弃该项，由用户在解锁检查页显式确认后再写入。
    // 注意只作用于预设路径，ApArmingCheckMask 的通用位掩码转换保持不变。
    out.removeWhere((key, value) => key == 'ARMING_CHECK' && value == 0);
    out = _dropLegacyAliases(out);

    if (ApCopter47ParameterProfile.uses47(
      version: version,
      parameters: fcParameters,
    )) {
      out = _toSiUnits(out);
    }

    if (fcParameters != null && fcParameters.isNotEmpty) {
      out = _filterExisting(out, fcParameters);
    }

    return out;
  }

  /// 旧版误用名 → 4.5/4.6 官方名（若目标键已存在则保留原值）。
  static Map<String, double> _dropLegacyAliases(Map<String, double> src) {
    const renames = {
      'ATC_RAT_RLL_FILT': 'ATC_RAT_RLL_FLTT',
      'ATC_RAT_PIT_FILT': 'ATC_RAT_PIT_FLTT',
      'INS_GYRO_FILT': 'INS_GYRO_FILTER',
      'INS_ACCEL_FILT': 'INS_ACCEL_FILTER',
    };
    final out = Map<String, double>.from(src);
    for (final e in renames.entries) {
      final v = out.remove(e.key);
      if (v != null && !out.containsKey(e.value)) {
        out[e.value] = v;
      }
    }
    // Copter 4.5/4.6 无 RTL_LOITER_RAD（Plane 参数）
    out.remove('RTL_LOITER_RAD');
    return out;
  }

  /// 4.7+ SI 单位与重命名（仅 ArduCopter/TradHeli 预设）。
  static Map<String, double> _toSiUnits(Map<String, double> legacy) {
    final out = <String, double>{};

    void put(String key, double value) {
      out[key] = value;
    }

    for (final e in legacy.entries) {
      final k = e.key;
      final v = e.value;
      final mapped = ApCopter47ParameterProfile.writeFromLegacy(k, v);
      if (mapped != null) put(mapped.key, mapped.value);
    }

    return out;
  }

  static Map<String, double> _filterExisting(
    Map<String, double> params,
    Map<String, dynamic> fcParameters,
  ) {
    final out = <String, double>{};
    for (final e in params.entries) {
      if (fcParameters.containsKey(e.key)) {
        out[e.key] = e.value;
      }
    }
    return out;
  }
}
