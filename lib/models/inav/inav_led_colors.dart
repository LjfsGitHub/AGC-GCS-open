import 'package:flutter/painting.dart' show Color, HSLColor;

/// INAV LED 可配置颜色表 + 模式颜色表。
///
/// 依据官方配置器 `tabs/led_strip.js`：
/// - 颜色表读取 `MSP_LED_COLORS`(46)，每项 4 字节 `h(u16) s(u8) v(u8)`
///   （`js/msp/MSPHelper.js:1110-1135`）。
/// - 模式颜色读取 `MSP_LED_STRIP_MODECOLOR`(127)，每项 3 字节
///   `mode(u8) direction(u8) color(u8)`（`MSPHelper.js:1137-1156`）。
/// - 固件侧发送顺序见 `inav/src/main/fc/fc_msp.c:1331-1346`：
///   先 `LED_MODE_COUNT(7) × LED_DIRECTION_COUNT(6)`，再
///   `LED_SPECIAL_COLOR_COUNT(9)` 且 mode 固定为 `LED_SPECIAL`(=7)。
class InavLedHsvColor {
  /// 0..359
  final int h;

  /// 0..255，**反向**饱和度：0 = 最饱和、255 = 全白。
  /// 依据 `tabs/led_strip.js:1197` `HSV.s = 1 - HSV.s / 255`。
  final int s;

  /// 0..255 明度
  final int v;

  const InavLedHsvColor({required this.h, required this.s, required this.v});

  static const InavLedHsvColor black = InavLedHsvColor(h: 0, s: 0, v: 0);

  InavLedHsvColor copyWith({int? h, int? s, int? v}) => InavLedHsvColor(
        h: (h ?? this.h).clamp(0, 359),
        s: (s ?? this.s).clamp(0, 255),
        v: (v ?? this.v).clamp(0, 255),
      );

  /// 官方 `HsvToColor()`（`tabs/led_strip.js:1195-1216`）的等价实现。
  ///
  /// 注意三点，写错就会有肉眼可见的偏差：
  /// 1. `s` 是反向饱和度，先 `1 - s/255`；
  /// 2. 官方中间量叫 `HSL.v` 实际是 `HSV.v/255`，最终 `l = (2 - s) * v / 2`；
  /// 3. `s == 0 && v == 0` 官方直接返回空串（= 不着色），我方给全透明。
  Color toColor() {
    if (s == 0 && v == 0) return const Color(0x00000000);
    final sat = 1 - s / 255.0;
    final val = v / 255.0;
    final lightness = (2 - sat) * val / 2;
    final hslSat = (lightness != 0 && lightness < 1)
        ? (sat * val / (lightness < 0.5 ? lightness * 2 : 2 - lightness * 2))
        : sat;
    // HSLColor 的 hue 必须 < 360，官方 h 上限 359，这里再兜一次。
    return HSLColor.fromAHSL(1, (h % 360).toDouble(),
            hslSat.clamp(0.0, 1.0), lightness.clamp(0.0, 1.0))
        .toColor();
  }

  @override
  bool operator ==(Object other) =>
      other is InavLedHsvColor &&
      other.h == h &&
      other.s == s &&
      other.v == v;

  @override
  int get hashCode => Object.hash(h, s, v);

  @override
  String toString() => 'hsv($h,$s,$v)';
}

/// 一条「模式 → 方向 → 调色板索引」映射。
class InavLedModeColor {
  final int mode;
  final int direction;
  final int color;

  const InavLedModeColor({
    required this.mode,
    required this.direction,
    required this.color,
  });

  InavLedModeColor copyWith({int? color}) => InavLedModeColor(
        mode: mode,
        direction: direction,
        color: color ?? this.color,
      );

  @override
  bool operator ==(Object other) =>
      other is InavLedModeColor &&
      other.mode == mode &&
      other.direction == direction &&
      other.color == color;

  @override
  int get hashCode => Object.hash(mode, direction, color);
}

/// 模式颜色表的静态文案与分组规则。
class InavLedColorTables {
  /// 飞行模式名（下标即固件 `ledModeIndex_e`，`inav/src/main/io/ledstrip.h:79-87`）。
  ///
  /// 固件本版 `LED_MODE_COUNT = 7`，比官方配置器下拉多一个 `Loiter`（索引 6），
  /// 所以模式列表按实际收到的数据动态生成，不写死 6 个。
  static const List<List<String>> flightModeLabels = <List<String>>[
    ['Orientation', '机头朝向'],
    ['Headfree', '无头模式'],
    ['Horizon', '增稳'],
    ['Angle', '自稳'],
    ['Mag', '磁力计'],
    ['Baro', '气压定高'],
    ['Loiter', '定点悬停'],
  ];

  /// 方向（`ledDirectionLetters`，`ledstrip.h:101-108`）。
  static const List<String> directionLetters = <String>[
    'n',
    'e',
    's',
    'w',
    'u',
    'd'
  ];

  static const List<List<String>> directionLabels = <List<String>>[
    ['N', '北'],
    ['E', '东'],
    ['S', '南'],
    ['W', '西'],
    ['U', '上'],
    ['D', '下'],
  ];

  /// 特殊颜色（`ledSpecialColorIds_e`，`ledstrip.h:89-99`）。
  ///
  /// 索引 3 是 `BACKGROUND`，官方 HTML 里被注释掉（`led_strip.html:169`），
  /// 这里保留文案但默认不渲染，与官方一致。
  static const List<List<String>> specialLabels = <List<String>>[
    ['Disarmed', '未解锁'],
    ['Armed', '已解锁'],
    ['Animation', '动画'],
    ['Background', '背景'],
    ['Blink background', '闪烁背景'],
    ['GPS no sats', 'GPS 无星'],
    ['GPS no lock', 'GPS 未定位'],
    ['GPS locked', 'GPS 已定位'],
    ['Strobe', '爆闪'],
  ];

  /// 判定「特殊颜色组」的 mode 索引。
  ///
  /// 固件用 `LED_SPECIAL`(=7) 发特殊色（`fc_msp.c:1341-1345`），但官方配置器
  /// HTML 把按钮写死成 `mode_color-6-*`（`led_strip.html:166-173`），与固件的
  /// 7 对不上 —— 官方自己在本版固件下取不到颜色（`getModeColor(6,d)` 返回空）。
  /// 我方改成从数据推导：方向组固定 6 条，条数不等于 6 的那组就是特殊色；
  /// 若都等于 6（老固件用 6 发特殊色，共 8 条），退回「出现过的最大 mode」。
  static int specialModeIndex(List<InavLedModeColor> colors) {
    if (colors.isEmpty) return 6;
    final counts = <int, int>{};
    for (final c in colors) {
      counts[c.mode] = (counts[c.mode] ?? 0) + 1;
    }
    final odd = counts.entries.where((e) => e.value != 6).toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    if (odd.isNotEmpty) return odd.last.key;
    final modes = counts.keys.toList()..sort();
    return modes.last;
  }

  /// 该组是否属于特殊颜色组。
  static bool isSpecialMode(int mode, List<InavLedModeColor> colors) =>
      mode == specialModeIndex(colors);

  /// 数据里出现的飞行模式索引（升序，排除特殊组）。
  static List<int> flightModes(List<InavLedModeColor> colors) {
    final special = specialModeIndex(colors);
    final set = <int>{};
    for (final c in colors) {
      if (c.mode != special) set.add(c.mode);
    }
    if (set.isEmpty) set.addAll(const [0, 1, 2, 3, 4, 5]);
    final out = set.toList()..sort();
    return out;
  }

  static String flightModeLabel(int mode, {bool zh = true}) {
    final row = mode >= 0 && mode < flightModeLabels.length
        ? flightModeLabels[mode]
        : null;
    if (row == null) return 'Mode $mode';
    return zh ? row[1] : row[0];
  }

  static String specialLabel(int index, {bool zh = true}) {
    final row = index >= 0 && index < specialLabels.length
        ? specialLabels[index]
        : null;
    if (row == null) return 'Special $index';
    return zh ? row[1] : row[0];
  }

  static String directionLabel(int dir, {bool zh = true}) {
    final row = dir >= 0 && dir < directionLabels.length
        ? directionLabels[dir]
        : null;
    if (row == null) return 'D$dir';
    return zh ? row[1] : row[0];
  }

  /// 官方 `ledStrip.html:182-197` 的 16 色按钮配色名（仅用于 tooltip）。
  static const List<String> paletteNames = <String>[
    'Black',
    'White',
    'Red',
    'Orange',
    'Yellow',
    'Lime green',
    'Green',
    'Mint green',
    'Cyan',
    'Light blue',
    'Blue',
    'Dark violet',
    'Magenta',
    'Deep pink',
    'Black (14)',
    'Black (15)',
  ];

  /// 官方默认调色板（`inav/src/main/io/ledstrip.c:97-113` 的 `const hsvColor_t hsv[]`）。
  ///
  /// 固件只定义 14 个命名色，14/15 号槽位 `memset` 为 0（= 黑），官方 HTML 也把
  /// 这两个按钮的 tooltip 写成 `colorBlack`（`led_strip.html:196-197`）。
  /// 这里只在读不到飞控颜色表时兜底；读到就一直用飞控的值。
  static const List<InavLedHsvColor> defaultPalette = <InavLedHsvColor>[
    InavLedHsvColor(h: 0, s: 0, v: 0), // 0 BLACK
    InavLedHsvColor(h: 0, s: 255, v: 255), // 1 WHITE
    InavLedHsvColor(h: 0, s: 0, v: 255), // 2 RED
    InavLedHsvColor(h: 30, s: 0, v: 255), // 3 ORANGE
    InavLedHsvColor(h: 60, s: 0, v: 255), // 4 YELLOW
    InavLedHsvColor(h: 90, s: 0, v: 255), // 5 LIME_GREEN
    InavLedHsvColor(h: 120, s: 0, v: 255), // 6 GREEN
    InavLedHsvColor(h: 150, s: 0, v: 255), // 7 MINT_GREEN
    InavLedHsvColor(h: 180, s: 0, v: 255), // 8 CYAN
    InavLedHsvColor(h: 210, s: 0, v: 255), // 9 LIGHT_BLUE
    InavLedHsvColor(h: 240, s: 0, v: 255), // 10 BLUE
    InavLedHsvColor(h: 270, s: 0, v: 255), // 11 DARK_VIOLET
    InavLedHsvColor(h: 300, s: 0, v: 255), // 12 MAGENTA
    InavLedHsvColor(h: 330, s: 0, v: 255), // 13 DEEP_PINK
    InavLedHsvColor(h: 0, s: 0, v: 0), // 14 未定义
    InavLedHsvColor(h: 0, s: 0, v: 0), // 15 未定义
  ];
}
