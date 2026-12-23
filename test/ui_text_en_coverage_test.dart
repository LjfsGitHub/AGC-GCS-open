import 'dart:io';

import 'package:agc_flutter/utils/app_text.dart';
import 'package:agc_flutter/utils/ui_text_en.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// 守门测试：源码里每个 `AppText.ui('中文')` 都必须能在 [kUiTextEn] 找到英文。
///
/// 缺条目时英文界面会回落中文原文，等于没做国际化，所以这里直接让 CI 失败。
/// 新增文案的流程：写 `AppText.ui('中文')` → 跑本测试拿到缺失清单 →
/// 补进 `.workbuddy/tmp/i18n/ui_en_batch*.tsv`（或直接改 `lib/utils/ui_text_en.dart`
/// 的生成源）→ 重新生成。
void main() {
  final zhRe = RegExp(r'[\u4e00-\u9fff]');
  final callRe = RegExp(r"AppText\.ui\(\s*'((?:[^'\\\n]|\\.)*)'\s*\)");

  String unescape(String raw) => raw
      .replaceAll(r"\'", "'")
      .replaceAll(r'\"', '"')
      .replaceAll(r'\n', '\n')
      .replaceAll(r'\r', '\r')
      .replaceAll(r'\t', '\t')
      .replaceAll(r'\$', r'$')
      .replaceAll(r'\\', r'\');

  test('每个 AppText.ui 的中文都有英文对照', () {
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();
    expect(files, isNotEmpty, reason: '没扫到 lib 下的 dart 文件');

    final missing = <String>[];
    final seen = <String>{};
    for (final file in files) {
      final src = file.readAsStringSync();
      if (!src.contains('AppText.ui(')) continue;
      for (final m in callRe.allMatches(src)) {
        final raw = m.group(1)!;
        if (!zhRe.hasMatch(raw)) continue;
        final text = unescape(raw);
        if (kUiTextEn.containsKey(text) || kUiTextEn.containsKey(raw)) continue;
        if (!seen.add(raw)) continue;
        final line = '\n'.allMatches(src.substring(0, m.start)).length + 1;
        missing.add('${file.path}:$line  ${raw.replaceAll('\n', r'\n')}');
      }
    }

    expect(
      missing,
      isEmpty,
      reason: '这些界面中文还没进 kUiTextEn（${missing.length} 条）：\n'
          '${missing.take(80).join('\n')}',
    );
  });

  test('英文表没有空值，也不含残留中文', () {
    final bad = <String>[];
    kUiTextEn.forEach((zh, en) {
      if (en.trim().isEmpty) bad.add('$zh → (空)');
      if (zhRe.hasMatch(en)) bad.add('$zh → $en');
    });
    expect(bad, isEmpty, reason: bad.take(50).join('\n'));
  });

  test('AppText.ui 在无 locale / 简体下返回原文', () {
    AppText.syncLocale(const Locale('zh'));
    expect(AppText.ui('未连接'), '未连接');
    expect(AppText.ui(''), '');
    expect(AppText.ui(null), '');
    // 表里没有的文案退回原文，不能变空串
    expect(AppText.ui('表里没有的界面文案'), '表里没有的界面文案');
  });

  test('AppText.ui 在英文下返回英文，繁体下转字形', () {
    AppText.syncLocale(const Locale('en'));
    expect(AppText.ui('未连接'), kUiTextEn['未连接']);
    AppText.syncLocale(const Locale('zh', 'TW'));
    expect(AppText.ui('未连接'), '未連接');
    AppText.syncLocale(const Locale('zh'));
  });
}
