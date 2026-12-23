import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/feidan_doc_catalog.dart';
import '../utils/app_text.dart';

/// 展示层的一本书：保留原始 [book]（slug / url / 抓取到的原始标题），
/// 另附人工维护的显示标题、固件标签与排好序的章节。
class TutorialDisplayBook {
  const TutorialDisplayBook({
    required this.book,
    required this.title,
    required this.tag,
    required this.tagEn,
    required this.pages,
    required this.order,
    this.needsMapping = false,
  });

  final FeidanDocBook book;
  final String title;
  final String tag;
  final String tagEn;
  final List<FeidanDocPage> pages;
  final int order;
  final bool needsMapping;

  String tagFor(String languageCode) =>
      languageCode.toLowerCase() == 'en' ? tagEn : tag;
}

/// 展示层的一个分类（按机型 / 主题划分）。
class TutorialDisplayGroup {
  const TutorialDisplayGroup({
    required this.id,
    required this.label,
    required this.labelEn,
    required this.order,
    required this.books,
  });

  final String id;
  final String label;
  final String labelEn;
  final int order;
  final List<TutorialDisplayBook> books;

  String labelFor(String languageCode) =>
      languageCode.toLowerCase() == 'en' ? labelEn : label;
}

class _GroupDef {
  const _GroupDef(this.label, this.labelEn, this.order);

  final String label;
  final String labelEn;
  final int order;
}

class _BookDef {
  const _BookDef({
    required this.groupId,
    required this.title,
    required this.tag,
    required this.tagEn,
    required this.order,
  });

  final String groupId;
  final String title;
  final String tag;
  final String tagEn;
  final int order;
}

class _OrderedPage {
  const _OrderedPage(this.page, this.key, this.index);

  final FeidanDocPage page;
  final int key;
  final int index;
}

/// 文档中心目录的展示层映射。
///
/// 抓取器按 slug 猜分类（`_inferBookCategory()`），分类名与内容并不对应：
/// 「飞控硬件文档」里 0 本硬件文档、同一机型被劈到两个分类。本类不修改抓取
/// 结果，也不写回缓存，只在每次渲染时把当前目录重新套用
/// `assets/data/tutorial_groups.json`，所以 8 秒后台刷新不会冲掉修正。
/// 映射表未覆盖的新书由 [inferGroupId] 按型号关键词兜底归类，
/// 界面上统一按「分类」呈现，不暴露「待补录」之类的内部状态。
class TutorialDisplayCatalog {
  TutorialDisplayCatalog._();
  static final TutorialDisplayCatalog instance = TutorialDisplayCatalog._();

  static const String assetPath = 'assets/data/tutorial_groups.json';

  static const int _unsequencedKey = 1 << 30;
  static const int _leadingKey = -1000;

  static const Map<String, int> _cnDigits = {
    '零': 0,
    '〇': 0,
    '一': 1,
    '二': 2,
    '两': 2,
    '三': 3,
    '四': 4,
    '五': 5,
    '六': 6,
    '七': 7,
    '八': 8,
    '九': 9,
  };

  static final RegExp _chapterPattern =
      RegExp(r'^\s*第\s*([0-9零〇一二两三四五六七八九十百]+)\s*[章节篇讲]\s*[:：.、．]?');
  static final RegExp _numberPattern = RegExp(r'^\s*(\d{1,2})\s*[.、．:：]');

  Map<String, _GroupDef> _groups = const {};
  Map<String, _BookDef> _books = const {};
  Future<void>? _loading;

  bool get hasMapping => _groups.isNotEmpty && _books.isNotEmpty;

  /// 幂等加载；失败时静默退回原目录分类，教程区仍可正常使用。
  Future<void> load() {
    final pending = _loading;
    if (pending != null) return pending;
    final future = _loadInternal();
    _loading = future;
    return future;
  }

  Future<void> _loadInternal() async {
    try {
      final raw = await rootBundle.loadString(assetPath);
      applyJson(raw);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('TutorialDisplayCatalog: mapping asset load failed: $e');
      }
    }
  }

  /// 解析映射 JSON；抽成公开方法便于用本地目录做回归校验。
  void applyJson(String raw) {
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final groups = <String, _GroupDef>{};
    final groupJson = decoded['groups'] as List<dynamic>? ?? const [];
    for (final item in groupJson) {
      if (item is! Map) continue;
      final map = item.cast<String, dynamic>();
      final id = map['id'] as String? ?? '';
      if (id.isEmpty) continue;
      groups[id] = _GroupDef(
        map['label'] as String? ?? id,
        map['labelEn'] as String? ?? id,
        (map['order'] as num?)?.toInt() ?? 999,
      );
    }

    final books = <String, _BookDef>{};
    final bookJson = decoded['books'] as Map<String, dynamic>? ?? const {};
    for (final entry in bookJson.entries) {
      final value = entry.value;
      if (value is! Map) continue;
      final map = value.cast<String, dynamic>();
      books[entry.key] = _BookDef(
        groupId: map['group'] as String? ?? 'other',
        title: map['title'] as String? ?? '',
        tag: map['tag'] as String? ?? '',
        tagEn: map['tagEn'] as String? ?? '',
        order: (map['order'] as num?)?.toInt() ?? 500,
      );
    }

    if (groups.isEmpty || books.isEmpty) return;
    _groups = groups;
    _books = books;
  }

  /// 映射表未命中时的兜底分类：只认明确的型号 / 主题关键词。
  ///
  /// 抓取器那套「slug 以 agc 结尾 = AGC 飞控说明书」已被证明名不副实，
  /// 这里改按机型名归到展示层的同一套分类；完全判断不出才落 other
  /// （组名「其他文档」），也不再给书打「待补录」标签。
  static String inferGroupId(FeidanDocBook book) {
    final text = '${book.slug} ${book.title}'.toLowerCase();
    if (text.contains('ch4')) return 'h743_ch4';
    if (text.contains('h743')) {
      return text.contains('air') ? 'h743_air' : 'h743_basic';
    }
    if (text.contains('f405')) return 'f405';
    if (text.contains('u7')) return 'u7';
    if (text.contains('gnss') ||
        text.contains('gps') ||
        text.contains('rid') ||
        text.contains('4g') ||
        text.contains('电流计') ||
        text.contains('空速') ||
        text.contains('模块') ||
        text.contains('盒子')) {
      return 'accessory';
    }
    if (text.contains('常见问题') ||
        text.contains('faq') ||
        text.contains('小白') ||
        text.contains('参数检查')) {
      return 'faq';
    }
    return 'other';
  }

  /// 把任意一份目录（本地 asset 或后台刷新后的远程目录）转成按分类的展示结构。
  List<TutorialDisplayGroup> build(FeidanDocCatalog catalog) {
    if (!hasMapping) return _fallbackGroups(catalog);

    final buckets = <String, List<TutorialDisplayBook>>{};
    for (final book in catalog.books) {
      if (book.slug.isEmpty) continue;
      final def = _books[book.slug];
      // 未命中映射也按型号 / 主题关键词归到对应分类，而不是全塞进「其他」；
      // 标签留空时列表只显示篇数，不再出现「待补录」这种像残缺数据的字样。
      final groupId = def?.groupId ?? inferGroupId(book);
      final title = (def != null && def.title.isNotEmpty)
          ? def.title
          : book.title;
      final entry = TutorialDisplayBook(
        book: book,
        title: title,
        tag: def?.tag ?? '',
        tagEn: def?.tagEn ?? '',
        pages: sortPages(book.pages),
        order: def?.order ?? 500,
        needsMapping: def == null,
      );
      buckets.putIfAbsent(groupId, () => <TutorialDisplayBook>[]).add(entry);
    }

    final result = <TutorialDisplayGroup>[];
    for (final bucket in buckets.entries) {
      if (bucket.value.isEmpty) continue;
      final group = _groups[bucket.key] ??
          _GroupDef(AppText.ui('其他文档'), 'Other documents', 999);
      final items = bucket.value..sort((a, b) {
          final byOrder = a.order.compareTo(b.order);
          return byOrder != 0
              ? byOrder
              : a.title.compareTo(b.title);
        });
      result.add(TutorialDisplayGroup(
        id: bucket.key,
        label: group.label,
        labelEn: group.labelEn,
        order: group.order,
        books: items,
      ));
    }
    result.sort((a, b) => a.order.compareTo(b.order));
    return result;
  }

  /// 映射表缺失/损坏时，退回抓取器自带的分类，保证功能不中断。
  List<TutorialDisplayGroup> _fallbackGroups(FeidanDocCatalog catalog) {
    if (catalog.categories.isEmpty) {
      return [
        TutorialDisplayGroup(
          id: 'all',
          label: AppText.tr('全部文档', 'All documents'),
          labelEn: 'All documents',
          order: 1,
          books: [
            for (final book in catalog.books)
              TutorialDisplayBook(
                book: book,
                title: book.title,
                tag: '',
                tagEn: '',
                pages: book.pages,
                order: 500,
              ),
          ],
        ),
      ];
    }
    final groups = <TutorialDisplayGroup>[];
    var index = 0;
    for (final category in catalog.categories) {
      groups.add(TutorialDisplayGroup(
        id: category.id,
        label: category.label,
        labelEn: category.label,
        order: index++,
        books: [
          for (final book in category.books)
            TutorialDisplayBook(
              book: book,
              title: book.title,
              tag: '',
              tagEn: '',
              pages: book.pages,
              order: 500,
            ),
        ],
      ));
    }
    return groups;
  }

  /// 章节按「第 N 章 / 第 N 节 / N.」升序；无序号的保持原相对次序并排到末尾，
  /// 「目录 / 产品简介 / 前言 / 概述」这类前置页排到最前。
  static List<FeidanDocPage> sortPages(List<FeidanDocPage> pages) {
    final decorated = <_OrderedPage>[];
    for (var i = 0; i < pages.length; i++) {
      decorated.add(_OrderedPage(pages[i], _sortKey(pages[i].title), i));
    }
    decorated.sort((a, b) {
      final byKey = a.key.compareTo(b.key);
      return byKey != 0 ? byKey : a.index.compareTo(b.index);
    });
    return decorated.map((e) => e.page).toList(growable: false);
  }

  static int _sortKey(String title) {
    final trimmed = title.trim();
    final leading = [AppText.ui('目录'), AppText.ui('产品简介'), AppText.ui('前言'), AppText.ui('概述'), AppText.ui('说明')];
    if (leading.contains(trimmed)) return _leadingKey;

    final chapter = _chapterPattern.firstMatch(trimmed);
    if (chapter != null) {
      final value = _parseNumber(chapter.group(1)!);
      if (value != null) return value;
    }
    final numbered = _numberPattern.firstMatch(trimmed);
    if (numbered != null) {
      final value = int.tryParse(numbered.group(1)!);
      if (value != null) return value;
    }
    return _unsequencedKey;
  }

  static int? _parseNumber(String raw) {
    final arabic = int.tryParse(raw);
    if (arabic != null) return arabic;

    var section = 0;
    var digit = 0;
    var matched = false;
    for (final codeUnit in raw.codeUnits) {
      final ch = String.fromCharCode(codeUnit);
      final value = _cnDigits[ch];
      if (value != null) {
        digit = value;
        matched = true;
        continue;
      }
      if (ch == '十') {
        section += (digit == 0 ? 1 : digit) * 10;
        digit = 0;
        matched = true;
        continue;
      }
      if (ch == '百') {
        section += (digit == 0 ? 1 : digit) * 100;
        digit = 0;
        matched = true;
        continue;
      }
      return null;
    }
    return matched ? section + digit : null;
  }
}
