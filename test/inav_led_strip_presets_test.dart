import 'package:agc_flutter/models/inav/inav_led_strip.dart';
import 'package:agc_flutter/models/inav/inav_led_strip_presets.dart';
import 'package:flutter_test/flutter_test.dart';

/// LED 快速布局预设的解析回归。
///
/// 官方 `tabs/led_strip_presets.js` 里 `functions: 'cwi'` 是「首位基础功能 +
/// 其余叠加功能」，`directions: 'nw'` 是「同时朝北和朝西」。这两条解析错了，
/// 预设画到网格上就会是空槽或方向全错。
void main() {
  test('三个预设都存在，每个 20 条', () {
    expect(inavLedStripPresets.length, 3);
    for (final p in inavLedStripPresets) {
      expect(p.entries.length, 20, reason: '${p.id} 应为 20 条');
    }
    expect(inavLedStripPresetById('xframe'), isNotNull);
    expect(inavLedStripPresetById('crossframe'), isNotNull);
    expect(inavLedStripPresetById('wing'), isNotNull);
    expect(inavLedStripPresetById('nope'), isNull);
  });

  test('functions 解析：首位基础、其余叠加', () {
    const c = InavLedPresetEntry(
        x: 0, y: 0, directions: 'n', functions: 'c', color: 2);
    expect(c.baseLetter, 'c');
    expect(c.baseFunctionId,
        InavLedStripConstants.baseFunctionLetters.indexOf('c'));
    expect(c.overlayMask, 0);

    const cwi = InavLedPresetEntry(
        x: 0, y: 0, directions: 'n', functions: 'cwi', color: 2);
    final iW = InavLedStripConstants.overlayLetters.indexOf('w');
    final iI = InavLedStripConstants.overlayLetters.indexOf('i');
    expect(cwi.overlayMask, (1 << iW) | (1 << iI));

    const cw = InavLedPresetEntry(
        x: 0, y: 0, directions: 'e', functions: 'cw', color: 6);
    expect(cw.overlayMask, 1 << InavLedStripConstants.overlayLetters.indexOf('w'));
  });

  test('directions 解析：字母逐位或运算', () {
    const nw = InavLedPresetEntry(
        x: 0, y: 0, directions: 'nw', functions: 'c', color: 2);
    final n = InavLedStripConstants.directionLetters.indexOf('n');
    final w = InavLedStripConstants.directionLetters.indexOf('w');
    expect(nw.directionMask, (1 << n) | (1 << w));
  });

  test('toLeds 按导线顺序展开，短于总数时补空槽', () {
    final preset = inavLedStripPresetById('xframe')!;
    final leds = preset.toLeds(totalCount: 24);
    expect(leds.length, 24);
    // 第一条 = 预设第一条
    final first = preset.entries.first;
    expect(leds[0].index, 0);
    expect(leds[0].x, first.x);
    expect(leds[0].y, first.y);
    expect(leds[0].color, first.color);
    // 尾部补空槽
    for (var i = 20; i < 24; i++) {
      expect(leds[i].isPlaced, isFalse, reason: '索引 $i 应为空槽');
    }
    // 预设内的灯必须被判为「已放置」——这是 X 型预设大量 `c`+颜色 的坑
    expect(leds[0].isPlaced, isTrue);
  });

  test('toLeds 预设长于总数时截断，不改总长度', () {
    final preset = inavLedStripPresetById('wing')!;
    final leds = preset.toLeds(totalCount: 8);
    expect(leds.length, 8);
    expect(leds.last.index, 7);
  });

  test('空槽判定与固件上报一致：c + color0 + 无叠加 = 空', () {
    const empty = InavLedStripLed(
      index: 0,
      x: 0,
      y: 0,
      baseFunctionId: 0,
      overlayMask: 0,
      directionMask: 0,
      color: 0,
      parameters: 0,
    );
    expect(empty.isPlaced, isFalse);

    final colored = empty.copyWith(color: 6);
    expect(colored.isPlaced, isTrue);

    final withOverlay = empty.copyWith(
        overlayMask: 1 << InavLedStripConstants.overlayLetters.indexOf('w'));
    expect(withOverlay.isPlaced, isTrue);
  });

  test('预设编码后可被固件解码路径还原（往返一致）', () {
    final preset = inavLedStripPresetById('crossframe')!;
    final leds = preset.toLeds(totalCount: 20);
    for (final led in leds) {
      final bytes = led.encodeForSet();
      expect(bytes.length, 6);
      final mask = bytes[1] |
          (bytes[2] << 8) |
          (bytes[3] << 16) |
          (bytes[4] << 24);
      final extra = bytes[5];
      final back = InavLedStripLed.decode(
          index: led.index, mask: mask, extra: extra);
      expect(back.x, led.x);
      expect(back.y, led.y);
      expect(back.baseFunctionId, led.baseFunctionId);
      expect(back.overlayMask, led.overlayMask);
      expect(back.color, led.color);
      expect(back.directionMask, led.directionMask);
    }
  });
}
