import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 一条「最近查看」记录。key 为文档中心书籍的 slug，
/// 应用内教程用 `local:0` / `local:1` 这类前缀标识。
class TutorialRecentEntry {
  const TutorialRecentEntry(this.key, this.at);

  final String key;
  final int at;

  Map<String, dynamic> toJson() => <String, dynamic>{'key': key, 'at': at};

  static TutorialRecentEntry? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final map = raw.cast<String, dynamic>();
    final key = map['key'] as String? ?? '';
    final at = (map['at'] as num?)?.toInt();
    if (key.isEmpty || at == null) return null;
    return TutorialRecentEntry(key, at);
  }
}

/// 最近查看记录：只在打开文档/教程时追加，不记录虚构的阅读进度。
/// 数据很小（最多 10 条），直接放在 SharedPreferences，避免为首页引入新状态层。
class TutorialRecentStore {
  TutorialRecentStore._();

  static const String prefsKey = 'tutorial.recent.v1';
  static const int maxItems = 10;
  static const int homeItems = 3;

  static const String localPrefix = 'local:';

  static List<TutorialRecentEntry> decode(String? raw) {
    if (raw == null || raw.isEmpty) return <TutorialRecentEntry>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <TutorialRecentEntry>[];
      final result = <TutorialRecentEntry>[];
      for (final item in decoded) {
        final entry = TutorialRecentEntry.fromJson(item);
        if (entry != null) result.add(entry);
      }
      result.sort((a, b) => b.at.compareTo(a.at));
      return result;
    } catch (_) {
      return <TutorialRecentEntry>[];
    }
  }

  /// 纯函数：把 [key] 提到最前并去重，便于回归测试。
  static List<TutorialRecentEntry> record(
    List<TutorialRecentEntry> current,
    String key,
    int nowMillis,
  ) {
    if (key.isEmpty) return current;
    final result = <TutorialRecentEntry>[TutorialRecentEntry(key, nowMillis)];
    for (final entry in current) {
      if (entry.key == key) continue;
      result.add(entry);
      if (result.length >= maxItems) break;
    }
    return result;
  }

  static Future<List<TutorialRecentEntry>> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return decode(prefs.getString(prefsKey));
    } catch (_) {
      return <TutorialRecentEntry>[];
    }
  }

  /// 打开文档时调用；失败静默，绝不影响打开动作本身。
  static Future<void> touch(String key) async {
    if (key.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final current = decode(prefs.getString(prefsKey));
      final updated = record(
        current,
        key,
        DateTime.now().millisecondsSinceEpoch,
      );
      await prefs.setString(
        prefsKey,
        jsonEncode(updated.map((e) => e.toJson()).toList()),
      );
    } catch (_) {
      // Reading history is best-effort only.
    }
  }

  static void touchInBackground(String key) => unawaited(touch(key));
}
