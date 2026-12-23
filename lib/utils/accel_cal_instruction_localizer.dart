import 'package:agc_flutter/l10n/app_localizations.dart';

/// 将 ArduPilot 加速度计校准流程中常见的英文 STATUSTEXT 转为当前 locale。
/// 未知文案原样返回（便于后续补充规则）。
class AccelCalInstructionLocalizer {
  static String localize(String raw, AppLocalizations loc) {
    final normalized = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (normalized.isEmpty) return raw;
    final lower = normalized.toLowerCase();

    final press = r'and press (?:any key|ok)';

    bool matches(String core) => RegExp(
          '^place vehicle $core\\s+$press\\.?\$',
          caseSensitive: false,
        ).hasMatch(lower);

    if (matches('level')) {
      return loc.accelCalPlaceLevelPressKey;
    }
    if (matches('on its left side')) {
      return loc.accelCalPlaceLeftPressKey;
    }
    if (matches('on its right side')) {
      return loc.accelCalPlaceRightPressKey;
    }
    if (matches(r'(?:with )?nose down')) {
      return loc.accelCalPlaceNoseDownPressKey;
    }
    if (matches(r'(?:with )?nose up')) {
      return loc.accelCalPlaceNoseUpPressKey;
    }
    if (matches('on its back') || matches('upside down')) {
      return loc.accelCalPlaceOnBackPressKey;
    }

    return raw;
  }
}
