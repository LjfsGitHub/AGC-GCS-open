import 'package:flutter/material.dart';

import '../../../models/inav/inav_led_colors.dart';
import '../widgets/inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

/// LED「模式颜色」与「调色板」两块。
///
/// 官方位置：`tabs/led_strip.html:146-174`（`.mode_colors` + `.special_colors`，
/// 在第 ③ 步 Function 里）与 `tabs/led_strip.html:181-199`（`.colors` 16 色 +
/// `.editPalette` 按钮，在第 ④ 步 Color 里）。样式取
/// `src/css/tabs/led_strip.css:180-190`（按钮 padding 7×6、1px silver 边框、
/// 圆角 3）与 `:369-371`（`width:23%`，即一行约 4 个）。
///
/// 交互口径（`tabs/led_strip.js:303-345`）：先点一个模式颜色按钮选中它，
/// 再点调色板色块 → `setModeColor(mode, dir, index)`；不选模式颜色时点色块
/// 只是「选中该调色板项准备编辑」。
class InavLedModeColorsBlock extends StatefulWidget {
  final List<InavLedModeColor> modeColors;
  final List<InavLedHsvColor> palette;

  /// 当前选中的 `(mode, direction)`，无选中时传 null。
  final InavLedModeColor? selected;
  final ValueChanged<InavLedModeColor> onSelect;
  final bool zh;

  /// 是否显示「飞行模式 + 6 方向」那一组。
  ///
  /// 官方只在选中 LED 的基础功能是 `f`（模式与朝向）时显示
  /// （`tabs/led_strip.js:1030-1034`），其余功能下只显示对应的特殊色。
  final bool showModeGrid;

  /// 需要显示的特殊色方向下标；`null` = 全显示（旧行为）。
  ///
  /// 官方按功能白名单显示（`led_strip.js:1046-1073`）：
  /// `a` → 0/1（已锁定/已解锁）、`g` → 5/6/7（GPS 三态）、`b` → 4（闪烁背景）。
  final List<int>? specialDirections;

  const InavLedModeColorsBlock({
    super.key,
    required this.modeColors,
    required this.palette,
    required this.selected,
    required this.onSelect,
    required this.zh,
    this.showModeGrid = true,
    this.specialDirections,
  });

  @override
  State<InavLedModeColorsBlock> createState() => _InavLedModeColorsBlockState();
}

class _InavLedModeColorsBlockState extends State<InavLedModeColorsBlock> {
  int? _mode;

  int get _specialMode =>
      InavLedColorTables.specialModeIndex(widget.modeColors);

  List<int> get _modes => InavLedColorTables.flightModes(widget.modeColors);

  int get _effectiveMode {
    final modes = _modes;
    final m = _mode;
    if (m != null && modes.contains(m)) return m;
    return modes.isEmpty ? 0 : modes.first;
  }

  /// 取某条模式颜色对应的底色；`null` = **没有颜色**。
  ///
  /// 官方 `setModeBackgroundColor()`（`tabs/led_strip.js:903-913`）走
  /// `HsvToColor(FC.LED_COLORS[getModeColor(m, d)])`：
  /// - `getModeColor` 找不到这条时返回 `''`（`:1238-1245`），
  ///   `FC.LED_COLORS['']` 是 `undefined`；
  /// - `HsvToColor(undefined)` 返回 `''`（`:1216-1218`），
  ///   `css('background-color', '')` 等于**清掉内联样式**，按钮落回
  ///   `led_strip.css:180-188` 的默认 `#ececec` + 深色字。
  ///
  /// 所以越界（`< 0` 或 `>= palette.length`）必须画成「无颜色」，
  /// 上一版给 `#3A3A3A` 深灰 + 白字，是自造的第 17 种颜色。
  Color? _colorAt(int index) {
    if (index < 0 || index >= widget.palette.length) return null;
    return widget.palette[index].toColor();
  }

  @override
  Widget build(BuildContext context) {
    final mode = _effectiveMode;
    final specials = widget.modeColors
        .where((mc) => mc.mode == _specialMode)
        .toList()
      ..sort((a, b) => a.direction.compareTo(b.direction));
    // 官方把 BACKGROUND（索引 3）注释掉了（`led_strip.html:169`），这里同样跳过。
    final allowed = widget.specialDirections;
    final visibleSpecials = specials
        .where((mc) => mc.direction != 3)
        .where((mc) => allowed == null || allowed.contains(mc.direction))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showModeGrid) ...[
          DropdownButtonFormField<int>(
            value: mode,
            isExpanded: true,
            dropdownColor: _dropdownBg(context),
            decoration: InavWebInputDecorations.outlined(
              labelText: widget.zh ? '飞行模式' : 'Flight mode',
            ),
            items: [
              for (final m in _modes)
                DropdownMenuItem(
                  value: m,
                  child: Text(
                    InavLedColorTables.flightModeLabel(m, zh: widget.zh),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (v) {
              if (v == null) return;
              setState(() => _mode = v);
            },
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var dir = 0; dir < 6; dir++)
                _ModeColorButton(
                  label: InavLedColorTables.directionLabel(dir, zh: widget.zh),
                  color: _colorAt(widget.modeColors
                      .firstWhere(
                        (mc) => mc.mode == mode && mc.direction == dir,
                        orElse: () => const InavLedModeColor(
                            mode: -1, direction: -1, color: -1),
                      )
                      .color),
                  selected: widget.selected?.mode == mode &&
                      widget.selected?.direction == dir,
                  onTap: () => widget.onSelect(
                      InavLedModeColor(mode: mode, direction: dir, color: 0)),
                ),
            ],
          ),
        ],
        if (visibleSpecials.isNotEmpty) ...[
          const SizedBox(height: 10),
          InavWebSubHeader(
              title: widget.zh ? '特殊状态颜色' : 'Special state colors'),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final mc in visibleSpecials)
                _ModeColorButton(
                  label: InavLedColorTables.specialLabel(mc.direction,
                      zh: widget.zh),
                  color: _colorAt(mc.color),
                  selected: widget.selected?.mode == _specialMode &&
                      widget.selected?.direction == mc.direction,
                  wide: true,
                  onTap: () => widget.onSelect(mc),
                ),
            ],
          ),
        ],
        if (widget.specialDirections == null && visibleSpecials.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              widget.zh
                  ? '官方仅在选中 LED 功能为「GPS / 解锁 / 闪烁」时显示对应项，这里一次性列出全部。'
                  : 'Official shows a subset based on the selected LED function; all are listed here.',
              style: const TextStyle(
                  color: InavWebColors.textSecondary, fontSize: 11),
            ),
          ),
      ],
    );
  }

  Color _dropdownBg(BuildContext context) {
    // 跟其它 INAV 页面保持一致：浅色主题下用白底，深色主题交给主题色。
    return Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF2B2B2B)
        : Colors.white;
  }
}

class _ModeColorButton extends StatelessWidget {
  final String label;

  /// `null` = 这条模式颜色没取到 / 下标越界 → 官方清空内联样式，按钮用默认底色。
  final Color? color;
  final bool selected;
  final bool wide;
  final VoidCallback onTap;

  const _ModeColorButton({
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
    this.wide = false,
  });

  @override
  Widget build(BuildContext context) {
    // 官方 `led_strip.css:180-188`：按钮默认 `#ececec` + 1px silver。
    // `HsvToColor` 返回 `''`（`led_strip.js:1216-1218` 的 undefined 与
    // `:1209-1210` 的 s==0&&v==0 两支）时内联样式被清空，落回这个默认值，
    // 所以「取不到色」与「调色板 0/14/15 号（固件里是黑洞色）」在这里同路。
    final raw = color;
    final hasColor = raw != null && raw.a != 0;
    final bg = hasColor ? raw : const Color(0xFFECECEC);
    // 深色块上用白字，浅色块上用黑字，避免"黄色底白字"看不清。
    final fg = hasColor
        ? (raw.computeLuminance() > 0.55 ? Colors.black : Colors.white)
        : InavWebColors.textPrimary;
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minWidth: 52, minHeight: 32),
        width: wide ? 118 : null,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          border: Border.all(
            // 官方 `led_strip.css:180-188` 基础边框 `1px solid silver`（#c0c0c0），
            // 选中态只在 `:256-260` 把 border-color 换成 #000，**宽度不变**。
            color: selected ? Colors.black : const Color(0xFFC0C0C0),
            width: 1,
          ),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
              color: fg,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              height: 1.1),
        ),
      ),
    );
  }
}

/// 16 色调色板 + HSV 滑块。
///
/// 官方 `.colors` 是 16 个纯色块（`led_strip.html:182-197`），双击某个块弹出
/// 浮动 `.colorDefineSliders`（`led_strip.js:406-412`）。我方把滑块固定在色块
/// 下方常显 —— 浮动层在平板/手机上会挡住色块，且官方那套绝对定位不好做触控。
class InavLedPaletteBlock extends StatelessWidget {
  final List<InavLedHsvColor> palette;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final void Function(int index, InavLedHsvColor color) onChanged;
  final bool zh;

  const InavLedPaletteBlock({
    super.key,
    required this.palette,
    required this.selectedIndex,
    required this.onSelect,
    required this.onChanged,
    required this.zh,
  });

  @override
  Widget build(BuildContext context) {
    final idx = (selectedIndex >= 0 && selectedIndex < palette.length)
        ? selectedIndex
        : 0;
    final current = palette.isEmpty ? InavLedHsvColor.black : palette[idx];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, c) {
            // 官方一行 4 个（`width:23%`），手机端缩到 4 个但加大触控高度。
            final perRow = c.maxWidth < 360 ? 4 : 8;
            const spacing = 6.0;
            final w = ((c.maxWidth - spacing * (perRow - 1)) / perRow)
                .clamp(28.0, 56.0);
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (var i = 0; i < palette.length; i++)
                  _Swatch(
                    index: i,
                    color: palette[i].toColor(),
                    size: w,
                    selected: i == idx,
                    tooltip: InavLedColorTables.paletteNames[
                        i < InavLedColorTables.paletteNames.length ? i : 0],
                    onTap: () => onSelect(i),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 10),
        _SliderRow(
          label: 'H',
          value: current.h.toDouble(),
          max: 359,
          display: '${current.h}',
          onChanged: (v) => onChanged(idx, current.copyWith(h: v.round())),
        ),
        _SliderRow(
          label: 'S',
          value: current.s.toDouble(),
          max: 255,
          display: '${current.s}',
          onChanged: (v) => onChanged(idx, current.copyWith(s: v.round())),
        ),
        _SliderRow(
          label: 'V',
          value: current.v.toDouble(),
          max: 255,
          display: '${current.v}',
          onChanged: (v) => onChanged(idx, current.copyWith(v: v.round())),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: current.toColor(),
                border: Border.all(color: const Color(0xFFBFBFBF)),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                zh
                    ? '第 $idx 号色（S 为反向饱和度：0 = 最鲜艳）'
                    : 'Color #$idx (S is de-saturation: 0 = most vivid)',
                style: const TextStyle(
                    color: InavWebColors.textSecondary, fontSize: 11),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Swatch extends StatelessWidget {
  final int index;
  final Color color;
  final double size;
  final bool selected;
  final String tooltip;
  final VoidCallback onTap;

  const _Swatch({
    required this.index,
    required this.color,
    required this.size,
    required this.selected,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // 官方调色板是 16 个 `<button class="color-N">`（`led_strip.html:182-197`），
    // 底色由 `setBackgroundColor()` 写成 `HsvToColor(FC.LED_COLORS[N])`
    // （`led_strip.js:917-928`）。`HsvToColor` 对 s==0&&v==0 返回空串
    // （`:1209-1210`）→ 内联样式被清空 → 落回 `led_strip.css:180-188` 的
    // 按钮默认 `#ececec`；所以 0/14/15 号「黑」在官方界面里就是普通灰底按钮。
    final transparent = color.a == 0;
    final lum = transparent ? 0.0 : color.computeLuminance();
    return Tooltip(
      message: '$index · $tooltip',
      child: InkWell(
        onTap: onTap,
        child: Container(
          width: size,
          height: size * 0.8 < 28 ? 28 : size * 0.8,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: transparent ? const Color(0xFFECECEC) : color,
            border: Border.all(
              // 同模式颜色按钮：`silver` 边框、选中只换色不换宽
              // （`led_strip.css:180-188` + `:256-260`）。
              color: selected ? Colors.black : const Color(0xFFC0C0C0),
              width: 1,
            ),
            borderRadius: BorderRadius.circular(3),
          ),
          child: Text(
            '$index',
            style: TextStyle(
              color: transparent
                  ? InavWebColors.textSecondary
                  : (lum > 0.55 ? Colors.black : Colors.white),
              fontSize: AgcType.micro,
              fontWeight: FontWeight.w600,
              height: 1,
            ),
          ),
        ),
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  final String label;
  final double value;
  final double max;
  final String display;
  final ValueChanged<double> onChanged;

  const _SliderRow({
    required this.label,
    required this.value,
    required this.max,
    required this.display,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 34,
      child: Row(
        children: [
          SizedBox(
            width: 14,
            child: Text(label,
                style: const TextStyle(
                    fontSize: AgcType.bodySmall,
                    fontWeight: FontWeight.w600,
                    color: InavWebColors.textPrimary)),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              ),
              child: Slider(
                value: value.clamp(0, max),
                max: max,
                onChanged: onChanged,
              ),
            ),
          ),
          SizedBox(
            width: 34,
            child: Text(display,
                textAlign: TextAlign.right,
                style: const TextStyle(
                    fontSize: AgcType.bodySmall, color: InavWebColors.textSecondary)),
          ),
        ],
      ),
    );
  }
}
