import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../models/inav/inav_logic_condition_meta.dart';
import '../../../utils/app_text.dart';
import 'inav_numeric_cell.dart';
import 'inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

/// 操作数编辑器：官方「类型下拉 + 取值控件」两件套。
///
/// 逐条对应官方源码：
/// - 类型下拉：`js/logicCondition.js:147-171`（`<select class="logic_element__operand--type">`，
///   选项按 `OPERAND_TYPES` 的对象键升序遍历，即 id 0..7）；
/// - 取值控件：`js/gui.js:290-336` `GUI.renderOperandValue()`：
///   * `value`      → `<input type="number" step min max>`（自由数值，±1000000）
///   * `range`      → `<select>`，选项是从 `range[0]` 到 `range[1]` 的**逐个整数**
///   * `dictionary` → `<select>`，选项按**名称小写升序**排（`gui.js:319-324`）
/// - 换类型时把值重置成该类型的 `default`（`logicCondition.js:110-118`、
///   `programmingPid.js:164-172`），避免「RC 通道号」被当成比较阈值继续用。
///
/// 逻辑条件表（programming / mixer 的 LC 弹窗）与编程 PID 表都用它——
/// 官方这两处的操作数单元格是同一段渲染函数。
class InavOperandEditor extends StatelessWidget {
  const InavOperandEditor({
    super.key,
    required this.fieldKeyPrefix,
    required this.type,
    required this.value,
    required this.onTypeChanged,
    required this.onValueChanged,
    this.enabled = true,
    this.typeWidth = 88,
  });

  /// 稳定 key 前缀（同一页多行时必须唯一，否则输入框状态会串行）。
  final String fieldKeyPrefix;
  final int type;
  final int value;

  /// 回调时带上新类型的默认值，调用方直接写进模型即可。
  final void Function(int type, int defaultValue) onTypeChanged;
  final ValueChanged<int> onValueChanged;

  /// 为 false 时只显示类型下拉、不画取值控件（官方 `hasOperand = false`，
  /// `logicCondition.js:145` 的 `$container.html('')` 之后不再 append）。
  final bool enabled;

  final double typeWidth;

  /// 字典候选按名称小写升序（官方 `gui.js:319-324`）。抽成静态方法便于单测。
  static List<MapEntry<int, String>> sortedDictionary(InavOperandType t) {
    final list = t.values.entries.toList();
    list.sort((a, b) => a.value.toLowerCase().compareTo(b.value.toLowerCase()));
    return list;
  }

  /// `range` 类型的候选整数（官方 `gui.js:303-306` 的 `for (i = range[0] .. range[1])`）。
  static List<int> rangeCandidates(InavOperandType t) {
    if (!t.isRange) return const <int>[];
    if (t.max < t.min) return const <int>[];
    return <int>[for (var i = t.min; i <= t.max; i++) i];
  }

  static InputDecoration _denseDecor() => const InputDecoration(
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        border: OutlineInputBorder(),
      );

  @override
  Widget build(BuildContext context) {
    final t = inavOperandTypeById(type) ?? inavOperandTypes[0]!;

    return Row(
      children: [
        SizedBox(
          width: typeWidth,
          child: DropdownButtonFormField<int>(
            key: ValueKey('$fieldKeyPrefix-type'),
            value: inavOperandTypeById(type) != null ? type : 0,
            isExpanded: true,
            dropdownColor: AppTheme.dropdownMenuBackground(context),
            decoration: _denseDecor(),
            items: [
              for (final entry in inavOperandTypes.values)
                DropdownMenuItem<int>(
                  value: entry.id,
                  child: Text(entry.name, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (v) {
              if (v == null) return;
              final next = inavOperandTypes[v];
              onTypeChanged(v, next?.defaultValue ?? 0);
            },
          ),
        ),
        const SizedBox(width: 4),
        Expanded(child: enabled ? _valueField(context, t) : const SizedBox.shrink()),
      ],
    );
  }

  Widget _valueField(BuildContext context, InavOperandType t) {
    if (t.isDictionary) {
      final items = sortedDictionary(t);
      return DropdownButtonFormField<int>(
        key: ValueKey('$fieldKeyPrefix-dict-${t.id}'),
        value: t.values.containsKey(value) ? value : null,
        isExpanded: true,
        dropdownColor: AppTheme.dropdownMenuBackground(context),
        decoration: _denseDecor(),
        // 字典下拉的提示行：官方没有这一行（`gui.js:319-324` 只填 `<option>`，
        // 空值时就显示第一个选项）。我方用它显示候选总数，故走双语。
        hint: Text(AppText.tr('${items.length} 项', '${items.length} items'),
            style: const TextStyle(fontSize: AgcType.bodySmall)),
        items: [
          for (final e in items)
            DropdownMenuItem<int>(
              value: e.key,
              child: Text(e.value,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: AgcType.bodySmall)),
            ),
        ],
        onChanged: (v) {
          if (v != null) onValueChanged(v);
        },
      );
    }

    if (t.isRange) {
      final candidates = rangeCandidates(t);
      final inRange = candidates.contains(value);
      return DropdownButtonFormField<int>(
        key: ValueKey('$fieldKeyPrefix-range-${t.id}'),
        value: inRange ? value : null,
        isExpanded: true,
        dropdownColor: AppTheme.dropdownMenuBackground(context),
        decoration: _denseDecor(),
        // 官方 `<select>.val()` 命中不了就什么都不选；这里同样给空选中 + 量程提示。
        hint: Text('${t.min}..${t.max}', style: const TextStyle(fontSize: AgcType.bodySmall)),
        items: [
          for (final v in candidates)
            DropdownMenuItem<int>(
              value: v,
              child: Text('$v', style: const TextStyle(fontSize: AgcType.bodySmall)),
            ),
        ],
        onChanged: (v) {
          if (v != null) onValueChanged(v);
        },
      );
    }

    // value：官方 `<input type="number" step="1" min=-1000000 max=1000000>`。
    return InavNumericCell(
      key: ValueKey('$fieldKeyPrefix-num-${t.id}'),
      value: value.toDouble(),
      min: t.min.toDouble(),
      max: t.max.toDouble(),
      width: double.infinity,
      onChanged: (v) => onValueChanged(v.round()),
    );
  }
}

/// 逻辑条件表格里「状态」列的标记。
///
/// 官方 `js/logicCondition.js:176-211` + `src/css/logic.css:53-67`：
/// - `output == "boolean"`：12×12、`border-radius:6px`、`1px solid #aaa` 的圆点，
///   为真时填 `rgb(55,168,219)`，为假时透明；
/// - `output == "raw"`：直接把状态值当文本塞进 `.logic_cell__raw_value`；
/// - 行未启用时整格为空。
class InavLogicStatusCell extends StatelessWidget {
  const InavLogicStatusCell({
    super.key,
    required this.enabled,
    required this.output,
    required this.value,
  });

  final bool enabled;
  final InavLogicOutput output;
  final int? value;

  @override
  Widget build(BuildContext context) {
    if (!enabled || output == InavLogicOutput.none) return const SizedBox.shrink();
    final v = value;
    if (output == InavLogicOutput.raw) {
      if (v == null) return const SizedBox.shrink();
      return Text('$v',
          style: const TextStyle(fontSize: AgcType.bodySmall, color: InavWebColors.textPrimary));
    }
    // 状态还没拉到时按「未激活」画空心圈，避免整格跳动。
    final active = (v ?? 0) != 0;
    return Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFFAAAAAA)),
        color: active ? InavWebColors.brandBlue : Colors.transparent,
      ),
    );
  }
}
