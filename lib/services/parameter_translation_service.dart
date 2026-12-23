import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../firmware/firmware_plugin_registry.dart';

/// 在后台 isolate（compute）中解析并归一化单个翻译文件的 JSON 字符串。
///
/// 返回值结构与 [ParameterTranslationService._translations] 的单语言条目一致：
/// 普通参数 -> Map<String, String>；`_OPTION_VALUES`/`_BITMASK_OPTIONS` ->
/// Map<String, Map<String, String>>；`_UNITS`/`_GROUPS`/`_USER_LEVELS` ->
/// Map<String, String>。仅含可序列化的纯数据，便于跨 isolate 传回主 isolate。
Map<String, dynamic> _decodeTranslationJson(String jsonString) {
  final Map<String, dynamic> jsonData = json.decode(jsonString);
  final Map<String, dynamic> langData = {};
  jsonData.forEach((paramName, translations) {
    if (translations is Map) {
      // 特殊处理特殊键：_OPTION_VALUES, _UNITS, _GROUPS, _USER_LEVELS, _BITMASK_OPTIONS
      if (paramName == '_OPTION_VALUES' || paramName == '_BITMASK_OPTIONS') {
        // 嵌套的 Map<String, Map<String, String>>
        final nestedMap = <String, Map<String, String>>{};
        translations.forEach((key, value) {
          if (value is Map) {
            nestedMap[key.toString()] = Map<String, String>.from(
                value.map((k, v) => MapEntry(k.toString(), v.toString())));
          }
        });
        langData[paramName] = nestedMap;
      } else if (paramName == '_UNITS' ||
          paramName == '_GROUPS' ||
          paramName == '_USER_LEVELS') {
        // 简单的 Map<String, String>
        langData[paramName] = Map<String, String>.from(
            translations.map((k, v) => MapEntry(k.toString(), v.toString())));
      } else {
        // 普通参数翻译
        langData[paramName] = Map<String, String>.from(
            translations.map((k, v) => MapEntry(k.toString(), v.toString())));
      }
    }
  });
  return langData;
}

/// 参数翻译服务
/// 从JSON文件加载参数描述的翻译
class ParameterTranslationService {
  static ParameterTranslationService? _instance;
  static ParameterTranslationService get instance {
    _instance ??= ParameterTranslationService._();
    return _instance!;
  }

  ParameterTranslationService._();

  // 翻译缓存：语言代码 -> 参数名 -> 翻译文本
  // 格式：{ "zh_CN": { "GPS_TYPE": { "displayName": "...", "description": "..." } } }
  // 注意：_OPTION_VALUES 的值是嵌套的 Map<String, Map<String, String>>
  // 新增：_UNITS, _GROUPS, _USER_LEVELS, _BITMASK_OPTIONS 也是特殊结构
  //
  // 只加载「当前界面语言」这一份：简繁两份各 1.3 MB，全量常驻在手机上
  // 容易触发 LMK。en 直接用 XML 英文原文，不需要翻译文件。
  final Map<String, Map<String, dynamic>> _translations = {};

  /// 已加载（或已尝试加载）的语言包
  final Set<String> _loadedLangCodes = <String>{};

  /// 正在加载中的语言包，避免并发重复解析
  final Map<String, Future<void>> _pendingLoads = <String, Future<void>>{};

  /// 语言包就绪信号：每加载完一份 +1，界面据此重建（首屏会先用英文兜底）
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// 语言包资产路径。
  ///
  /// PX4 与 ArduPilot 有大量同名参数（`BARO_*`、`ACCEL_*`、`SYS_*` 前缀重叠），
  /// 但语义与取值完全不同（例如 AP 的 `ACCEL_Z_D` 是油门加速度微分增益，
  /// PX4 的是机体 Z 轴加速度计标定）。混在一张表里必然互相覆盖，
  /// 所以按固件拆成两份独立资产。
  static const Map<String, String> _localeAssets = {
    'zh_CN': 'assets/parameter_translations_zh_CN.json',
    'zh_TW': 'assets/parameter_translations_zh_TW.json',
    'en': 'assets/parameter_translations_en.json',
  };

  /// PX4 专用语言包（由 `scripts/px4_i18n_generate.py` 从
  /// `assets/ParameterFactMetaData.xml` 生成，覆盖 2668 个 PX4 参数）。
  static const Map<String, String> _px4LocaleAssets = {
    'zh_CN': 'assets/parameter_translations_px4_zh_CN.json',
    'zh_TW': 'assets/parameter_translations_px4_zh_CN.json',
    'en': 'assets/parameter_translations_px4_zh_CN.json',
  };

  /// 当前生效的资产映射：PX4 固件走 PX4 表，其余走 AP 表。
  Map<String, String> get _activeLocaleAssets =>
      FirmwarePluginRegistry.isPx4 ? _px4LocaleAssets : _localeAssets;

  /// 缓存键带上固件，切换固件后需要重新解析对应语言包。
  String _cacheKey(String langCode) =>
      '${FirmwarePluginRegistry.isPx4 ? 'px4' : 'ap'}:$langCode';

  /// 是否已加载过任意语言包
  bool get isLoaded => _loadedLangCodes.isNotEmpty;

  /// 指定语言是否已就绪
  bool isLoadedFor(Locale? locale) => _loadedLangCodes
      .contains(_cacheKey(_getLangCode(locale ?? const Locale('en'))));

  /// 按需加载指定语言（幂等，重复调用只解析一次）
  Future<void> ensureLoadedFor(Locale? locale) {
    final langCode = _cacheKey(_getLangCode(locale ?? const Locale('en')));
    if (_loadedLangCodes.contains(langCode)) return Future<void>.value();
    final pending = _pendingLoads[langCode];
    if (pending != null) return pending;
    final future = _loadForLocale(langCode);
    _pendingLoads[langCode] = future;
    return future;
  }

  Future<void> _loadForLocale(String cacheKey) async {
    // cacheKey 形如 "px4:zh_CN" / "ap:zh_CN"
    final langCode = cacheKey.split(':').last;
    final asset = _activeLocaleAssets[langCode] ?? _localeAssets[langCode]!;
    try {
      await _loadTranslationFile(asset, cacheKey);
    } catch (e) {
      debugPrint('⚠️ [参数翻译] 加载 $cacheKey 失败: $e');
      _translations[cacheKey] = const {};
    } finally {
      _loadedLangCodes.add(cacheKey);
      _pendingLoads.remove(cacheKey);
      revision.value++;
    }
  }

  /// 预加载（旧接口）：等价于加载简体中文一份
  ///
  /// 保留是为了兼容既有调用点；新代码请用 [ensureLoadedFor]。
  Future<void> loadTranslations() =>
      ensureLoadedFor(const Locale('zh', 'CN'));

  /// 加载单个翻译文件
  Future<void> _loadTranslationFile(String assetPath, String langCode) async {
    try {
      final String jsonString = await rootBundle.loadString(assetPath);
      // json.decode 与结构归一化为 CPU 密集操作，放到后台 isolate（compute），
      // 避免在启动/首帧期间阻塞 UI isolate。
      final Map<String, dynamic> langData =
          await compute(_decodeTranslationJson, jsonString);

      _translations[langCode] = langData;

      final paramCount = _translations[langCode]!.length;
      debugPrint('✅ [参数翻译] 加载 $langCode 翻译成功，共 $paramCount 个参数');
    } catch (e) {
      // 文件不存在或格式错误，忽略
      debugPrint('⚠️ [参数翻译] 加载 $assetPath 失败: $e');
      // 即使加载失败，也创建一个空字典，避免后续检查出错
      _translations[langCode] = {};
    }
  }

  /// 获取翻译后的描述
  /// [paramName] 参数名称
  /// [englishText] 英文原文（DisplayName或Description）
  /// [locale] 语言环境
  /// [isDisplayName] 是否为DisplayName（true）还是Description（false）
  String? getTranslation(String paramName, String englishText, Locale? locale,
      {bool isDisplayName = false}) {
    if (locale == null) {
      return null;
    }

    if (!_ensureLocaleReady(locale)) {
      return null;
    }

    // 获取语言代码（zh_CN, zh_TW, en）
    final langCode = _cacheKey(_getLangCode(locale));
    final translations = _translations[langCode];

    if (translations == null) {
      debugPrint('⚠️ [参数翻译] 未找到语言代码 $langCode 的翻译，参数: $paramName');
      return null;
    }

    final paramTranslations = translations[paramName];
    if (paramTranslations == null ||
        paramTranslations is! Map<String, String>) {
      // 只在调试模式下打印，避免日志过多
      // debugPrint('⚠️ [参数翻译] 未找到参数 $paramName 的翻译（语言: $langCode）');
      return null;
    }

    // 根据类型返回对应的翻译
    final key = isDisplayName ? 'displayName' : 'description';
    final translation = paramTranslations[key];

    if (translation == null || translation.isEmpty) {
      // debugPrint('⚠️ [参数翻译] 参数 $paramName 的 $key 翻译为空（语言: $langCode）');
      return null;
    }

    return translation;
  }

  /// 同步查询前确认语言包已就绪：未就绪则后台触发加载并先返回英文兜底
  bool _ensureLocaleReady(Locale locale) {
    // 英文直接使用 XML 原文，不需要任何翻译文件
    if (locale.languageCode == 'en') return true;
    if (isLoadedFor(locale)) return true;
    ensureLoadedFor(locale);
    return false;
  }

  /// 获取语言代码
  String _getLangCode(Locale locale) {
    if (locale.languageCode == 'zh') {
      if (locale.countryCode == 'CN') {
        return 'zh_CN';
      } else if (locale.countryCode == 'TW') {
        return 'zh_TW';
      }
      return 'zh_CN'; // 默认简体中文
    }
    return locale.languageCode; // en
  }

  /// 获取选项值翻译
  /// [paramName] 参数名称
  /// [optionValue] 选项值（字符串形式的数字，如"0", "1", "2"）
  /// [locale] 语言环境
  /// 返回翻译后的选项文本，如果找不到则返回null
  String? getOptionValueTranslation(
      String paramName, String optionValue, Locale? locale) {
    if (locale == null || !_ensureLocaleReady(locale)) {
      return null;
    }

    // 获取语言代码（zh_CN, zh_TW, en）
    final langCode = _cacheKey(_getLangCode(locale));
    final translations = _translations[langCode];

    if (translations == null) {
      return null;
    }

    // 查找 _OPTION_VALUES 下的参数选项值翻译
    final optionValues = translations['_OPTION_VALUES'];
    if (optionValues == null ||
        optionValues is! Map<String, Map<String, String>>) {
      return null;
    }

    Map<String, String>? paramOptions = optionValues[paramName];
    // RC1…RC16 的选项集相同，未单独维护的通道名回退到 RC1_OPTION
    if (paramOptions == null &&
        paramName != 'RC1_OPTION' &&
        paramName.startsWith('RC') &&
        paramName.endsWith('_OPTION')) {
      paramOptions = optionValues['RC1_OPTION'];
    }
    if (paramOptions == null) {
      return _getRcOptionTranslationFromZhCn(paramName, optionValue, langCode);
    }

    // 返回对应选项值的翻译
    var result = paramOptions[optionValue];
    if (result == null &&
        paramName != 'RC1_OPTION' &&
        paramName.startsWith('RC') &&
        paramName.endsWith('_OPTION')) {
      final r1 = optionValues['RC1_OPTION'];
      if (r1 != null) {
        result = r1[optionValue];
      }
    }
    if (result == null) {
      return _getRcOptionTranslationFromZhCn(paramName, optionValue, langCode);
    }
    if (result is String) {
      return result;
    }
    return null;
  }

  String? _getRcOptionTranslationFromZhCn(
      String paramName, String optionValue, String langCode) {
    if (langCode != 'zh_TW' ||
        !paramName.startsWith('RC') ||
        !paramName.endsWith('_OPTION')) {
      return null;
    }
    final zhCnOptions = _translations['zh_CN']?['_OPTION_VALUES'];
    if (zhCnOptions is! Map<String, Map<String, String>>) {
      return null;
    }
    return zhCnOptions['RC1_OPTION']?[optionValue];
  }

  /// 获取单位翻译
  /// [unit] 单位字符串（如 "Hz", "m/s", "degrees" 等）
  /// [locale] 语言环境
  /// 返回翻译后的单位，如果找不到则返回null
  String? getUnitTranslation(String unit, Locale? locale) {
    if (locale == null || unit.isEmpty || !_ensureLocaleReady(locale)) {
      return null;
    }

    // 获取语言代码
    final langCode = _cacheKey(_getLangCode(locale));
    final translations = _translations[langCode];

    if (translations == null) {
      return null;
    }

    // 先检查参数特定的单位翻译（如果参数名已知）
    // 这里暂时只使用通用单位翻译表

    // 查找通用单位翻译表
    final units = translations['_UNITS'];
    if (units != null && units is Map<String, String>) {
      return units[unit];
    }

    return null;
  }

  /// 获取分组翻译
  /// [group] 分组字符串（如 "CAM_", "GPS_", "BAT_" 等）
  /// [locale] 语言环境
  /// 返回翻译后的分组，如果找不到则返回null
  String? getGroupTranslation(String group, Locale? locale) {
    if (locale == null || group.isEmpty || !_ensureLocaleReady(locale)) {
      return null;
    }

    // 获取语言代码
    final langCode = _cacheKey(_getLangCode(locale));
    final translations = _translations[langCode];

    if (translations == null) {
      return null;
    }

    // 查找通用分组翻译表
    final groups = translations['_GROUPS'];
    if (groups != null && groups is Map<String, String>) {
      return groups[group];
    }

    return null;
  }

  /// 获取用户级别翻译
  /// [userLevel] 用户级别字符串（如 "Standard", "Advanced" 等）
  /// [locale] 语言环境
  /// 返回翻译后的用户级别，如果找不到则返回null
  String? getUserLevelTranslation(String userLevel, Locale? locale) {
    if (locale == null || userLevel.isEmpty || !_ensureLocaleReady(locale)) {
      return null;
    }

    // 获取语言代码
    final langCode = _cacheKey(_getLangCode(locale));
    final translations = _translations[langCode];

    if (translations == null) {
      return null;
    }

    // 查找用户级别翻译表
    final userLevels = translations['_USER_LEVELS'];
    if (userLevels != null && userLevels is Map<String, String>) {
      return userLevels[userLevel];
    }

    return null;
  }

  /// RC1_OPTION 全部选项翻译（RC5~RC16 共用同一套枚举）。
  /// XML 元数据未就绪时供模式设置等界面兜底。
  Map<int, String>? getRc1OptionValueTranslations(Locale? locale) {
    if (locale == null || !_ensureLocaleReady(locale)) {
      return null;
    }

    // 注意：这里刻意用「裸语言码」而非 _cacheKey ——
    // `RC1_OPTION` 是 ArduPilot 专属参数，PX4 走不到这个分支
    // （parameter_metadata_service 已按 autopilotType 提前返回）。
    final langCode = _getLangCode(locale);
    Map<String, String>? paramOptions =
        _rc1OptionValuesForLangCode(langCode);
    if ((paramOptions == null || paramOptions.isEmpty) &&
        langCode == 'zh_TW') {
      paramOptions = _rc1OptionValuesForLangCode('zh_CN');
    }
    if (paramOptions == null || paramOptions.isEmpty) {
      return null;
    }

    final result = <int, String>{};
    for (final entry in paramOptions.entries) {
      final code = int.tryParse(entry.key);
      if (code != null) {
        result[code] = entry.value;
      }
    }
    return result.isEmpty ? null : result;
  }

  Map<String, String>? _rc1OptionValuesForLangCode(String langCode) {
    final optionValues = _translations[langCode]?['_OPTION_VALUES'];
    if (optionValues is! Map<String, Map<String, String>>) {
      return null;
    }
    return optionValues['RC1_OPTION'];
  }

  /// 获取位掩码选项翻译
  /// [paramName] 参数名称
  /// [bit] 位位置（0-based）
  /// [englishText] 英文原文（可选，用于回退）
  /// [locale] 语言环境
  /// 返回翻译后的位掩码选项描述，如果找不到则返回null
  String? getBitmaskOptionTranslation(
      String paramName, int bit, String englishText, Locale? locale) {
    if (locale == null || !_ensureLocaleReady(locale)) {
      return null;
    }

    // 获取语言代码
    final langCode = _cacheKey(_getLangCode(locale));
    final translations = _translations[langCode];

    if (translations == null) {
      return null;
    }

    // 查找 _BITMASK_OPTIONS 下的参数位掩码选项翻译
    final bitmaskOptions = translations['_BITMASK_OPTIONS'];
    if (bitmaskOptions == null ||
        bitmaskOptions is! Map<String, Map<String, String>>) {
      return null;
    }

    final paramBitmasks = bitmaskOptions[paramName];
    if (paramBitmasks == null) {
      return null;
    }

    // 返回对应位的翻译（使用字符串形式的位号作为key）
    final result = paramBitmasks[bit.toString()];
    if (result is String && result.isNotEmpty) {
      return result;
    }

    return null;
  }

  /// 检查是否已加载
}
