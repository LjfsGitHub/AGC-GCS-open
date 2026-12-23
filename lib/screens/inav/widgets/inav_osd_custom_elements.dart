import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../config/app_theme.dart';
import '../../../models/inav/inav_osd_custom_element.dart';
import '../../../utils/app_text.dart';
import '../../../widgets/osd_font_renderer.dart';
import 'inav_osd_icon_picker.dart';
import 'inav_web_metrics.dart';
import 'inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

/// 「自定义 OSD 元素」编辑区（官方 `tabs/osd.html:359-368` 的
/// `gui_box.grey.custom-element-container` + `tabs/osd.js:3838-4180` 的卡片）。
///
/// 官方把每个自定义元素做成一张可折叠卡片（`buildCustomElementCard`）：
/// 卡片头 = 「是否显示」开关 + 「自定义元素 N」+ 段摘要 + 折叠箭头；
/// 卡片体 = 每个槽位一行「来源下拉 +（GV/LC 时）格式下拉 + 值控件」，
/// 最后一行是可见性条件（一直显示 / 全局变量 / 逻辑条件）。
///
/// 与官方的差异（写了理由的才保留）：
/// 1. 官方改一项就立刻 `MSP2_INAV_SET_CUSTOM_OSD_ELEMENTS` 回写，我方跟着
///    整页的「保存」按钮走，避免用户误点即写。
///
/// 图标选择器已按官方回收（原 D-15 的「数字框 + 预览」等价替代已删除）：
/// 点击预览按钮弹出 255 格字形网格，见 `inav_osd_icon_picker.dart`。
class InavOsdCustomElementsSection extends StatelessWidget {
  const InavOsdCustomElementsSection({
    super.key,
    required this.info,
    required this.elements,
    required this.isVisible,
    required this.onToggleVisible,
    required this.onChanged,
    this.logicConditionSlots = const <int>[],
    this.busy = false,
  });

  final InavOsdCustomElementsInfo info;
  final List<InavOsdCustomElement> elements;

  /// 元素在 OSD 布局里的显示开关（`CUSTOM_ELEMENT_n` 的 isVisible）。
  final bool Function(int index) isVisible;
  final void Function(int index, bool value) onToggleVisible;

  final void Function(int index, InavOsdCustomElement element) onChanged;

  /// LC 下拉可选项：官方只列已配置的槽位（`getLCoptions`）。
  final List<int> logicConditionSlots;

  final bool busy;

  @override
  Widget build(BuildContext context) {
    if (info.isEmpty || elements.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < elements.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _CeCard(
              index: i,
              element: elements[i],
              visible: isVisible(i),
              busy: busy,
              logicConditionSlots: logicConditionSlots,
              textSize: info.textSize,
              onToggleVisible: (v) => onToggleVisible(i, v),
              onChanged: (e) => onChanged(i, e),
            ),
          ),
      ],
    );
  }
}

class _CeCard extends StatefulWidget {
  const _CeCard({
    required this.index,
    required this.element,
    required this.visible,
    required this.busy,
    required this.logicConditionSlots,
    required this.textSize,
    required this.onToggleVisible,
    required this.onChanged,
  });

  final int index;
  final InavOsdCustomElement element;
  final bool visible;
  final bool busy;
  final List<int> logicConditionSlots;

  /// 固件给的文本长度上限（`customElementTextSize`，官方拿它当 `maxlength`）。
  final int textSize;
  final ValueChanged<bool> onToggleVisible;
  final ValueChanged<InavOsdCustomElement> onChanged;

  @override
  State<_CeCard> createState() => _CeCardState();
}

class _CeCardState extends State<_CeCard> {
  late bool _expanded;
  late final TextEditingController _textController;

  @override
  void initState() {
    super.initState();
    // 官方 `updateCustomElementCardStates`：已配置的展开，未配置的只展开第一张。
    _expanded = widget.element.isConfigured || widget.index == 0;
    _textController = TextEditingController(text: widget.element.text);
  }

  @override
  void didUpdateWidget(covariant _CeCard old) {
    super.didUpdateWidget(old);
    if (widget.element.text != _textController.text &&
        !_textController.selection.isValid) {
      _textController.text = widget.element.text;
    }
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  List<int> get _types => [for (final p in widget.element.parts) p.type];

  @override
  Widget build(BuildContext context) {
    final summary = widget.element.summary();
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF9F9F9),
        border: Border.all(color: const Color(0xFFCCCCCC)),
        borderRadius: BorderRadius.circular(AgcRadius.xs),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(context, summary),
          if (_expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < widget.element.parts.length; i++)
                    _slotRow(context, i),
                  const Divider(height: 16),
                  _visibilityRow(context),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _header(BuildContext context, String summary) {
    final label = '${AppText.tr('自定义元素', 'Custom element')} '
        '${widget.index + 1}';
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _expanded = !_expanded),
      child: Container(
        height: InavWebMetrics.titleBarHeight,
        color: const Color(0xFFE4E4E4),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            SizedBox(
              height: 18,
              child: FittedBox(
                fit: BoxFit.contain,
                child: Switch(
                  value: widget.visible,
                  onChanged: widget.busy ? null : widget.onToggleVisible,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                color: InavWebColors.textPrimary,
                fontSize: AgcType.bodySmall,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                summary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: InavWebColors.textSecondary,
                  fontSize: 11,
                ),
              ),
            ),
            Icon(
              _expanded ? Icons.expand_less : Icons.expand_more,
              size: 18,
              color: InavWebColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }

  // ── 槽位 ────────────────────────────────────────────────────────────

  Widget _slotRow(BuildContext context, int i) {
    final part = widget.element.parts[i];
    final source = part.source;
    final textTakenElsewhere = _types
        .asMap()
        .entries
        .any((e) => e.key != i && e.value == inavCeTypeOf(InavCeSource.text));

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: DropdownButtonFormField<InavCeSource>(
                  key: ValueKey('ce-$i-source-${widget.index}'),
                  isExpanded: true,
                  value: source,
                  dropdownColor: AppTheme.dropdownMenuBackground(context),
                  decoration: InavWebInputDecorations.outlined(
                    labelText:
                        '${AppText.tr('段', 'Slot')} ${i + 1}',
                  ),
                  items: [
                    for (final s in InavCeSource.values)
                      DropdownMenuItem(
                        value: s,
                        // 官方 disable 掉别的槽位上的 Text 选项
                        // （`customElementDisableNonValidOptionsRow`）。
                        enabled: !(s == InavCeSource.text &&
                            textTakenElsewhere),
                        child: Text(
                          AppText.tr(s.zh, s.en),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: widget.busy
                      ? null
                      : (v) {
                          if (v == null) return;
                          widget.onChanged(widget.element.withPart(
                            i,
                            InavOsdCePart(
                              type: inavCeTypeOf(v, part.formatIndex),
                              value: part.value,
                            ),
                          ));
                        },
                ),
              ),
              if (source == InavCeSource.gv || source == InavCeSource.lc) ...[
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<int>(
                    key: ValueKey('ce-$i-fmt-${widget.index}'),
                    isExpanded: true,
                    value: part.formatIndex,
                    dropdownColor: AppTheme.dropdownMenuBackground(context),
                    decoration: InavWebInputDecorations.outlined(
                      labelText: AppText.tr('格式', 'Format'),
                    ),
                    items: [
                      for (var f = 0; f < kInavCeFormatLabels.length; f++)
                        DropdownMenuItem(
                          value: f,
                          child: Text(kInavCeFormatLabels[f]),
                        ),
                    ],
                    onChanged: widget.busy
                        ? null
                        : (f) {
                            if (f == null) return;
                            widget.onChanged(widget.element.withPart(
                              i,
                              InavOsdCePart(
                                type: inavCeTypeOf(source, f),
                                value: part.value,
                              ),
                            ));
                          },
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          _valueControl(context, i, part),
        ],
      ),
    );
  }

  Widget _valueControl(BuildContext context, int i, InavOsdCePart part) {
    switch (part.source) {
      case InavCeSource.none:
        return Text(
          AppText.tr('该段关闭', 'This slot is off'),
          style: const TextStyle(
              color: InavWebColors.textSecondary, fontSize: 11),
        );
      case InavCeSource.text:
        return TextField(
          controller: _textController,
          enabled: !widget.busy,
          maxLength: widget.textSize > 0 ? widget.textSize : 8,
          inputFormatters: [
            // 官方 normalise：全大写 + 只留 A-Z 0-9 ! . * 空格（osd.js:4368-4384）。
            TextInputFormatter.withFunction((oldValue, newValue) => newValue
                .copyWith(text: normaliseInavCeText(newValue.text))),
          ],
          decoration: InavWebInputDecorations.outlined(
            labelText: AppText.tr('文本（自动大写）', 'Text (upper-cased)'),
          ),
          onChanged: (v) {
            widget.onChanged(widget.element.copyWith(
                text: normaliseInavCeText(v)));
          },
        );
      case InavCeSource.iconStatic:
        // 官方 `.ce-ico-picker-btn`（`osd.css:897-910`）：左边字模预览、右边
        // `#<编号>`（未选时是 `Pick icon`，`osd.js:3924-3931`），整块可点，
        // 点开 `openIconPicker` 的 255 格弹窗（`osd.js:3778-3818`）。
        // 之前是「1~255 数字框 + 预览」（D-15 的等价替代），现在按官方回收。
        return Align(
          alignment: Alignment.centerLeft,
          child: _GlyphPickerButton(
            key: ValueKey('ce-$i-ico-${widget.index}'),
            charCode: part.value,
            enabled: !widget.busy,
            onPick: () async {
              final picked =
                  await showInavOsdIconPicker(context, current: part.value);
              if (picked == null) return;
              widget.onChanged(
                  widget.element.withPart(i, part.copyWith(value: picked)));
            },
          ),
        );
      case InavCeSource.iconGv:
      case InavCeSource.gv:
        return _refDropdown(context, i, part, gv: true);
      case InavCeSource.iconLc:
      case InavCeSource.lc:
        return _refDropdown(context, i, part, gv: false);
    }
  }

  Widget _refDropdown(BuildContext context, int i, InavOsdCePart part,
      {required bool gv}) {
    final options = gv
        ? List<int>.generate(8, (e) => e) // 官方 getGVoptions：固定 8 项
        : (widget.logicConditionSlots.isEmpty
            // 固件没给掩码时退化成前 8 个槽位，保证还能选（官方会得到空下拉）。
            ? List<int>.generate(8, (e) => e)
            : widget.logicConditionSlots);
    final current = options.contains(part.value) ? part.value : options.first;
    return DropdownButtonFormField<int>(
      key: ValueKey('ce-$i-ref-$gv-${widget.index}'),
      isExpanded: true,
      value: current,
      dropdownColor: AppTheme.dropdownMenuBackground(context),
      decoration: InavWebInputDecorations.outlined(
        labelText: gv ? 'GV' : 'LC',
      ),
      items: [
        for (final o in options)
          DropdownMenuItem(value: o, child: Text('${gv ? 'GV' : 'LC'} $o')),
      ],
      onChanged: widget.busy
          ? null
          : (v) {
              if (v == null) return;
              widget.onChanged(
                  widget.element.withPart(i, part.copyWith(value: v)));
            },
    );
  }

  // ── 可见性 ──────────────────────────────────────────────────────────

  Widget _visibilityRow(BuildContext context) {
    final vis = widget.element.visibility;
    final options = vis.type == 2
        ? (widget.logicConditionSlots.isEmpty
            ? List<int>.generate(8, (e) => e)
            : widget.logicConditionSlots)
        : List<int>.generate(8, (e) => e);
    final current = options.contains(vis.value) ? vis.value : options.first;

    return Row(
      children: [
        Expanded(
          flex: 3,
          child: DropdownButtonFormField<int>(
            key: ValueKey('ce-vis-${widget.index}'),
            isExpanded: true,
            value: vis.type,
            dropdownColor: AppTheme.dropdownMenuBackground(context),
            decoration: InavWebInputDecorations.outlined(
              labelText: AppText.tr('显示条件', 'Show when'),
            ),
            items: [
              DropdownMenuItem(
                  value: 0, child: Text(AppText.tr('一直显示', 'Always'))),
              DropdownMenuItem(
                  value: 1,
                  child: Text(AppText.tr('全局变量非零', 'Global variable'))),
              DropdownMenuItem(
                  value: 2,
                  child: Text(AppText.tr('逻辑条件成立', 'Logic condition'))),
            ],
            onChanged: widget.busy
                ? null
                : (v) {
                    if (v == null) return;
                    widget.onChanged(widget.element.copyWith(
                        visibility: InavOsdCeVisibility(
                            type: v, value: vis.value)));
                  },
          ),
        ),
        if (vis.type != 0) ...[
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: DropdownButtonFormField<int>(
              key: ValueKey('ce-vis-val-${widget.index}'),
              isExpanded: true,
              value: current,
              dropdownColor: AppTheme.dropdownMenuBackground(context),
              decoration: InavWebInputDecorations.outlined(
                labelText: vis.type == 2 ? 'LC' : 'GV',
              ),
              items: [
                for (final o in options)
                  DropdownMenuItem(
                      value: o, child: Text('${vis.type == 2 ? 'LC' : 'GV'} $o')),
              ],
              onChanged: widget.busy
                  ? null
                  : (v) {
                      if (v == null) return;
                      widget.onChanged(widget.element.copyWith(
                          visibility: InavOsdCeVisibility(
                              type: vis.type, value: v)));
                    },
            ),
          ),
        ],
      ],
    );
  }
}

/// 官方的图标选择按钮 `.ce-ico-picker-btn`（`src/css/tabs/osd.css:897-910`）。
///
/// 左侧是当前字模缩略图（官方 `max-width:20px; max-height:20px`，12×18 等比
/// 缩到 13.33×20），右侧是 `#<编号>`；未选（0）时官方显示 `Pick icon`
/// （`osd.js:3924-3931`）。整块可点，点开 255 格弹窗。
class _GlyphPickerButton extends StatefulWidget {
  const _GlyphPickerButton({
    super.key,
    required this.charCode,
    required this.enabled,
    required this.onPick,
  });

  final int charCode;
  final bool enabled;
  final VoidCallback onPick;

  @override
  State<_GlyphPickerButton> createState() => _GlyphPickerButtonState();
}

class _GlyphPickerButtonState extends State<_GlyphPickerButton> {
  bool _ready = OsdFontRenderer.fontImage != null;

  @override
  void initState() {
    super.initState();
    if (!_ready) _load();
  }

  Future<void> _load() async {
    await OsdFontRenderer.loadFont();
    if (!mounted) return;
    setState(() => _ready = OsdFontRenderer.fontImage != null);
  }

  @override
  Widget build(BuildContext context) {
    final code = widget.charCode;
    final valid = code >= 1 && code <= 0xFF;
    return MouseRegion(
      cursor:
          widget.enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: InkWell(
        onTap: widget.enabled ? widget.onPick : null,
        borderRadius: BorderRadius.circular(3),
        child: Container(
          constraints: const BoxConstraints(minHeight: 24),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: const Color(0xFFFAFAFA),
            // 官方 border: 1px solid silver
            border: Border.all(color: const Color(0xFFC0C0C0)),
            borderRadius: BorderRadius.circular(3),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 20,
                height: 20,
                child: (valid && _ready)
                    ? Center(
                        child: OsdFontRenderer.buildCharWidget(code, 13.33))
                    : null,
              ),
              const SizedBox(width: 4),
              Text(
                valid ? '#$code' : AppText.tr('选择图标', 'Pick icon'),
                style: TextStyle(
                  fontSize: AgcType.bodySmall,
                  color: widget.enabled ? Colors.black87 : Colors.black38,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
