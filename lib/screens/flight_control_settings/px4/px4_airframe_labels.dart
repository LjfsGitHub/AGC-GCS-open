import '../../../utils/app_text.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

/// SYS_AUTOSTART → 本地化机架名（概况/快速设置共用）。
String px4AirframeLabel(AppLocalizations loc, int id) {
  switch (id) {
    case 4001:
      return AppText.ui('通用四旋翼');
    case 4011:
      return AppText.ui('通用六旋翼');
    case 4500:
      return AppText.ui('通用固定翼');
    case 4600:
      return AppText.ui('通用 VTOL 四旋翼');
    case 4901:
      return AppText.ui('通用地面车');
    case 5001:
      return AppText.ui('通用船');
    case 6001:
      return AppText.ui('通用水下 ROV');
    case 6002:
      return AppText.ui('通用潜艇');
    case 7001:
      return AppText.ui('通用直升机');
    case 8001:
      return AppText.ui('通用飞艇');
    default:
      return '${AppText.ui('机架 ')}${id}';
  }
}
