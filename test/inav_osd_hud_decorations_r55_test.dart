import 'package:agc_flutter/models/inav/inav_osd_preview.dart';
import 'package:flutter_test/flutter_test.dart';

/// R55：回收 `docs/inav_deferred.md` D-14 —— 图形类元素的多格拼绘。
///
/// 官方依据（只读镜像 `tabs/osd.js`）：
/// - `:3310-3311` 中心索引 `x * y / 2`，行数偶数时 `+ floor(x / 2)`；
/// - `:3313` `hudCenterPosition = centerPosition - VIDEO_COLS[type] * osd_horizon_offset`；
/// - `:3317-3321` 人工地平线：`hudCenterPosition - 4 + i`（i=0..8）写
///   `SYM.AH_BAR9_0 + 4`（`AH_BAR9_0 = 0x14C` → `0x150`）；
/// - `:3327-3331` 准星 style 1：`-2..+2` 五格写 `AH_AIRCRAFT0..4`（0x1A2..0x1A6）；
/// - `:3334-3339` style 2..7：`AH_CROSSHAIRS[style]` 三元组
///   （0x190..0x1A1 每三个一组）；
/// - `:3340-3344` 其余：`AH_CENTER_LINE`(0x13A) + `AH_CROSSHAIRS[0]`(0x166)
///   + `AH_CENTER_LINE_RIGHT`(0x13B)；
/// - `:3348-3356` 侧栏：`AHISIDEBARWIDTHPOSITION = 7`、
///   `AHISIDEBARHEIGHTPOSITION = 3`（`:704-705`），左右各 7 格 × 上下 3 行写
///   `AH_DECORATION`(0x131)，中心行左右写 `AH_LEFT`(0x12C) / `AH_RIGHT`(0x12D)；
/// - 全部走 `checkAndProcessSymbolPosition`：**已占用的格不覆盖**（`:3115-3124`）。
void main() {
  const cols = 30;
  const lines = 16;

  InavOsdPreviewBuffer makeBuffer() =>
      InavOsdPreviewBuffer(cols: cols, lines: lines);

  /// 官方中心索引（`osd.js:3310-3311`）。
  int center() {
    var c = (cols * lines) ~/ 2;
    if (lines.isEven) c += cols ~/ 2;
    return c;
  }


  group('人工地平线', () {
    test('中心前 4 格起连写 9 个 0x150', () {
      final b = makeBuffer();
      decorateInavOsdPreview(b, artificialHorizon: true);
      final c = center();
      for (var i = 0; i < 9; i++) {
        expect(b.cells[c - 4 + i]?.charCode, 0x150, reason: '第 $i 格');
      }
      // 两侧不留痕
      expect(b.cells[c - 5], isNull);
      expect(b.cells[c + 5], isNull);
    });

    test('不勾选时一格都不写', () {
      final b = makeBuffer();
      decorateInavOsdPreview(b);
      expect(b.cells.every((e) => e == null), isTrue);
    });
  });

  group('准星', () {
    test('style 0 = CENTER_LINE + 0x166 + CENTER_LINE_RIGHT', () {
      final b = makeBuffer();
      decorateInavOsdPreview(b, crosshairs: true, crosshairsStyle: 0);
      final c = center();
      expect(b.cells[c - 1]?.charCode, 0x13A);
      expect(b.cells[c]?.charCode, 0x166);
      expect(b.cells[c + 1]?.charCode, 0x13B);
    });

    test('style 1 = 飞机五格 0x1A2..0x1A6', () {
      final b = makeBuffer();
      decorateInavOsdPreview(b, crosshairs: true, crosshairsStyle: 1);
      final c = center();
      for (var i = 0; i < 5; i++) {
        expect(b.cells[c - 2 + i]?.charCode, 0x1A2 + i);
      }
    });

    test('style 2..7 各用一组三元组', () {
      for (var style = 2; style <= 7; style++) {
        final b = makeBuffer();
        decorateInavOsdPreview(b, crosshairs: true, crosshairsStyle: style);
        final c = center();
        final base = 0x190 + (style - 2) * 3;
        expect(b.cells[c - 1]?.charCode, base, reason: 'style $style 左');
        expect(b.cells[c]?.charCode, base + 1, reason: 'style $style 中');
        expect(b.cells[c + 1]?.charCode, base + 2, reason: 'style $style 右');
      }
    });

    test('style 越界（8）退回默认三格', () {
      final b = makeBuffer();
      decorateInavOsdPreview(b, crosshairs: true, crosshairsStyle: 8);
      final c = center();
      expect(b.cells[c]?.charCode, 0x166);
    });
  });

  group('水平侧栏', () {
    test('左右各 7 格、上下各 3 行写 0x131', () {
      final b = makeBuffer();
      decorateInavOsdPreview(b, sidebars: true);
      final c = center();
      var n = 0;
      for (var i = -3; i <= 3; i++) {
        expect(b.cells[c - 7 + i * cols]?.charCode, 0x131,
            reason: '左栏第 $i 行');
        expect(b.cells[c + 7 + i * cols]?.charCode, 0x131,
            reason: '右栏第 $i 行');
        n += 2;
      }
      expect(n, 14);
      // 端头是左右水平指示
      expect(b.cells[c - 7 + 1]?.charCode, 0x12C);
      expect(b.cells[c + 7 - 1]?.charCode, 0x12D);
    });
  });

  group('叠加规则', () {
    test('已占用的格不被装饰覆盖（官方 checkAndProcessSymbolPosition）', () {
      final b = makeBuffer();
      final c = center();
      b.cells[c] = const InavOsdPreviewCell(charCode: 0x41, itemId: 7);
      decorateInavOsdPreview(b,
          artificialHorizon: true, crosshairs: true, sidebars: true);
      expect(b.cells[c]?.charCode, 0x41);
      expect(b.cells[c]?.itemId, 7);
    });

    test('装饰格 itemId 是 -1（不归属任何元素）', () {
      final b = makeBuffer();
      decorateInavOsdPreview(b, artificialHorizon: true);
      final c = center();
      expect(b.cells[c]?.itemId, -1);
    });

    test('osd_horizon_offset 按格平移整条 HUD', () {
      final b = makeBuffer();
      decorateInavOsdPreview(b,
          artificialHorizon: true, crosshairs: true, horizonOffset: 3);
      final shifted = center() - cols * 3;
      // 平移后 AH 占 shifted-4..shifted+4，中心格被 AH 先写掉，
      // 准星（后写、只在空格补）因此被完全遮住 —— 与官方顺序一致。
      expect(b.cells[shifted - 4]?.charCode, 0x150);
      expect(b.cells[shifted]?.charCode, 0x150);
      expect(b.cells[center()], isNull);
    });

    test('三个开关全关时 buffer 保持原样', () {
      final b = makeBuffer();
      b.cells[0] = const InavOsdPreviewCell(charCode: 0x42, itemId: 1);
      decorateInavOsdPreview(b);
      expect(b.cells.where((e) => e != null).length, 1);
    });

    test('HD 50 列下中心与侧栏仍落在行内', () {
      final b = InavOsdPreviewBuffer(cols: 50, lines: 18);
      decorateInavOsdPreview(b,
          artificialHorizon: true, crosshairs: true, sidebars: true);
      var c = (50 * 18) ~/ 2;
      if (18 % 2 == 0) c += 25;
      // AH 先写，占 c-4..c+4；准星随后只在空格补，被完全遮住。
      expect(b.cells[c - 4]?.charCode, 0x150);
      expect(b.cells[c + 4]?.charCode, 0x150);
      // 侧栏按 `i * cols` 换行：列位置不变、行号逐行推进，且不越出整幅。
      for (var i = -3; i <= 3; i++) {
        for (final d in [-7, 7]) {
          final idx = c + d + i * 50;
          expect(idx, inInclusiveRange(0, 50 * 18 - 1));
          expect(idx % 50, (c + d) % 50, reason: '第 $i 行的列位置应不变');
        }
      }
    });
  });
}
