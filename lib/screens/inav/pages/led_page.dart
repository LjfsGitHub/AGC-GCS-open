import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../config/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/inav/inav_led_colors.dart';
import '../../../models/inav/inav_led_strip.dart';
import '../../../models/inav/inav_led_strip_presets.dart';
import '../../../providers/inav/led_strip_provider.dart';
import '../../../utils/app_text.dart';
import '../widgets/inav_led_grid.dart';
import '../widgets/inav_led_mode_colors.dart';
import '../widgets/inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

String _ledText(String zh, String en) => AppText.tr(zh, en);

/// 基础功能下拉的文案与下标（官方 `led_strip.html:93-103` 的 9 个选项）。
///
/// 官方第一个选项是「无」（`value=""`），但固件把「无基础功能」编码成
/// `functionId = 0`，与「颜色」完全等价（`MSPHelper.js:1070-1076` 解码、
/// `:2872-2874` 的字母表首项就是 `c`），所以这里只列 8 项真实功能。
const List<List<String>> _baseFunctionLabels = <List<String>>[
  <String>['颜色', 'Color'],
  <String>['模式和方向', 'Modes & Orientation'],
  <String>['锁定状态', 'Arm State'],
  <String>['电池', 'Battery'],
  <String>['RSSI', 'RSSI'],
  <String>['GPS', 'GPS'],
  <String>['环', 'Ring'],
  <String>['通道', 'Channel'],
];

/// 叠加功能：位序与 `InavLedStripConstants.overlayLetters`
/// （`t/o/b/n/i/w/e`，`MSP.js:132`）一一对应。
const List<List<String>> _overlayLabels = <List<String>>[
  <String>['油门', 'Throttle'], // t bit0
  <String>['左右扫描', 'Larson scanner'], // o bit1
  <String>['持续闪烁', 'Blink always'], // b bit2
  <String>['着陆时闪烁', 'Blink on landing'], // n bit3
  <String>['指示灯', 'Indicator'], // i bit4
  <String>['警告', 'Warnings'], // w bit5
  <String>['开启闪光灯效果', 'Enable strobe light effect'], // e bit6
];

/// 方向按钮文案（官方 `ledStripDirN/E/S/W/U/D`）。
const List<List<String>> _directionLabels = <List<String>>[
  <String>['北', 'N'],
  <String>['东', 'E'],
  <String>['南', 'S'],
  <String>['西', 'W'],
  <String>['上', 'U'],
  <String>['下', 'D'],
];

class InavLedPage extends StatefulWidget {
  const InavLedPage({super.key});

  @override
  State<InavLedPage> createState() => _InavLedPageState();
}

class _InavLedPageState extends State<InavLedPage> {
  /// 布线模式（官方 `.funcWire`，`tabs/led_strip.js:435-439`）。
  bool _wireMode = false;

  /// 选中的格子集合（键 = `y*16+x`），对应官方 `.ui-selected`。
  Set<int> _selection = <int>{};

  /// 最后一次点中的已布线灯下标（右侧属性面板的编辑对象）。
  int? _primaryIndex;

  /// 选中的模式颜色条目；非空时点调色板色块 = 给它赋色。
  InavLedModeColor? _selectedModeColor;

  /// 正在编辑的调色板下标（官方 `selectedColorIndex`）。
  int _paletteIndex = 0;

  /// 画布焦点：只有把焦点放在画布上时 `Ctrl+Z` 才生效，避免整页
  /// （`IndexedStack` 里所有页都会 build）抢走其它页的键盘焦点。
  final FocusNode _gridFocus = FocusNode(debugLabel: 'inavLedGrid');

  @override
  void dispose() {
    _gridFocus.dispose();
    super.dispose();
  }

  bool get _shiftDown => HardwareKeyboard.instance.isShiftPressed;

  /// 选中格子里真正放了灯的灯下标（官方 `.ui-selected` 里挑有 `.wire` 的）。
  List<int> _selectedLedIndices(InavLedStripProvider p) {
    final out = <int>[];
    for (final cell in _selection) {
      final x = cell % InavLedStripConstants.gridSize;
      final y = cell ~/ InavLedStripConstants.gridSize;
      final led = p.ledAt(x, y);
      if (led != null) out.add(led.index);
    }
    out.sort();
    return out;
  }

  void _resetSelection({int? primary}) {
    setState(() {
      _selection = <int>{};
      _primaryIndex = primary;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<InavLedStripProvider>();
    final l10n = AppLocalizations.of(context)!;
    final leds = p.leds;

    final actions = <Widget>[
      InavWebOutlinedButton(
        label: l10n.inavRefresh,
        icon: Icons.refresh,
        onPressed: (p.isLoading || p.isSaving)
            ? null
            : () {
                _resetSelection();
                p.load();
              },
      ),
    ];

    if (leds == null) {
      return InavWebPage(
        title: l10n.inavTabLedStrip,
        actions: actions,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InavWebInfoStrip(text: l10n.inavLedStripLoading),
            if (p.error != null) ...[
              const SizedBox(height: 8),
              InavWebInfoBlock(text: '${l10n.inavError}：${p.error}'),
            ],
            const SizedBox(height: 8),
            if (!p.isLoading)
              InavWebPrimaryButton(
                label: l10n.inavLoadLedStrip,
                icon: Icons.download,
                onPressed: p.load,
              ),
          ],
        ),
      );
    }

    if (leds.isEmpty) {
      return InavWebPage(
        title: l10n.inavTabLedStrip,
        actions: actions,
        child: InavWebInfoBlock(text: l10n.inavLedStripNoData),
      );
    }

    final paletteHsv = p.palette;
    final paletteRgb = <Color>[for (final c in paletteHsv) c.toColor()];
    final selectedIndices = _selectedLedIndices(p);
    final primary = p.byIndex(_primaryIndex ?? -1) ??
        (selectedIndices.isEmpty ? null : p.byIndex(selectedIndices.last));
    final baseId = primary?.baseFunctionId ?? 0;
    final baseLetter = InavLedStripConstants.baseFunctionLetters[
        baseId.clamp(0, InavLedStripConstants.baseFunctionLetters.length - 1)];

    // 特殊色可见性（官方 `setOptionalGroupsVisibility()`，
    // `led_strip.js:1046-1073`）。
    List<int>? specialDirections;
    switch (baseLetter) {
      case 'a':
        specialDirections = const [0, 1];
        break;
      case 'g':
        specialDirections = const [5, 6, 7];
        break;
      case 'b':
        specialDirections = const [4];
        break;
      default:
        specialDirections = const <int>[];
    }
    final showModeGrid = baseLetter == 'f';

    void onTapCell(int x, int y) {
      _gridFocus.requestFocus();
      if (_wireMode) {
        final idx = p.assignWireAt(x, y);
        if (idx == null) return;
        setState(() {
          _selection = <int>{y * InavLedStripConstants.gridSize + x};
          _primaryIndex = idx;
        });
        return;
      }
      final key = y * InavLedStripConstants.gridSize + x;
      final led = p.ledAt(x, y);
      setState(() {
        if (_shiftDown) {
          final next = Set<int>.of(_selection);
          if (next.contains(key)) {
            next.remove(key);
          } else {
            next.add(key);
          }
          _selection = next;
        } else {
          _selection = <int>{key};
        }
        if (led != null) _primaryIndex = led.index;
      });
    }

    void onBandSelect(Set<int> cells) {
      _gridFocus.requestFocus();
      if (cells.isEmpty) return;
      if (_wireMode) {
        final assigned = p.assignWiresToCells(cells);
        setState(() {
          _selection = cells;
          if (assigned.isNotEmpty) _primaryIndex = assigned.last;
        });
        return;
      }
      setState(() {
        _selection =
            _shiftDown ? <int>{..._selection, ...cells} : Set<int>.of(cells);
        final indices = _selectedLedIndices(p);
        if (indices.isNotEmpty) _primaryIndex = indices.last;
      });
    }

    final gridBody = InavWebSection(
      title: l10n.inavLedGrid,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _WireToggleButton(
                active: _wireMode,
                label: _ledText('布线模式', 'Wire ordering mode'),
                onTap: () => setState(() => _wireMode = !_wireMode),
              ),
              InavWebOutlinedButton(
                label: _ledText('清除已选定', 'Clear selected'),
                icon: Icons.remove_circle_outline,
                onPressed: (selectedIndices.isEmpty && _selection.isEmpty)
                    ? null
                    : () {
                        p.clearCells(_selection);
                        setState(() => _primaryIndex = null);
                      },
              ),
              InavWebOutlinedButton(
                label: _ledText('清除所有布线', 'Clear ALL wiring'),
                icon: Icons.delete_sweep_outlined,
                onPressed: p.placedCount == 0
                    ? null
                    : () {
                        p.clearAllWires();
                        _resetSelection();
                      },
              ),
              if (p.canUndo)
                InavWebOutlinedButton(
                  label: _ledText('撤销', 'Undo'),
                  icon: Icons.undo,
                  onPressed: () => p.undo(),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                '${p.placedCount}',
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: InavWebColors.textPrimary),
              ),
              Text(
                ' / 128 ${_ledText('已放置', 'placed')}',
                style: const TextStyle(
                    fontSize: AgcType.bodySmall, color: InavWebColors.textSecondary),
              ),
              const Spacer(),
              Text(
                _ledText('已选 ${_selection.length} 格',
                    'selected ${_selection.length}'),
                style: const TextStyle(
                    fontSize: AgcType.bodySmall, color: InavWebColors.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Center(
            child: InavLedGridCanvas(
              leds: leds,
              palette: paletteRgb,
              selection: _selection,
              wireMode: _wireMode,
              onTapCell: onTapCell,
              onBandSelect: onBandSelect,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _wireMode
                ? _ledText(
                    '布线模式已开启：按灯带实际接线顺序点击（或拖过）格子，'
                        '格子左上角数字即导线序号。',
                    'Wire ordering is on: click (or drag over) cells in the order '
                        'the LEDs are chained; the number on each cell is the wire index.')
                : _ledText(
                    '在网格上拖拽可框选多个灯珠（按住 Shift 追加），'
                        '右侧功能/方向/颜色都会作用在选中的灯珠上。',
                    'Drag on the grid to box-select several LEDs (hold Shift to add); '
                        'function/direction/color act on the selection.'),
            style: const TextStyle(
                fontSize: 11, color: InavWebColors.textSecondary, height: 1.35),
          ),
        ],
      ),
    );

    final gridSection = Shortcuts(
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.keyZ, control: true): _UndoIntent(),
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          _UndoIntent: CallbackAction<_UndoIntent>(
            onInvoke: (_) {
              p.undo();
              return null;
            },
          ),
        },
        child: Focus(focusNode: _gridFocus, child: gridBody),
      ),
    );

    final directionSection = InavWebSection(
      title: '②  ${_ledText('位置和方向', 'Position & Direction')}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var bit = 0;
                  bit < InavLedStripConstants.directionLetters.length;
                  bit++)
                _DirectionButton(
                  label: _ledText(
                      _directionLabels[bit][0], _directionLabels[bit][1]),
                  on: selectedIndices.any((i) =>
                      ((p.byIndex(i)?.directionMask ?? 0) >> bit) & 1 != 0),
                  enabled: selectedIndices.isNotEmpty,
                  // 官方语义：按钮亮 = 「选中集合里任一格子有该方向」，
                  // 再点就从**全部**选中格去掉（`led_strip.js:281-295`）。
                  onTap: () {
                    final anyOn = selectedIndices.any((i) =>
                        ((p.byIndex(i)?.directionMask ?? 0) >> bit) & 1 != 0);
                    p.toggleDirection(selectedIndices, bit, !anyOn);
                  },
                ),
            ],
          ),
          const SizedBox(height: 8),
          _SelectedSummary(
            primary: primary,
            selectedCount: selectedIndices.length,
          ),
        ],
      ),
    );

    final functionSection = InavWebSection(
      title: '③  ${_ledText('功能', 'Function')}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox(
                width: 92,
                child: Text(_ledText('基本功能', 'Function'),
                    style: const TextStyle(
                        fontSize: AgcType.bodySmall,
                        fontWeight: FontWeight.w600,
                        color: InavWebColors.textPrimary)),
              ),
              Expanded(
                child: DropdownButtonFormField<int>(
                  value: baseId.clamp(0, _baseFunctionLabels.length - 1),
                  isExpanded: true,
                  dropdownColor: AppTheme.dropdownMenuBackground(context),
                  decoration: InavWebInputDecorations.outlined(
                      labelText: _ledText('基本功能', 'Function')),
                  items: [
                    for (var i = 0; i < _baseFunctionLabels.length; i++)
                      DropdownMenuItem(
                        value: i,
                        child: Text(
                          _ledText(_baseFunctionLabels[i][0],
                              _baseFunctionLabels[i][1]),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: selectedIndices.isEmpty
                      ? null
                      : (v) {
                          if (v == null) return;
                          p.applyBaseFunction(selectedIndices, v);
                        },
                ),
              ),
            ],
          ),
          if (baseLetter == 'h') ...[
            const SizedBox(height: 6),
            Text(
              _ledText('从颜色列表中选择通道', 'Select Channel from color list'),
              style: const TextStyle(
                  fontSize: 11, color: InavWebColors.textSecondary),
            ),
          ],
          const SizedBox(height: 10),
          InavWebSubHeader(title: _ledText('叠加功能', 'Overlay')),
          const SizedBox(height: 4),
          Wrap(
            spacing: 4,
            runSpacing: 0,
            children: [
              for (var bit = 0; bit < _overlayLabels.length; bit++)
                _OverlayCheck(
                  label:
                      _ledText(_overlayLabels[bit][0], _overlayLabels[bit][1]),
                  value: selectedIndices.any((i) =>
                      ((p.byIndex(i)?.overlayMask ?? 0) >> bit) & 1 != 0),
                  enabled: selectedIndices.isNotEmpty &&
                      InavLedStripProvider.overlayAllowed(baseId, bit),
                  onChanged: (v) => p.toggleOverlay(selectedIndices, bit, v),
                ),
            ],
          ),
          if (p.modeColors.isNotEmpty) ...[
            const SizedBox(height: 10),
            InavWebSubHeader(title: _ledText('模式颜色', 'Mode colors')),
            const SizedBox(height: 6),
            InavLedModeColorsBlock(
              modeColors: p.modeColors,
              palette: paletteHsv,
              selected: _selectedModeColor,
              showModeGrid: showModeGrid,
              specialDirections: specialDirections,
              // 跟随界面语言（官方这两块文案走 i18n）。
              zh: Localizations.localeOf(context).languageCode.startsWith('zh'),
              onSelect: (mc) {
                setState(() {
                  if (_selectedModeColor?.mode == mc.mode &&
                      _selectedModeColor?.direction == mc.direction) {
                    _selectedModeColor = null;
                  } else {
                    _selectedModeColor = mc;
                    final idx = p.modeColorIndexOf(mc.mode, mc.direction);
                    if (idx >= 0) _paletteIndex = idx;
                  }
                });
              },
            ),
          ],
        ],
      ),
    );

    final colorSection = InavWebSection(
      title: '④  ${_ledText('颜色', 'Color')}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InavLedPaletteBlock(
            palette: paletteHsv,
            selectedIndex: _paletteIndex,
            zh: Localizations.localeOf(context).languageCode.startsWith('zh'),
            onSelect: (index) => _onSwatch(index, p, selectedIndices),
            onChanged: p.setPaletteColor,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              SizedBox(
                width: 92,
                child: Text(_ledText('参数 (0..63)', 'Params (0..63)'),
                    style: const TextStyle(
                        fontSize: AgcType.bodySmall,
                        fontWeight: FontWeight.w600,
                        color: InavWebColors.textPrimary)),
              ),
              Expanded(
                child: primary == null
                    ? const Text('—',
                        style: TextStyle(
                            fontSize: AgcType.bodySmall, color: InavWebColors.textSecondary))
                    : TextFormField(
                        key: ValueKey<String>(
                            '${primary.index}-${primary.parameters}'),
                        initialValue: primary.parameters.toString(),
                        keyboardType: TextInputType.number,
                        decoration: InavWebInputDecorations.outlined(
                            labelText:
                                _ledText('参数 (0..63)', 'Params (0..63)')),
                        onChanged: (v) {
                          final n = int.tryParse(v);
                          if (n == null) return;
                          p.updateLed(
                              primary.copyWith(parameters: n.clamp(0, 63)));
                        },
                      ),
              ),
            ],
          ),
          if (primary == null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _ledText('先选中一颗已布线的灯珠再改参数',
                    'Select a wired LED first, then edit its settings'),
                style: const TextStyle(
                    fontSize: 11, color: InavWebColors.textSecondary),
              ),
            ),
        ],
      ),
    );

    return InavWebPage(
      title: _ledText('LED 灯带', 'LED strip'),
      actions: actions,
      bottomBar: InavWebSaveBar(
        enabled: !p.isLoading && !p.isSaving,
        busy: p.isSaving,
        onSave: () => p.save(reboot: false),
        label: AppText.tr('保存', 'Save'),
        leading: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: InavWebOutlinedButton(
              label: l10n.inavSaveAndReboot,
              icon: Icons.restart_alt,
              onPressed: (!p.isLoading && !p.isSaving)
                  ? () => p.save(reboot: true)
                  : null,
            ),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InavWebNoteBox(
            child: Text(
              _ledText(
                '飞控可以控制 LED 灯带上的每一个灯珠的颜色和效果。\n'
                    '配置灯珠的位置、连线的顺序，然后按位置将灯带接入。'
                    '没有设置过接线顺序的灯珠设置不会被保存。\n'
                    '在一个颜色上双击可编辑 HSV 值（本页把滑块常显在色块下方）。',
                'The flight controller can control colors and effects of '
                    'individual LEDs on a strip.\n'
                    'Configure LEDs on the grid, configure wiring order then '
                    'attach LEDs on your aircraft according to grid positions. '
                    'LEDs without wire ordering number will not be saved.\n'
                    'Double-click on a color to edit the HSV values.',
              ),
              style: const TextStyle(
                  fontSize: 11, height: 1.4, color: InavWebColors.textPrimary),
            ),
          ),
          _QuickPresetBar(
            count: leds.length,
            onApply: (id) {
              if (p.applyPreset(id)) _resetSelection();
            },
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, c) {
              final wide = InavLayout.fitsTwoColumn(context, c.maxWidth);
              if (!wide) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    gridSection,
                    const SizedBox(height: 8),
                    directionSection,
                    const SizedBox(height: 8),
                    functionSection,
                    const SizedBox(height: 8),
                    colorSection,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 5, child: gridSection),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 4,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        directionSection,
                        const SizedBox(height: 8),
                        functionSection,
                        const SizedBox(height: 8),
                        colorSection,
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
          if (p.error != null) ...[
            const SizedBox(height: 8),
            InavWebInfoBlock(text: '${AppText.ui('错误：')}${p.error}'),
          ],
        ],
      ),
    );
  }

  /// 调色板色块点击。
  ///
  /// 三条优先级照官方（`tabs/led_strip.js:355-408`）：
  /// 1. 选了模式颜色 → 改那条模式颜色指向的调色板下标；
  /// 2. 选了灯珠 → 给所有选中的灯珠赋色；
  /// 3. 都没选 → 只是切换「当前编辑的调色板项」。
  void _onSwatch(int index, InavLedStripProvider p, List<int> selectedIndices) {
    setState(() => _paletteIndex = index);
    final modeColor = _selectedModeColor;
    if (modeColor != null) {
      p.setModeColor(modeColor.mode, modeColor.direction, index);
      return;
    }
    if (selectedIndices.isNotEmpty) {
      p.setColorOnLeds(selectedIndices, index);
    }
  }
}

/// Ctrl+Z 撤销意图（官方 `led_strip.js:466-471`）。
class _UndoIntent extends Intent {
  const _UndoIntent();
}

/// 官方 `.funcWire.btnOn`（`led_strip.css:193-195`）：开启时整块变绿。
class _WireToggleButton extends StatelessWidget {
  final bool active;
  final String label;
  final VoidCallback onTap;

  const _WireToggleButton({
    required this.active,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(3),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF0FAB16) : const Color(0xFFECECEC),
          border: Border.all(color: const Color(0xFFC0C0C0)),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cable,
                size: 15,
                color: active ? Colors.white : InavWebColors.textPrimary),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: AgcType.bodySmall,
                fontWeight: FontWeight.w600,
                color: active ? Colors.white : InavWebColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 方向按钮（官方 `.directions .btnOn { background:#FFF }`，
/// `led_strip.css:266-268`）。
class _DirectionButton extends StatelessWidget {
  final String label;
  final bool on;
  final bool enabled;
  final VoidCallback onTap;

  const _DirectionButton({
    required this.label,
    required this.on,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bg = !enabled
        ? const Color(0xFFF4F4F4)
        : (on ? Colors.white : const Color(0xFFECECEC));
    final fg = !enabled
        ? const Color(0xFFAAAAAA)
        : (on ? Colors.black : InavWebColors.textPrimary);
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(3),
      child: Container(
        width: 44,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          border: Border.all(
              color: on && enabled
                  ? InavWebColors.accent
                  : const Color(0xFFC0C0C0),
              width: on && enabled ? 2 : 1),
          borderRadius: BorderRadius.circular(3),
          boxShadow: on && enabled
              ? const [BoxShadow(color: Color(0x22000000), blurRadius: 2)]
              : null,
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: AgcType.bodySmall, fontWeight: FontWeight.w700, color: fg)),
      ),
    );
  }
}

/// 叠加勾选框（官方 `.overlays-grid .checkbox`，`led_strip.html:109-138`）。
class _OverlayCheck extends StatelessWidget {
  final String label;
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  const _OverlayCheck({
    required this.label,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 168,
      child: InkWell(
        onTap: enabled ? () => onChanged(!value) : null,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 30,
              height: 30,
              child: Checkbox(
                value: value,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onChanged: enabled ? (v) => onChanged(v ?? false) : null,
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: AgcType.bodySmall,
                  color: enabled
                      ? InavWebColors.textPrimary
                      : const Color(0xFFAAAAAA),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 选中灯珠摘要（对应官方底部 `updateBulkCmd()` 里的 `#bulkCmd` 文本框）。
class _SelectedSummary extends StatelessWidget {
  final InavLedStripLed? primary;
  final int selectedCount;

  const _SelectedSummary({required this.primary, required this.selectedCount});

  @override
  Widget build(BuildContext context) {
    if (primary == null) {
      return Text(
        _ledText('未选中灯珠', 'No LED selected'),
        style:
            const TextStyle(fontSize: 11, color: InavWebColors.textSecondary),
      );
    }
    final led = primary!;
    final funcs = '${led.baseFunctionLetter()}${led.overlayLetters().join()}';
    return Text(
      '${_ledText('已选', 'selected')} $selectedCount · '
      '#${led.index}  x=${led.x}, y=${led.y}  '
      '${_ledText('功能', 'function')}=$funcs  '
      '${_ledText('颜色', 'color')}=${led.color}',
      style: const TextStyle(
          fontSize: 11, color: InavWebColors.textSecondary, height: 1.35),
    );
  }
}

/// 「快速预设」三个按钮（官方 `.quickLayout`，`led_strip.html:11-16`）。
class _QuickPresetBar extends StatelessWidget {
  final int count;
  final void Function(String presetId) onApply;

  const _QuickPresetBar({required this.count, required this.onApply});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          _ledText('快速预设：', 'Quick Presets:'),
          style: const TextStyle(
              fontSize: AgcType.bodySmall,
              fontWeight: FontWeight.w600,
              color: InavWebColors.textPrimary),
        ),
        for (final preset in inavLedStripPresets)
          Builder(builder: (context) {
            final enough = count >= preset.entries.length;
            return InavWebOutlinedButton(
              label: _ledText(preset.labelZh, preset.labelEn),
              icon: Icons.auto_fix_high,
              onPressed: enough ? () => onApply(preset.id) : null,
            );
          }),
        if (inavLedStripPresets.any((p) => count < p.entries.length))
          Text(
            _ledText(
              '灯带只有 $count 颗，预设需要 ${inavLedStripPresets.first.entries.length} 颗',
              'Strip has $count LEDs, presets need '
                  '${inavLedStripPresets.first.entries.length}',
            ),
            style: const TextStyle(
                fontSize: 11, color: InavWebColors.textSecondary),
          ),
      ],
    );
  }
}
