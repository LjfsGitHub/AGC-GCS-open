import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 文档加载方式。
enum DocLoadMode {
  /// 简体中文界面，直接加载原文 URL。
  direct,

  /// 存在正式本地化 URL（文档中心英文/繁体书）。
  officialLocale,

  /// 无正式译文，抓取中文 HTML 后机翻正文。
  machineTranslate,
}

/// [DocLocaleResolver.resolve] 的加载计划。
class DocLoadPlan {
  const DocLoadPlan({
    required this.mode,
    required this.sourceUrl,
    this.resolvedUrl,
  });

  final DocLoadMode mode;
  final String sourceUrl;
  final String? resolvedUrl;

  String get loadUrl => resolvedUrl ?? sourceUrl;

  /// [WebViewController.loadHtmlString] 的 baseUrl，保证相对资源路径可用。
  String get htmlBaseUrl => sourceUrl;
}

/// 根据界面语言解析飞蛋文档中心 URL：正式译文优先，否则机翻兜底。
class DocLocaleResolver {
  DocLocaleResolver._();
  static final DocLocaleResolver instance = DocLocaleResolver._();

  static const String assetPath = 'assets/data/doc_locale_urls.json';
  static const String docHost = 'doc.example.com';

  Map<String, Map<String, String?>>? _mapping;

  Future<void> ensureLoaded() async {
    if (_mapping != null) return;
    try {
      final raw = await rootBundle.loadString(assetPath);
      final json = jsonDecode(raw) as Map<String, dynamic>;
      _mapping = json.map((key, value) {
        final locales = value as Map<String, dynamic>;
        return MapEntry(
          _normalizeUrl(key),
          {
            'en': locales['en'] as String?,
            'zh-TW': locales['zh-TW'] as String?,
          },
        );
      });
    } catch (_) {
      _mapping = {};
    }
  }

  bool isDocSiteUrl(String url) {
    final uri = Uri.tryParse(url);
    return uri != null && uri.host == docHost;
  }

  String? localeKey(Locale locale) {
    final lang = locale.languageCode.toLowerCase();
    if (lang == 'en') return 'en';
    if (lang == 'zh' && locale.countryCode?.toUpperCase() == 'TW') {
      return 'zh-TW';
    }
    return null;
  }

  bool needsLocalization(Locale locale) => localeKey(locale) != null;

  String normalizeUrl(String url) => _normalizeUrl(url);

  Future<DocLoadPlan> resolve(Locale locale, String url) async {
    final normalized = _normalizeUrl(url);
    final key = localeKey(locale);

    if (key == null) {
      return DocLoadPlan(mode: DocLoadMode.direct, sourceUrl: normalized);
    }

    await ensureLoaded();
    final mapping = _mapping ?? {};

    final exact = mapping[normalized];
    if (exact != null) {
      final official = exact[key];
      if (official != null && official.isNotEmpty) {
        return DocLoadPlan(
          mode: DocLoadMode.officialLocale,
          sourceUrl: normalized,
          resolvedUrl: official,
        );
      }
    }

    String? bestPrefix;
    String? bestOfficial;
    for (final entry in mapping.entries) {
      final prefix = entry.key;
      if (normalized == prefix || normalized.startsWith('$prefix/')) {
        if (bestPrefix == null || prefix.length > bestPrefix.length) {
          final official = entry.value[key];
          if (official != null && official.isNotEmpty) {
            bestPrefix = prefix;
            bestOfficial = official;
          }
        }
      }
    }
    if (bestPrefix != null && bestOfficial != null) {
      final suffix = normalized.substring(bestPrefix.length);
      return DocLoadPlan(
        mode: DocLoadMode.officialLocale,
        sourceUrl: normalized,
        resolvedUrl: '$bestOfficial$suffix',
      );
    }

    return DocLoadPlan(
      mode: DocLoadMode.machineTranslate,
      sourceUrl: normalized,
    );
  }

  String _normalizeUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return url.trim();
    return uri.replace(fragment: '').toString();
  }
}
