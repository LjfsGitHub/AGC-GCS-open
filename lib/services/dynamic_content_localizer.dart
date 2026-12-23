import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/app_localizations.dart';

/// 将服务端/文档中心下发的中文动态文案按当前语言本地化。
///
/// - 简体中文界面：原文展示
/// - 英文界面：自动翻译（带磁盘缓存）
/// - 繁体中文界面：优先使用已知分类映射，其余自动翻译为繁体
class DynamicContentLocalizer {
  DynamicContentLocalizer._();
  static final DynamicContentLocalizer instance = DynamicContentLocalizer._();

  static const _cachePrefix = 'dynamic_content_tr.v1.';
  static const _maxChunkLength = 450;
  static const _maxConcurrentTranslations = 4;

  final Map<String, String> _memoryCache = {};
  final Map<String, Future<String>> _inFlight = {};
  final Queue<Completer<void>> _translationSlots = Queue();
  int _activeTranslations = 0;

  SharedPreferences? _prefs;
  Future<SharedPreferences>? _prefsFuture;

  Future<SharedPreferences> _preferences() {
    return _prefsFuture ??= SharedPreferences.getInstance().then((prefs) {
      _prefs = prefs;
      return prefs;
    });
  }

  String _cacheKey(String target, String text) => '$target::${text.trim()}';

  /// 同步读取内存缓存（命中则无需异步翻译）。
  String? peekCached(Locale locale, String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return text;
    if (!needsLocalization(locale, trimmed)) return trimmed;

    final target = _targetLangCode(locale);
    if (target == null) return trimmed;

    return _memoryCache[_cacheKey(target, trimmed)];
  }

  /// 已知论坛分区 slug → ARB 静态翻译。
  String? forumCategoryLabel(BuildContext context, String slug) {
    final l10n = AppLocalizations.of(context)!;
    switch (slug) {
      case 'general':
        return l10n.forumCategoryGeneral;
      case 'hardware':
        return l10n.forumCategoryHardware;
      case 'firmware':
        return l10n.forumCategoryFirmware;
      case 'help':
        return l10n.forumCategoryHelp;
      default:
        return null;
    }
  }

  String resolveForumCategoryLabel(
    BuildContext context,
    String slug,
    String fallback,
  ) {
    return forumCategoryLabel(context, slug) ?? fallback;
  }

  /// 已知文档分类 ID → 使用 ARB 静态翻译，避免重复机翻。
  String? categoryLabel(BuildContext context, String categoryId) {
    final l10n = AppLocalizations.of(context)!;
    switch (categoryId) {
      case 'agc_fc':
        return l10n.tutorialCategoryAgcFc;
      case 'fc_hardware':
        return l10n.tutorialCategoryFcHardware;
      case 'sensor_accessory':
        return l10n.tutorialCategorySensorAccessory;
      case 'other':
        return l10n.tutorialCategoryOther;
      default:
        return null;
    }
  }

  /// 同步解析分类标题；未知分类回退原文（由 [localize] 异步翻译）。
  String resolveCategoryLabel(
    BuildContext context,
    String categoryId,
    String fallback,
  ) {
    return categoryLabel(context, categoryId) ?? fallback;
  }

  bool needsLocalization(Locale locale, String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;
    final lang = locale.languageCode.toLowerCase();
    if (lang != 'zh' && lang != 'en') return _containsCjk(trimmed);
    if (lang == 'zh' && locale.countryCode?.toUpperCase() != 'TW') {
      return false;
    }
    if (!_containsCjk(trimmed)) return false;
    return true;
  }

  Future<String> localize(BuildContext context, String text) {
    return localizeForLocale(Localizations.localeOf(context), text);
  }

  /// 批量翻译（去重 + 小并发），供文档 HTML 机翻使用。
  Future<Map<String, String>> localizeManyForLocale(
    Locale locale,
    Iterable<String> texts,
  ) async {
    final result = <String, String>{};
    final pending = <String>[];

    for (final raw in texts) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      if (!needsLocalization(locale, trimmed)) {
        result[trimmed] = trimmed;
        continue;
      }
      final cached = peekCached(locale, trimmed);
      if (cached != null) {
        result[trimmed] = cached;
      } else if (!pending.contains(trimmed)) {
        pending.add(trimmed);
      }
    }

    const batchSize = 4;
    for (var i = 0; i < pending.length; i += batchSize) {
      final batch = pending.skip(i).take(batchSize);
      await Future.wait(
        batch.map((text) async {
          result[text] = await localizeForLocale(locale, text);
        }),
      );
    }
    return result;
  }

  Future<String> localizeForLocale(Locale locale, String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return text;

    if (!needsLocalization(locale, trimmed)) return text;

    final target = _targetLangCode(locale);
    if (target == null) return text;

    final cacheKey = _cacheKey(target, trimmed);
    final mem = _memoryCache[cacheKey];
    if (mem != null && mem.isNotEmpty) return mem;

    final inFlight = _inFlight[cacheKey];
    if (inFlight != null) return inFlight;

    final future = _resolveUncached(trimmed, target, cacheKey);
    _inFlight[cacheKey] = future;
    try {
      return await future;
    } finally {
      _inFlight.remove(cacheKey);
    }
  }

  Future<String> _resolveUncached(
    String trimmed,
    String target,
    String cacheKey,
  ) async {
    final prefs = await _preferences();
    final diskKey = '$_cachePrefix${base64Url.encode(utf8.encode(cacheKey))}';
    final cached = prefs.getString(diskKey);
    if (cached != null && cached.isNotEmpty) {
      _memoryCache[cacheKey] = cached;
      return cached;
    }

    try {
      final translated = await _runWithConcurrencyLimit(
        () => _translate(trimmed, target),
      );
      if (translated.isNotEmpty && translated != trimmed) {
        _memoryCache[cacheKey] = translated;
        unawaited(prefs.setString(diskKey, translated));
        return translated;
      }
    } catch (_) {
      // 网络或配额失败时回退原文。
    }
    return trimmed;
  }

  Future<T> _runWithConcurrencyLimit<T>(Future<T> Function() task) async {
    await _acquireTranslationSlot();
    try {
      return await task();
    } finally {
      _releaseTranslationSlot();
    }
  }

  Future<void> _acquireTranslationSlot() async {
    while (_activeTranslations >= _maxConcurrentTranslations) {
      final completer = Completer<void>();
      _translationSlots.add(completer);
      await completer.future;
    }
    _activeTranslations++;
  }

  void _releaseTranslationSlot() {
    _activeTranslations =
        (_activeTranslations - 1).clamp(0, _maxConcurrentTranslations);
    if (_translationSlots.isNotEmpty) {
      _translationSlots.removeFirst().complete();
    }
  }

  String? _targetLangCode(Locale locale) {
    final lang = locale.languageCode.toLowerCase();
    if (lang == 'en') return 'en';
    if (lang == 'zh' && locale.countryCode?.toUpperCase() == 'TW') {
      return 'zh-TW';
    }
    return null;
  }

  static bool _containsCjk(String text) {
    return RegExp(r'[\u4e00-\u9fff]').hasMatch(text);
  }

  Future<String> _translate(String text, String targetLang) async {
    if (text.length <= _maxChunkLength) {
      return _translateChunk(text, targetLang);
    }

    final buffer = StringBuffer();
    var offset = 0;
    while (offset < text.length) {
      final end = (offset + _maxChunkLength).clamp(0, text.length);
      var chunkEnd = end;
      if (chunkEnd < text.length) {
        final sub = text.substring(offset, chunkEnd);
        final lastBreak = sub.lastIndexOf(RegExp(r'[，。；！？,.!?;\s]'));
        if (lastBreak > _maxChunkLength ~/ 3) {
          chunkEnd = offset + lastBreak + 1;
        }
      }
      final chunk = text.substring(offset, chunkEnd);
      buffer.write(await _translateChunk(chunk, targetLang));
      offset = chunkEnd;
    }
    return buffer.toString();
  }

  Future<String> _translateChunk(String text, String targetLang) async {
    final uri = Uri.https('api.mymemory.translated.net', '/get', {
      'q': text,
      'langpair': 'zh-CN|$targetLang',
    });
    final response = await http
        .get(uri)
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) return text;

    final body = jsonDecode(response.body);
    if (body is! Map) return text;
    final responseData = body['responseData'];
    if (responseData is! Map) return text;
    final translated = responseData['translatedText']?.toString().trim();
    if (translated == null || translated.isEmpty) return text;
    return translated;
  }
}
