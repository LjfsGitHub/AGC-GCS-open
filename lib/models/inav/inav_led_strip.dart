import 'dart:typed_data';

/// INAV LED strip config (MSP2 INAV LED_STRIP_CONFIG_EX / SET_LED_STRIP_CONFIG_EX).
///
/// Reference: INAV Configurator `js/msp/MSPHelper.js` decode/encode paths.
class InavLedStripConstants {
  // Matches `MSP.ledDirectionLetters` (LSB bit order).
  static const List<String> directionLetters = <String>[
    'n',
    'e',
    's',
    'w',
    'u',
    'd'
  ];

  // Matches `MSP.ledBaseFunctionLetters` (index stored as functionId).
  static const List<String> baseFunctionLetters = <String>[
    'c',
    'f',
    'a',
    'l',
    's',
    'g',
    'r',
    'h'
  ];

  // Matches `MSP.ledOverlayLetters` (bitmask).
  static const List<String> overlayLetters = <String>[
    't',
    'o',
    'b',
    'n',
    'i',
    'w',
    'e'
  ];

  /// 官方网格边长：16×16 = 256 格（`tabs/led_strip.js:229` 的 256 次循环）。
  static const int gridSize = 16;

  /// 网格总格数。
  static const int gridCells = gridSize * gridSize;

  /// 布线时按格子位置自动推荐朝向（官方 `tabs/led_strip.js:145-162`
  /// `suggestDirection()` 的逐字移植）。
  ///
  /// 外圈 4 格是转角区（例如左上角 `nw`），四边中点区是单方向，
  /// 中间 4×4 以外的区域返回空串（官方也不给方向）。
  static String suggestDirections(int x, int y) {
    if (y < 4) {
      if (x < 4) {
        return 'nw';
      }
      if (x > 11) {
        return 'ne';
      }
      return 'n';
    }
    if (y > 11) {
      if (x < 4) {
        return 'sw';
      }
      if (x > 11) {
        return 'se';
      }
      return 's';
    }
    if (x < 4) {
      return 'w';
    }
    if (x > 11) {
      return 'e';
    }
    return '';
  }

  /// 方向字母串 → 位掩码（与 [directionLetters] 的位序一致）。
  static int directionMaskOf(String letters) {
    var mask = 0;
    for (var i = 0; i < letters.length; i++) {
      final bit = directionLetters.indexOf(letters[i]);
      if (bit >= 0) mask |= 1 << bit;
    }
    return mask;
  }
}

class InavLedStripLed {
  final int index;
  final int x; // 0..15
  final int y; // 0..15
  final int
      baseFunctionId; // 0..255 (INAV uses 0..baseFunctionLetters.length-1)
  final int overlayMask; // 8-bit mask (aligned to overlayLetters)
  final int directionMask; // up to 6 bits (aligned to directionLetters)
  final int color; // 0..15
  final int parameters; // 0..63 (extra >> 2)

  const InavLedStripLed({
    required this.index,
    required this.x,
    required this.y,
    required this.baseFunctionId,
    required this.overlayMask,
    required this.directionMask,
    required this.color,
    required this.parameters,
  });

  /// 空槽位（官方 `updateBulkCmd()` 里补洞用的 `defaultLed`：
  /// `{x:0, y:0, directions:'', functions:''}`，`tabs/led_strip.js:884-890`）。
  const InavLedStripLed.empty(this.index)
      : x = 0,
        y = 0,
        baseFunctionId = 0,
        overlayMask = 0,
        directionMask = 0,
        color = 0,
        parameters = 0;

  InavLedStripLed copyWith({
    int? x,
    int? y,
    int? baseFunctionId,
    int? overlayMask,
    int? directionMask,
    int? color,
    int? parameters,
  }) {
    return InavLedStripLed(
      index: index,
      x: x ?? this.x,
      y: y ?? this.y,
      baseFunctionId: baseFunctionId ?? this.baseFunctionId,
      overlayMask: overlayMask ?? this.overlayMask,
      directionMask: directionMask ?? this.directionMask,
      color: color ?? this.color,
      parameters: parameters ?? this.parameters,
    );
  }

  bool hasAnyFunction() => baseFunctionId != 0 || overlayMask != 0;

  /// 该槽位是否真的放了灯。
  ///
  /// 对齐官方 `tabs/led_strip.js:49-65` 的 `isLedSlotConfigured()`：
  ///
  /// - 只要**有一个字段**离开空槽模板（坐标 / 基础功能 / 叠加 / 朝向 /
  ///   颜色 / 参数），就算放了灯；
  /// - 全部等于空槽模板 `{x:0, y:0, fn:0, overlay:0, dir:0, color:0, params:0}`
  ///   → 空槽（固件补洞用的正是这一份默认值，`led_strip.js:884-890`）。
  ///
  /// 判空必须看朝向位：布线模式下刚点过的格子只有坐标和自动朝向、
  /// 还没有功能和颜色，若按「功能/颜色是否全默认」判就会把 (0,0) 那颗吞掉。
  ///
  /// 这条判断很关键：布线模式下刚点过的格子只有坐标和朝向、没有功能，
  /// 用 [hasAnyFunction] 或「颜色≠0」判断会把它当成空槽，布线就白点了。
  bool get isPlaced => !(x == 0 &&
      y == 0 &&
      baseFunctionId == 0 &&
      overlayMask == 0 &&
      directionMask == 0 &&
      color == 0 &&
      parameters == 0);

  String baseFunctionLetter() {
    final i = baseFunctionId;
    if (i < 0 || i >= InavLedStripConstants.baseFunctionLetters.length)
      return '-';
    return InavLedStripConstants.baseFunctionLetters[i];
  }

  List<String> overlayLetters() {
    final out = <String>[];
    for (var i = 0; i < InavLedStripConstants.overlayLetters.length; i++) {
      if (((overlayMask >> i) & 1) != 0)
        out.add(InavLedStripConstants.overlayLetters[i]);
    }
    return out;
  }

  List<String> directionLetters() {
    final out = <String>[];
    for (var i = 0; i < InavLedStripConstants.directionLetters.length; i++) {
      if (((directionMask >> i) & 1) != 0)
        out.add(InavLedStripConstants.directionLetters[i]);
    }
    return out;
  }

  /// Decode one LED entry from `mask(u32)` + `extra(u8)` format.
  static InavLedStripLed decode(
      {required int index, required int mask, required int extra}) {
    final x = (mask >> 4) & 0xF;
    final y = mask & 0xF;
    final baseFunctionId = (mask >> 8) & 0xFF;
    final overlayMask = (mask >> 16) & 0xFF;
    final color = (mask >> 24) & 0xF;
    final directionMask = ((mask >> 28) & 0xF) | ((extra & 0x3) << 4);
    final parameters = (extra >> 2) & 0x3F;
    return InavLedStripLed(
      index: index,
      x: x,
      y: y,
      baseFunctionId: baseFunctionId,
      overlayMask: overlayMask,
      directionMask: directionMask,
      color: color,
      parameters: parameters,
    );
  }

  /// Encode this entry as INAV expects in `SET_LED_STRIP_CONFIG_EX`:
  /// payload = [index(u8), mask(u32 little endian), extra(u8)].
  Uint8List encodeForSet() {
    var mask = 0;
    mask |= (y & 0xF) << 0;
    mask |= (x & 0xF) << 4;
    mask |= (baseFunctionId & 0xFF) << 8;
    mask |= (overlayMask & 0xFF) << 16;
    mask |= (color & 0xF) << 24;

    final lowDir = directionMask & 0xF;
    final hiDir = (directionMask >> 4) & 0x3;
    mask |= (lowDir & 0xF) << 28;

    var extra = 0;
    extra |= (hiDir & 0x3) << 0;
    extra |= (parameters & 0x3F) << 2;

    final bd = ByteData(6);
    bd.setUint8(0, index & 0xFF);
    bd.setUint32(1, mask, Endian.little);
    bd.setUint8(5, extra & 0xFF);
    return bd.buffer.asUint8List();
  }
}
