import 'package:flutter/widgets.dart';

import 'ui_text_en.dart';
import 'zh_hant_table.dart';

/// 界面文案的「简/繁/英」选择器。
///
/// 项目里有 40+ 个页面用本地 `_t(zh: ..., en: ...)` 双语文案（历史原因，
/// 没走 ARB）。这里统一收口：简体返回原文，繁体（TW/HK/MO/Hant）对简体
/// 做字形与台湾用语转换，其它语言返回英文。
///
/// 新代码优先用 `AppLocalizations`（ARB 三语齐全），`AppText` 只是让存量
/// 双语文案在繁体下不再显示简体。
abstract final class AppText {
  /// 当前界面语言。由根 `MaterialApp` 在构建时同步，供拿不到
  /// `BuildContext` 的代码（服务层、规则表、数据模型的展示方法）使用。
  static Locale? _locale;

  /// 根组件每次构建时调用，语言切换后立即生效。
  static void syncLocale(Locale? locale) {
    if (locale != null) _locale = locale;
  }

  /// 不依赖 `BuildContext` 的取词：简体返回原文，繁体转字形，
  /// 其它语言返回英文。拿得到 context 时优先用 [pick]。
  static String tr(String zh, String en) {
    final locale = _locale;
    if (locale == null) return zh;
    if (locale.languageCode != 'zh') return en;
    if (_isTraditional(locale)) return toTraditionalChinese(zh);
    return zh;
  }

  /// 只有中文一版的存量文案：英文走 `ui_text_en.dart` 的对照表，
  /// 繁体走字形/用语转换。表里没有的条目在英文下回落中文原文
  /// （`test/ui_text_en_coverage_test.dart` 会守住这一点）。
  static String ui(String? zh) {
    if (zh == null || zh.isEmpty) return zh ?? '';
    return tr(zh, kUiTextEn[zh] ?? zh);
  }

  static String pick(
    BuildContext context, {
    required String zh,
    required String en,
  }) {
    final locale = Localizations.localeOf(context);
    if (locale.languageCode != 'zh') return en;
    if (_isTraditional(locale)) return toTraditionalChinese(zh);
    return zh;
  }

  static bool _isTraditional(Locale locale) {
    if (locale.scriptCode == 'Hant') return true;
    switch (locale.countryCode) {
      case 'TW':
      case 'HK':
      case 'MO':
        return true;
    }
    return false;
  }
}
