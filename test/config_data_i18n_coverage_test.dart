import 'dart:io';

import 'package:agc_flutter/utils/config_data_i18n.dart';
import 'package:flutter_test/flutter_test.dart';

/// 守门测试：三张机型参数表（固定翼 / 多轴、车船、直升机）里的每条中文字面量
/// 都必须能在 [kConfigDataEn] 找到英文。
///
/// 例外只有一种：字面量本身就是 `AppText.tr(中文, 英文)` 的第一个实参 —— 那种写法
/// 英文是手写在调用点的，不需要再进表。判定方式是按括号配对求出所有
/// `AppText.tr(` 调用的字符区间，区间内的字面量跳过。
void main() {
  const dataFiles = <String>[
    'lib/models/frame_parameter_config.dart',
    'lib/models/rover_parameter_config.dart',
    'lib/models/heli_parameter_config.dart',
  ];

  const zhRange = [0x4e00, 0x9fff];

  bool hasChinese(String s) =>
      s.codeUnits.any((c) => c >= zhRange[0] && c <= zhRange[1]);

  /// 返回所有 `AppText.tr(` 调用（含实参）的字符区间。
  List<List<int>> appTextTrRanges(String src) {
    final ranges = <List<int>>[];
    final re = RegExp(r'AppText\.tr\s*\(');
    for (final m in re.allMatches(src)) {
      var depth = 0;
      var i = m.end - 1;
      var quote = '';
      while (i < src.length) {
        final c = src[i];
        if (quote.isNotEmpty) {
          if (c == r'\') {
            i += 2;
            continue;
          }
          if (c == quote) quote = '';
        } else if (c == "'" || c == '"') {
          quote = c;
        } else if (c == '(' || c == '[' || c == '{') {
          depth++;
        } else if (c == ')' || c == ']' || c == '}') {
          depth--;
          if (depth == 0) break;
        }
        i++;
      }
      ranges.add([m.start, i]);
    }
    return ranges;
  }

  String unescape(String raw) => raw
      .replaceAll(r"\'", "'")
      .replaceAll(r'\"', '"')
      .replaceAll(r'\n', '\n')
      .replaceAll(r'\$', r'$')
      .replaceAll(r'\\', r'\');

  test('机型参数表的中文文案都有英文对照', () {
    final missing = <String>[];
    for (final path in dataFiles) {
      final file = File(path);
      expect(file.existsSync(), isTrue, reason: '找不到 $path');
      final src = file.readAsStringSync();
      final skip = appTextTrRanges(src);

      bool inAppTextTr(int pos) =>
          skip.any((r) => pos >= r[0] && pos <= r[1]);

      final literal = RegExp(r"'((?:[^'\\\n]|\\.)*)'");
      for (final m in literal.allMatches(src)) {
        final raw = m.group(1)!;
        if (!hasChinese(raw)) continue;
        if (inAppTextTr(m.start)) continue;
        final text = unescape(raw);
        if (kConfigDataEn.containsKey(text)) continue;
        final line = '\n'.allMatches(src.substring(0, m.start)).length + 1;
        missing.add('$path:$line  ${raw.replaceAll('\n', r'\n')}');
      }
    }

    expect(
      missing,
      isEmpty,
      reason: '这些中文文案还没进 kConfigDataEn（新增数据文案时请同步补英文）：\n'
          '${missing.join('\n')}',
    );
  });

  test('英文表没有空值，也不含残留中文字符', () {
    final bad = <String>[];
    kConfigDataEn.forEach((zh, en) {
      if (en.trim().isEmpty) bad.add('$zh → (空)');
      if (hasChinese(en)) bad.add('$zh → $en');
    });
    expect(bad, isEmpty, reason: bad.join('\n'));
  });

  test('cfgText 在无 locale 时返回简体原文', () {
    expect(cfgText('舵机'), '舵机');
    expect(cfgText(''), '');
    expect(cfgText(null), '');
    // 未收录的文案退回原文，不能变成空串
    expect(cfgText('这是一个表里没有的新文案'), '这是一个表里没有的新文案');
  });

  test('cfgTextOrNull 对未收录返回 null', () {
    expect(cfgTextOrNull('舵机'), '舵机');
    expect(cfgTextOrNull('表里没有'), isNull);
  });
}
