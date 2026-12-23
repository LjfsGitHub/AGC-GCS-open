import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/app_text.dart';

class LanguageProvider with ChangeNotifier {
  Locale _locale = const Locale('zh', 'CN');
  final String _languageKey = 'app_language';

  Locale get locale => _locale;

  LanguageProvider() {
    _loadLanguage();
  }

  Future<void> _loadLanguage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedLanguage = prefs.getString(_languageKey);
      if (savedLanguage != null) {
        final parts = savedLanguage.split('_');
        if (parts.length == 2) {
          final country = parts[1].trim();
          _locale =
              country.isEmpty ? Locale(parts[0]) : Locale(parts[0], country);
        } else {
          _locale = Locale(parts[0]);
        }
        notifyListeners();
      }
    } catch (e) {
      // 如果加载失败，使用默认语言
      debugPrint('加载语言设置失败: $e');
    }
  }

  Future<void> setLocale(Locale locale) async {
    if (_locale == locale) return;

    _locale = locale;
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      final country = (locale.countryCode ?? '').trim();
      final value = country.isEmpty
          ? locale.languageCode
          : '${locale.languageCode}_$country';
      await prefs.setString(_languageKey, value);
    } catch (e) {
      debugPrint('保存语言设置失败: $e');
    }
  }

  // 支持的语言列表
  static const List<Locale> supportedLocales = [
    Locale('zh', 'CN'), // 简体中文
    Locale('en'), // 英文
    Locale('zh', 'TW'), // 繁体中文
  ];

  // 获取语言显示名称
  String getLanguageName(Locale locale) {
    if (locale.languageCode == 'zh') {
      if (locale.countryCode == 'CN') {
        return AppText.ui('简体中文');
      } else if (locale.countryCode == 'TW') {
        return AppText.ui('繁體中文');
      }
    } else if (locale.languageCode == 'en') {
      return 'English';
    }
    return locale.toString();
  }
}
