import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../models/inav/inav_osd.dart';
import '../../../models/inav/inav_osd_font.dart';
import '../../../models/inav/inav_osd_preview.dart';
import '../../../widgets/osd_font_renderer.dart';
import 'inav_web_widgets.dart';

/// OSD 预览盒：按 MAX7456 的 12×18 点阵把元素**画成字符**，而不是编号。
///
/// 官方 `tabs/osd.html:37-60` 的 `div.gui_box.preview` + `OSD.GUI.updatePreviews()`
/// （`tabs/osd.js:3219-3304`）：先把每个已显示元素的 `preview` 串铺进
/// `display_size.x * display_size.y` 的字符缓冲，再用加载的字模逐格绘制；
/// 同一格被两个元素占用时把该格底色标红（`osd.js:3286-3290`）。
///
/// 字模来源自 R48 起是官方随包 `.mcm`（`resources/osd/analogue/default.mcm`，
/// 解析见 `InavOsdFont`），与官方 `FONT.draw(charAddress)` + `drawCanvas`
/// （`osd.js:295-326`）同一口径：字符编码直接当页内地址，**两页 512 个字形**
/// 都能画（`SYM_DIR_TO_HOME = 0x13C` 这类第二页符号不再是占位）。
///
/// 拖拽对齐官方 `OSD.GUI.preview.onDragStart / onDrop`（`osd.js:2762-2809`）：
/// 从某个元素的字形格拖到另一格松手 → 该元素的坐标改成落点；若「落点 + 元素
/// 宽度」超出本行，官方把落点左移（`position += overflows_line`），这里同样
/// 用 `col = cols - width` 回退。
///
/// 参考线对齐官方 `OSD.GUI.updateGuidesView`（`osd.js:3110-3150`）：只有勾了
/// 「显示预览指南」才画，且形状跟视频制式走（HD 的 4:3 边、HDZERO 的 30:16
/// 框、PAL/AUTO 的 NTSC 下边线）。
class InavOsdPreviewBox extends StatefulWidget {
  const InavOsdPreviewBox({
    super.key,
    required this.cols,
    required this.lines,
    required this.items,
    required this.selectedItemId,
    required this.keyOf,
    this.units = 1,
    this.previewOverride,
    this.videoType = 'PAL',
    this.showGuides = false,
    this.artificialHorizon = false,
    this.crosshairs = false,
    this.horizonSidebars = false,
    this.crosshairsStyle = 0,
    this.horizonOffset = 0,
    this.onCellTap,
    this.isPositionable,
    this.onDropItem,
  });

  final int cols;
  final int lines;
  final List<InavOsdItemPosition> items;
  final int selectedItemId;

  /// 元素编号 → 官方枚举名（`kInavOsdElements` 里的 `key`）。
  final String Function(int itemId) keyOf;

  /// 官方 `preferences.units`（0 Imperial / 1 Metric / 3 UK / 4 GA）。
  final int units;

  /// 覆盖个别元素的预览串（自定义元素 `CUSTOM_ELEMENT_n` 用，
  /// 官方 `updateOSDCustomElementsDisplay`，`osd.js:4180-4275`）。
  final Map<int, String>? previewOverride;

  /// 当前视频制式名（`AUTO/PAL/NTSC/HDZERO/...`），只用于参考线形状。
  final String videoType;

  /// 官方 `#videoGuides` 勾选态。
  final bool showGuides;

  /// 三处 HUD 装饰（官方 `ARTIFICIAL_HORIZON` / `CROSSHAIRS` /
  /// `HORIZON_SIDEBARS` 三个复选框），见 `decorateInavOsdPreview`。
  final bool artificialHorizon;
  final bool crosshairs;
  final bool horizonSidebars;

  /// 官方 `osd_crosshairs_style`（决定准星用哪组字模）。
  final int crosshairsStyle;

  /// 官方 `osd_horizon_offset`（按格平移整条 HUD）。
  final int horizonOffset;

  final void Function(int col, int row)? onCellTap;

  /// 该元素能否拖动（官方 `item.positionable !== false`，`osd.js:3390`）。
  final bool Function(int itemId)? isPositionable;

  /// 拖放落点回调（官方 `onDrop` 里把落点换算成 position 后写 item）。
  final void Function(int itemId, int col, int row)? onDropItem;

  @override
  State<InavOsdPreviewBox> createState() => _InavOsdPreviewBoxState();
}

class _InavOsdPreviewBoxState extends State<InavOsdPreviewBox> {
  bool _fontReady = false;

  /// 正在拖的元素编号 / 它的宽度（格）/ 当前悬停格。
  int? _dragItemId;
  int _dragWidth = 1;
  int? _hoverCol;
  int? _hoverRow;

  @override
  void initState() {
    super.initState();
    _ensureFont();
  }

  Future<void> _ensureFont() async {
    if (OsdFontRenderer.mcmFont != null || OsdFontRenderer.fontImage != null) {
      setState(() => _fontReady = true);
      return;
    }
    await OsdFontRenderer.loadFont();
    if (!mounted) return;
    setState(() =>
        _fontReady = OsdFontRenderer.mcmFont != null ||
        OsdFontRenderer.fontImage != null);
  }

  bool _positionable(int itemId) =>
      widget.isPositionable?.call(itemId) ?? true;

  @override
  Widget build(BuildContext context) {
    final buffer = buildInavOsdPreview(
      cols: widget.cols,
      lines: widget.lines,
      items: widget.items,
      keyOf: widget.keyOf,
      units: widget.units,
      previewOverride: widget.previewOverride,
    );
    // 官方 `OSD.GUI.updatePreviews()` 在元素铺完之后叠三处 HUD 装饰
    // （`osd.js:3315-3356`），只在空格上补字。
    decorateInavOsdPreview(
      buffer,
      artificialHorizon: widget.artificialHorizon,
      crosshairs: widget.crosshairs,
      sidebars: widget.horizonSidebars,
      crosshairsStyle: widget.crosshairsStyle,
      horizonOffset: widget.horizonOffset,
    );
    final selectedBounds = buffer.boundsOf(widget.selectedItemId);

    return Container(
      decoration: BoxDecoration(
        color: Colors.black,
        border: Border.all(color: InavWebColors.panelBorder),
      ),
      padding: const EdgeInsets.all(8),
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth;
          // 官方字符格 12×18（宽高比 2:3），整幅比例由 cols/lines 决定。
          final cellW = w / widget.cols;
          final cellH = cellW * 18.0 / 12.0;
          final h = cellH * widget.lines;

          ({int col, int row}) cellAt(Offset p) => (
                col: (p.dx / cellW).floor().clamp(0, widget.cols - 1),
                row: (p.dy / cellH).floor().clamp(0, widget.lines - 1),
              );

          void startDrag(Offset p) {
            if (widget.onDropItem == null) return;
            final cell = cellAt(p);
            final at = buffer.at(cell.col, cell.row);
            if (at == null || !_positionable(at.itemId)) return;
            final b = buffer.boundsOf(at.itemId);
            setState(() {
              _dragItemId = at.itemId;
              _dragWidth = b == null ? 1 : (b.x1 - b.x0 + 1);
              _hoverCol = cell.col;
              _hoverRow = cell.row;
            });
          }

          void updateDrag(Offset p) {
            if (_dragItemId == null) return;
            final cell = cellAt(p);
            setState(() {
              _hoverCol = cell.col;
              _hoverRow = cell.row;
            });
          }

          void endDrag() {
            final id = _dragItemId;
            final col = _hoverCol;
            final row = _hoverRow;
            setState(() {
              _dragItemId = null;
              _hoverCol = null;
              _hoverRow = null;
            });
            if (id == null || col == null || row == null) return;
            // 官方 onDrop：`overflows_line = LINE - (position % LINE + item_width)`，
            // 小于 0 时把落点左移，元素整体不出右边界。
            var target = col;
            if (target + _dragWidth > widget.cols) {
              target = widget.cols - _dragWidth;
            }
            if (target < 0) target = 0;
            widget.onDropItem!(id, target, row);
          }

          final dragBounds =
              _dragItemId == null ? null : buffer.boundsOf(_dragItemId!);

          return SizedBox(
            width: w,
            height: h,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: widget.onCellTap == null
                  ? null
                  : (details) {
                      final cell = cellAt(details.localPosition);
                      widget.onCellTap!(cell.col, cell.row);
                    },
              onPanStart: (d) => startDrag(d.localPosition),
              onPanUpdate: (d) => updateDrag(d.localPosition),
              onPanEnd: (_) => endDrag(),
              onPanCancel: endDrag,
              child: MouseRegion(
                cursor: _dragItemId != null
                    ? SystemMouseCursors.grabbing
                    : SystemMouseCursors.click,
                child: CustomPaint(
                  size: Size(w, h),
                  painter: _OsdBufferPainter(
                    buffer: buffer,
                    selectedBounds: selectedBounds,
                    fontImage: _fontReady ? OsdFontRenderer.fontImage : null,
                    mcmReady: _fontReady && OsdFontRenderer.mcmFont != null,
                    videoType: widget.videoType,
                    showGuides: widget.showGuides,
                    dragBounds: dragBounds,
                    hoverCol: _hoverCol,
                    hoverRow: _hoverRow,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _OsdBufferPainter extends CustomPainter {
  _OsdBufferPainter({
    required this.buffer,
    required this.selectedBounds,
    required this.fontImage,
    required this.mcmReady,
    required this.videoType,
    required this.showGuides,
    this.dragBounds,
    this.hoverCol,
    this.hoverRow,
  });

  final InavOsdPreviewBuffer buffer;
  final ({int x0, int y0, int x1, int y1})? selectedBounds;
  final ui.Image? fontImage;

  /// 官方 `.mcm` 字库是否就绪（就绪时用它，PNG 只作兜底）。
  final bool mcmReady;

  /// `AUTO/PAL/NTSC/HDZERO/DJIWTF/AVATAR/BF43COMPAT/BFHDCOMPAT/DJI_NATIVE`
  final String videoType;
  final bool showGuides;

  final ({int x0, int y0, int x1, int y1})? dragBounds;
  final int? hoverCol;
  final int? hoverRow;

  @override
  void paint(Canvas canvas, Size size) {
    final cellW = size.width / buffer.cols;
    final cellH = size.height / buffer.lines;

    // 重叠格红底（官方 `osd.js:3288` 的 `'red'`）。
    final redBg =
        Paint()..color = const Color(0xFFDB250E).withValues(alpha: 0.55);
    for (var i = 0; i < buffer.cells.length; i++) {
      final cell = buffer.cells[i];
      if (cell == null || !cell.overlap) continue;
      final x = (i % buffer.cols) * cellW;
      final y = (i ~/ buffer.cols) * cellH;
      canvas.drawRect(Rect.fromLTWH(x, y, cellW, cellH), redBg);
    }

    // 字模逐格绘制。
    final img = fontImage;
    final glyphPaint = Paint()..filterQuality = FilterQuality.none;
    for (var i = 0; i < buffer.cells.length; i++) {
      final cell = buffer.cells[i];
      if (cell == null) continue;
      final x = (i % buffer.cols) * cellW;
      final y = (i ~/ buffer.cols) * cellH;
      final dst = Rect.fromLTWH(x, y, cellW, cellH);
      // 官方 `.mcm`：字符编码就是页内地址（`FONT.draw(charAddress)`，
      // `tabs/osd.js:320-326`），两页共 512 个字形。
      if (mcmReady) {
        final picture = OsdFontRenderer.glyphPicture(cell.charCode);
        if (picture != null) {
          canvas.save();
          canvas.translate(x, y);
          canvas.scale(cellW / InavOsdFont.charWidth,
              cellH / InavOsdFont.charHeight);
          canvas.drawPicture(picture);
          canvas.restore();
          continue;
        }
      }
      if (img != null && cell.charCode >= 0 && cell.charCode <= 0xFF) {
        canvas.drawImageRect(
          img,
          OsdFontRenderer.getCharRect(cell.charCode),
          dst,
          glyphPaint,
        );
      } else {
        _drawFallbackChar(canvas, cell.charCode, dst, cellH);
      }
    }

    // 选中元素描边（我方超集：官方靠拖动，没有选中态）。
    final b = selectedBounds;
    if (b != null) {
      _strokeBounds(canvas, b, cellW, cellH, InavWebColors.accent);
    }

    if (showGuides) _paintGuides(canvas, size);

    // 拖拽：源元素虚线框 + 落点格高亮。
    final db = dragBounds;
    if (db != null) {
      _strokeBounds(canvas, db, cellW, cellH, const Color(0xFFFFD54F),
          dashed: true);
    }
    if (hoverCol != null && hoverRow != null) {
      canvas.drawRect(
        Rect.fromLTWH(
            hoverCol! * cellW, hoverRow! * cellH, cellW * _dragWidth(), cellH),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0xFFFFD54F),
      );
    }
  }

  int _dragWidth() {
    final db = dragBounds;
    if (db == null) return 1;
    final w = db.x1 - db.x0 + 1;
    return w.clamp(1, buffer.cols);
  }

  void _strokeBounds(Canvas canvas,
      ({int x0, int y0, int x1, int y1}) b, double cellW, double cellH,
      Color color,
      {bool dashed = false}) {
    final rect = Rect.fromLTWH(
      b.x0 * cellW,
      b.y0 * cellH,
      (b.x1 - b.x0 + 1) * cellW,
      (b.y1 - b.y0 + 1) * cellH,
    ).deflate(0.5);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = dashed ? 1.5 : 1
      ..color = color;
    canvas.drawRect(rect, paint);
  }

  /// 官方 `updateGuidesView`（`osd.js:3110-3150`）的几何。
  ///
  /// 官方按固定像素预览框（HDZERO 600px / DJI 720px）写死偏移，这里是按
  /// 16:9 与字符行列比例换算：
  /// * HD 系列的 4:3 边线 = 左右各 12.5%（`(1 - 4/3 / 16*9) / 2`）—— 官方
  ///   HDZERO 是 60/600 = 10%、DJI 是 84/720 ≈ 11.7%，同一含义、取整方式不同；
  /// * HDZERO 的 30:16 框 = 宽 30/50 = 60%、从第 1 行到第 lines-1 行；
  /// * PAL/AUTO 的 NTSC 下边线 = 13/16 高度（PAL 16 行 / NTSC 13 行）。
  void _paintGuides(Canvas canvas, Size size) {
    final isHd = videoType == 'HDZERO' ||
        videoType == 'DJIWTF' ||
        videoType == 'AVATAR' ||
        videoType == 'BFHDCOMPAT' ||
        videoType == 'BF43COMPAT' ||
        videoType == 'DJI_NATIVE';
    final red = Paint()
      ..color = const Color(0xFFE53935)
      ..strokeWidth = 2;
    final blue = Paint()
      ..color = const Color(0xFF2196F3)
      ..strokeWidth = 2;
    final green = Paint()
      ..color = const Color(0xFF43A047)
      ..strokeWidth = 2;

    if (isHd) {
      final inset = size.width * 0.125;
      canvas.drawLine(Offset(inset, 0), Offset(inset, size.height), red);
      canvas.drawLine(Offset(size.width - inset, 0),
          Offset(size.width - inset, size.height), red);
    }
    if (videoType == 'HDZERO') {
      final left = size.width * 0.2;
      final right = size.width * 0.8;
      final top = size.height / buffer.lines;
      final bottom = size.height * (buffer.lines - 1) / buffer.lines;
      canvas.drawRect(
          Rect.fromLTRB(left, top, right, bottom),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = blue.color);
    }
    if (videoType == 'PAL' || videoType == 'AUTO') {
      final y = size.height * 13 / 16;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), green);
    }
  }

  /// 位图未就绪（或字形地址超出 512）时的兜底：只对可打印 ASCII 用等宽文字画，
  /// 其余不出字（官方 `drawImage` 拿到 `undefined` 也是什么都不画）。
  void _drawFallbackChar(Canvas canvas, int charCode, Rect dst, double cellH) {
    if (charCode < 0x20 || charCode > 0x7E) return;
    final tp = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(charCode),
        style: TextStyle(
          color: Colors.white,
          fontSize: cellH * 0.85,
          height: 1.0,
          fontFamily: 'monospace',
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset(
        dst.left + (dst.width - tp.width) / 2,
        dst.top + (dst.height - tp.height) / 2,
      ),
    );
  }

  @override
  bool shouldRepaint(covariant _OsdBufferPainter old) {
    return old.fontImage != fontImage ||
        old.mcmReady != mcmReady ||
        old.buffer != buffer ||
        old.selectedBounds != selectedBounds ||
        old.videoType != videoType ||
        old.showGuides != showGuides ||
        old.dragBounds != dragBounds ||
        old.hoverCol != hoverCol ||
        old.hoverRow != hoverRow;
  }
}
