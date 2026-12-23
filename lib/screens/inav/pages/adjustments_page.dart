import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/inav/inav_adjustment_models.dart';
import '../../../providers/inav/adjustments_provider.dart';
import '../../../providers/inav_capabilities_provider.dart';
import '../widgets/inav_aux_range_slider.dart';
import '../widgets/inav_web_widgets.dart';
import '../../../config/app_theme.dart';
import '../../../utils/app_text.dart';
import '../../../theme/agc_tokens.dart';

String _adjText(BuildContext context, {required String zh, required String en}) {
  final isZh =
      Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');
  return isZh ? zh : en;
}

/// 官方调整功能的完整清单与分组。
///
/// 依据 `tabs/adjustments.html:66-131`：`<option value="N">` 的 61 个 id，
/// 以及四个 `<optgroup>`（`adjustmentsGroupRates` / `PIDTuning` /
/// `NavigationFlight` / `Misc`）。顺序与官方 HTML 完全一致，方便逐项比对。
class _AdjOption {
  final int id;
  final String zh;
  final String en;
  const _AdjOption(this.id, this.zh, this.en);
}

class _AdjGroup {
  final String zh;
  final String en;
  final List<_AdjOption> options;
  const _AdjGroup(this.zh, this.en, this.options);
}

const List<_AdjGroup> _adjGroups = [
  _AdjGroup('', '', [
    _AdjOption(0, '不调整', 'No changes'),
  ]),
  _AdjGroup('速率与 Expo', 'Rates & Expo', [
    _AdjOption(1, 'RC 比率调整', 'RC Rate Adjustment'),
    _AdjOption(2, 'RC Expo 调整', 'RC Expo Adjustment'),
    _AdjOption(25, 'RC 偏航 Expo 调整', 'RC Yaw Expo Adjustment'),
    _AdjOption(3, '油门 Expo 调整', 'Throttle Expo Adjustment'),
    _AdjOption(4, '俯仰和横滚速率调整', 'Pitch & Roll Rate Adjustment'),
    _AdjOption(23, '俯仰速率', 'Pitch Rate'),
    _AdjOption(24, '横滚速率', 'Roll Rate'),
    _AdjOption(5, '偏航速率调整', 'Yaw Rate Adjustment'),
    _AdjOption(28, '手动俯仰和横滚速率调整', 'Manual Pitch & Roll Rate Adjustment'),
    _AdjOption(30, '手动俯仰速率调整', 'Manual Pitch Rate Adjustment'),
    _AdjOption(29, '手动横滚速率调整', 'Manual Roll Rate Adjustment'),
    _AdjOption(31, '手动偏航速率调整', 'Manual Yaw Rate Adjustment'),
    _AdjOption(26, '手动 RC Expo 调整', 'Manual RC Expo Adjustment'),
    _AdjOption(27, '手动 RC 偏航 Expo 调整', 'Manual RC Yaw Expo Adjustment'),
  ]),
  _AdjGroup('PID 调参', 'PID Tuning', [
    _AdjOption(6, '俯仰和横滚 P 调整', 'Pitch & Roll P Adjustment'),
    _AdjOption(7, '俯仰和横滚 I 调整', 'Pitch & Roll I Adjustment'),
    _AdjOption(8, '俯仰和横滚 D', 'Pitch & Roll D'),
    _AdjOption(9, '俯仰和横滚 CD/FF 调整', 'Pitch & Roll CD/FF Adjustment'),
    _AdjOption(10, '俯仰 P 调整', 'Pitch P Adjustment'),
    _AdjOption(11, '俯仰 I 调整', 'Pitch I Adjustment'),
    _AdjOption(12, '俯仰 D 调整', 'Pitch D Adjustment'),
    _AdjOption(13, '俯仰 CD/FF 调整', 'Pitch CD/FF Adjustment'),
    _AdjOption(14, '横滚 P 调整', 'Roll P Adjustment'),
    _AdjOption(15, '横滚 I 调整', 'Roll I Adjustment'),
    _AdjOption(16, '横滚 D 调整', 'Roll D Adjustment'),
    _AdjOption(17, '横滚 CD/FF 调整', 'Roll CD/FF Adjustment'),
    _AdjOption(18, '偏航 P 调整', 'Yaw P Adjustment'),
    _AdjOption(19, '偏航 I 调整', 'Yaw I Adjustment'),
    _AdjOption(20, '偏航 D 调整', 'Yaw D Adjustment'),
    _AdjOption(21, '偏航 CD/FF 调整', 'Yaw CD/FF Adjustment'),
    _AdjOption(54, '推力 PID 衰减（TPA）调整', 'Thrust PID Attenuation (TPA) Adjustment'),
    _AdjOption(55, 'TPA 断点调整', 'TPA Breakpoint Adjustment'),
    _AdjOption(57, '固定翼 TPA 时间常数', 'Fixed Wing TPA Time Constant'),
  ]),
  _AdjGroup('导航与飞行', 'Navigation and Flight', [
    _AdjOption(34, '机体横滚校准调整', 'Board Roll Alignment Adjustment'),
    _AdjOption(35, '机体俯仰校准调整', 'Board Pitch Alignment Adjustment'),
    _AdjOption(58, '固定翼水平微调', 'Fixed Wing Level Trim'),
    _AdjOption(32, '导航固定翼巡航油门调整', 'Navigation FW Cruise Throttle Adjustment'),
    _AdjOption(33, '导航固定翼俯仰-油门调整', 'Navigation FW Pitch To Throttle Adjustment'),
    _AdjOption(52, '固定翼最小油门下俯仰角调整', 'FW min thr down pitch angle Adjustment'),
    _AdjOption(56, '控制平滑度调整', 'Control Smoothness Adjustment'),
    _AdjOption(36, '自稳 P 调整', 'Level P Adjustment'),
    _AdjOption(37, '自稳 I 调整', 'Level I Adjustment'),
    _AdjOption(38, '自稳 D 调整', 'Level D Adjustment'),
    _AdjOption(39, '位置 XY P 调整', 'Pos XY P Adjustment'),
    _AdjOption(40, '位置 XY I 调整', 'Pos XY I Adjustment'),
    _AdjOption(41, '位置 XY D 调整', 'Pos XY D Adjustment'),
    _AdjOption(42, '位置 Z P 调整', 'Pos Z P Adjustment'),
    _AdjOption(43, '位置 Z I 调整', 'Pos Z I Adjustment'),
    _AdjOption(44, '位置 Z D 调整', 'Pos Z D Adjustment'),
    _AdjOption(45, '航向 P 调整', 'Heading P Adjustment'),
    _AdjOption(46, '速度 XY P 调整', 'Vel XY P Adjustment'),
    _AdjOption(47, '速度 XY I 调整', 'Vel XY I Adjustment'),
    _AdjOption(48, '速度 XY D 调整', 'Vel XY D Adjustment'),
    _AdjOption(49, '速度 Z P 调整', 'Vel Z P Adjustment'),
    _AdjOption(50, '速度 Z I 调整', 'Vel Z I Adjustment'),
    _AdjOption(51, '速度 Z D 调整', 'Vel Z D Adjustment'),
    _AdjOption(60, '固定翼高度控制响应调整', 'Fixed Wing Alt Control Response Adjustment'),
  ]),
  _AdjGroup('杂项', 'Misc', [
    _AdjOption(53, '图传功率等级调整', 'VTX power level Adjustment'),
    _AdjOption(59, '多任务索引调整', 'Multi Mission Index Adjustment'),
  ]),
];

/// 官方 `adjustmentsFunction*` 的 id → (zh, en)，由 [_adjGroups] 摊平得到。
final Map<int, _AdjOption> _adjOptionById = {
  for (final g in _adjGroups)
    for (final o in g.options) o.id: o,
};

/// 官方 `<optgroup>` 标题在 `DropdownButton` 里没有原生支持，
/// 用 `enabled: false` 的伪选项占位（值为负数，永不与真实 id 相撞）。
int _adjHeaderValue(int index) => -1000 - index;

/// 表格最小可用宽度：低于此值改为横向滚动，保证 6 列控件不被压扁。
const double _kAdjustmentsTableMinWidth = 1020;

class InavAdjustmentsPage extends StatefulWidget {
  const InavAdjustmentsPage({super.key});

  @override
  State<InavAdjustmentsPage> createState() => _InavAdjustmentsPageState();
}

class _InavAdjustmentsPageState extends State<InavAdjustmentsPage> {
  /// 延迟一帧再构建表格，避免首帧对未完成 layout 的 viewport 做 hit-test 导致
  /// "Cannot hit test a render box that has never been laid out"（_RenderDeferredLayoutBox）
  bool _tableBuiltAfterLayout = false;

  late final InavAdjustmentsProvider _provider;

  @override
  void initState() {
    super.initState();
    // dispose 时不能再 context.read（祖先已 deactivate），这里先存引用。
    _provider = context.read<InavAdjustmentsProvider>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _provider.load();
      if (mounted) setState(() => _tableBuiltAfterLayout = true);
    });
  }

  @override
  void dispose() {
    // 页面离开就停 50ms 轮询（官方 adjustmentsTab.cleanup 会 interval.remove）。
    _provider.stopLive();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cap =
        context.watch<InavCapabilitiesProvider>().stateOf('adjustments');
    final readOnly = cap.isReadOnly;

    return Consumer<InavAdjustmentsProvider>(
      builder: (context, p, _) {
        return InavWebPage(
          title: AppLocalizations.of(context)!.inavAdjustmentsTitle,
          scroll: false,
          actions: [
            InavWebOutlinedButton(
              label: AppLocalizations.of(context)!.inavRefresh,
              icon: Icons.refresh,
              onPressed: p.isLoading ? null : () => p.load(),
            ),
          ],
          bottomBar: InavWebSaveBar(
            enabled: !readOnly && !p.isLoading,
            busy: p.isLoading,
            onSave: () => p.save(),
          ),
          bottomBarInScroll: true,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (readOnly) ...[
                  const SizedBox(height: 6),
                  InavWebWarning(text: '${AppText.ui('只读：')}${cap.reason}'),
                ],
                if (p.error != null) ...[
                  const SizedBox(height: 6),
                  InavWebInfoBlock(text: p.error!),
                ],
                // 官方顶部 `div.note.spacebottom`（`adjustments.html:4-13`）：
                // 一段总说明 + “Examples” + 两条示例，此前我方只有一句 intro。
                const _AdjustmentsHelpNote(),
                const SizedBox(height: 8),
                if (p.isLoading && p.ranges.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 48),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_adjText(context, zh: AppText.tr('加载中...', 'Loading...'), en: 'Loading...'),
                              style: const TextStyle(
                                  color: InavWebColors.textSecondary,
                                  fontSize: 13)),
                          const SizedBox(height: 8),
                          const CircularProgressIndicator(
                              strokeWidth: 2, color: InavWebColors.accent),
                        ],
                      ),
                    ),
                  )
                else if (p.ranges.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 48),
                    child: Center(
                      child: Text(
                        AppLocalizations.of(context)!.inavAdjustmentsNoDataHint,
                        style: const TextStyle(
                            color: InavWebColors.textSecondary, fontSize: 13),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                else if (!_tableBuiltAfterLayout)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 32),
                    child: Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: InavWebColors.accent),
                      ),
                    ),
                  )
                else
                  // 注意：_AdjustmentsTable 内部用的是 Row + Expanded（表格列），
                  // 绝不能直接塞进横向 SingleChildScrollView —— 横向 viewport 给的宽度
                  // 是无穷大，Expanded 会抛
                  // "RenderFlex children have non-zero flex but incoming width constraints are unbounded"，
                  // 整个内容区随之未完成布局，页面表现为纯空白（且随后 hit-test 会再抛
                  // "Cannot hit test a render box that has never been laid out"）。
                  // 必须像 ports_page 那样先用 LayoutBuilder 判断是否放得下，放不下再给固定宽度。
                  LayoutBuilder(
                    builder: (context, c) {
                      final table = RepaintBoundary(
                        child: _AdjustmentsTable(
                          ranges: p.ranges,
                          auxChannelCount: p.auxChannelCount,
                          readOnly: readOnly,
                          channelValueOf: p.channelValueOf,
                          onChanged: (index, r) => p.updateRange(index, r),
                        ),
                      );
                      if (c.maxWidth >= _kAdjustmentsTableMinWidth) return table;
                      return InavHScroll(
                        child: SizedBox(
                            width: _kAdjustmentsTableMinWidth, child: table),
                      );
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 官方顶部说明块：`adjustmentsHelp` + “Examples” + `adjustmentExample1/2`。
class _AdjustmentsHelpNote extends StatelessWidget {
  const _AdjustmentsHelpNote();

  @override
  Widget build(BuildContext context) {
    String t(String zh, String en) => _adjText(context, zh: zh, en: en);
    const body = TextStyle(
        color: InavWebColors.textPrimary, fontSize: AgcType.bodySmall, height: 1.45);
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: InavWebColors.infoBg,
        border: Border.all(color: InavWebColors.panelBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            t(
              '配置调整开关。详见手册中的「飞行中调整」章节。调整功能所做的更改不会自动保存。共有 4 个槽位，每个用于同时调整的开关都需要独占一个槽位。',
              "Configure adjustment switches. See the 'in-flight adjustments' section of the manual for details. The changes that adjustment functions make are not saved automatically. There are 4 slots. Each switch used to concurrently make adjustments requires exclusive use of a slot.",
            ),
            style: body,
          ),
          const SizedBox(height: 8),
          Text(t('示例', 'Examples'),
              style: body.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          _bullet(
            context,
            zh: '使用槽位 1 与 CH5 上的三段开关在「俯仰/横滚 P、I、D」之间切换，再用 CH6 上的三段开关上下拨动来增大或减小数值。',
            en: 'Use Slot 1 and a 3POS switch on CH5 to select between Pitch/Roll P, I and D and another 3POS switch on CH6 to increase or decrease the value when held up or down.',
            style: body,
          ),
          _bullet(
            context,
            zh: '使用槽位 2 与 CH8 上的三段开关，通过同一通道上的同一个三段开关来启用速率档位选择。',
            en: 'Use Slot 2 and a 3POS switch on CH8 to select enable Rate Profile Selection via the same 3POS switch on the same channel.',
            style: body,
          ),
        ],
      ),
    );
  }

  Widget _bullet(BuildContext context,
      {required String zh, required String en, required TextStyle style}) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, top: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('• ', style: style),
          Expanded(child: Text(_adjText(context, zh: zh, en: en), style: style)),
        ],
      ),
    );
  }
}

class _AdjustmentsTable extends StatelessWidget {
  final List<InavAdjustmentRange> ranges;
  final int auxChannelCount;
  final bool readOnly;
  final int Function(InavAdjustmentRange) channelValueOf;
  final void Function(int index, InavAdjustmentRange r) onChanged;

  const _AdjustmentsTable({
    required this.ranges,
    required this.auxChannelCount,
    required this.readOnly,
    required this.channelValueOf,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    // 官方表头是「If enabled / when channel / is in range / then apply /
    // using slot / via channel」这种连读句式（`adjustments.html:15-29`）。
    final columns = [
      _adjText(context, zh: AppText.tr('若启用', 'If enabled'), en: 'If enabled'),
      _adjText(context, zh: AppText.tr('当通道', 'when channel'), en: 'when channel'),
      _adjText(context, zh: AppText.tr('处于范围', 'is in range'), en: 'is in range'),
      _adjText(context, zh: AppText.tr('则应用', 'then apply'), en: 'then apply'),
      _adjText(context, zh: AppText.tr('使用槽位', 'using slot'), en: 'using slot'),
      _adjText(context, zh: AppText.tr('经由通道', 'via channel'), en: 'via channel'),
    ];
    final rows = <List<Widget>>[];
    final channelCount = auxChannelCount < 1 ? 4 : auxChannelCount;
    final channelOptions = List.generate(channelCount, (i) => i + 5);

    for (var i = 0; i < ranges.length; i++) {
      final r = ranges[i];
      final enabled = r.isEnabled;
      final channelValue = channelValueOf(r);
      rows.add([
        Checkbox(
          value: enabled,
          onChanged: readOnly
              ? null
              : (v) {
                  if (v == true) {
                    onChanged(i, r.copyWith(start: 1300, end: 1700));
                  } else {
                    onChanged(i, r.copyWith(start: 900, end: 900));
                  }
                },
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        DropdownButton<int>(
          value: r.auxChannelIndex.clamp(0, channelCount - 1),
          dropdownColor: AppTheme.dropdownMenuBackground(context),
          isExpanded: true,
          isDense: true,
          underline: const SizedBox(),
          items: channelOptions
              .map(
                  (ch) => DropdownMenuItem(
                      value: ch - 5,
                      child: Text(_adjText(context, zh: AppText.tr('通道$ch', 'Channel $ch'), en: 'CH$ch'))))
              .toList(),
          onChanged: readOnly || !enabled
              ? null
              : (v) => v != null
                  ? onChanged(i, r.copyWith(auxChannelIndex: v))
                  : null,
        ),
        // 官方 `channel-slider` 上下各有一行 `Min: / Max:`（`adjustments.html:52-59`）。
        SizedBox(
          width: 200,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                      '${_adjText(context, zh: AppText.tr('最小', 'Min'), en: 'Min')}: ${r.start}',
                      style: const TextStyle(
                          fontSize: 11, color: InavWebColors.textSecondary)),
                  const Spacer(),
                  Text(
                      '${_adjText(context, zh: AppText.tr('最大', 'Max'), en: 'Max')}: ${r.end}',
                      style: const TextStyle(
                          fontSize: 11, color: InavWebColors.textSecondary)),
                ],
              ),
              // 官方 `adjustments.html:62-64` 的 `div.channel-slider` 内含
              // `.marker`；`adjustments.js:234-250` 的 update_marker 把当前
              // AUX 通道 PWM clamp 到 900~2100 后画成游标。noUiSlider 配置
              // （`adjustments.js:109-125`：step 25 / margin 50 / connect /
              // 同 9 个 pips）与 auxiliary 页完全一致，故复用已实现 marker 的
              // InavAuxRangeSlider（见 modes_page.dart 同款用法）。
              InavAuxRangeSlider(
                start: r.start,
                end: r.end,
                channelValue: channelValue >= 0 ? channelValue : null,
                onChanged: readOnly || !enabled
                    ? null
                    : (s, e) => onChanged(i, r.copyWith(start: s, end: e)),
              ),
            ],
          ),
        ),
        // 官方 61 个功能分四组（`<optgroup>`），这里用不可选的分组标题行还原。
        DropdownButton<int>(
          value: _adjOptionById.containsKey(r.adjustmentFunction)
              ? r.adjustmentFunction
              : 0,
          dropdownColor: AppTheme.dropdownMenuBackground(context),
          isExpanded: true,
          isDense: true,
          underline: const SizedBox(),
          items: _functionDropdownItems(context),
          onChanged: readOnly || !enabled
              ? null
              : (v) => v != null && v >= 0
                  ? onChanged(i, r.copyWith(adjustmentFunction: v))
                  : null,
        ),
        DropdownButton<int>(
          value: r.slotIndex.clamp(0, 3),
          dropdownColor: AppTheme.dropdownMenuBackground(context),
          isExpanded: true,
          isDense: true,
          underline: const SizedBox(),
          // 官方 `adjustmentsSlot0..3` 的显示文本是 Slot 1..4（值 0..3）。
          items: [0, 1, 2, 3]
              .map((s) => DropdownMenuItem(
                  value: s,
                  child: Text(_adjText(context,
                      zh: '槽位 ${s + 1}', en: 'Slot ${s + 1}'))))
              .toList(),
          onChanged: readOnly || !enabled
              ? null
              : (v) =>
                  v != null ? onChanged(i, r.copyWith(slotIndex: v)) : null,
        ),
        DropdownButton<int>(
          value: r.auxSwitchChannelIndex.clamp(0, channelCount - 1),
          dropdownColor: AppTheme.dropdownMenuBackground(context),
          isExpanded: true,
          isDense: true,
          underline: const SizedBox(),
          items: channelOptions
              .map(
                  (ch) => DropdownMenuItem(
                      value: ch - 5,
                      child: Text(_adjText(context, zh: AppText.tr('通道$ch', 'Channel $ch'), en: 'CH$ch'))))
              .toList(),
          onChanged: readOnly || !enabled
              ? null
              : (v) => v != null
                  ? onChanged(i, r.copyWith(auxSwitchChannelIndex: v))
                  : null,
        ),
      ]);
    }

    if (rows.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Text(_adjText(context, zh: AppText.tr('无调整数据', 'No tuning data'), en: 'No adjustment data'),
            style: const TextStyle(color: InavWebColors.textSecondary)),
      );
    }

    return InavWebTable(
      columns: columns,
      rows: rows,
      columnFlex: const [0.6, 0.9, 1.6, 2.0, 0.7, 0.9],
    );
  }

  /// 61 个功能 + 4 个分组标题，顺序与官方 HTML 完全一致。
  List<DropdownMenuItem<int>> _functionDropdownItems(BuildContext context) {
    final items = <DropdownMenuItem<int>>[];
    for (var gi = 0; gi < _adjGroups.length; gi++) {
      final g = _adjGroups[gi];
      if (g.options.isEmpty) continue;
      if (gi > 0) {
        items.add(DropdownMenuItem<int>(
          value: _adjHeaderValue(gi),
          enabled: false,
          child: Text(
            _adjText(context, zh: g.zh, en: g.en),
            style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: InavWebColors.textSecondary),
          ),
        ));
      }
      for (final o in g.options) {
        items.add(DropdownMenuItem<int>(
          value: o.id,
          child: Text(_adjText(context, zh: o.zh, en: o.en),
              overflow: TextOverflow.ellipsis),
        ));
      }
    }
    return items;
  }
}
