import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../utils/app_text.dart';
import '../../../widgets/osd_font_renderer.dart';
import 'inav_web_widgets.dart';

/// MAX7456 字模选择弹窗（官方 `tabs/osd.js:3778-3818` 的 `openIconPicker`）。
///
/// 官方行为逐条对应：
/// - `for (var c = 1; c <= 255; c++)`：1~255 共 255 格，不含 0；
/// - `FONT.draw(c)`：格子内画对应字模，`osd.css:887-891` 限制 20×20 且
///   `image-rendering: pixelated`（Flutter 侧用 [FilterQuality.none] 等价）；
/// - `c === currentVal` 加 `.ce-icon-picker-selected`；
/// - 点格子写值并 `trigger('change')` → 这里返回选中值，由调用方落库；
/// - 点遮罩关闭（`$overlay.on('click', remove)`）→ `barrierDismissible`。
///
/// 尺寸取自 `src/css/tabs/osd.css:829-895`：遮罩 `rgba(0,0,0,0.5)`、
/// 弹窗白底 `radius 6`、`padding 12`、`max-width 520`、`max-height 80vh`、
/// 网格 16 列 `gap 2`、格子 28×28 `radius 3` `#fafafa` 底 `#ddd` 边，
/// hover 边框 `#37a8db` 底 `#e8f4fd`，选中底 `#d0ecfa` 加 1px 外环。
///
/// 三端差异：官方是浏览器绝对宽度，窄屏靠 `max-width` 不缩格子。这里按可用
/// 宽度反算格子边长（14~28），保证 390 宽手机也不横向溢出，桌面仍是官方 28。
Future<int?> showInavOsdIconPicker(
  BuildContext context, {
  int current = 0,
}) {
  return showDialog<int>(
    context: context,
    barrierDismissible: true,
    // 官方 overlay 是 rgba(0,0,0,0.5)；showDialog 默认是 black54。
    barrierColor: const Color(0x80000000),
    builder: (_) => _InavOsdIconPickerDialog(current: current),
  );
}

class _InavOsdIconPickerDialog extends StatefulWidget {
  const _InavOsdIconPickerDialog({required this.current});

  final int current;

  @override
  State<_InavOsdIconPickerDialog> createState() =>
      _InavOsdIconPickerDialogState();
}

class _InavOsdIconPickerDialogState extends State<_InavOsdIconPickerDialog> {
  /// 官方网格与配色常量（`osd.css:858-895`）。
  static const int _columns = 16;
  static const double _gap = 2;
  static const double _padding = 12;
  static const double _tileMax = 28;
  static const double _tileMin = 14;

  static const Color _tileBg = Color(0xFFFAFAFA);
  static const Color _tileBorder = Color(0xFFDDDDDD);
  static const Color _tileHoverBg = Color(0xFFE8F4FD);
  static const Color _tileSelectedBg = Color(0xFFD0ECFA);

  bool _fontReady = OsdFontRenderer.fontImage != null;
  int? _hovered;

  @override
  void initState() {
    super.initState();
    if (!_fontReady) _loadFont();
  }

  Future<void> _loadFont() async {
    await OsdFontRenderer.loadFont();
    if (!mounted) return;
    setState(() => _fontReady = OsdFontRenderer.fontImage != null);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // 官方 max-width:520px（osd.css:842-851）；窄屏留 32 的边距。
    final maxWidth = math.min(520.0, media.size.width - 32);
    final maxHeight = media.size.height * 0.8;
    final tile = (((maxWidth - _padding * 2) - (_columns - 1) * _gap) / _columns)
        .clamp(_tileMin, _tileMax)
        .toDouble();

    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      elevation: 0,
      child: Container(
        constraints: BoxConstraints(maxWidth: 520, maxHeight: maxHeight),
        // 官方 box-shadow: 0 4px 20px rgba(0,0,0,0.3)：Dialog 自带遮罩，这里补投影。
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(6),
          boxShadow: const [
            BoxShadow(
              color: Color(0x4D000000),
              blurRadius: 20,
              offset: Offset(0, 4),
            ),
          ],
        ),
        padding: const EdgeInsets.all(_padding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppText.tr('选择 OSD 图标', 'Select OSD Icon'),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: GridView.builder(
                shrinkWrap: true,
                primary: false,
                padding: EdgeInsets.zero,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: _columns,
                  crossAxisSpacing: _gap,
                  mainAxisSpacing: _gap,
                  mainAxisExtent: tile,
                ),
                itemCount: 255,
                itemBuilder: (context, index) => _buildTile(index + 1, tile),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTile(int code, double tile) {
    final selected = code == widget.current;
    final hovered = _hovered == code;
    // 官方 12×18 字模按 `max-width:20px; max-height:20px` 等比缩放。
    final glyphHeight = math.min(20.0, tile - 4);
    final glyphWidth = glyphHeight * 12 / 18;

    // 官方列宽是 `1fr`、格子自身固定 28px：列比格子宽时格子居中留白，
    // 不能把格子拉伸到列宽（否则桌面下会变成 29.125）。
    return Center(
      child: SizedBox(
        key: ValueKey('inav-osd-icon-$code'),
        width: tile,
        height: tile,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = code),
          onExit: (_) {
            if (_hovered == code) setState(() => _hovered = null);
          },
          child: Tooltip(
            message: '#$code',
            waitDuration: const Duration(milliseconds: 400),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).pop(code),
              child: Container(
                decoration: BoxDecoration(
                  color: selected
                      ? _tileSelectedBg
                      : (hovered ? _tileHoverBg : _tileBg),
                  border: Border.all(
                    color: (selected || hovered)
                        ? InavWebColors.brandBlue
                        : _tileBorder,
                  ),
                  borderRadius: BorderRadius.circular(3),
                  // 选中：box-shadow: 0 0 0 1px #37a8db
                  boxShadow: selected
                      ? const [
                          BoxShadow(
                              color: InavWebColors.brandBlue, spreadRadius: 1)
                        ]
                      : null,
                ),
                alignment: Alignment.center,
                child: _fontReady
                    ? OsdFontRenderer.buildCharWidget(code, glyphWidth)
                    : const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
