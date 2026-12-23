import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

import '../config/app_config.dart';
import '../models/feidan_doc_catalog.dart';
import '../utils/app_text.dart';

/// 从飞蛋文档中心 (BookStack) 公开页面抓取教程目录，无需 CDN 中转。
class FeidanDocCatalogFetcher {
  FeidanDocCatalogFetcher({Dio? dio}) : _dio = dio ?? Dio();

  final Dio _dio;

  static const _categoryOrder = [
    'agc_fc',
    'fc_hardware',
    'sensor_accessory',
    'other',
  ];

  Future<FeidanDocCatalog> fetchCatalog() async {
    final booksHtml = await _fetchHtml(AppConfig.docCenterBooksUrl);
    final bookStubs = await _parseBooksList(booksHtml);

    final books = <FeidanDocBook>[];
    for (var i = 0; i < bookStubs.length; i++) {
      final stub = bookStubs[i];
      if (i > 0) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      try {
        final bookHtml = await _fetchHtml(stub.url);
        final pages = await _parseBookPages(bookHtml, stub.slug);
        books.add(
          FeidanDocBook(
            slug: stub.slug,
            title: stub.title,
            url: stub.url,
            category: _inferBookCategory(stub.slug),
            pages: pages,
          ),
        );
      } catch (_) {
        books.add(
          FeidanDocBook(
            slug: stub.slug,
            title: stub.title,
            url: stub.url,
            category: _inferBookCategory(stub.slug),
            pages: const [],
          ),
        );
      }
    }

    books.sort((a, b) => a.title.compareTo(b.title));

    final categories = <FeidanDocCategory>[];
    for (final catId in _categoryOrder) {
      final catBooks =
          books.where((b) => b.category == catId).toList(growable: false);
      if (catBooks.isEmpty) continue;
      categories.add(
        FeidanDocCategory(
          id: catId,
          label: _categoryLabel(catId),
          books: catBooks,
        ),
      );
    }

    return FeidanDocCatalog(
      updatedAt: DateTime.now().toUtc().toIso8601String(),
      source: AppConfig.docCenterBooksUrl,
      categories: categories,
      books: books,
    );
  }

  Future<String> _fetchHtml(String url) async {
    final response = await _dio
        .get<String>(
          url,
          options: Options(
            responseType: ResponseType.plain,
            headers: const {
              'User-Agent': 'AGC-GCS/1.0 (compatible; FeidanDocCatalog)',
              'Accept': 'text/html,application/xhtml+xml;q=0.9,*/*;q=0.8',
              'Accept-Language': 'zh-CN,zh;q=0.9,en;q=0.8',
            },
          ),
        )
        .timeout(const Duration(seconds: 20));
    final body = response.data;
    if (response.statusCode != 200 || body == null || body.isEmpty) {
      throw DioException(
        requestOptions: response.requestOptions,
        response: response,
        message: 'Failed to fetch $url',
      );
    }
    return body;
  }

  Future<List<_BookStub>> _parseBooksList(String html) async {
    try {
      final maps = await compute(_parseBooksListMaps, html);
      return maps
          .map(
            (m) => _BookStub(
              slug: m['slug']!,
              title: m['title']!,
              url: m['url']!,
            ),
          )
          .toList(growable: false);
    } catch (_) {
      return _parseBooksListOnMainThread(html);
    }
  }

  List<_BookStub> _parseBooksListOnMainThread(String html) {
    final document = html_parser.parse(html);
    final bySlug = <String, _BookStub>{};

    for (final anchor in document.querySelectorAll('a[data-entity-type="book"]')) {
      final href = anchor.attributes['href']?.trim();
      if (href == null || href.isEmpty) continue;

      final url = _normalizeBookUrl(href);
      final slug = _bookSlugFromUrl(url);
      if (slug == null || bySlug.containsKey(slug)) continue;

      final title = _readBookTitle(anchor) ?? slug;
      bySlug[slug] = _BookStub(slug: slug, title: title, url: url);
    }

    final books = bySlug.values.toList()
      ..sort((a, b) => a.title.compareTo(b.title));
    return books;
  }

  String? _readBookTitle(dom.Element anchor) {
    final h4 = anchor.querySelector('h4.entity-list-item-name');
    if (h4 != null) {
      final text = h4.text.trim();
      if (text.isNotEmpty) return text;
    }
    final h2 = anchor.querySelector('.grid-card-content h2');
    if (h2 != null) {
      final text = h2.text.trim();
      if (text.isNotEmpty) return text;
    }
    return anchor.text.trim().isEmpty ? null : anchor.text.trim();
  }

  Future<List<FeidanDocPage>> _parseBookPages(String html, String bookSlug) async {
    try {
      final maps = await compute(
        _parseBookPagesMaps,
        <String, String>{'html': html, 'bookSlug': bookSlug},
      );
      return maps
          .map(
            (m) => FeidanDocPage(
              title: m['title']!,
              url: m['url']!,
            ),
          )
          .toList(growable: false);
    } catch (_) {
      return _parseBookPagesOnMainThread(html, bookSlug);
    }
  }

  List<FeidanDocPage> _parseBookPagesOnMainThread(String html, String bookSlug) {
    final document = html_parser.parse(html);
    final byUrl = <String, FeidanDocPage>{};

    for (final anchor
        in document.querySelectorAll('div.book-contents a[data-entity-type="page"]')) {
      final href = anchor.attributes['href']?.trim();
      if (href == null || href.isEmpty) continue;

      final url = _normalizePageUrl(href);
      if (!_isChapterPageUrl(url, bookSlug)) continue;

      final titleEl = anchor.querySelector('h4.entity-list-item-name');
      final title = titleEl?.text.trim() ?? anchor.text.trim();
      if (title.isEmpty) continue;

      byUrl[url] = FeidanDocPage(title: title, url: url);
    }

    return byUrl.values.toList();
  }

  String _normalizeBookUrl(String href) {
    if (href.startsWith('http')) return _stripTrailingSlash(href);
    final base = Uri.parse(AppConfig.docCenterBooksUrl);
    return _stripTrailingSlash(base.resolve(href).toString());
  }

  String _normalizePageUrl(String href) {
    if (href.startsWith('http')) return _stripTrailingSlash(href);
    final base = Uri.parse(AppConfig.docCenterBooksUrl);
    return _stripTrailingSlash(base.resolve(href).toString());
  }

  String _stripTrailingSlash(String url) {
    var u = url.trim();
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    return u;
  }

  String? _bookSlugFromUrl(String url) {
    final segments =
        Uri.parse(url).pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.length >= 2 && segments[0] == 'books') {
      return segments[1];
    }
    return null;
  }

  bool _isChapterPageUrl(String url, String bookSlug) {
    final segments =
        Uri.parse(url).pathSegments.where((s) => s.isNotEmpty).toList();
    return segments.length >= 4 &&
        segments[0] == 'books' &&
        segments[1] == bookSlug &&
        segments[2] == 'page';
  }

  static String _inferBookCategory(String slug) {
    final s = slug.toLowerCase();
    const agcFcSlugs = {
      'aet-f405agc',
      'aet-h743basicagc',
      'aet-u7agc',
      'aet-h743-airagc',
    };
    if (agcFcSlugs.contains(s) || s.endsWith('agc')) {
      return 'agc_fc';
    }
    if (s.contains('gnss') ||
        s.contains('gps') ||
        s.contains('neo-m9n') ||
        s.contains('m9n')) {
      return 'sensor_accessory';
    }
    if (s.startsWith('aet-')) {
      return 'fc_hardware';
    }
    return 'other';
  }

  static String _categoryLabel(String category) {
    switch (category) {
      case 'agc_fc':
        return AppText.ui('AGC 飞控说明书');
      case 'fc_hardware':
        return AppText.ui('飞控硬件文档');
      case 'sensor_accessory':
        return AppText.ui('传感器与配件');
      default:
        return AppText.ui('其他文档');
    }
  }

  /// 用于判断目录是否有实质变化（忽略 updatedAt）。
  static String catalogSignature(FeidanDocCatalog catalog) {
    final parts = <String>[];
    for (final book in catalog.books) {
      parts.add('${book.slug}:${book.pages.length}:${book.title}');
      for (final page in book.pages) {
        parts.add('${book.slug}/${page.url}');
      }
    }
    parts.sort();
    return parts.join('|');
  }
}

class _BookStub {
  const _BookStub({
    required this.slug,
    required this.title,
    required this.url,
  });

  final String slug;
  final String title;
  final String url;
}

String encodeCatalog(FeidanDocCatalog catalog) =>
    jsonEncode(catalog.toJson());

List<Map<String, String>> _parseBooksListMaps(String html) {
  final document = html_parser.parse(html);
  final bySlug = <String, Map<String, String>>{};

  for (final anchor in document.querySelectorAll('a[data-entity-type="book"]')) {
    final href = anchor.attributes['href']?.trim();
    if (href == null || href.isEmpty) continue;

    final url = _normalizeBookUrlForIsolate(href);
    final slug = _bookSlugFromUrlForIsolate(url);
    if (slug == null || bySlug.containsKey(slug)) continue;

    final title = _readBookTitleForIsolate(anchor) ?? slug;
    bySlug[slug] = {'slug': slug, 'title': title, 'url': url};
  }

  final books = bySlug.values.toList()
    ..sort((a, b) => a['title']!.compareTo(b['title']!));
  return books;
}

List<Map<String, String>> _parseBookPagesMaps(Map<String, String> args) {
  final html = args['html'] ?? '';
  final bookSlug = args['bookSlug'] ?? '';
  final document = html_parser.parse(html);
  final byUrl = <String, Map<String, String>>{};

  for (final anchor
      in document.querySelectorAll('div.book-contents a[data-entity-type="page"]')) {
    final href = anchor.attributes['href']?.trim();
    if (href == null || href.isEmpty) continue;

    final url = _normalizePageUrlForIsolate(href);
    if (!_isChapterPageUrlForIsolate(url, bookSlug)) continue;

    final titleEl = anchor.querySelector('h4.entity-list-item-name');
    final title = titleEl?.text.trim() ?? anchor.text.trim();
    if (title.isEmpty) continue;

    byUrl[url] = {'title': title, 'url': url};
  }

  return byUrl.values.toList();
}

String _normalizeBookUrlForIsolate(String href) {
  if (href.startsWith('http')) return _stripTrailingSlashForIsolate(href);
  final base = Uri.parse(AppConfig.docCenterBooksUrl);
  return _stripTrailingSlashForIsolate(base.resolve(href).toString());
}

String _normalizePageUrlForIsolate(String href) {
  if (href.startsWith('http')) return _stripTrailingSlashForIsolate(href);
  final base = Uri.parse(AppConfig.docCenterBooksUrl);
  return _stripTrailingSlashForIsolate(base.resolve(href).toString());
}

String _stripTrailingSlashForIsolate(String url) {
  var u = url.trim();
  while (u.endsWith('/')) {
    u = u.substring(0, u.length - 1);
  }
  return u;
}

String? _bookSlugFromUrlForIsolate(String url) {
  final segments =
      Uri.parse(url).pathSegments.where((s) => s.isNotEmpty).toList();
  if (segments.length >= 2 && segments[0] == 'books') {
    return segments[1];
  }
  return null;
}

bool _isChapterPageUrlForIsolate(String url, String bookSlug) {
  final segments =
      Uri.parse(url).pathSegments.where((s) => s.isNotEmpty).toList();
  return segments.length >= 4 &&
      segments[0] == 'books' &&
      segments[1] == bookSlug &&
      segments[2] == 'page';
}

String? _readBookTitleForIsolate(dom.Element anchor) {
  final h4 = anchor.querySelector('h4.entity-list-item-name');
  if (h4 != null) {
    final text = h4.text.trim();
    if (text.isNotEmpty) return text;
  }
  final h2 = anchor.querySelector('.grid-card-content h2');
  if (h2 != null) {
    final text = h2.text.trim();
    if (text.isNotEmpty) return text;
  }
  return anchor.text.trim().isEmpty ? null : anchor.text.trim();
}
