import 'dart:typed_data';

/// 官方 OSD「自定义元素」（Custom OSD elements）数据层。
///
/// 依据：
/// - 结构 `MSP2_INAV_CUSTOM_OSD_ELEMENTS`（0x2100）→ 3 个 u8：
///   `customElementsCount / customElementTextSize / customElementParts`
///   （`js/msp/MSPHelper.js:1630-1652`）；
/// - 单个元素 `MSP2_INAV_CUSTOM_OSD_ELEMENT`（0x2101，payload 一个下标）：
///   每段 `type(u8) + value(u16 LE)`、可见性 `type(u8) + value(u16 LE)`、
///   再跟 `textSize` 个字节的文本（遇到 0 就结束，`MSPHelper.js:1654-1686`）；
/// - 写回 `MSP2_INAV_SET_CUSTOM_OSD_ELEMENTS`（0x2102）：顺序与读一致，
///   文本按 `textSize` 补 0（`tabs/osd.js:4408-4495` `customElementGetDataForRow`）；
/// - 段类型 0~28 的语义与「源 + 格式」的换算见 `osd.js:3815-3831`
///   （`ceSourceFormatToType` / `ceTypeToSourceFormat`）。
///
/// 注意：文本是**整个元素**共享一个字段（官方界面上只有一个 Text 槽位可用，
/// 其余槽位的 Text 选项会被 disable，`osd.js:4386-4406`）。

/// 官方 `OSD.constants.CE_FORMATS`（`tabs/osd.js:921-926`）：12 种数值格式。
///
/// 下标即 `formatIndex`，GV 段用它决定显示成 `0` / `000.00` 之类。
const List<String> kInavCeFormatLabels = <String>[
  '0',
  '00',
  '000',
  '0000',
  '00000',
  '0.0',
  '0.00',
  '00.0',
  '00.00',
  '000.0',
  '000.00',
  '0000.0',
];

/// 段来源（官方界面上那个「7 选项」下拉）。
enum InavCeSource {
  none,
  text,
  iconStatic,
  iconGv,
  iconLc,
  gv,
  lc;

  /// 官方 `buildSlotRow()` 里的英文标签（`osd.js:3880-3888`）。
  /// 这三段文案官方没进 locale，是硬编码英文，这里保持一致。
  String get en => switch (this) {
        InavCeSource.none => 'None',
        InavCeSource.text => 'Text',
        InavCeSource.iconStatic => 'Icon (static)',
        InavCeSource.iconGv => 'Icon (GV)',
        InavCeSource.iconLc => 'Icon (LC)',
        InavCeSource.gv => 'Global Variable',
        InavCeSource.lc => 'Logic Condition',
      };

  String get zh => switch (this) {
        InavCeSource.none => '无',
        InavCeSource.text => '文本',
        InavCeSource.iconStatic => '图标（固定）',
        InavCeSource.iconGv => '图标（全局变量）',
        InavCeSource.iconLc => '图标（逻辑条件）',
        InavCeSource.gv => '全局变量',
        InavCeSource.lc => '逻辑条件',
      };
}

/// 段来源 → 扁平 type（官方 `ceSourceFormatToType`，`osd.js:3820-3826`）。
///
/// * 0~4 直接是 type 本身；
/// * 全局变量占 5~16（12 种格式）；
/// * 逻辑条件占 17~28（12 种格式）。
int inavCeTypeOf(InavCeSource source, [int formatIndex = 0]) {
  switch (source) {
    case InavCeSource.none:
    case InavCeSource.text:
    case InavCeSource.iconStatic:
    case InavCeSource.iconGv:
    case InavCeSource.iconLc:
      return source.index;
    case InavCeSource.gv:
      return 5 + formatIndex.clamp(0, kInavCeFormatLabels.length - 1);
    case InavCeSource.lc:
      return 17 + formatIndex.clamp(0, kInavCeFormatLabels.length - 1);
  }
}

/// 扁平 type → 段来源（官方 `ceTypeToSourceFormat`，`osd.js:3829-3835`）。
InavCeSource inavCeSourceOf(int type) {
  if (type <= 4) return InavCeSource.values[type.clamp(0, 4)];
  if (type <= 16) return InavCeSource.gv;
  if (type <= 28) return InavCeSource.lc;
  return InavCeSource.none;
}

/// 扁平 type → 格式下标；非 GV/LC 段恒为 0。
int inavCeFormatOf(int type) {
  if (type >= 5 && type <= 16) return type - 5;
  if (type >= 17 && type <= 28) return type - 17;
  return 0;
}

/// 文本槽合法性：官方只允许**一个**段用 Text，其余段的 Text 选项被 disable
/// （`customElementDisableNonValidOptionsRow`，`osd.js:4386-4406`）。
bool inavCeTextSlotEnabled({required int partIndex, required List<int> types}) {
  final textIndex = types.indexOf(inavCeTypeOf(InavCeSource.text));
  return textIndex == -1 || textIndex == partIndex;
}

/// 文本规范化（官方 `customElementNormaliseRow`，`osd.js:4368-4384`）：
/// 全大写，且只保留 `A-Z 0-9 ! . * 空格`。
String normaliseInavCeText(String raw) {
  return raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9!.\* ]'), '');
}

/// 一段：`type` + `value`（文本段的 value 不用，占位 0）。
class InavOsdCePart {
  const InavOsdCePart({required this.type, this.value = 0});

  final int type;
  final int value;

  InavOsdCePart copyWith({int? type, int? value}) =>
      InavOsdCePart(type: type ?? this.type, value: value ?? this.value);

  InavCeSource get source => inavCeSourceOf(type);
  int get formatIndex => inavCeFormatOf(type);
}

/// 可见性：0 = 一直显示，1 = 全局变量为真，2 = 逻辑条件为真
/// （`osd.js:3979-3986` `buildVisibilityRow`）。
class InavOsdCeVisibility {
  const InavOsdCeVisibility({this.type = 0, this.value = 0});

  final int type;
  final int value;

  InavOsdCeVisibility copyWith({int? type, int? value}) =>
      InavOsdCeVisibility(type: type ?? this.type, value: value ?? this.value);
}

class InavOsdCustomElement {
  const InavOsdCustomElement({
    required this.parts,
    this.visibility = const InavOsdCeVisibility(),
    this.text = '',
  });

  final List<InavOsdCePart> parts;
  final InavOsdCeVisibility visibility;

  /// 文本槽的内容（已规范化，见 [normaliseInavCeText]）。
  final String text;

  InavOsdCustomElement copyWith({
    List<InavOsdCePart>? parts,
    InavOsdCeVisibility? visibility,
    String? text,
  }) {
    return InavOsdCustomElement(
      parts: parts ?? this.parts,
      visibility: visibility ?? this.visibility,
      text: text ?? this.text,
    );
  }

  InavOsdCustomElement withPart(int index, InavOsdCePart part) {
    final next = List<InavOsdCePart>.from(parts);
    if (index < 0 || index >= next.length) return this;
    next[index] = part;
    return copyWith(parts: next);
  }

  /// 是否有任何一段被配置过（官方用它决定卡片默认展开/收起，
  /// `updateCustomElementCardStates`，`osd.js:4086-4112`）。
  bool get isConfigured => parts.any((p) => p.type != 0);

  /// 卡片标题右侧的摘要串（官方 `updateCardHeaderPreviews`，`osd.js:4114-4140`）。
  String summary({bool useZh = true}) {
    final out = <String>[];
    for (final p in parts) {
      if (p.type == 0) continue;
      switch (p.source) {
        case InavCeSource.text:
          final t = text.trim();
          out.add(t.isEmpty ? (useZh ? '文本' : 'Text') : '"$t"');
        case InavCeSource.iconStatic:
        case InavCeSource.iconGv:
        case InavCeSource.iconLc:
          out.add(useZh ? '图标' : 'Icon');
        case InavCeSource.gv:
          out.add('GV ${kInavCeFormatLabels[p.formatIndex]}');
        case InavCeSource.lc:
          out.add('LC ${kInavCeFormatLabels[p.formatIndex]}');
        case InavCeSource.none:
          break;
      }
    }
    return out.join(' + ');
  }
}

/// 0x2100 的应答。
class InavOsdCustomElementsInfo {
  const InavOsdCustomElementsInfo({
    required this.count,
    required this.textSize,
    required this.parts,
  });

  final int count;
  final int textSize;
  final int parts;

  bool get isEmpty => count == 0;
}

/// `InavOsdCustomElement` 的空壳（全 None + 永远可见）。
InavOsdCustomElement emptyInavCe({required int parts}) => InavOsdCustomElement(
      parts: List<InavOsdCePart>.generate(
          parts, (_) => const InavOsdCePart(type: 0)),
    );

/// 解一个元素（官方 `MSP2_INAV_CUSTOM_OSD_ELEMENT` 分支，`MSPHelper.js:1654-1686`）。
InavOsdCustomElement decodeInavCeElement(
  Uint8List payload, {
  required int partCount,
  required int textSize,
}) {
  final bd = ByteData.sublistView(payload);
  var o = 0;
  int u8() => o < payload.length ? bd.getUint8(o++) : 0;
  int u16() {
    if (o + 1 >= payload.length) {
      o = payload.length;
      return 0;
    }
    final v = bd.getUint16(o, Endian.little);
    o += 2;
    return v;
  }

  final parts = <InavOsdCePart>[];
  for (var i = 0; i < partCount; i++) {
    final type = u8();
    final value = u16();
    parts.add(InavOsdCePart(type: type, value: value));
  }
  final visType = u8();
  final visValue = u16();

  final sb = StringBuffer();
  for (var i = 0; i < textSize && o < payload.length; i++) {
    final c = u8();
    if (c == 0) break;
    sb.writeCharCode(c);
  }

  return InavOsdCustomElement(
    parts: parts,
    visibility: InavOsdCeVisibility(type: visType, value: visValue),
    text: sb.toString(),
  );
}

/// 组一行写回数据（官方 `customElementGetDataForRow`，`osd.js:4408-4495`）。
Uint8List encodeInavCeRow({
  required int row,
  required InavOsdCustomElement element,
  required int textSize,
}) {
  final b = BytesBuilder(copy: false);
  b.addByte(row & 0xFF);
  for (final p in element.parts) {
    b.addByte(p.type & 0xFF);
    b.add((ByteData(2)..setUint16(0, p.value & 0xFFFF, Endian.little))
        .buffer
        .asUint8List());
  }
  b.addByte(element.visibility.type & 0xFF);
  b.add((ByteData(2)
        ..setUint16(0, element.visibility.value & 0xFFFF, Endian.little))
      .buffer
      .asUint8List());

  // 文本按 textSize 补 0：官方只写 `text.length` 个字节，其余补 0。
  final text = element.text;
  for (var i = 0; i < textSize; i++) {
    b.addByte(i < text.length ? text.codeUnitAt(i) & 0xFF : 0);
  }
  return b.toBytes();
}

// ── 预览串 ────────────────────────────────────────────────────────────

/// MAX7456 半高小数点（官方 `FONT.embed_dot`，`tabs/osd.js:394-401`）。
String _embedDot(String str) {
  const zero = 0x30;
  const trailing = 0xA1; // SYM.ZERO_HALF_TRAILING_DOT
  const leading = 0xB1; // SYM.ZERO_HALF_LEADING_DOT
  return str.replaceAllMapped(RegExp(r'\d\.\d'), (m) {
    final s = m.group(0)!;
    return String.fromCharCode(s.codeUnitAt(0) + trailing - zero) +
        String.fromCharCode(s.codeUnitAt(2) + leading - zero);
  });
}

const int _symBlank = 0x20; // SYM.BLANK（osd.js:23）
const int _symHome = 0x10; // SYM.HOME

/// GV / LC 段的示例数值（官方 `updateOSDCustomElementsDisplay` 的 switch，
/// `osd.js:4195-4265`，按 type 逐个写死的演示串）。
String? _sampleOfType(int type) {
  switch (type) {
    case 5:
    case 17:
      return '2';
    case 6:
    case 18:
      return '57';
    case 7:
    case 19:
      return '316';
    case 8:
    case 20:
      return '6926';
    case 9:
    case 21:
      return '36520';
    case 10:
    case 22:
      return _embedDot('1.6');
    case 11:
    case 23:
      return _embedDot('2.64');
    case 12:
    case 24:
      return _embedDot('21.4');
    case 13:
    case 25:
      return _embedDot('34.26');
    case 14:
    case 26:
      return _embedDot('315.7');
    case 15:
    case 27:
      return _embedDot('562.46');
    case 16:
    case 28:
      return _embedDot('4629.1');
  }
  return null;
}

/// 自定义元素在 OSD 预览画布上的字符串（官方 `updateOSDCustomElementsDisplay`，
/// `osd.js:4180-4275`）。
///
/// 与官方一致的地方：文本段直接用文本、固定图标用该字形、图标(GV/LC) 用 HOME
/// 符号、GV/LC 段是「空格 + 演示数字」；不一致的是官方遇到空配置就回退成
/// `CE_<n>` 占位串，我方返回空串让预览直接不画（占位串在画布上会误导）。
String inavCePreviewText(InavOsdCustomElement element) {
  final sb = StringBuffer();
  for (final p in element.parts) {
    switch (p.source) {
      case InavCeSource.none:
        break;
      case InavCeSource.text:
        sb.write(element.text.trim());
      case InavCeSource.iconStatic:
        if (p.value >= 1 && p.value <= 0xFF) sb.writeCharCode(p.value);
      case InavCeSource.iconGv:
      case InavCeSource.iconLc:
        sb.writeCharCode(_symHome);
      case InavCeSource.gv:
      case InavCeSource.lc:
        final s = _sampleOfType(p.type);
        if (s != null) sb.write(String.fromCharCode(_symBlank) + s);
    }
  }
  return sb.toString();
}
