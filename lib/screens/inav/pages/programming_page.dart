import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/inav/inav_programming_models.dart';
import '../../../providers/inav/programming_provider.dart';
import '../widgets/inav_logic_condition_table.dart';
import '../widgets/inav_numeric_cell.dart';
import '../widgets/inav_operand_editor.dart';
import '../widgets/inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

/// 编程页（官方 `tabs/programming.html` + `tabs/programming.js`）。
///
/// 页面结构与官方逐条对应：
/// 1. 顶部两个**子标签**（`subtab__header_label`）：`逻辑条件` / `PID控制器`，
///    当前项是 `#37a8db` 实底白字加粗（`src/css/main.css:2414-2430`）；
/// 2. 子标签下面是 **GVAR 栏**（`.gvar__container`，`programming.css:1-29`）：
///    每个 `GVAR n` 一个 `#37a8db` 方块，标题 1em `#eee`、数值 2em 白色加粗，
///    宽度按 `100/count %` 均分 —— 两个子标签共用这一条，不在各自内容里重复；
/// 3. 内容区两张表，底部固定「保存」条（`toolbar_fixed_bottom`）。
class InavProgrammingPage extends StatefulWidget {
  const InavProgrammingPage({super.key});

  @override
  State<InavProgrammingPage> createState() => _InavProgrammingPageState();
}

class _InavProgrammingPageState extends State<InavProgrammingPage> {
  /// 0 = 逻辑条件，1 = PID 控制器。
  int _subtab = 0;

  /// 缓存 provider：`dispose()` 里再 `context.read` 会抛
  /// 「Looking up a deactivated widget's ancestor is unsafe」，而且
  /// `stopPolling()` 会来不及执行，100ms 状态轮询变成泄漏的定时器。
  InavProgrammingProvider? _p;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _p ??= context.read<InavProgrammingProvider>();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final p = _p ?? context.read<InavProgrammingProvider>();
      _p = p;
      p.load();
    });
  }

  @override
  void dispose() {
    _p?.stopPolling();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Consumer<InavProgrammingProvider>(
      builder: (context, p, _) {
        return InavWebPage(
          title: l10n.inavTabProgramming,
          actions: [
            InavWebOutlinedButton(
              label: l10n.inavRefresh,
              icon: Icons.refresh,
              onPressed: (p.isLoading || p.isSaving) ? null : () => p.load(),
            ),
            const SizedBox(width: 8),
            if (p.isLoading || p.isSaving)
              const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: InavWebColors.accent)),
          ],
          scroll: false,
          contentPadding: EdgeInsets.zero,
          bottomBar: InavWebSaveBar(
            enabled: !p.isLoading && !p.isSaving,
            busy: p.isSaving,
            onSave: () => p.save(),
            label: l10n.inavSave,
          ),
          bottomBarInScroll: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (p.error != null) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                  child: InavWebWarning(text: p.error!),
                ),
              ],
              _SubtabHeader(
                current: _subtab,
                onSelect: (i) => setState(() => _subtab = i),
              ),
              _GvarBanner(status: p.gvarStatus),
              Expanded(
                child: p.isLoading &&
                        p.logicConditions.isEmpty &&
                        p.programmingPids.isEmpty
                    ? const Center(
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: InavWebColors.accent))
                    : SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                        child: _subtab == 0
                            ? InavLogicConditionTable(
                                conditions: p.logicConditions,
                                valueAt: p.logicValueAt,
                                onUpdate: (idx, c) =>
                                    p.updateLogicCondition(idx, c),
                              )
                            : _ProgrammingPidTable(provider: p),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 官方子标签条：`<span class="subtab__header_label">`，当前项加 `--current`
/// （实底 `#37a8db` + 白字 + 加粗，`src/css/main.css:2409-2434`）。
class _SubtabHeader extends StatelessWidget {
  const _SubtabHeader({required this.current, required this.onSelect});

  final int current;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final labels = [
      l10n.inavProgrammingLogicConditions,
      l10n.inavProgrammingPidControllers,
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (var i = 0; i < labels.length; i++)
            GestureDetector(
              onTap: () => onSelect(i),
              child: Container(
                constraints: const BoxConstraints(minWidth: 126),
                height: 27,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                alignment: Alignment.center,
                color: i == current
                    ? InavWebColors.brandBlue
                    : const Color(0xFFEEEEEE),
                child: Text(
                  labels[i],
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight:
                        i == current ? FontWeight.w700 : FontWeight.w400,
                    color: i == current
                        ? Colors.white
                        : InavWebColors.textPrimary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 官方 `.gvar__container`：每个 GVAR 一个色块，宽度均分。
///
/// 官方 `js/globalVariablesStatus.js:31-48` 按**应答条数**生成格子并
/// `width: 100/count %`，所以这里是「有多少条画多少条」——原来是写死最多 8 个、
/// 单行 `Row` 排开，390 宽必炸（8 个 × 约 90px）。
class _GvarBanner extends StatelessWidget {
  const _GvarBanner({required this.status});

  final InavGvarStatus status;

  static const double _minItemWidth = 92;
  static const double _gap = 8;

  @override
  Widget build(BuildContext context) {
    final values = status.values;
    if (values.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
      child: LayoutBuilder(
        builder: (context, c) {
          final n = values.length;
          final avail = c.maxWidth.isFinite ? c.maxWidth : 600.0;
          final perRow = math.max(
              1, math.min(n, ((avail + _gap) / (_minItemWidth + _gap)).floor()));
          final itemWidth = (avail - _gap * (perRow - 1)) / perRow;
          return Wrap(
            spacing: _gap,
            runSpacing: _gap,
            children: [
              for (var i = 0; i < n; i++)
                SizedBox(
                  width: itemWidth,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 8),
                    color: InavWebColors.brandBlue,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('GVAR $i',
                            style: const TextStyle(
                                fontSize: AgcType.bodySmall, color: Color(0xFFEEEEEE))),
                        Text('${values[i]}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: Colors.white)),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// 编程 PID 表（官方 `tabs/programming.html:38-56` + `js/programmingPid.js`）。
///
/// 与逻辑条件表共用操作数编辑器：设定点 / 测量方式都是
/// 「类型下拉 + 取值控件」（`programmingPid.js:175-215` 直接复用
/// `GUI.renderOperandValue`），四个增益是
/// `<input type=number step=1 min=0 max=32767>`（`:144-154`）。
class _ProgrammingPidTable extends StatelessWidget {
  const _ProgrammingPidTable({required this.provider});

  final InavProgrammingProvider provider;

  static const double wIndex = 44;
  static const double wEnabled = 56;
  static const double wOperand = 184;
  static const double wGain = 70;
  static const double wOutput = 56;

  static const double minTotalWidth =
      wIndex + wEnabled + wOperand * 2 + wGain * 4 + wOutput;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final pids = provider.programmingPids;
    final status = provider.programmingPidStatus;
    if (pids.isEmpty) {
      return Text(l10n.inavNoProgrammablePids,
          style: const TextStyle(
              color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall));
    }

    return LayoutBuilder(
      builder: (context, c) {
        final available = c.maxWidth.isFinite ? c.maxWidth : minTotalWidth;
        final total = math.max(available, minTotalWidth);
        final extra = total - minTotalWidth;
        // 多出来的宽度分给两个操作数列，其余列保持官方定宽。
        final widths = <double>[
          wIndex,
          wEnabled,
          wOperand + extra / 2,
          wOperand + extra / 2,
          wGain,
          wGain,
          wGain,
          wGain,
          wOutput,
        ];

        final headers = <String>[
          l10n.inavPidId,
          l10n.inavProgPidEnabled,
          l10n.inavPidSetpoint,
          l10n.inavProgPidMeasurement,
          l10n.inavProgGainP,
          l10n.inavProgGainI,
          l10n.inavProgGainD,
          l10n.inavProgGainFF,
          l10n.inavPidOutput,
        ];

        final table = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              for (var i = 0; i < headers.length; i++)
                SizedBox(
                  width: widths[i],
                  child: Container(
                    height: 34,
                    color: const Color(0xFF828885),
                    alignment: Alignment.center,
                    child: Text(headers[i],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: AgcType.bodySmall,
                            fontWeight: FontWeight.w600)),
                  ),
                ),
            ]),
            for (var i = 0; i < pids.length; i++)
              _row(
                context,
                i,
                pids[i],
                widths,
                output: i < status.length ? status[i] : 0,
              ),
          ],
        );

        if (total <= available) return table;
        return InavHScroll(child: SizedBox(width: total, child: table));
      },
    );
  }

  Widget _row(
    BuildContext context,
    int idx,
    InavProgrammingPid p,
    List<double> widths, {
    required int output,
  }) {
    final bg = idx.isEven ? const Color(0xFFFFFFFF) : const Color(0xFFEBE7E7);
    Widget cell(double w, Widget child) => Container(
          width: w,
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: bg,
            border: Border(
              bottom: BorderSide(
                  color: InavWebColors.panelBorder.withValues(alpha: 0.6),
                  width: 0.6),
            ),
          ),
          alignment: Alignment.center,
          child: child);

    void update(InavProgrammingPid next) =>
        provider.updateProgrammingPid(idx, next);

    return Row(
      children: [
        cell(wIndex, Text('$idx', style: const TextStyle(fontSize: AgcType.bodySmall))),
        cell(
          wEnabled,
          Checkbox(
            value: p.enabled,
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            onChanged: (v) => update(p.copyWith(enabled: v ?? false)),
          ),
        ),
        cell(
          widths[2],
          InavOperandEditor(
            fieldKeyPrefix: 'progpid-sp-$idx',
            type: p.setpointType,
            value: p.setpointValue,
            onTypeChanged: (t, def) =>
                update(p.copyWith(setpointType: t, setpointValue: def)),
            onValueChanged: (v) => update(p.copyWith(setpointValue: v)),
          ),
        ),
        cell(
          widths[3],
          InavOperandEditor(
            fieldKeyPrefix: 'progpid-mv-$idx',
            type: p.measurementType,
            value: p.measurementValue,
            onTypeChanged: (t, def) =>
                update(p.copyWith(measurementType: t, measurementValue: def)),
            onValueChanged: (v) => update(p.copyWith(measurementValue: v)),
          ),
        ),
        cell(
          widths[4],
          InavNumericCell(
            key: ValueKey('progpid-p-$idx'),
            value: p.gainP.toDouble(),
            min: 0,
            max: 32767,
            width: double.infinity,
            onChanged: (v) => update(p.copyWith(gainP: v.round())),
          ),
        ),
        cell(
          widths[5],
          InavNumericCell(
            key: ValueKey('progpid-i-$idx'),
            value: p.gainI.toDouble(),
            min: 0,
            max: 32767,
            width: double.infinity,
            onChanged: (v) => update(p.copyWith(gainI: v.round())),
          ),
        ),
        cell(
          widths[6],
          InavNumericCell(
            key: ValueKey('progpid-d-$idx'),
            value: p.gainD.toDouble(),
            min: 0,
            max: 32767,
            width: double.infinity,
            onChanged: (v) => update(p.copyWith(gainD: v.round())),
          ),
        ),
        cell(
          widths[7],
          InavNumericCell(
            key: ValueKey('progpid-ff-$idx'),
            value: p.gainFF.toDouble(),
            min: 0,
            max: 32767,
            width: double.infinity,
            onChanged: (v) => update(p.copyWith(gainFF: v.round())),
          ),
        ),
        cell(
          widths[8],
          Text('$output',
              style: const TextStyle(
                  fontSize: AgcType.bodySmall, color: InavWebColors.textSecondary)),
        ),
      ],
    );
  }
}
