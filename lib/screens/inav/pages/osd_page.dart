import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/inav/inav_osd.dart';
import '../../../models/inav/inav_osd_element_names.dart';
import '../../../models/inav/inav_osd_groups.dart';
import '../../../models/inav/inav_osd_preview.dart';
import '../../../models/inav/inav_osd_extra_settings.dart';
import '../../../models/inav/inav_osd_settings.dart';
import '../../../providers/inav/osd_provider.dart';
import '../../../providers/msp_provider.dart';
import '../../../utils/app_text.dart';
import '../widgets/inav_osd_custom_elements.dart';
import '../widgets/inav_osd_font_dialog.dart';
import '../widgets/inav_osd_preview.dart';
import '../widgets/inav_setting_field.dart';
import '../widgets/inav_settings_table.dart';
import '../widgets/inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

String _osdText(BuildContext context, {required String zh, required String en}) {
  final isZh =
      Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');
  return isZh ? zh : en;
}

/// OSD 元素展示名（官方 `osdElement_<KEY>` 名称表，缺表回退「元素 N」）。
String _osdItemLabel(BuildContext context, int idx) {
  final isZh =
      Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');
  return inavOsdElementLabel(idx, useZh: isZh);
}

/// 官方 `tabs/osd.html` 里写成 `<select>` 的设置项。
///
/// `grep -c "<select" tabs/osd.html` = 25，其中两个是手写下拉
/// （`:11` 的布局 `osd_layouts`、`:67` 的视频制式 `video-types`，都不走 settings API），
/// 其余 **23** 个带 `data-setting` / `data-setting-placeholder`（`:96-410`）。
/// 去掉走 D-12（DJI HD 块）的 `dji_esc_temp_source` / `dji_rssi_source` /
/// `dji_message_speed_source` 三项，剩下这 20 项在我方渲染时必须与官方一样是下拉：
/// 官方 `js/settings.js:137` 只看「标签是不是 SELECT」，是就按 `min..max`
/// 铺 `<option>`（`:153-159`），跟固件有没有 lookup 表无关。
const Set<String> kInavOsdSelectSettings = <String>{
  'osd_units', // osd.html:96（data-setting-placeholder）
  'osd_crosshairs_style', // :101
  'osd_left_sidebar_scroll', // :105
  'osd_right_sidebar_scroll', // :109
  'osd_crsf_lq_format', // :114
  'osd_main_voltage_decimals', // :135
  'osd_decimals_altitude', // :139
  'osd_decimals_distance', // :143
  'osd_mah_precision', // :147
  'osd_coordinate_digits', // :151
  'osd_plus_code_digits', // :156
  'osd_plus_code_short', // :161
  'osd_esc_rpm_precision', // :166
  'osd_speed_source', // :301
  'osd_switch_indicator_zero_channel', // :335
  'osd_switch_indicator_one_channel', // :341
  'osd_switch_indicator_two_channel', // :347
  'osd_switch_indicator_three_channel', // :353
  'osd_pan_servo_index', // :379
  'osd_horizon_offset', // :410
  // DJI 块（`osd.html:293-305`）：官方三个 `dji_*_source` 都是 <select>。
  'dji_esc_temp_source', // :293
  'dji_rssi_source', // :297
  'dji_message_speed_source', // :305
};

/// 官方 `data-setting-invert-select="true"` 只有 `tabs/osd.html:410` 的
/// `osd_horizon_offset` 一处：`js/settings.js:145-151` 会从 `max` 往 `min`
/// 倒着铺选项（负数在前），我方必须同样降序。
const Set<String> kInavOsdInvertSelectSettings = <String>{
  'osd_horizon_offset',
};

/// 官方 `osdElement_<KEY>_HELP` 的 Tooltip 文案（osd.js:2979-2989 的 helpicon）。
String _osdItemHelp(BuildContext context, int idx) {
  final isZh =
      Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');
  final raw = (isZh ? kInavOsdElementHelpZh[idx] : kInavOsdElementHelpEn[idx]) ?? '';
  // 官方用 jBox 渲染 HTML；Flutter Tooltip 是纯文本，去掉简单的 <i>/<b> 标签。
  return raw.replaceAll(RegExp(r'<[^>]*>'), '').trim();
}

class InavOsdPage extends StatefulWidget {
  const InavOsdPage({super.key});

  @override
  State<InavOsdPage> createState() => _InavOsdPageState();
}

class _InavOsdPageState extends State<InavOsdPage> {
  int _layoutIndex = 0;
  int _selectedItemId = 0;
  List<InavOsdItemPosition>? _clipboard;
  final TextEditingController _searchController = TextEditingController();

  /// 官方 `#videoGuides` 只存 localStorage（`store.set('showOSDGuides')`，
  /// `osd.js:3057-3068`），不进固件，所以这里也只放页面状态。
  bool _showGuides = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final p = context.watch<InavOsdProvider>();
    final counts = p.counts;
    final layouts = p.layouts;
    final prefs = p.preferences;
    final alarms = p.alarms;

    final busy = p.isLoading || p.isSaving;

    final actions = <Widget>[
      InavWebOutlinedButton(
        label: AppText.tr('字体', 'Fonts'),
        icon: Icons.text_fields,
        // 官方 `osd.html:493-495` 工具栏第二个按钮 `#fontmanager`。
        onPressed: busy
            ? null
            : () {
                // MspProvider 是 InavConfiguratorScreen 提供的（在根 Navigator
                // 之下），而 showDialog 默认 push 到根 Navigator —— 弹窗的
                // context 往上找不到它。和 mixer / outputs 页一样显式传进去，
                // 否则预览会卡在 loading（ProviderNotFoundException）。
                final msp = context.read<MspProvider>();
                showDialog<void>(
                  context: context,
                  builder: (_) => InavOsdFontDialog(mspProvider: msp),
                );
              },
      ),
      const SizedBox(width: 8),
      InavWebOutlinedButton(
        label: l10n.inavRefresh,
        icon: Icons.refresh,
        onPressed: busy ? null : () => p.load(),
      ),
      const SizedBox(width: 8),
      InavWebPrimaryButton(
        label: l10n.inavSaveEeprom,
        icon: Icons.save,
        // 官方配置器的保存按钮是常亮的：把当前缓存值全部回写并写 EEPROM。
        // 没有修改时等价于原样回写，无害；不再要求 isDirty（那会让人
        // 以为按钮坏了）。
        onPressed: (busy || p.counts == null) ? null : () => p.save(),
      ),
      const SizedBox(width: 8),
      InavWebOutlinedButton(
        label: l10n.inavSaveAndReboot,
        icon: Icons.restart_alt,
        onPressed: (busy || p.counts == null)
            ? null
            : () => p.save(reboot: true),
      ),
    ];

    if (counts == null || layouts == null || prefs == null || alarms == null) {
      return InavWebPage(
        title: l10n.inavOsdTitle,
        actions: actions,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InavWebWarning(text: l10n.inavOsdLoading),
            if (p.error != null) ...[
              const SizedBox(height: 8),
              InavWebInfoBlock(text: '${AppText.ui('错误：')}${p.error}'),
            ],
            const SizedBox(height: 8),
            if (!p.isLoading)
              InavWebPrimaryButton(
                label: l10n.inavLoadOsdData,
                icon: Icons.download,
                onPressed: p.load,
              ),
          ],
        ),
      );
    }

    final layoutCount = counts.layoutCount;
    final itemCount = counts.itemCount;
    if (_layoutIndex >= layoutCount) _layoutIndex = 0;
    if (_selectedItemId >= itemCount) _selectedItemId = 0;

    final cols = prefs.resolvedCols();
    final lines = prefs.resolvedLines();

    final currentPos =
        p.positionOf(layoutIndex: _layoutIndex, itemId: _selectedItemId) ??
            const InavOsdItemPosition(x: 0, y: 0, isVisible: false);

    return InavWebPage(
      title: l10n.inavOsdTitle,
      intro: _osdText(context,
          zh: AppText.ui('布局预览、元素列表与位置/可见性编辑；视频制式与偏好设置在右侧。保存会写入 EEPROM，可选重启。'),
          en: 'Layout preview, item list, and position/visibility editor; video system and preferences are on the right. Save writes to EEPROM, with optional reboot.'),
      actions: actions,
      bottomBar: InavWebSaveBar(
        enabled: !busy,
        busy: p.isSaving,
        onSave: () => p.save(reboot: false),
        label: l10n.inavSave,
        leading: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: InavWebOutlinedButton(
              label: l10n.inavSaveAndReboot,
              icon: Icons.restart_alt,
              onPressed: (p.isDirty && !busy) ? () => p.save(reboot: true) : null,
            ),
          ),
        ],
      ),
      // 整页内容（168 行元素表 + 预览 + 61 项设置 + 自定义元素卡片）远高于一屏，
      // 必须走可滚动区；保存栏固定在底部。
      scroll: true,
      bottomBarInScroll: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, c) {
              final wide = InavLayout.fitsTwoColumn(context, c.maxWidth);
              final left = _buildLeftPanel(
                context,
                layoutCount: layoutCount,
                itemCount: itemCount,
                cols: cols,
                lines: lines,
                selectedLayout: _layoutIndex,
                selectedItemId: _selectedItemId,
                onSelectLayout: (v) => setState(() => _layoutIndex = v),
                onSelectItem: (v) => setState(() => _selectedItemId = v),
              );

              final right = _buildRightPanel(
                context,
                cols: cols,
                lines: lines,
                selectedLayout: _layoutIndex,
                selectedItemId: _selectedItemId,
                pos: currentPos,
                onMove: (dx, dy) {
                  final pos = p.positionOf(
                      layoutIndex: _layoutIndex, itemId: _selectedItemId);
                  if (pos == null) return;
                  final nx = (pos.x + dx).clamp(0, cols - 1);
                  final ny = (pos.y + dy).clamp(0, lines - 1);
                  p.updateItemPosition(
                      layoutIndex: _layoutIndex,
                      itemId: _selectedItemId,
                      pos: pos.copyWith(x: nx, y: ny));
                },
                onToggleVisible: (v) {
                  final pos = p.positionOf(
                      layoutIndex: _layoutIndex, itemId: _selectedItemId);
                  if (pos == null) return;
                  p.updateItemPosition(
                      layoutIndex: _layoutIndex,
                      itemId: _selectedItemId,
                      pos: pos.copyWith(isVisible: v));
                },
              );

              if (!wide) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    left,
                    const SizedBox(height: 8),
                    right,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 5, child: left),
                  const SizedBox(width: 12),
                  Expanded(flex: 7, child: right),
                ],
              );
            },
          ),
          const SizedBox(height: 8),
          _OsdSettingsSection(p: p),
          _buildCustomElementsSection(context, p),
          if (p.error != null) ...[
            const SizedBox(height: 8),
            InavWebInfoBlock(text: '${AppText.ui('错误：')}${p.error}'),
          ],
        ],
      ),
    );
  }

  // ── 左列：布局 / 元素列表 ──────────────────────────────────────────

  Widget _buildLeftPanel(
    BuildContext context, {
    required int layoutCount,
    required int itemCount,
    required int cols,
    required int lines,
    required int selectedLayout,
    required int selectedItemId,
    required ValueChanged<int> onSelectLayout,
    required ValueChanged<int> onSelectItem,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final p = context.watch<InavOsdProvider>();
    final items = p.layouts![selectedLayout];
    final busy = p.isLoading || p.isSaving;
    final searchQuery = _searchController.text.trim().toLowerCase();
    // 官方按 `ALL_DISPLAY_GROUPS` 分组渲染（`osd.js:2372-2410 / 2930-2955`），
    // 组标题 + 组内官方顺序；搜索时退化为扁平结果列表。
    final listEntries = <Object>[];
    if (searchQuery.isEmpty) {
      final covered = <int>{};
      for (final g in kInavOsdGroups) {
        // 官方组级显隐（`osd.js:1473 / 1581`）：
        //   CURRENT_METER(bit11) / GPS(bit7)。Rx 组的 `useRx` 需要串口能力位，
        // 本轮先不判（宁可多显示，也不要误藏）。
        if (g.key == 'osdGroupCurrentMeter' && !p.isFeatureEnabled(11)) {
          continue;
        }
        if (g.key == 'osdGroupGPS' && !p.isFeatureEnabled(7)) continue;
        final ids = (kInavOsdGroupItemOrder[g.key] ?? const <int>[])
            .where((i) => i < itemCount)
            .toList();
        if (ids.isEmpty) continue;
        listEntries.add(g);
        for (final id in ids) {
          listEntries.add(id);
          covered.add(id);
        }
      }
      // 固件有、但官方分组表没收录的编号（新固件新增项）兜底放到最后。
      final rest = [
        for (var i = 0; i < itemCount; i++)
          if (!covered.contains(i)) i
      ];
      if (rest.isNotEmpty) {
        listEntries.add(const InavOsdGroupDef(
          key: '_other',
          zh: '其它',
          en: 'Other',
        ));
        listEntries.addAll(rest);
      }
    } else {
      listEntries.addAll(List<int>.generate(itemCount, (i) => i).where((i) =>
          i.toString() == searchQuery ||
          '$i'.startsWith(searchQuery) ||
          _osdItemLabel(context, i).toLowerCase().contains(searchQuery) ||
          (kInavOsdElements[i]?.key.toLowerCase().contains(searchQuery) ??
              false)));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InavWebSection(
          // 官方标题 `osd_elements` = 「元素」（`osd.html:29`）。
          title: _osdText(context, zh: '元素', en: 'Elements'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  ConstrainedBox(
                    constraints:
                        const BoxConstraints(minWidth: 160, maxWidth: 260),
                    child: DropdownButtonFormField<int>(
                      isExpanded: true,
                      value: selectedLayout,
                      dropdownColor: AppTheme.dropdownMenuBackground(context),
                      decoration: InavWebInputDecorations.outlined(
                          labelText: _osdText(context,
                              zh: AppText.tr('布局', 'Layout'), en: 'Layout')),
                      items: [
                        for (var i = 0; i < layoutCount; i++)
                          DropdownMenuItem(
                              value: i,
                              child: Text(
                                  '${_osdText(context, zh: AppText.tr('布局', 'Layout'), en: 'Layout')} ${i + 1}')),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        onSelectLayout(v);
                      },
                    ),
                  ),
                  ConstrainedBox(
                    constraints:
                        const BoxConstraints(minWidth: 160, maxWidth: 260),
                    child: DropdownButtonFormField<int>(
                      isExpanded: true,
                      value: selectedItemId,
                      dropdownColor: AppTheme.dropdownMenuBackground(context),
                      decoration: InavWebInputDecorations.outlined(
                          labelText: _osdText(context,
                              zh: AppText.tr('元素', 'Elements'), en: 'Item')),
                      items: [
                        for (var i = 0; i < itemCount; i++)
                          DropdownMenuItem(
                              value: i,
                              child: Text(
                                '$i  ${_osdItemLabel(context, i)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              )),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        onSelectItem(v);
                      },
                    ),
                  ),
                  InavWebOutlinedButton(
                    label: l10n.inavCopy,
                    icon: Icons.copy,
                    onPressed: busy
                        ? null
                        : () => setState(() =>
                            _clipboard = List<InavOsdItemPosition>.from(items)),
                  ),
                  InavWebOutlinedButton(
                    label: l10n.inavPaste,
                    icon: Icons.content_paste,
                    onPressed: (_clipboard == null ||
                            _clipboard!.length != itemCount ||
                            busy)
                        ? null
                        : () {
                            for (var i = 0;
                                i < itemCount && i < _clipboard!.length;
                                i++) {
                              p.updateItemPosition(
                                  layoutIndex: selectedLayout,
                                  itemId: i,
                                  pos: _clipboard![i]);
                            }
                            setState(() {});
                          },
                  ),
                  InavWebOutlinedButton(
                    label: l10n.inavClear,
                    icon: Icons.clear_all,
                    onPressed: busy
                        ? null
                        : () {
                            // 官方 `osd.js:3441-3461`：Clear 只把 `isVisible`
                            // 置 false，**保留 x/y** —— 清空后还能原样恢复布局。
                            for (var i = 0; i < itemCount; i++) {
                              final pos = items[i];
                              p.updateItemPosition(
                                  layoutIndex: selectedLayout,
                                  itemId: i,
                                  pos: pos.copyWith(isVisible: false));
                            }
                            setState(() {});
                          },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _searchController,
                decoration: InavWebInputDecorations.outlined(
                    labelText: _osdText(context,
                        zh: AppText.ui('搜索元素（按编号）'),
                        en: 'Search items (by item number)')),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: InavLayout.of(context).chartHeight(320, min: 200),
                child: ListView.builder(
                  itemCount: listEntries.length,
                  itemBuilder: (context, listIdx) {
                    final entry = listEntries[listIdx];
                    if (entry is InavOsdGroupDef) {
                      final zh = Localizations.localeOf(context)
                          .languageCode
                          .toLowerCase()
                          .startsWith('zh');
                      // 官方组标题条：`gui_box_titlebar` 风格，11px、灰字。
                      return Container(
                        padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
                        color: const Color(0xFFEFEFEF),
                        child: Text(
                          entry.label(useZh: zh),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: InavWebColors.textSecondary,
                          ),
                        ),
                      );
                    }
                    final idx = entry as int;
                    final pos = items[idx];
                    final selected = idx == selectedItemId;
                    return InkWell(
                      onTap: () => onSelectItem(idx),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: selected
                              ? const Color(0xFFEAF3FB)
                              : Colors.transparent,
                          border: Border(
                            bottom: BorderSide(
                                color: InavWebColors.panelBorder
                                    .withValues(alpha: 0.6)),
                          ),
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 26,
                              child: Text(
                                '$idx',
                                style: TextStyle(
                                  color: InavWebColors.textSecondary,
                                  fontSize: 11,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ],
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                ),
                              ),
                            ),
                            // 官方 osd.js:2979-2989：只有带 `osdElement_<KEY>_HELP`
                            // 的元素才画 helpicon（cf_tip Tooltip）。
                            if (_osdItemHelp(context, idx).isNotEmpty) ...[
                              InavSettingHelp(
                                  message: _osdItemHelp(context, idx)),
                              const SizedBox(width: 2),
                            ],
                            // 官方 osd.js:2994-3018：togglesmall 点击即写
                            // SET_LAYOUT_ITEM（我方经 provider.updateItemPosition）。
                            SizedBox(
                              width: 24,
                              height: 24,
                              child: Checkbox(
                                key: ValueKey('osd-visible-$idx'),
                                value: pos.isVisible,
                                onChanged: busy
                                    ? null
                                    : (v) {
                                        final cur = p.positionOf(
                                            layoutIndex: selectedLayout,
                                            itemId: idx);
                                        if (cur == null) return;
                                        final show = v ?? false;
                                        // 官方 `osd.js:3009-3016`：勾可见时如果
                                        // 坐标已超出当前制式范围，先搬回 (0,0)，
                                        // 否则勾了也看不见、也点不到。
                                        final outOfRange = show &&
                                            (cur.x >= cols || cur.y >= lines);
                                        p.updateItemPosition(
                                          layoutIndex: selectedLayout,
                                          itemId: idx,
                                          pos: outOfRange
                                              ? cur.copyWith(
                                                  x: 0,
                                                  y: 0,
                                                  isVisible: true)
                                              : cur.copyWith(isVisible: show),
                                        );
                                      },
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                visualDensity: VisualDensity.compact,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                _osdItemLabel(context, idx),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: InavWebColors.textPrimary,
                                  fontSize: AgcType.bodySmall,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                ),
                              ),
                            ),
                            if (!InavLayout.of(context).isPhone) ...[
                              const SizedBox(width: 4),
                              SizedBox(
                                width: 54,
                                child: Text(
                                  'x=${pos.x}, y=${pos.y}',
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(
                                      color: InavWebColors.textSecondary,
                                      fontSize: 11),
                                ),
                              ),
                            ],
                            const SizedBox(width: 4),
                            // 官方 osd.js:3030-3036：position number 输入，改动后
                            // calculate.coords() 把 position 换算回 x/y 再写固件。
                            _OsdPositionField(
                              itemId: idx,
                              // 官方 `osd.js:2488` 把 `FONT.constants.SIZES.LINE`
                              // 设成当前制式的列数（PAL/NTSC 30、HDZERO 50、
                              // DJI WTF 60、AVATAR/BF 53），不是恒 30。
                              value: pos.y * cols + pos.x,
                              enabled: !busy,
                              onCommitted: (position) {
                                final cur = p.positionOf(
                                    layoutIndex: selectedLayout, itemId: idx);
                                if (cur == null) return;
                                final nx = (position % cols) & 0x3F;
                                final ny = (position ~/ cols) & 0x3F;
                                p.updateItemPosition(
                                  layoutIndex: selectedLayout,
                                  itemId: idx,
                                  pos: cur.copyWith(x: nx, y: ny),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${AppText.ui('显示尺寸：')}${cols}${'×'}${lines}'
                '${AppText.ui('（由 Preferences.video_system 决定）')}',
                style: const TextStyle(
                    color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── 右列：视频制式 / 单位 → 预览 → 选中元素 ────────────────────────

  Widget _buildRightPanel(
    BuildContext context, {
    required int cols,
    required int lines,
    required int selectedLayout,
    required int selectedItemId,
    required InavOsdItemPosition pos,
    required void Function(int dx, int dy) onMove,
    required ValueChanged<bool> onToggleVisible,
  }) {
    final p = context.watch<InavOsdProvider>();
    final layouts = p.layouts!;
    final items = layouts[selectedLayout];
    final prefs = p.preferences!;
    final busy = p.isLoading || p.isSaving;

    /// 官方按元素 key 查「是否显示」（`$('input[name="ARTIFICIAL_HORIZON"]')`
    /// 这类复选框即元素的 isVisible，`osd.js:3316`）。
    bool visibleByKey(String key) {
      for (final entry in kInavOsdElements.entries) {
        if (entry.value.key != key) continue;
        final at =
            p.positionOf(layoutIndex: selectedLayout, itemId: entry.key);
        return at?.isVisible ?? false;
      }
      return false;
    }

    /// 取 OSD setting 的整数值（`osd_crosshairs_style` / `osd_horizon_offset`）。
    int intSetting(String name) {
      final v = p.osdSettingValues[name];
      if (v is int) return v;
      if (v is num) return v.toInt();
      return 0;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildVideoSection(context, p),
        InavWebSection(
          // 官方标题 `osd_preview_title` = 「预览(拖动以改变位置)」。
          title: _osdText(context,
              zh: AppText.tr('预览（拖动以改变位置）', 'Preview'),
              en: 'Preview (drag to change position)'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  AppText.tr('拖动字形可换位置；点一下网格把选中元素放过去',
                      'Drag a glyph to move it, or tap a cell to place the selected item'),
                  style: const TextStyle(
                      color: InavWebColors.textSecondary, fontSize: 11),
                ),
              ),
              // 官方预览是把元素的 preview 串按 12×18 字模画出来（osd.js:3219-3304），
              // 不是编号占位；重叠格官方画红底。
              InavOsdPreviewBox(
                cols: cols,
                lines: lines,
                items: items,
                selectedItemId: selectedItemId,
                units: prefs.units,
                previewOverride: p.buildCustomElementPreviews(),
                videoType: prefs.videoTypeName(),
                showGuides: _showGuides,
                // 官方三处 HUD 装饰（`osd.js:3315-3356`）都挂在元素的
                // 「是否显示」上：勾了 ARTIFICIAL_HORIZON / CROSSHAIRS /
                // HORIZON_SIDEBARS 才叠。准星形态与整条 HUD 的平移量取
                // `osd_crosshairs_style` / `osd_horizon_offset` 两个 setting。
                artificialHorizon: visibleByKey('ARTIFICIAL_HORIZON'),
                crosshairs: visibleByKey('CROSSHAIRS'),
                horizonSidebars: visibleByKey('HORIZON_SIDEBARS'),
                crosshairsStyle: intSetting('osd_crosshairs_style'),
                horizonOffset: intSetting('osd_horizon_offset'),
                keyOf: (id) => kInavOsdElements[id]?.key ?? '',
                isPositionable: (id) => _isPositionable(id),
                onDropItem: busy
                    ? null
                    : (itemId, col, row) {
                        final at = p.positionOf(
                            layoutIndex: selectedLayout, itemId: itemId);
                        if (at == null) return;
                        setState(() => _selectedItemId = itemId);
                        p.updateItemPosition(
                          layoutIndex: selectedLayout,
                          itemId: itemId,
                          pos: at.copyWith(
                            x: col.clamp(0, cols - 1),
                            y: row.clamp(0, lines - 1),
                            isVisible: true,
                          ),
                        );
                      },
                onCellTap: busy
                    ? null
                    : (col, row) {
                        final at = p.positionOf(
                            layoutIndex: selectedLayout,
                            itemId: selectedItemId);
                        if (at == null) return;
                        p.updateItemPosition(
                          layoutIndex: selectedLayout,
                          itemId: selectedItemId,
                          pos: at.copyWith(
                              x: col.clamp(0, cols - 1),
                              y: row.clamp(0, lines - 1)),
                        );
                      },
              ),
              const SizedBox(height: 4),
              Text(
                // 走双语 tr 而非 AppText.ui：kUiTextEn 由 tool/i18n/gen_ui_text_en.py
                // 生成，本轮新增文案没有对应 seed，直接写双语更稳。
                AppText.tr('红底格 = 多个元素占用同一位置',
                    'Red cell = two elements share one position'),
                style: const TextStyle(
                    color: InavWebColors.textSecondary, fontSize: 11),
              ),
              // 图形类元素（人工地平线/准星/侧栏）官方用 AH_CROSSHAIRS、AH_BAR9
              // 系列多格图形拼，没有单行 preview 串（osd.js:1046-1100），这里明说。
              if (inavOsdPreviewText(
                      kInavOsdElements[selectedItemId]?.key ?? '',
                      units: prefs.units)
                  .isEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  AppText.tr(
                      '该元素是图形类（如人工地平线），官方以多格图形绘制，暂无字符预览',
                      'Graphic element (e.g. artificial horizon): drawn as a multi-cell glyph in the official configurator, no character preview yet'),
                  style: const TextStyle(
                      color: InavWebColors.textSecondary, fontSize: 11),
                ),
              ],
              const SizedBox(height: 8),
              InavWebSubHeader(
                  title: _osdText(context,
                      zh: AppText.tr('已选元素', 'Selected elements'),
                      en: 'Selected item')),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_osdItemLabel(context, selectedItemId)}  —  x=${pos.x}, y=${pos.y}',
                      style: const TextStyle(
                          color: InavWebColors.textPrimary,
                          fontSize: AgcType.bodySmall,
                          fontWeight: FontWeight.w600),
                    ),
                  ),
                  Switch(
                    value: pos.isVisible,
                    onChanged: busy ? null : onToggleVisible,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    pos.isVisible ? AppText.tr('显示', 'Shown') : AppText.ui('隐藏'),
                    style: const TextStyle(
                        color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  InavWebOutlinedButton(
                      label: '←', onPressed: busy ? null : () => onMove(-1, 0)),
                  InavWebOutlinedButton(
                      label: '→', onPressed: busy ? null : () => onMove(1, 0)),
                  InavWebOutlinedButton(
                      label: '↑', onPressed: busy ? null : () => onMove(0, -1)),
                  InavWebOutlinedButton(
                      label: '↓', onPressed: busy ? null : () => onMove(0, 1)),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 官方 `item.positionable !== false`（`osd.js:3390`）。
  ///
  /// 官方在元素表里给纯图形类（人工地平线、准星、侧栏）标了
  /// `positionable: false`，但 `kInavOsdElements` 是机械提取的名称表，没有这个
  /// 字段；这里按官方那几组 key 前缀硬判，避免把「一整块仪表」拖成两半。
  static bool _isPositionable(int itemId) {
    final key = kInavOsdElements[itemId]?.key ?? '';
    if (key.startsWith('AH_') ||
        key == 'CROSSHAIRS' ||
        key == 'ARTIFICIAL_HORIZON' ||
        key.startsWith('LEFT_SIDEBAR') ||
        key.startsWith('RIGHT_SIDEBAR') ||
        key == 'HORIZON_SIDEBAR') {
      return false;
    }
    return true;
  }

  /// 官方 `osd_video_format` 框：视频制式下拉 + 显示预览指南 + 单位制式。
  ///
  /// 单位在官方是「设置」框里的第 4 行（`osd.html:95-99` 的 `#unit_mode`），
  /// 但它和视频制式同属 `MSP2_INAV_OSD_PREFERENCES` 一个包，放同一框更省事，
  /// 也避免和 61 个 setting 的表格混排。
  Widget _buildVideoSection(BuildContext context, InavOsdProvider p) {
    final prefs = p.preferences!;
    final busy = p.isLoading || p.isSaving;
    final allowed = p.allowedVideoSystems;
    final current = allowed.contains(prefs.videoSystem)
        ? prefs.videoSystem
        : allowed.first;
    final units = InavOsdConstants.unitTypes;
    final unit = units.firstWhere(
      (u) => u.value == prefs.units,
      orElse: () => units.first,
    );
    final isZh =
        Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');

    return InavWebSection(
      title: _osdText(context, zh: '视频制式', en: 'Video Format'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ConstrainedBox(
                constraints:
                    const BoxConstraints(minWidth: 140, maxWidth: 200),
                child: DropdownButtonFormField<int>(
                  isExpanded: true,
                  value: current,
                  dropdownColor: AppTheme.dropdownMenuBackground(context),
                  decoration: InavWebInputDecorations.outlined(
                      labelText: _osdText(context,
                          zh: AppText.tr('制式', 'Format'), en: 'Format')),
                  items: [
                    for (final i in allowed)
                      DropdownMenuItem(
                          value: i,
                          child: Text(InavOsdConstants.videoTypes[i])),
                  ],
                  onChanged: busy ? null : (v) { if (v != null) p.setVideoSystem(v); },
                ),
              ),
              ConstrainedBox(
                constraints:
                    const BoxConstraints(minWidth: 140, maxWidth: 200),
                child: Tooltip(
                  message: unit.tip(useZh: isZh) ?? '',
                  child: DropdownButtonFormField<int>(
                    isExpanded: true,
                    value: unit.value,
                    dropdownColor: AppTheme.dropdownMenuBackground(context),
                    decoration: InavWebInputDecorations.outlined(
                        labelText: _osdText(context,
                            zh: '单位制式', en: 'Units')),
                    items: [
                      for (final u in units)
                        DropdownMenuItem(
                            value: u.value, child: Text(u.label(useZh: isZh))),
                    ],
                    onChanged: busy ? null : (v) { if (v != null) p.setUnits(v); },
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Checkbox(
                    value: _showGuides,
                    onChanged: (v) => setState(() => _showGuides = v ?? false),
                  ),
                  Text(
                    _osdText(context,
                        zh: '显示预览指南', en: 'Show preview guides'),
                    style: const TextStyle(fontSize: AgcType.bodySmall),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${InavOsdConstants.videoTypes[current]} · '
            '${prefs.resolvedCols()}${'×'}${prefs.resolvedLines()}',
            style: const TextStyle(
                color: InavWebColors.textSecondary, fontSize: 11),
          ),
        ],
      ),
    );
  }

  // ── 自定义元素 ──────────────────────────────────────────────────────

  Widget _buildCustomElementsSection(BuildContext context, InavOsdProvider p) {
    final info = p.customElementsInfo;
    if (info == null || info.isEmpty) return const SizedBox.shrink();
    final busy = p.isLoading || p.isSaving;
    final mask = p.logicConditionMask;
    final slots = <int>[
      if (mask != null)
        for (var i = 0; i < 64; i++)
          if (((mask >> i) & 1) == 1) i,
    ];
    final ids = p.customElementItemIds;

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: InavWebSection(
        title: _osdText(context, zh: '自定义 OSD 元素', en: 'Custom OSD elements'),
        child: InavOsdCustomElementsSection(
          info: info,
          elements: p.customElements,
          busy: busy,
          logicConditionSlots: slots,
          isVisible: (i) {
            if (i >= ids.length || ids[i] < 0) return false;
            return p
                    .positionOf(layoutIndex: _layoutIndex, itemId: ids[i])
                    ?.isVisible ??
                false;
          },
          onToggleVisible: (i, v) {
            if (i >= ids.length || ids[i] < 0) return;
            final at =
                p.positionOf(layoutIndex: _layoutIndex, itemId: ids[i]);
            if (at == null) return;
            p.updateItemPosition(
                layoutIndex: _layoutIndex,
                itemId: ids[i],
                pos: at.copyWith(isVisible: v));
          },
          onChanged: p.setCustomElement,
        ),
      ),
    );
  }
}

/// 官方 9.x 的 OSD 偏好 / 告警 / HUD / 开关指示器全部走 settings API。
///
/// 这里按官方 `tabs/osd.html` 的分组把 `osd_*` 设置项渲染出来；
/// 固件没有的项由 provider 过滤掉，不会出现「不支持」占位。
class _OsdSettingsSection extends StatelessWidget {
  final InavOsdProvider p;
  const _OsdSettingsSection({required this.p});

  /// 生成清单里 `en`/`zh` 为空、官方另有专属 key 的项（见
  /// `kInavOsdLabelOverrides`），例如 DJI 块里的 `osd_speed_source`。
  String _labelFor(InavOsdSettingDef d, bool isZh) {
    final o = kInavOsdLabelOverrides[d.name];
    if (o != null) return isZh ? o.$1 : o.$2;
    return d.label(useZh: isZh);
  }

  static const _titles = <InavOsdSettingGroup, (String, String)>{
    InavOsdSettingGroup.pref: ('偏好设置', 'Preferences'),
    InavOsdSettingGroup.alarm: ('告警', 'Alarms'),
    InavOsdSettingGroup.hud: ('HUD 与相机', 'HUD & Camera'),
    InavOsdSettingGroup.switchInd: ('开关指示器', 'Switch Indicators'),
    InavOsdSettingGroup.pan: ('云台舵机 OSD', 'Pan Servo OSD'),
    // 官方 `osd_dji_HD_FPV`（locale/zh_CN = 「DJI数字图传系统」）。
    InavOsdSettingGroup.dji: ('DJI 数字图传系统', 'DJI HD FPV'),
  };

  @override
  Widget build(BuildContext context) {
    final isZh =
        Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');
    final groups = <InavOsdSettingGroup>[
      InavOsdSettingGroup.pref,
      InavOsdSettingGroup.alarm,
      InavOsdSettingGroup.hud,
      InavOsdSettingGroup.switchInd,
      InavOsdSettingGroup.pan,
      // 官方 `if (!HARDWARE.capabilities.isDjiHdFpv) $('#dji_settings').hide();`
      // （`osd.js:2828-2830`）：非 DJI 硬件整块不出现。
      if (p.hasDjiFpv) InavOsdSettingGroup.dji,
    ];

    final sections = <Widget>[];
    for (final g in groups) {
      final defs = <InavOsdSettingDef>[
        // `osd_speed_source` 在生成清单里被归到 `pref`（按 DOM 出现顺序），
        // 但官方只在 DJI 块里显示它（文案是 `osd_dji_GPS_source`），故剔除。
        for (final d in p.osdSettingsOf(g))
          if (!(g == InavOsdSettingGroup.pref &&
              kInavOsdDjiOnlyNames.contains(d.name)))
            d,
      ];
      if (g == InavOsdSettingGroup.dji) {
        // 官方 DJI 块的第三个 select 是 `data-setting="osd_speed_source"`
        // （`osd.html:307`），与偏好组里的同一个 setting 共用值。这里按官方
        // DOM 顺序插到 RSSI 之后。
        final speed = p.osdSettingDefByName('osd_speed_source');
        if (speed != null && p.osdSettingInfos.containsKey(speed.name)) {
          final at = defs.indexWhere((d) => d.name == 'dji_rssi_source');
          defs.insert(at < 0 ? defs.length : at + 1, speed);
        }
        // 整块必须真的挂着一个 `dji_*` 设置才显示：只有 osd_speed_source 时
        // 说明固件没有 DJI 相关项，官方那块也就无从渲染。
        if (!defs.any((d) => d.name.startsWith('dji_'))) continue;
      }
      if (defs.isEmpty) continue;
      final title = _titles[g]!;
      sections.add(InavWebSection(
        title: isZh ? title.$1 : title.$2,
        child: LayoutBuilder(builder: (context, c) {
          final two = c.maxWidth > 560;
          final fields = [
            for (final d in defs)
              InavSettingField(
                label: _labelFor(d, isZh),
                info: p.osdSettingInfos[d.name]!,
                value: p.osdSettingValues[d.name],
                // 官方这一项是 <select> 就必须是下拉（见 kInavOsdSelectSettings）。
                forceSelect: kInavOsdSelectSettings.contains(d.name),
                invertOptions: kInavOsdInvertSelectSettings.contains(d.name),
                onChanged: (v) => p.setOsdSetting(d.name, v),
              ),
          ];
          if (!two) return Column(children: fields);
          return Column(
            children: [
              for (var i = 0; i < fields.length; i += 2)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: fields[i]),
                    const SizedBox(width: 16),
                    Expanded(
                      child: i + 1 < fields.length
                          ? fields[i + 1]
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
            ],
          );
        }),
      ));
      sections.add(const SizedBox(height: 8));
    }

    if (sections.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: sections,
    );
  }
}

/// 官方 osd.js:3030-3036 的 `input.position`：编辑的是 `y * LINE + x`
/// （LINE=30，osd.js:190），提交后由调用方换算回 x/y。用 StatefulWidget 持有
/// controller，避免 provider 通知重建时把用户正在输入的文本冲掉。
class _OsdPositionField extends StatefulWidget {
  final int itemId;
  final int value;
  final bool enabled;
  final ValueChanged<int> onCommitted;

  const _OsdPositionField({
    required this.itemId,
    required this.value,
    required this.enabled,
    required this.onCommitted,
  });

  @override
  State<_OsdPositionField> createState() => _OsdPositionFieldState();
}

class _OsdPositionFieldState extends State<_OsdPositionField> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.value.toString());

  @override
  void didUpdateWidget(covariant _OsdPositionField oldWidget) {
    super.didUpdateWidget(oldWidget);
    final text = widget.value.toString();
    if (oldWidget.value != widget.value && _controller.text != text) {
      _controller.text = text;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _commit() {
    final n = int.tryParse(_controller.text.trim());
    if (n == null) return;
    widget.onCommitted(n.clamp(0, 0x0FFF));
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 48,
      child: TextField(
        key: ValueKey('osd-position-${widget.itemId}'),
        controller: _controller,
        enabled: widget.enabled,
        keyboardType: TextInputType.number,
        decoration: InavWebInputDecorations.compact(),
        onSubmitted: (_) => _commit(),
      ),
    );
  }
}
