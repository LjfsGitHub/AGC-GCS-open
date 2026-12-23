import 'inav_led_strip.dart';

/// 官方 LED 灯带「快速布局」预设。
///
/// 直接移植 `tabs/led_strip_presets.js`（三个预设共 60 条 LED 定义），
/// 语义与官方 `applyPreset()` 一致：
///
/// - 预设按**导线顺序**（wire index）排列，索引 0 是第一颗灯；
/// - 预设覆盖前 N 条，剩余槽位用空条目（x=0,y=0,无功能,color=0）补齐；
/// - 不改变灯带总长度。
///
/// `functions` 是字母串：**首位是基础功能**，其余是叠加功能。
/// 例：`cwi` = 基础 `c`（颜色）+ 叠加 `w`（告警）+ `i`（指示器）。
/// `directions` 是方向字母串，例：`nw` 表示同时朝北和朝西。
class InavLedPresetEntry {
  final int x;
  final int y;
  final String directions;
  final String functions;
  final int color;

  const InavLedPresetEntry({
    required this.x,
    required this.y,
    required this.directions,
    required this.functions,
    required this.color,
  });

  /// 基础功能字母（`functions` 首位，缺省 `c`）。
  String get baseLetter =>
      functions.isEmpty ? 'c' : functions.substring(0, 1);

  /// 叠加功能字母（`functions` 除首位）。
  String get overlayLetters =>
      functions.length <= 1 ? '' : functions.substring(1);

  int get baseFunctionId {
    final i = InavLedStripConstants.baseFunctionLetters.indexOf(baseLetter);
    return i < 0 ? 0 : i;
  }

  int get overlayMask {
    var mask = 0;
    for (final ch in overlayLetters.split('')) {
      final i = InavLedStripConstants.overlayLetters.indexOf(ch);
      if (i >= 0) mask |= 1 << i;
    }
    return mask;
  }

  int get directionMask {
    var mask = 0;
    for (final ch in directions.split('')) {
      final i = InavLedStripConstants.directionLetters.indexOf(ch);
      if (i >= 0) mask |= 1 << i;
    }
    return mask;
  }
}

class InavLedStripPreset {
  final String id;
  final String labelZh;
  final String labelEn;
  final List<InavLedPresetEntry> entries;

  const InavLedStripPreset({
    required this.id,
    required this.labelZh,
    required this.labelEn,
    required this.entries,
  });

  /// 把预设展开成 `totalCount` 条灯带配置。
  ///
  /// [totalCount] 取飞控当前上报的条数；预设比它长时截断，比它短时补空槽。
  List<InavLedStripLed> toLeds({required int totalCount}) {
    final out = <InavLedStripLed>[];
    for (var i = 0; i < totalCount; i++) {
      if (i < entries.length) {
        final e = entries[i];
        out.add(InavLedStripLed(
          index: i,
          x: e.x,
          y: e.y,
          baseFunctionId: e.baseFunctionId,
          overlayMask: e.overlayMask,
          directionMask: e.directionMask,
          color: e.color,
          parameters: 0,
        ));
      } else {
        // 官方 `defaultLed = { x:0, y:0, directions:'', functions:'' }`
        out.add(InavLedStripLed(
          index: i,
          x: 0,
          y: 0,
          baseFunctionId: 0,
          overlayMask: 0,
          directionMask: 0,
          color: 0,
          parameters: 0,
        ));
      }
    }
    return out;
  }
}

/// 三个预设，顺序与官方 `LED_STRIP_PRESETS` 一致。
const List<InavLedStripPreset> inavLedStripPresets = <InavLedStripPreset>[
  InavLedStripPreset(
    id: 'xframe',
    labelZh: 'X 型机架（四轴）',
    labelEn: 'X frame (quad)',
    entries: <InavLedPresetEntry>[
      // 左前臂（NW 对角）5 颗，红（左舷），由内向外
      InavLedPresetEntry(x: 6, y: 6, directions: 'nw', functions: 'c', color: 2),
      InavLedPresetEntry(x: 5, y: 5, directions: 'nw', functions: 'c', color: 2),
      InavLedPresetEntry(x: 4, y: 4, directions: 'nw', functions: 'c', color: 2),
      InavLedPresetEntry(x: 3, y: 3, directions: 'nw', functions: 'c', color: 2),
      InavLedPresetEntry(
          x: 2, y: 2, directions: 'nw', functions: 'cwi', color: 2),
      // 右前臂（NE 对角）5 颗，绿（右舷）
      InavLedPresetEntry(x: 9, y: 6, directions: 'ne', functions: 'c', color: 6),
      InavLedPresetEntry(
          x: 10, y: 5, directions: 'ne', functions: 'c', color: 6),
      InavLedPresetEntry(
          x: 11, y: 4, directions: 'ne', functions: 'c', color: 6),
      InavLedPresetEntry(
          x: 12, y: 3, directions: 'ne', functions: 'c', color: 6),
      InavLedPresetEntry(
          x: 13, y: 2, directions: 'ne', functions: 'cw', color: 6),
      // 左后臂（SW 对角）5 颗，红（左舷）
      InavLedPresetEntry(x: 6, y: 9, directions: 'sw', functions: 'c', color: 2),
      InavLedPresetEntry(
          x: 5, y: 10, directions: 'sw', functions: 'c', color: 2),
      InavLedPresetEntry(
          x: 4, y: 11, directions: 'sw', functions: 'c', color: 2),
      InavLedPresetEntry(
          x: 3, y: 12, directions: 'sw', functions: 'c', color: 2),
      InavLedPresetEntry(
          x: 2, y: 13, directions: 'sw', functions: 'cwi', color: 2),
      // 右后臂（SE 对角）5 颗，绿（右舷）
      InavLedPresetEntry(x: 9, y: 9, directions: 'se', functions: 'c', color: 6),
      InavLedPresetEntry(
          x: 10, y: 10, directions: 'se', functions: 'c', color: 6),
      InavLedPresetEntry(
          x: 11, y: 11, directions: 'se', functions: 'c', color: 6),
      InavLedPresetEntry(
          x: 12, y: 12, directions: 'se', functions: 'c', color: 6),
      InavLedPresetEntry(
          x: 13, y: 13, directions: 'se', functions: 'cwi', color: 6),
    ],
  ),
  InavLedStripPreset(
    id: 'crossframe',
    labelZh: '十字机架（四轴）',
    labelEn: 'Cross frame (quad)',
    entries: <InavLedPresetEntry>[
      // 前臂（N）5 颗，白
      InavLedPresetEntry(x: 7, y: 6, directions: 'n', functions: 'c', color: 1),
      InavLedPresetEntry(x: 7, y: 5, directions: 'n', functions: 'c', color: 1),
      InavLedPresetEntry(x: 7, y: 4, directions: 'n', functions: 'c', color: 1),
      InavLedPresetEntry(x: 7, y: 3, directions: 'n', functions: 'c', color: 1),
      InavLedPresetEntry(x: 7, y: 2, directions: 'n', functions: 'cw', color: 1),
      // 右臂（E）5 颗，绿（右舷）
      InavLedPresetEntry(x: 9, y: 7, directions: 'e', functions: 'c', color: 6),
      InavLedPresetEntry(x: 10, y: 7, directions: 'e', functions: 'c', color: 6),
      InavLedPresetEntry(x: 11, y: 7, directions: 'e', functions: 'c', color: 6),
      InavLedPresetEntry(x: 12, y: 7, directions: 'e', functions: 'c', color: 6),
      InavLedPresetEntry(x: 13, y: 7, directions: 'e', functions: 'cw', color: 6),
      // 后臂（S）5 颗，白
      InavLedPresetEntry(x: 8, y: 9, directions: 's', functions: 'c', color: 1),
      InavLedPresetEntry(x: 8, y: 10, directions: 's', functions: 'c', color: 1),
      InavLedPresetEntry(x: 8, y: 11, directions: 's', functions: 'c', color: 1),
      InavLedPresetEntry(x: 8, y: 12, directions: 's', functions: 'c', color: 1),
      InavLedPresetEntry(x: 8, y: 13, directions: 's', functions: 'cwi', color: 1),
      // 左臂（W）5 颗，红（左舷）
      InavLedPresetEntry(x: 6, y: 8, directions: 'w', functions: 'c', color: 2),
      InavLedPresetEntry(x: 5, y: 8, directions: 'w', functions: 'c', color: 2),
      InavLedPresetEntry(x: 4, y: 8, directions: 'w', functions: 'c', color: 2),
      InavLedPresetEntry(x: 3, y: 8, directions: 'w', functions: 'c', color: 2),
      InavLedPresetEntry(x: 2, y: 8, directions: 'w', functions: 'cwi', color: 2),
    ],
  ),
  InavLedStripPreset(
    id: 'wing',
    labelZh: '固定翼（左右翼各 10 颗）',
    labelEn: 'Wing (10 + 10)',
    entries: <InavLedPresetEntry>[
      // 左翼 10 颗，全红，朝西；导线 0 在翼尖（x=0）
      InavLedPresetEntry(x: 0, y: 7, directions: 'w', functions: 'cwi', color: 2),
      InavLedPresetEntry(x: 1, y: 7, directions: 'w', functions: 'c', color: 2),
      InavLedPresetEntry(x: 2, y: 7, directions: 'w', functions: 'c', color: 2),
      InavLedPresetEntry(x: 3, y: 7, directions: 'w', functions: 'c', color: 2),
      InavLedPresetEntry(x: 4, y: 7, directions: 'w', functions: 'c', color: 2),
      InavLedPresetEntry(x: 5, y: 7, directions: 'w', functions: 'c', color: 2),
      InavLedPresetEntry(x: 6, y: 7, directions: 'w', functions: 'c', color: 2),
      InavLedPresetEntry(x: 7, y: 7, directions: 'w', functions: 'c', color: 2),
      InavLedPresetEntry(x: 8, y: 7, directions: 'w', functions: 'c', color: 2),
      InavLedPresetEntry(x: 9, y: 7, directions: 'w', functions: 'cw', color: 2),
      // 右翼 10 颗，全绿，朝东；导线 10 从 x=6 开始
      InavLedPresetEntry(x: 6, y: 9, directions: 'e', functions: 'cwi', color: 6),
      InavLedPresetEntry(x: 7, y: 9, directions: 'e', functions: 'c', color: 6),
      InavLedPresetEntry(x: 8, y: 9, directions: 'e', functions: 'c', color: 6),
      InavLedPresetEntry(x: 9, y: 9, directions: 'e', functions: 'c', color: 6),
      InavLedPresetEntry(x: 10, y: 9, directions: 'e', functions: 'c', color: 6),
      InavLedPresetEntry(x: 11, y: 9, directions: 'e', functions: 'c', color: 6),
      InavLedPresetEntry(x: 12, y: 9, directions: 'e', functions: 'c', color: 6),
      InavLedPresetEntry(x: 13, y: 9, directions: 'e', functions: 'c', color: 6),
      InavLedPresetEntry(x: 14, y: 9, directions: 'e', functions: 'c', color: 6),
      InavLedPresetEntry(x: 15, y: 9, directions: 'e', functions: 'cw', color: 6),
    ],
  ),
];

InavLedStripPreset? inavLedStripPresetById(String id) {
  for (final p in inavLedStripPresets) {
    if (p.id == id) return p;
  }
  return null;
}
