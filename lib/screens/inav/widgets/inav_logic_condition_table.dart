import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/inav/inav_logic_condition_meta.dart';
import '../../../models/inav/inav_mixer_models.dart';
import 'inav_logic_condition_select.dart';
import 'inav_numeric_cell.dart';
import 'inav_operand_editor.dart';
import 'inav_web_metrics.dart';
import 'inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

/// 逻辑条件表（官方 `tabs/programming.html:20-35` 的 `.logic__table`，
/// 混控页的 LC 弹窗 `tabs/mixer.html:179-194` 是同一张表）。
///
/// 列顺序与宽度全按官方 `<th style="width: …">`：
/// `#(50) 启用(80) 激活(145) 操作(120) A(auto) B(auto) 标志(40) 状态(50)`，
/// 其中 `.logic_cell__activator { width:145px }`（`src/css/tabs/programming.css:32-34`）。
///
/// 三处「控件在但行为错」的官方事实，本轮按原码修正：
/// 1. **激活器是逻辑条件下拉**，不是数字框 —— `logicCondition.js:219-234`
///    `renderActivator()` 调 `GUI.renderLogicConditionSelect(..., withAlways=true,
///    onlyEnabled=true)`，且**只在行启用时**渲染，禁用行整格为空；
/// 2. **操作符下拉按 `operandType` 分组**，optgroup 文字是 `** <operandType> **`
///    （`logicCondition.js:293-312`）；
/// 3. **状态列不是「真/假」文字**：布尔操作符画 12px 圆点（真=#37A8DB 实心），
///    `raw` 操作符直接印数值（`logicCondition.js:176-211`、`src/css/logic.css:53-67`）。
class InavLogicConditionTable extends StatelessWidget {
  const InavLogicConditionTable({
    super.key,
    required this.conditions,
    required this.onUpdate,
    this.valueAt,
    this.emptyText,
    this.editableFlags = true,
    this.showStatus = true,
  });

  final List<InavLogicCondition> conditions;
  final void Function(int index, InavLogicCondition condition) onUpdate;

  /// 实时状态（每 100ms 刷新）。为 null 时状态列留空。
  final int? Function(int index)? valueAt;
  final String? emptyText;

  /// 官方 flags 列没有控件（`logicCondition.js:245` 只建 `<td>`，从不填内容），
  /// 这里保留一个数字框当作额外能力，见 `docs/inav_deferred.md` D-33。
  final bool editableFlags;

  /// 是否画「状态」列。两处都开着：编程页 100ms 轮询（`programming.js:71`）、
  /// 混控页 LC 弹窗 350ms 轮询（`mixer.js:1062`）。没有 `valueAt` 时格子留空。
  final bool showStatus;

  static const double wIndex = 50;
  static const double wEnabled = 56;
  static const double wActivator = 145;
  static const double wOperation = 128;
  static const double wFlags = 56;
  static const double wStatus = 46;
  static const double minOperand = 150;

  static const double rowHeight = 36;

  static double get minTotalWidth =>
      wIndex +
      wEnabled +
      wActivator +
      wOperation +
      wFlags +
      wStatus +
      minOperand * 2;

  /// 不画状态列时的最小宽度（少 `wStatus`）。
  double get _effectiveMinWidth =>
      minTotalWidth - (showStatus ? 0 : wStatus);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (conditions.isEmpty) {
      return Text(emptyText ?? l10n.inavNoLogicConditions,
          style: const TextStyle(
              color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall));
    }

    return LayoutBuilder(
      builder: (context, c) {
        final available =
            c.maxWidth.isFinite ? c.maxWidth : _effectiveMinWidth;
        final total = math.max(available, _effectiveMinWidth);
        final operandW = (total -
                (wIndex +
                    wEnabled +
                    wActivator +
                    wOperation +
                    wFlags +
                    (showStatus ? wStatus : 0))) /
            2;
        final widths = <double>[
          wIndex,
          wEnabled,
          wActivator,
          wOperation,
          operandW,
          operandW,
          wFlags,
          if (showStatus) wStatus,
        ];

        final table = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _headerRow(l10n, widths),
            for (var i = 0; i < conditions.length; i++)
              _row(context, i, conditions[i], widths),
          ],
        );

        if (total <= available) return table;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(width: total, child: table),
        );
      },
    );
  }

  Widget _headerRow(AppLocalizations l10n, List<double> widths) {
    final titles = <String>[
      l10n.inavLogicId,
      l10n.inavLogicEnabled,
      l10n.inavLogicActivator,
      l10n.inavLogicOp,
      l10n.inavLogicOperandA,
      l10n.inavLogicOperandB,
      l10n.inavLogicFlags,
      if (showStatus) l10n.inavLogicStatus,
    ];
    return Row(
      children: [
        for (var i = 0; i < titles.length; i++)
          SizedBox(
            width: widths[i],
            child: Container(
              height: InavWebMetrics.titleBarHeight,
              // 官方 `.mixer-table thead tr { background-color:#828885; color:#FFF }`
              color: const Color(0xFF828885),
              alignment: Alignment.center,
              child: Text(titles[i],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: AgcType.bodySmall,
                      fontWeight: FontWeight.w600)),
            ),
          ),
      ],
    );
  }

  Widget _row(
      BuildContext context, int idx, InavLogicCondition c, List<double> widths) {
    final bg = idx.isEven ? const Color(0xFFFFFFFF) : const Color(0xFFEBE7E7);
    Widget cell(double w, Widget child) => Container(
          width: w,
          height: rowHeight,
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

    final op = inavLogicOperatorById(c.operation);
    final output = op?.output ?? InavLogicOutput.none;

    return Row(
      children: [
        cell(wIndex, Text('$idx', style: const TextStyle(fontSize: AgcType.bodySmall))),
        cell(
          wEnabled,
          Checkbox(
            value: c.enabled,
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            onChanged: (v) => onUpdate(idx, c.copyWith(enabled: v ?? false)),
          ),
        ),
        // 官方：禁用行不渲染激活器（`renderActivator` 的 else 分支 `$e.html("")`）。
        cell(
          wActivator,
          c.enabled
              ? InavLogicConditionSelect(
                  fieldKey: ValueKey('prog-activator-$idx'),
                  width: wActivator - 8,
                  value: c.activatorId,
                  conditions: conditions,
                  onChanged: (v) =>
                      onUpdate(idx, c.copyWith(activatorId: v)),
                )
              : const SizedBox.shrink(),
        ),
        cell(
          wOperation,
          DropdownButtonFormField<int>(
            key: ValueKey('prog-operation-$idx'),
            value: op != null ? c.operation : 0,
            isExpanded: true,
            dropdownColor: AppTheme.dropdownMenuBackground(context),
            decoration: _denseDecor(),
            items: operatorItems(),
            onChanged: (v) {
              if (v == null || v < 0) return;
              // 官方 `onOperatorChange`（`logicCondition.js:91-102`）：
              // 换操作符时两个操作数的类型与值全部清 0。
              onUpdate(
                idx,
                c.copyWith(
                  operation: v,
                  operandAType: 0,
                  operandAValue: 0,
                  operandBType: 0,
                  operandBValue: 0,
                ),
              );
            },
          ),
        ),
        cell(
          widths[4],
          InavOperandEditor(
            fieldKeyPrefix: 'prog-a-$idx',
            type: c.operandAType,
            value: c.operandAValue,
            enabled: op?.hasOperandA ?? true,
            onTypeChanged: (t, def) => onUpdate(
                idx, c.copyWith(operandAType: t, operandAValue: def)),
            onValueChanged: (v) =>
                onUpdate(idx, c.copyWith(operandAValue: v)),
          ),
        ),
        cell(
          widths[5],
          InavOperandEditor(
            fieldKeyPrefix: 'prog-b-$idx',
            type: c.operandBType,
            value: c.operandBValue,
            enabled: op?.hasOperandB ?? true,
            onTypeChanged: (t, def) => onUpdate(
                idx, c.copyWith(operandBType: t, operandBValue: def)),
            onValueChanged: (v) =>
                onUpdate(idx, c.copyWith(operandBValue: v)),
          ),
        ),
        cell(
          wFlags,
          editableFlags
              ? InavNumericCell(
                  key: ValueKey('prog-flags-$idx'),
                  value: c.flags.toDouble(),
                  min: -128,
                  max: 127,
                  width: double.infinity,
                  onChanged: (v) =>
                      onUpdate(idx, c.copyWith(flags: v.round())),
                )
              : const SizedBox.shrink(),
        ),
        if (showStatus)
          cell(
            wStatus,
            InavLogicStatusCell(
              enabled: c.enabled,
              output: output,
              value: valueAt?.call(idx),
            ),
          ),
      ],
    );
  }

  /// 官方 optgroup：`** <operandType> **`（`logicCondition.js:293-312`）。
  /// 分组标题用不可选中的负数项承载（Dropdown 要求选项 value 唯一，
  /// 而当前选中值一定 ≥ 0，因此负数项不会与选择值冲突）。
  static List<DropdownMenuItem<int>> operatorItems() {
    final items = <DropdownMenuItem<int>>[];
    String? group;
    var groupId = -1000;
    for (final op in inavLogicOperators) {
      if (op.group != group) {
        group = op.group;
        items.add(DropdownMenuItem<int>(
          enabled: false,
          value: groupId--,
          child: Text('** ${op.group} **',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 11,
                  fontStyle: FontStyle.italic,
                  color: InavWebColors.textSecondary)),
        ));
      }
      items.add(DropdownMenuItem<int>(
        value: op.id,
        child: Text(op.name,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: AgcType.bodySmall)),
      ));
    }
    return items;
  }

  static InputDecoration _denseDecor() => const InputDecoration(
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        border: OutlineInputBorder(),
      );
}
