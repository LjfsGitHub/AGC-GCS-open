import 'dart:convert';
import 'dart:io';

import 'package:agc_flutter/models/feidan_doc_catalog.dart';
import 'package:agc_flutter/services/tutorial_display_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

/// 2026-11-09 文档中心已从 6 月的 18 本快照变为 23 本：
/// 下线 4 本、新增 9 本。这里构造线上目录做回归，避免只测本地 asset。
const _retiredSlugs = {'37bc2', 'a01a0', 'c058f', 'efe93'};

const _newRemoteBooks = [
  FeidanDocBook(
    slug: 'aet-4g',
    title: 'AET-4G模块使用说明',
    url: 'https://doc.example.com/books/aet-4g',
    category: 'other',
    pages: [],
  ),
  FeidanDocBook(
    slug: 'aet-h743-air',
    title: 'AET-H743-AIR飞控调参指南',
    url: 'https://doc.example.com/books/aet-h743-air',
    category: 'fc_hardware',
    pages: [],
  ),
  FeidanDocBook(
    slug: 'aet-h743air-pro',
    title: 'AET-H743AIR PRO说明书',
    url: 'https://doc.example.com/books/aet-h743air-pro',
    category: 'fc_hardware',
    pages: [],
  ),
  FeidanDocBook(
    slug: 'aet-h743-basic-v20',
    title: 'AET-H743_basic-v2.0版',
    url: 'https://doc.example.com/books/aet-h743-basic-v20',
    category: 'fc_hardware',
    pages: [],
  ),
  FeidanDocBook(
    slug: 'h743-20-inav',
    title: '飞蛋H743 2.0版本飞控 INAV说明书',
    url: 'https://doc.example.com/books/h743-20-inav',
    category: 'fc_hardware',
    pages: [],
  ),
  FeidanDocBook(
    slug: 'aet-f405-Vuk',
    title: 'AET—F405接线图',
    url: 'https://doc.example.com/books/aet-f405-Vuk',
    category: 'other',
    pages: [],
  ),
  FeidanDocBook(
    slug: 'f405mini',
    title: 'F405MINI说明书',
    url: 'https://doc.example.com/books/f405mini',
    category: 'other',
    pages: [],
  ),
  FeidanDocBook(
    slug: 'b3967',
    title: '数字电流计设置+使用教程',
    url: 'https://doc.example.com/books/b3967',
    category: 'other',
    pages: [],
  ),
  FeidanDocBook(
    slug: 'f0935',
    title: '参数检查-小白可以看看',
    url: 'https://doc.example.com/books/f0935',
    category: 'other',
    pages: [],
  ),
];

void main() {
  late FeidanDocCatalog catalog;
  late TutorialDisplayCatalog display;

  setUpAll(() {
    final catalogRaw =
        File('assets/data/feidan_doc_catalog.json').readAsStringSync();
    catalog = FeidanDocCatalog.fromJson(
      jsonDecode(catalogRaw) as Map<String, dynamic>,
    );
    display = TutorialDisplayCatalog.instance;
    display.applyJson(
      File('assets/data/tutorial_groups.json').readAsStringSync(),
    );
  });

  List<TutorialDisplayGroup> groups() => display.build(catalog);

  TutorialDisplayBook bySlug(String slug) => groups()
      .expand((group) => group.books)
      .firstWhere((book) => book.book.slug == slug);

  String groupOf(List<TutorialDisplayGroup> groups, String slug) => groups
      .firstWhere((group) => group.books.any((book) => book.book.slug == slug))
      .id;

  FeidanDocCatalog remoteCatalog() => FeidanDocCatalog(
        updatedAt: '2026-11-09T06:00:00Z',
        source: catalog.source,
        categories: const [],
        books: [
          ...catalog.books.where((book) => !_retiredSlugs.contains(book.slug)),
          ..._newRemoteBooks,
        ],
      );

  FeidanDocBook book(String slug, String title) => FeidanDocBook(
        slug: slug,
        title: title,
        url: 'https://doc.example.com/books/$slug',
        category: 'other',
        pages: const [],
      );

  test('本地 18 本快照全部命中映射，按机型分成 7 组', () {
    final result = groups();
    expect(result.length, 7);
    expect(
      result.map((group) => group.id).toList(),
      [
        'h743_basic',
        'h743_air',
        'h743_ch4',
        'f405',
        'u7',
        'accessory',
        'faq',
      ],
    );
    expect(result.fold<int>(0, (sum, group) => sum + group.books.length), 18);
    expect(
      result.every((group) => group.books.every((book) => !book.needsMapping)),
      isTrue,
    );
    expect(
      result.firstWhere((group) => group.id == 'h743_basic').books.length,
      5,
    );
  });

  test('H743-CH4 是独立机型，不并入 H743-Basic', () {
    final result = groups();
    final ch4 = result.firstWhere((group) => group.id == 'h743_ch4');
    expect(ch4.label, 'H743-CH4');
    expect(ch4.books.length, 1);
    expect(ch4.books.single.book.slug, 'aet-h743-ch4');
    expect(ch4.books.single.tag, '穿越机');
    expect(
      result
          .firstWhere((group) => group.id == 'h743_basic')
          .books
          .every((book) => book.book.slug != 'aet-h743-ch4'),
      isTrue,
    );
  });

  test('显示标题规范化：slug 标题与固件错拼被修正', () {
    expect(bySlug('aet-f405agc').title, 'AET-F405 使用 AGC 调参说明');
    expect(bySlug('aet-h743-basic-ardupolit').title, contains('ArduPilot'));
    expect(bySlug('aet-u7missionplanner').title, contains('MissionPlanner'));
    expect(bySlug('aet-h743basicagc').tag, 'AGC 地面站');
    expect(bySlug('aet-h743-basic-inav').tagFor('en'), 'INAV');
  });

  test('章节按章号升序，无序号的保持原序排到末尾', () {
    final f405 = bySlug('aet-f405');
    expect(f405.pages.first.title, startsWith('第一章'));
    expect(f405.pages[1].title, startsWith('第二章'));
    expect(f405.pages.last.title, isNot(startsWith('第')));

    final box = bySlug('a01a0');
    expect(box.pages.first.title, '目录');
    expect(box.pages[1].title, contains('注意事项'));
  });

  test('线上 23 本全部命中，按 7 个分类呈现，无「其他 / 待补录」', () {
    final result = display.build(remoteCatalog());
    expect(result.fold<int>(0, (sum, group) => sum + group.books.length), 23);
    expect(result.length, 7);
    expect(result.map((group) => group.id).toList(), [
      'h743_basic',
      'h743_air',
      'h743_ch4',
      'f405',
      'u7',
      'accessory',
      'faq',
    ]);
    expect(result.any((group) => group.id == 'other'), isFalse);
    expect(
      result.every((group) => group.books.every((book) => !book.needsMapping)),
      isTrue,
    );
    expect(
      result.expand((group) => group.books).every(
            (item) =>
                !item.tag.contains('待补录') &&
                !item.tagEn.contains('Unmapped'),
          ),
      isTrue,
    );
    // 9 本新书都归到对应分类，而不是全塞进 other。
    expect(groupOf(result, 'aet-h743-air'), 'h743_air');
    expect(groupOf(result, 'aet-h743air-pro'), 'h743_air');
    expect(groupOf(result, 'aet-h743-basic-v20'), 'h743_basic');
    expect(groupOf(result, 'h743-20-inav'), 'h743_basic');
    expect(groupOf(result, 'aet-f405-Vuk'), 'f405');
    expect(groupOf(result, 'f405mini'), 'f405');
    expect(groupOf(result, 'aet-4g'), 'accessory');
    expect(groupOf(result, 'b3967'), 'accessory');
    expect(groupOf(result, 'f0935'), 'faq');
    // 只有 1 本的分类也正常成组，不打特殊标记。
    final faq = result.firstWhere((group) => group.id == 'faq');
    expect(faq.books.length, 1);
    expect(faq.label, '常见问题');
    expect(faq.books.single.tag, '参数检查');
  });

  test('兜底按型号关键词归类，未命中也不再打「待补录」', () {
    expect(
      TutorialDisplayCatalog.inferGroupId(
        book('aet-h743-something-new', 'AET-H743 新文档'),
      ),
      'h743_basic',
    );
    expect(
      TutorialDisplayCatalog.inferGroupId(
        book('aet-h743air-xyz', 'AET-H743AIR 新文档'),
      ),
      'h743_air',
    );
    expect(
      TutorialDisplayCatalog.inferGroupId(book('aet-f405-new', 'F405 新文档')),
      'f405',
    );
    expect(
      TutorialDisplayCatalog.inferGroupId(
        book('xyz', '数字电流计设置教程'),
      ),
      'accessory',
    );
    expect(
      TutorialDisplayCatalog.inferGroupId(book('totally-new', '新文档')),
      'other',
    );

    final result = display.build(
      FeidanDocCatalog(
        updatedAt: '2026-11-09T06:00:00Z',
        source: catalog.source,
        categories: const [],
        books: [book('aet-f405-new', 'F405 新文档')],
      ),
    );
    expect(result.length, 1);
    expect(result.single.id, 'f405');
    expect(result.single.books.single.tag, isEmpty);
    expect(result.single.books.single.tagEn, isEmpty);
  });

  test('后台刷新换目录后仍套用映射，无法判断的书落到中性「其他文档」', () {
    final refreshed = FeidanDocCatalog(
      updatedAt: '2026-11-09T00:00:00Z',
      source: catalog.source,
      categories: const [],
      books: [
        ...catalog.books,
        book('brand-new-book', 'Brand new book'),
      ],
    );
    final result = display.build(refreshed);
    expect(result.length, 8);
    expect(result.last.id, 'other');
    expect(result.last.label, '其他文档');
    expect(result.last.labelEn, 'Other documents');
    expect(result.last.books.single.needsMapping, isTrue);
    expect(result.last.books.single.tag, isEmpty);
    expect(result.last.books.single.tagEn, isEmpty);
    expect(
      result.firstWhere((group) => group.id == 'h743_basic').books.length,
      5,
    );
  });
}
