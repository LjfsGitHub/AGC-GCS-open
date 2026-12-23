/// 拉参 / 读缓存时的新旧参数名互为别名（兼容 ArduPilot 4.5～最新）。
abstract final class ApParameterReadAliases {
  static List<String> expandBidirectional(
    Iterable<String> names,
    Map<String, String> legacyToCurrent,
  ) {
    final expanded = <String>{...names};
    var changed = true;
    while (changed) {
      changed = false;
      for (final name in List<String>.from(expanded)) {
        final newer = legacyToCurrent[name];
        if (newer != null && expanded.add(newer)) changed = true;
        for (final e in legacyToCurrent.entries) {
          if (e.value == name && expanded.add(e.key)) changed = true;
        }
      }
    }
    return expanded.toList()..sort();
  }

  /// 在飞控缓存中解析实际存在的参数名（UI 偏好 legacy / MP 名）。
  static String resolvePresent(
    String preferredName,
    Map<String, dynamic> parameters,
    Iterable<Map<String, String>> renameTables,
  ) {
    final candidates = <String>{preferredName};
    for (final table in renameTables) {
      for (final name in List<String>.from(candidates)) {
        final newer = table[name];
        if (newer != null) candidates.add(newer);
        for (final e in table.entries) {
          if (e.value == name) candidates.add(e.key);
        }
      }
    }
    for (final c in candidates) {
      if (parameters.containsKey(c)) return c;
    }
    return preferredName;
  }
}
