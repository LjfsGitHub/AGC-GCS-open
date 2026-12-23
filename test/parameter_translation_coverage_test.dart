import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:agc_flutter/utils/zh_hant_table.dart';

/// 守门：参数翻译表必须覆盖 pdef 里的全部参数，且中文界面下不能漏出英文。
///
/// 背景：`全部参数`表的「说明」列走 ParameterTranslationService 取
/// description，取不到就回落 pdef 的英文原文。曾经有 78 个 library 参数
/// （BATT A~G / GPS1-2 / PRX1-5 / PSC_NE_VEL_*）只有 displayName 没有
/// description，中文界面下这几行说明是纯英文。
void main() {
  final zhCn = _load('assets/parameter_translations_zh_CN.json');
  final zhTw = _load('assets/parameter_translations_zh_TW.json');
  final params = _pdefParameterNames();

  final cjk = RegExp(r'[\u4e00-\u9fff]');

  test('pdef 参数能全部解析出来（防止规则写错导致空集合假通过）', () {
    expect(params.length, greaterThan(5000));
  });

  for (final entry in {'简中': zhCn, '繁体': zhTw}.entries) {
    final label = entry.key;
    final table = entry.value;

    test('$label：每个 pdef 参数都有中文 displayName', () {
      final missing = <String>[];
      final ascii = <String>[];
      for (final name in params) {
        final item = table[name];
        final display = item is Map ? (item['displayName'] ?? '').toString() : '';
        if (display.trim().isEmpty) {
          missing.add(name);
        } else if (!cjk.hasMatch(display)) {
          ascii.add('$name=$display');
        }
      }
      expect(missing, isEmpty, reason: '缺名称 ${missing.length} 条：${_head(missing)}');
      expect(ascii, isEmpty, reason: '名称仍是英文 ${ascii.length} 条：${_head(ascii)}');
    });

    test('$label：每个 pdef 参数都有中文 description', () {
      final missing = <String>[];
      final ascii = <String>[];
      for (final name in params) {
        final item = table[name];
        final desc = item is Map ? (item['description'] ?? '').toString() : '';
        if (desc.trim().isEmpty) {
          missing.add(name);
        } else if (!cjk.hasMatch(desc)) {
          ascii.add('$name=$desc');
        }
      }
      expect(missing, isEmpty, reason: '缺说明 ${missing.length} 条：${_head(missing)}');
      expect(ascii, isEmpty, reason: '说明仍是英文 ${ascii.length} 条：${_head(ascii)}');
    });
  }

  test('译文里没有混入生成期的报错文案', () {
    const polluted = ['查询长度超出限制', '最大允许查询长度', 'rate limit', 'quota exceeded'];
    for (final table in [zhCn, zhTw]) {
      for (final entry in table.entries) {
        final value = entry.value;
        if (value is! Map) continue;
        for (final field in ['displayName', 'description']) {
          final text = (value[field] ?? '').toString();
          for (final bad in polluted) {
            expect(text.contains(bad), isFalse,
                reason: '${entry.key}.$field 混入报错文案：$text');
          }
        }
      }
    }
  });

  test('繁体表不含简体词汇（硬件/软件/网络/默认…）', () {
    // 字形转换会把「硬件」变「硬體」，但手工或混合来源的条目可能漏掉，
    // 这些大陆用词在台湾正体里不该出现。
    const simplifiedWords = [
      '硬件', '软件', '网络', '默认', '文件夹', '服务器', '对话框', '缓存',
      '鼠标', '粘贴', '刷新', '固件', '设置', '文件', '信息', '内存',
      '屏幕', '视频', '搜索', '复制', '窗口', '菜单', '驱动', '字段',
    ];
    final hits = <String>[];
    for (final entry in zhTw.entries) {
      final value = entry.value;
      if (value is! Map) continue;
      for (final field in ['displayName', 'description']) {
        final text = (value[field] ?? '').toString();
        for (final word in simplifiedWords) {
          if (text.contains(word)) hits.add('${entry.key}.$field:$word');
        }
      }
    }
    expect(hits, isEmpty, reason: '繁体表里混了大陆用词 ${hits.length} 处：${_head(hits)}');
  });

  test('繁体表不含简体专用字形（再转一次只允许等价异体字变化）', () {
    // 「台/臺」「峰/峯」「里/裡」这类属于等价异体，转换器再转一次会动，属正常；
    // 其它任何变化都说明繁体表里混进了简体字。
    const equivalent = {
      '台', '臺', '峰', '峯', '里', '裡', '裏', '干', '乾', '幹',
    };
    final problems = <String>[];
    for (final entry in zhTw.entries) {
      final value = entry.value;
      if (value is! Map) continue;
      for (final field in ['displayName', 'description']) {
        final text = (value[field] ?? '').toString();
        if (text.isEmpty) continue;
        final again = toTraditionalChinese(text);
        if (again == text) continue;
        final outside = <String>{};
        for (var i = 0; i < text.length && i < again.length; i++) {
          if (text[i] == again[i]) continue;
          if (!equivalent.contains(text[i]) || !equivalent.contains(again[i])) {
            outside.add('${text[i]}->${again[i]}');
          }
        }
        if (outside.isNotEmpty) {
          problems.add('${entry.key}.$field ${outside.join(',')}');
        }
      }
    }
    expect(problems, isEmpty,
        reason: '繁体表里混进简体字 ${problems.length} 条：${_head(problems)}');
  });
}

Map<String, dynamic> _load(String path) =>
    json.decode(File(path).readAsStringSync()) as Map<String, dynamic>;

/// 去掉 pdef 里的 `ArduCopter:` 机型前缀后取唯一参数名。
Set<String> _pdefParameterNames() {
  final dir = Directory('assets/apm_pdef');
  final names = <String>{};
  final pattern = RegExp(r'<param humanName="[^"]*" name="([^"]+)"');
  for (final file in dir.listSync().whereType<File>()) {
    if (!file.path.endsWith('.xml')) continue;
    for (final match in pattern.allMatches(file.readAsStringSync())) {
      final raw = match.group(1)!;
      names.add(raw.contains(':') ? raw.split(':').last : raw);
    }
  }
  return names;
}

String _head(Iterable<String> items) => items.take(8).join(', ');
