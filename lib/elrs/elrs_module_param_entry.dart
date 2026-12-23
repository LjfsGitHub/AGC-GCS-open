/// 一条从高频头 [paramRead] 解析的 CRSF 模块参数（由 Android [CrsfPlugin.serializeParameterEntry] 输出）。
class ElrsModuleParamRow {
  ElrsModuleParamRow({required this.fieldIndex, required this.raw});

  final int fieldIndex;
  final Map<String, dynamic> raw;

  String get kind => (raw['kind'] as String?) ?? 'unknown';

  bool get valid => raw['valid'] == true;

  bool get hidden => raw['hidden'] == true;

  bool get chunksIncomplete => raw['chunksIncomplete'] == true;

  String? get name {
    final n = raw['name'];
    if (n is String && n.trim().isNotEmpty) return n.trim();
    return null;
  }

  String get dataType => (raw['dataType'] as String?) ?? '';

  /// 是否在列表中展示（隐藏项、越界占位、解析失败等不展示）。
  ///
  /// ELRS 4.x 等与 Xinyu SDK 组合时，偶发 `isValidFrame()==false` 但 `name`/`kind` 已解析；
  /// 仍展示条目以便与 Lua / 竞品工具行为对齐（用户可读写时再依赖具体字段）。
  bool get shouldList {
    if (hidden) return false;
    switch (kind) {
      case 'none':
      case 'unknown':
      case 'out_of_range':
        return false;
      default:
        break;
    }
    if (valid) return true;
    final n = name;
    return n != null && n.trim().isNotEmpty;
  }

  /// 是否提供简单写入（当前仅 UINT8 与底层 paramWrite 字节一致）。
  bool get canWriteUint8 => kind == 'uint8' && !chunksIncomplete;

  /// 枚举/选项类（CRSF text_selection），写入值为选项下标，与 [paramWrite] 单字节一致。
  bool get canWriteTextSelection =>
      kind == 'text_selection' &&
      !chunksIncomplete &&
      intMin != null &&
      intMax != null &&
      intValue != null;

  /// `options` 为 CRSF 中用 `;` 分隔的选项串。
  List<String> get textSelectionOptionLabels {
    final o = raw['options'];
    if (o is! String || o.isEmpty) return const [];
    return o
        .split(';')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  int? _intOf(String k) {
    final v = raw[k];
    if (v is int) return v;
    if (v is num) return v.round();
    return int.tryParse(v?.toString() ?? '');
  }

  int? get intValue => _intOf('value');
  int? get intMin => _intOf('min');
  int? get intMax => _intOf('max');

  String title() => name ?? ' #$fieldIndex';

  String subtitleSummary() {
    final parts = <String>[dataType];
    if (chunksIncomplete) parts.add('…');
    switch (kind) {
      case 'folder':
        final n = raw['childFieldIndices'];
        if (n is List) parts.add('${n.length}');
        break;
      case 'info':
        final i = raw['info']?.toString();
        if (i != null && i.isNotEmpty)
          parts.add(i.length > 48 ? '${i.substring(0, 48)}…' : i);
        break;
      case 'text_selection':
        parts.add(
            raw['currentOption']?.toString() ?? intValue?.toString() ?? '');
        break;
      case 'float':
        final fv = raw['value'];
        parts.add(fv is num ? fv.toString() : (intValue?.toString() ?? ''));
        final u = raw['unit']?.toString();
        if (u != null && u.isNotEmpty) parts.add(u);
        break;
      case 'uint8':
      case 'int8':
      case 'uint16':
      case 'int16':
      case 'uint32':
      case 'int32':
        if (intValue != null) parts.add('$intValue');
        break;
      case 'string':
        parts.add(raw['value']?.toString() ?? '');
        break;
      case 'command':
        parts.add(raw['status']?.toString() ?? '');
        break;
      default:
        break;
    }
    return parts.join(' · ');
  }

  static ElrsModuleParamRow? tryParse(
      int fieldIndex, Map<String, dynamic> map) {
    try {
      return ElrsModuleParamRow(fieldIndex: fieldIndex, raw: map);
    } catch (_) {
      return null;
    }
  }
}
