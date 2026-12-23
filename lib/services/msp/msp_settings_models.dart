enum MspSettingType {
  uint8,
  int8,
  uint16,
  int16,
  uint32,
  float32,
  string,
}

class MspParameterGroup {
  final int id;
  final int startIndex;
  final int endIndex;

  const MspParameterGroup(
      {required this.id, required this.startIndex, required this.endIndex});

  int get count => (endIndex - startIndex + 1).clamp(0, 1 << 30);
}

class MspSettingInfo {
  final String name;
  final int pgId;
  final MspSettingType type;
  final int mode;
  final int min;
  final int max;
  final int index;
  final List<String>? lookupValues;

  const MspSettingInfo({
    required this.name,
    required this.pgId,
    required this.type,
    required this.mode,
    required this.min,
    required this.max,
    required this.index,
    this.lookupValues,
  });

  bool get isLookup => lookupValues != null && lookupValues!.isNotEmpty;

  /// 序列化：用于把元信息缓存落盘（对齐官方 `js/settingsCache.js`）。
  /// 只存「固件不变就不会变」的字段，不存读到的值。
  Map<String, dynamic> toJson() => <String, dynamic>{
        'n': name,
        'p': pgId,
        't': type.name,
        'm': mode,
        'lo': min,
        'hi': max,
        'i': index,
        if (lookupValues != null) 'lk': lookupValues,
      };

  static MspSettingInfo? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final name = raw['n'];
    final typeName = raw['t'];
    if (name is! String || name.isEmpty || typeName is! String) return null;
    MspSettingType? type;
    for (final t in MspSettingType.values) {
      if (t.name == typeName) {
        type = t;
        break;
      }
    }
    if (type == null) return null;
    final lk = raw['lk'];
    return MspSettingInfo(
      name: name,
      pgId: (raw['p'] as num?)?.toInt() ?? 0,
      type: type,
      mode: (raw['m'] as num?)?.toInt() ?? 0,
      min: (raw['lo'] as num?)?.toInt() ?? 0,
      max: (raw['hi'] as num?)?.toInt() ?? 0,
      index: (raw['i'] as num?)?.toInt() ?? 0,
      lookupValues: lk is List
          ? lk.map((e) => e?.toString() ?? '').toList(growable: false)
          : null,
    );
  }
}
