import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/inav/inav_mixer_models.dart';
import 'inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

/// 逻辑条件下拉，等价于官方 `GUI.renderLogicConditionSelect($c, lcs, current, cb,
/// withAlways, onlyEnabled)`（`js/gui.js:345-373`）。
///
/// 官方行为（`tabs/mixer.js:360-370` 以 `withAlways=true, onlyEnabled=true` 调用）：
/// - 永远有第一项 `Always`，值是 `-1`；
/// - 其余只列**已启用**的 LC；
/// - 但当前值即使未启用也必须出现在候选里，否则 `<select>.val(current)` 会回落成
///   第一项，用户一保存就把舵机混控的 LC 条件悄悄改掉。该选项文字置灰
///   （`.lc_disabled { color: #aaa }`，`src/css/main.css:2226-2228`）。
class InavLogicConditionSelect extends StatelessWidget {
  const InavLogicConditionSelect({
    super.key,
    required this.value,
    required this.conditions,
    required this.onChanged,
    this.width = 150,
    this.fieldKey,
  });

  /// `-1` 表示 Always（无条件）。
  final int value;
  final List<InavLogicCondition> conditions;
  final ValueChanged<int> onChanged;
  final double width;

  /// 同一页出现多个实例时（例如编程页每行一个）必须给不同的 key，
  /// 否则 Dropdown 的 Element 会按位置复用，选中值跟着串行。
  final Key? fieldKey;

  static const Color disabledOptionColor = Color(0xFFAAAAAA);

  /// 候选值列表（`-1` 在最前）。抽成静态方法便于单测。
  static List<int> optionIds(
      {required int value, required List<InavLogicCondition> conditions}) {
    final ids = <int>[-1];
    for (var i = 0; i < conditions.length; i++) {
      if (i == value || conditions[i].enabled) ids.add(i);
    }
    if (!ids.contains(value)) ids.add(value);
    return ids;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final ids = optionIds(value: value, conditions: conditions);

    String textOf(int id) =>
        id < 0 ? l10n.inavAlways : l10n.inavLogicConditionLabel(id);

    bool enabledOf(int id) =>
        id < 0 || id >= conditions.length || conditions[id].enabled;

    return SizedBox(
      width: width,
      child: DropdownButtonFormField<int>(
        key: fieldKey ?? const ValueKey('inav-lc-select'),
        value: value,
        isExpanded: true,
        dropdownColor: AppTheme.dropdownMenuBackground(context),
        decoration: const InputDecoration(
          isDense: true,
          contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.zero,
              borderSide: BorderSide(color: InavWebColors.panelBorder)),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.zero,
              borderSide: BorderSide(color: InavWebColors.panelBorder)),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.zero,
              borderSide: BorderSide(color: InavWebColors.accent)),
        ),
        items: [
          for (final id in ids)
            DropdownMenuItem<int>(
              value: id,
              child: Text(
                textOf(id),
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: AgcType.bodySmall,
                  color: enabledOf(id)
                      ? InavWebColors.textPrimary
                      : disabledOptionColor,
                ),
              ),
            ),
        ],
        selectedItemBuilder: (context) => [
          for (final id in ids)
            Text(
              textOf(id),
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: AgcType.bodySmall, color: InavWebColors.textPrimary),
            ),
        ],
        onChanged: (v) => onChanged(v ?? -1),
      ),
    );
  }
}
