import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/inav/inav_modes_constants.dart';
import '../../../models/inav/inav_modes_models.dart';
import '../../../providers/inav/modes_provider.dart';
import '../../../providers/inav_capabilities_provider.dart';
import '../../../utils/app_text.dart';
import '../widgets/inav_aux_range_slider.dart';
import '../widgets/inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

/// 模式（官方 `tabs/auxiliary.html` —— 注意官方这个 tab 内部 id 是 auxiliary，
/// 但 `locale/en/messages.json` 里 `tabAuxiliary` 的文案就是 "Modes"，
/// 并且不存在 `tabModes` 这个 key）。
///
/// 结构对照（`tab-auxiliary` 模板）：
/// 1. `div.note`（`:4-8`）—— `auxiliaryHelp` 全文说明；
/// 2. `div.toolbox`（`:9-14`）—— 复选框 `switch-toggle-unused` + `auxiliaryToggleUnused`；
/// 3. `table.modes`（`:15-18`）—— 每个分组 `<tr class="modeSection">`（`#37a8db`
///    蓝条）后跟若干 `<tr class="mode">`；
/// 4. `tr.mode`（`:32-42`）—— 左 `td.info`（宽 130、高 85，三态配色）+
///    右 `td.ranges`；
/// 5. `.range`（`:43-62`）—— `select.channel` + `Min/Max` 两行 + 滑杆 + 右上角删除；
/// 6. `div.content_toolbar`（`:20-24`）—— 底部 Save；
/// 7. `div.acroEnabled`（`:25-27`）—— 左下角 ACRO 指示块。
///
/// 行数由 `MSP_BOXIDS` 驱动（`auxiliary.js:225` `LOCAL_AUX_CONFIG = FC.AUX_CONFIG`），
/// 而不是常量全表 —— 固件不支持的模式不出现。
class InavModesPage extends StatefulWidget {
  const InavModesPage({super.key});

  @override
  State<InavModesPage> createState() => _InavModesPageState();
}

class _InavModesPageState extends State<InavModesPage> {
  late final InavModesProvider _provider;

  @override
  void initState() {
    super.initState();
    _provider = context.read<InavModesProvider>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _provider.load();
      _provider.loadPrefs();
    });
  }

  @override
  void dispose() {
    // 页面离开就停 50ms 轮询（官方 cleanup 里也会 interval.remove）。
    _provider.stopLive();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cap = context.watch<InavCapabilitiesProvider>().stateOf('auxiliary');
    final readOnly = cap.isReadOnly;

    return Consumer<InavModesProvider>(
      builder: (context, p, _) {
        final sections = _buildSections(p, readOnly: readOnly);
        final layout = InavLayout.of(context);

        return InavWebPage(
          title: AppLocalizations.of(context)!.inavTabModes,
          bottomBar: InavWebSaveBar(
            enabled: !readOnly && !p.isLoading,
            busy: p.isLoading,
            onSave: () => p.save(reboot: false),
            label: AppLocalizations.of(context)!.inavSave,
            leading: [
              _AcroBadge(
                available: p.acroAvailable(_displayNames(p)),
                width: layout.isPhone ? 88 : 130,
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _AuxHelpNote(),
              _AuxToolbox(
                value: p.hideUnused,
                onChanged: (v) => p.setHideUnused(v),
              ),
              if (readOnly) ...[
                const SizedBox(height: 4),
                InavWebInfoBlock(
                    text:
                        '${AppLocalizations.of(context)!.inavReadOnlyPrefix}：${cap.reason}'),
              ],
              if (p.error != null) ...[
                const SizedBox(height: 4),
                InavWebInfoBlock(
                    text:
                        '${AppLocalizations.of(context)!.inavError}：${p.error}'),
              ],
              const SizedBox(height: 4),
              if (p.isLoading && p.ranges.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                      child: CircularProgressIndicator(strokeWidth: 2)),
                )
              else if (sections.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    AppLocalizations.of(context)!.inavModesNoData,
                    style: const TextStyle(
                        color: InavWebColors.textSecondary, fontSize: 13),
                    textAlign: TextAlign.center,
                  ),
                )
              else
                ...sections,
            ],
          ),
        );
      },
    );
  }

  /// 官方分组顺序（`auxiliary.js:55-68` 的 `modeSections` 对象）。
  ///
  /// 排序规则与官方一致：按分类表顺序取 `BOXIDS` 里存在的模式，没被任何分类
  /// 命中的模式追加到**最后一组**末尾（官方 `process_html` 的循环变量残留
  /// 会让它们落进最后一段，见 `auxiliary.js:238-243`）。
  List<Widget> _buildSections(InavModesProvider p, {required bool readOnly}) {
    final hideUnused = p.hideUnused && p.hasUsedMode;

    final Map<int, List<_IndexedRange>> byMode = {};
    for (var i = 0; i < p.ranges.length; i++) {
      final r = p.ranges[i];
      if (r.isEmpty) continue;
      byMode.putIfAbsent(r.id, () => []).add(_IndexedRange(i, r));
    }

    final ordered = <String, List<int>>{};
    final boxIds = p.boxIds;
    if (boxIds.isEmpty) {
      // 未连接/加载失败：退化为常量全表，便于离线检查结构。
      for (final e in modeSections.entries) {
        final ids = <int>[];
        for (final name in e.value) {
          final id = inavModeIdFromName(name);
          if (id != null) ids.add(id);
        }
        if (ids.isNotEmpty) ordered[e.key] = ids;
      }
    } else {
      final remaining = <int>[...boxIds];
      for (final e in modeSections.entries) {
        final ids = <int>[];
        for (final name in e.value) {
          final id = inavModeIdFromName(name);
          if (id == null || !boxIds.contains(id)) continue;
          ids.add(id);
          remaining.remove(id);
        }
        if (ids.isNotEmpty) ordered[e.key] = ids;
      }
      if (remaining.isNotEmpty) {
        // 官方把未归类模式放在最后一个分类（Misc Modes）的标题之后：
        // `sort_modes_for_display` 先追加到数组末尾，`process_html` 遍历时
        // `modeSelectionRange` 只剩最后一个 key，于是它们落进最后一段。
        final lastKey = modeSections.keys.last;
        final existing = ordered[lastKey];
        if (existing == null) {
          ordered[lastKey] = remaining;
        } else {
          existing.addAll(remaining);
        }
      }
    }

    final out = <Widget>[];
    for (final entry in ordered.entries) {
      var ids = entry.value;
      if (hideUnused) {
        ids = ids.where((id) => !p.isModeUnconfigured(id)).toList();
      }
      if (ids.isEmpty) continue; // 官方：hideUnused 时空分组标题一起隐藏
      out.add(_AuxSectionBar(title: entry.key));
      for (final id in ids) {
        out.add(_AuxModeRow(
          modeId: id,
          name: p.displayModeName(id),
          ranges: byMode[id] ?? const [],
          state: _stateOf(p, id, byMode[id] ?? const []),
          readOnly: readOnly,
          onAddRange: () => p.addRangeForMode(id),
          onRemove: p.removeRange,
          onChanged: p.updateRange,
          channelCount: p.auxChannelCount,
          channelValueOf: p.channelValueOf,
        ));
      }
      out.add(const SizedBox(height: 5)); // 官方 .modeSection > td padding-bottom:5px
    }
    return out;
  }

  _ModeVisual _stateOf(
      InavModesProvider p, int id, List<_IndexedRange> ranges) {
    if (ranges.isEmpty) return _ModeVisual.unconfigured;
    if (p.isModeActive(id)) return _ModeVisual.active;
    final inRange = ranges.any((ir) => p.isModeInRange(ir.range));
    return inRange ? _ModeVisual.inRange : _ModeVisual.idle;
  }

  /// ACRO 判定需要「id -> 模式名」的全表（`acroFail` 按名字比对）。
  List<String> _displayNames(InavModesProvider p) {
    final maxId = p.ranges.fold<int>(0, (m, r) => r.id > m ? r.id : m);
    return List.generate(maxId + 1, inavModeName);
  }
}

class _IndexedRange {
  final int index;
  final InavModeRange range;
  const _IndexedRange(this.index, this.range);
}

/// 官方 `tr.mode > td.info` 的三种着色（`auxiliary.css:15-36`）。
enum _ModeVisual {
  /// 无 range：`#e4e4e4` 底、grey 字
  unconfigured,

  /// 飞控已激活：`#37a8db` 底、白字
  active,

  /// 滑块落在范围内但飞控未激活：`#104156` 底、白字
  inRange,

  /// 有 range 但不在范围内：`#828885` 底、白字
  idle,
}

/// 官方 `div.note`（`main.css:1293`：`#fff7cd` 底、`#ffe55f` 边、11px、radius 3）。
class _AuxHelpNote extends StatelessWidget {
  const _AuxHelpNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 3, bottom: 7),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7CD),
        border: Border.all(color: const Color(0xFFFFE55F)),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            AppText.tr(
              '用范围来定义遥控器上的开关与对应的模式分配。接收机通道值落在某段范围的 min/max 之间时，该模式就会被激活。记得用「保存」按钮保存设置。',
              'Use ranges to define the switches on your transmitter and corresponding mode assignments. A receiver channel that gives a reading between a range min/max will activate the mode. Remember to save your settings using the Save button.',
            ),
            style: const TextStyle(
                fontSize: 11, height: 1.36, color: Color(0xFF303030)),
          ),
          const SizedBox(height: 3),
          // 官方 `auxiliaryAutoChannelSelect`（locale/en/messages.json）：选中 Auto 后
          // auxiliary.js:479-511 每 50ms 比较通道差，实时跟随抖动最大的 AUX 通道。
          Text(
            AppText.tr(
              '「自动」通道是实时的：选中后拨动遥控器摇杆/开关，会自动跟随变化最大的 AUX 通道（排除 RSSI）。',
              'The "Auto" channel is live: after selecting it, move a stick/switch and it will follow the AUX channel with the largest change (RSSI excluded).',
            ),
            style: const TextStyle(
                fontSize: 11,
                height: 1.36,
                color: Color(0xFF5A6B12),
                fontStyle: FontStyle.italic),
          ),
        ],
      ),
    );
  }
}

/// 官方 `div.toolbox`（`auxiliary.css:203-207`：粗体、`rgb(105,99,99)`、padding 10px 5px）。
class _AuxToolbox extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  const _AuxToolbox({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 10),
      child: Row(
        children: [
          SizedBox(
            width: 20,
            height: 20,
            child: Checkbox(
              value: value,
              onChanged: (v) => onChanged(v ?? false),
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
              side: const BorderSide(color: Color(0xFF9A9A9A), width: 1),
              activeColor: InavWebColors.accent,
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () => onChanged(!value),
            child: Text(
              AppLocalizations.of(context)!.inavModesHideUnused,
              style: const TextStyle(
                fontSize: AgcType.bodySmall,
                fontWeight: FontWeight.w700,
                color: Color(0xFF696363),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 官方 `.modeSectionArea`（`auxiliary.css:39-47`）：`#37a8db` 蓝条、白字、
/// bold、1.1em、padding 5px、文字阴影。
///
/// 组名官方不翻译（`createModeSection` 直接把 `modeSections` 的 key 当文本）。
class _AuxSectionBar extends StatelessWidget {
  final String title;
  const _AuxSectionBar({required this.title});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: const Color(0xFFF9F9F9),
      padding: const EdgeInsets.only(bottom: 0),
      child: Container(
        color: const Color(0xFF37A8DB),
        padding: const EdgeInsets.all(5),
        child: Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 12.1, // 11px * 1.1em
            shadows: [
              Shadow(
                  color: Color(0x80000000), offset: Offset(0, 1), blurRadius: 0)
            ],
          ),
        ),
      ),
    );
  }
}

/// 官方 `tr.mode`（`auxiliary.css:50-88`）：左 `td.info` 130×85、右 `td.ranges`。
class _AuxModeRow extends StatelessWidget {
  final int modeId;
  final String name;
  final List<_IndexedRange> ranges;
  final _ModeVisual state;
  final bool readOnly;
  final VoidCallback onAddRange;
  final void Function(int index) onRemove;
  final void Function(int index, InavModeRange r) onChanged;
  final int channelCount;
  final int Function(InavModeRange) channelValueOf;

  const _AuxModeRow({
    required this.modeId,
    required this.name,
    required this.ranges,
    required this.state,
    required this.readOnly,
    required this.onAddRange,
    required this.onRemove,
    required this.onChanged,
    required this.channelCount,
    required this.channelValueOf,
  });

  @override
  Widget build(BuildContext context) {
    final layout = InavLayout.of(context);
    final narrow = layout.isPhone;

    final info = _AuxInfoCell(
      modeId: modeId,
      name: name,
      state: state,
      readOnly: readOnly,
      onAddRange: onAddRange,
      compact: narrow,
    );
    final rangesArea = _AuxRangesArea(
      modeId: modeId,
      ranges: ranges,
      readOnly: readOnly,
      onRemove: onRemove,
      onChanged: onChanged,
      channelCount: channelCount,
      channelValueOf: channelValueOf,
      narrow: narrow,
    );

    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFFF9F9F9),
        border: Border(bottom: BorderSide(color: Color(0xFF000000), width: 1)),
      ),
      child: narrow
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [info, rangesArea],
            )
          : Row(
              // 官方 `.info` 固定 85px 高，`.ranges` 高度由内部 range 条数决定，
              // 所以不能 stretch（外层在滚动视图里高度无界）。
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                info,
                Expanded(child: rangesArea),
              ],
            ),
    );
  }
}

/// 官方 `td.info`：130px 宽、85px 高、`border-bottom: 5px solid white`。
class _AuxInfoCell extends StatelessWidget {
  final int modeId;
  final String name;
  final _ModeVisual state;
  final bool readOnly;
  final VoidCallback onAddRange;
  final bool compact;

  const _AuxInfoCell({
    required this.modeId,
    required this.name,
    required this.state,
    required this.readOnly,
    required this.onAddRange,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color fg;
    switch (state) {
      case _ModeVisual.unconfigured:
        bg = const Color(0xFFE4E4E4);
        fg = const Color(0xFF808080);
        break;
      case _ModeVisual.active:
        bg = const Color(0xFF37A8DB);
        fg = Colors.white;
        break;
      case _ModeVisual.inRange:
        bg = const Color(0xFF104156);
        fg = Colors.white;
        break;
      case _ModeVisual.idle:
        bg = const Color(0xFF828885);
        fg = Colors.white;
        break;
    }

    final addLink = readOnly
        ? const SizedBox.shrink()
        : _AuxAddRangeLink(onTap: onAddRange);

    // 官方 `.info` 的底色随状态三态变化（auxiliary.css:15-36），
    // 统一挂在最外层，便于测试按 key 读色值。
    return Container(
      key: ValueKey('modeinfo-$modeId'),
      width: compact ? null : 130,
      height: compact ? null : 85,
      decoration: BoxDecoration(
        color: bg,
        border: compact
            ? null
            : const Border(
                bottom: BorderSide(color: Colors.white, width: 5)),
      ),
      child: compact
          ? Padding(
              // 手机：130px 竖条会把滑杆挤到 <200px，改成整行横条（信息不变）
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      name,
                      style: TextStyle(
                          color: fg,
                          fontWeight: FontWeight.w700,
                          fontSize: AgcType.bodySmall),
                    ),
                  ),
                  addLink,
                ],
              ),
            )
          : Stack(
              children: [
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 13),
                  child: Center(
                    child: Text(
                      name,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: fg,
                        fontWeight: FontWeight.w700,
                        fontSize: 11,
                        height: 1.2,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  // 官方 .buttons bottom:14px，减去自身 padding 后视觉位置
                  bottom: 9,
                  child: Center(child: addLink),
                ),
              ],
            ),
    );
  }
}

/// 官方 `a.addRange`（`auxiliary.css:120-133`）：白底 80% 不透明、黑字粗体、
/// padding 2px 5px、radius 4；hover 提到 100%。
class _AuxAddRangeLink extends StatefulWidget {
  final VoidCallback onTap;
  const _AuxAddRangeLink({required this.onTap});

  @override
  State<_AuxAddRangeLink> createState() => _AuxAddRangeLinkState();
}

class _AuxAddRangeLinkState extends State<_AuxAddRangeLink> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: _hover ? 1.0 : 0.8),
            borderRadius: BorderRadius.circular(AgcRadius.xs),
          ),
          child: Text(
            AppLocalizations.of(context)!.inavAddRange,
            style: const TextStyle(
              color: Colors.black,
              fontWeight: FontWeight.w700,
              fontSize: 11,
              height: 1.2,
            ),
          ),
        ),
      ),
    );
  }
}

/// 官方 `td.ranges`（`auxiliary.css:89-93`：margin 10px、`border-bottom: 5px solid white`）。
class _AuxRangesArea extends StatelessWidget {
  final int modeId;
  final List<_IndexedRange> ranges;
  final bool readOnly;
  final void Function(int index) onRemove;
  final void Function(int index, InavModeRange r) onChanged;
  final int channelCount;
  final int Function(InavModeRange) channelValueOf;
  final bool narrow;

  const _AuxRangesArea({
    required this.modeId,
    required this.ranges,
    required this.readOnly,
    required this.onRemove,
    required this.onChanged,
    required this.channelCount,
    required this.channelValueOf,
    required this.narrow,
  });

  @override
  Widget build(BuildContext context) {
    if (ranges.isEmpty) {
      // 官方：没有 range 时 `.ranges` 是空单元格，只保留底部 5px 白边
      return const SizedBox(height: 5);
    }
    return Container(
      margin: EdgeInsets.fromLTRB(narrow ? 6 : 10, narrow ? 6 : 10,
          narrow ? 6 : 10, 0),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Colors.white, width: 5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < ranges.length; i++)
            _AuxRangeRow(
              key: ValueKey('range-${ranges[i].index}'),
              range: ranges[i].range,
              isFirst: i == 0,
              isLast: i == ranges.length - 1,
              readOnly: readOnly,
              channelCount: channelCount,
              channelValue: channelValueOf(ranges[i].range),
              onRemove: () => onRemove(ranges[i].index),
              onChanged: (nr) => onChanged(ranges[i].index, nr),
              narrow: narrow,
            ),
        ],
      ),
    );
  }
}

/// 官方 `div.range`（`auxiliary.css:95-113`）：高 70、`#ececec` 底、
/// 上下各 1px 分隔线（首行去上、末行去下）。
class _AuxRangeRow extends StatelessWidget {
  final InavModeRange range;
  final bool isFirst;
  final bool isLast;
  final bool readOnly;
  final int channelCount;
  final int channelValue;
  final VoidCallback onRemove;
  final ValueChanged<InavModeRange> onChanged;
  final bool narrow;

  const _AuxRangeRow({
    super.key,
    required this.range,
    required this.isFirst,
    required this.isLast,
    required this.readOnly,
    required this.channelCount,
    required this.channelValue,
    required this.onRemove,
    required this.onChanged,
    required this.narrow,
  });

  @override
  Widget build(BuildContext context) {
    final channelInfo = _AuxChannelInfo(
      range: range,
      readOnly: readOnly,
      channelCount: channelCount,
      onChanged: onChanged,
    );

    final slider = InavAuxRangeSlider(
      start: range.start,
      end: range.end,
      channelValue: channelValue >= 0 ? channelValue : null,
      onChanged: readOnly
          ? null
          : (s, e) => onChanged(range.copyWith(start: s, end: e)),
    );

    final body = narrow
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  // 下拉用了 isExpanded，必须给有限宽度（Row 里是松约束）。
                  SizedBox(width: 96, child: channelInfo),
                  const Spacer(),
                  _AuxDeleteButton(onTap: readOnly ? null : onRemove),
                ],
              ),
              const SizedBox(height: 4),
              slider,
            ],
          )
        : Row(
            children: [
              SizedBox(width: 96, child: channelInfo),
              const SizedBox(width: 20),
              Expanded(child: slider),
              const SizedBox(width: 6),
              SizedBox(
                width: 18,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: _AuxDeleteButton(onTap: readOnly ? null : onRemove),
                ),
              ),
            ],
          );

    return Container(
      padding: EdgeInsets.fromLTRB(0, narrow ? 6 : 10, 0, narrow ? 4 : 5),
      decoration: BoxDecoration(
        color: const Color(0xFFECECEC),
        border: Border(
          top: isFirst
              ? BorderSide.none
              : const BorderSide(color: Color(0xFFFFFFFF), width: 1),
          bottom: isLast
              ? BorderSide.none
              : const BorderSide(color: Color(0xFFCCCCCC), width: 1),
        ),
      ),
      child: body,
    );
  }
}

/// 官方 `.channelInfo`（`auxiliary.css:114-120`：min-width 90、居中；`.limits`
/// `padding: 10px 0`）+ `configureRangeTemplate`（`auxiliary.js:155-180`：
/// 首项 `Auto`（值 -1），其后 `CH 5` 起逐项递增）。
class _AuxChannelInfo extends StatelessWidget {
  final InavModeRange range;
  final bool readOnly;
  final int channelCount;
  final ValueChanged<InavModeRange> onChanged;

  const _AuxChannelInfo({
    required this.range,
    required this.readOnly,
    required this.channelCount,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    // 通道数未知（未连接）时至少给出当前值，避免下拉为空。
    final count = channelCount > 0 ? channelCount : range.auxChannelIndex + 1;
    const autoValue = InavModesProvider.autoChannelIndex;
    // 选中「自动」时下拉必须回显 Auto（value=-1），否则 Flutter 会因 value
    // 不在 items 里断言；官方 channelList.val(0) 只是初始默认值（auxiliary.js:168）。
    final dropdownValue = range.auxChannelIndex == autoValue
        ? autoValue
        : (range.auxChannelIndex >= 0 && range.auxChannelIndex < count
            ? range.auxChannelIndex
            : 0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 26,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: const Color(0xFFC0C0C0)),
              borderRadius: BorderRadius.circular(3),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  value: dropdownValue,
                  isDense: true,
                  isExpanded: true,
                  iconSize: 16,
                  style: const TextStyle(
                      fontSize: 11, color: Color(0xFF303030), height: 1.2),
                  items: [
                    DropdownMenuItem<int>(
                      value: autoValue,
                      child: Text(AppText.tr('自动', 'Auto'),
                          style: const TextStyle(fontSize: 11)),
                    ),
                    for (var i = 0; i < count; i++)
                      DropdownMenuItem<int>(
                        value: i,
                        child: Text('CH ${i + 5}',
                            style: const TextStyle(fontSize: 11)),
                      ),
                  ],
                  onChanged: readOnly
                      ? null
                      : (v) {
                          if (v == null) return;
                          if (v == autoValue) {
                            // 官方 auxiliary.js:158-169 的 `Auto`（val=-1）：
                            // 选中后写入 -1，由 provider 的 50ms RC 轮询里
                            // applyAutoSelectChannel()（等价 :479-511）实时把抖动
                            // 最大的 AUX 通道回写到这里。不是空操作。
                            onChanged(range.copyWith(auxChannelIndex: autoValue));
                            return;
                          }
                          onChanged(range.copyWith(auxChannelIndex: v));
                        },
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${AppText.tr('最小', 'Min')}: ${range.start}',
          style: const TextStyle(fontSize: 11, color: Color(0xFF303030)),
        ),
        Text(
          '${AppText.tr('最大', 'Max')}: ${range.end}',
          style: const TextStyle(fontSize: 11, color: Color(0xFF303030)),
        ),
      ],
    );
  }
}

/// 官方 `.delete a`（`auxiliary.css:134-150`）：15×15、`opacity: 0.3`、hover 0.6。
class _AuxDeleteButton extends StatelessWidget {
  final VoidCallback? onTap;
  const _AuxDeleteButton({this.onTap});

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: onTap == null
          ? SystemMouseCursors.basic
          : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null ? 0.12 : 0.35,
          child: const SizedBox(
            width: 15,
            height: 15,
            child: Icon(Icons.close, size: 15, color: Color(0xFF303030)),
          ),
        ),
      ),
    );
  }
}

/// 官方 `div.acroEnabled`（`auxiliary.css:209-233`）：`#828885` 底白字、
/// `.on` 时变 `#37a8db`；宽度取 `#mode-0 .info` 的宽度（130）。
class _AcroBadge extends StatelessWidget {
  final bool available;
  final double width;
  const _AcroBadge({required this.available, required this.width});

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('acro-badge'),
      width: width,
      height: 28,
      alignment: Alignment.center,
      color: available ? const Color(0xFF37A8DB) : const Color(0xFF828885),
      child: const Text(
        'ACRO',
        style: TextStyle(
          color: Colors.white,
          fontSize: AgcType.bodySmall,
          fontWeight: FontWeight.w700,
          height: 1.2,
        ),
      ),
    );
  }
}
