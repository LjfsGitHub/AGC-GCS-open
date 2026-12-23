import '../l10n/app_localizations.dart';

/// 上传/下载的 .param 配置分类展示名（JSON 内键为中文，界面按语言映射）。
String paramConfigCategoryLabel(AppLocalizations l10n, String categoryKey) {
  switch (categoryKey) {
    case '舵机参数':
      return l10n.paramConfigCategoryServo;
    case '串口配置':
      return l10n.paramConfigCategorySerial;
    case '导航参数':
      return l10n.paramConfigCategoryNavigation;
    case '电池管理':
      return l10n.paramConfigCategoryBattery;
    case '遥控器':
      return l10n.paramConfigCategoryRc;
    case '其他参数':
      return l10n.paramConfigCategoryOther;
    default:
      return categoryKey;
  }
}
