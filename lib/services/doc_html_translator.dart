import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'doc_locale_resolver.dart';
import 'dynamic_content_localizer.dart';

/// 机翻后的 HTML 页面结果。
class DocHtmlTranslateResult {
  const DocHtmlTranslateResult({
    required this.html,
    this.fromCache = false,
    this.translationFailed = false,
  });

  final String html;
  final bool fromCache;
  final bool translationFailed;
}

/// 抓取 BookStack 页面 HTML，翻译正文区域并缓存整页结果。
class DocHtmlTranslator {
  DocHtmlTranslator._();
  static final DocHtmlTranslator instance = DocHtmlTranslator._();

  static const _cachePrefix = 'doc_html_tr.v1.';
  static const _userAgent =
      'Mozilla/5.0 (compatible; AGC-GCS/1.0; +https://example.com)';

  final DynamicContentLocalizer _localizer = DynamicContentLocalizer.instance;

  Future<SharedPreferences>? _prefsFuture;

  Future<SharedPreferences> _preferences() {
    return _prefsFuture ??= SharedPreferences.getInstance();
  }

  String _cacheKey(Locale locale, String url) {
    final lang =
        DocLocaleResolver.instance.localeKey(locale) ?? locale.toLanguageTag();
    final urlHash = base64Url.encode(utf8.encode(url.trim()));
    return '$_cachePrefix$lang.$urlHash';
  }

  Future<DocHtmlTranslateResult> translate(Locale locale, String url) async {
    final normalized = url.trim();
    final cacheKey = _cacheKey(locale, normalized);

    final prefs = await _preferences();
    final cached = prefs.getString(cacheKey);
    if (cached != null && cached.isNotEmpty) {
      return DocHtmlTranslateResult(html: cached, fromCache: true);
    }

    try {
      final response = await http.get(
        Uri.parse(normalized),
        headers: const {'User-Agent': _userAgent},
      ).timeout(const Duration(seconds: 20));

      if (response.statusCode != 200) {
        return const DocHtmlTranslateResult(
          html: '',
          translationFailed: true,
        );
      }

      final body = response.body;
      if (body.isEmpty) {
        return const DocHtmlTranslateResult(
          html: '',
          translationFailed: true,
        );
      }

      final translated = await _translateDocument(locale, body);
      if (translated.isEmpty) {
        return const DocHtmlTranslateResult(
          html: '',
          translationFailed: true,
        );
      }

      unawaited(prefs.setString(cacheKey, translated));
      return DocHtmlTranslateResult(html: translated);
    } catch (e) {
      debugPrint('DocHtmlTranslator: failed for $normalized: $e');
      return const DocHtmlTranslateResult(
        html: '',
        translationFailed: true,
      );
    }
  }

  Future<String> _translateDocument(Locale locale, String html) async {
    final document = html_parser.parse(html);
    final content = _findContentRoot(document);
    if (content == null) return html;

    final texts = <String>{};
    _collectTexts(content, texts);
    if (texts.isEmpty) return document.outerHtml;

    final translations = await _localizer.localizeManyForLocale(locale, texts);

    _applyTranslations(content, translations);
    return document.outerHtml;
  }

  dom.Element? _findContentRoot(dom.Document document) {
    return document.querySelector('.page-content') ??
        document.querySelector('#main-content') ??
        document.querySelector('article') ??
        document.querySelector('.book-content');
  }

  static const _skipTags = {'script', 'style', 'pre', 'code', 'img', 'svg'};

  void _collectTexts(dom.Node node, Set<String> texts) {
    if (node is dom.Element) {
      final tag = node.localName?.toLowerCase();
      if (tag != null && _skipTags.contains(tag)) return;
      if (node.classes.contains('notranslate')) return;
    }

    if (node is dom.Text) {
      final text = node.text;
      if (text.trim().isNotEmpty) {
        texts.add(text.trim());
      }
      return;
    }

    for (final child in node.nodes) {
      _collectTexts(child, texts);
    }
  }

  void _applyTranslations(dom.Node node, Map<String, String> translations) {
    if (node is dom.Element) {
      final tag = node.localName?.toLowerCase();
      if (tag != null && _skipTags.contains(tag)) return;
      if (node.classes.contains('notranslate')) return;
    }

    if (node is dom.Text) {
      final original = node.text;
      final trimmed = original.trim();
      if (trimmed.isEmpty) return;
      final translated = translations[trimmed];
      if (translated != null && translated != trimmed) {
        node.text = original.replaceFirst(trimmed, translated);
      }
      return;
    }

    for (final child in node.nodes.toList()) {
      _applyTranslations(child, translations);
    }
  }
}
