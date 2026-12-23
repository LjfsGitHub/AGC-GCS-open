import 'package:flutter/material.dart';

import '../../../models/inav/inav_mission_multi.dart';
import '../../../providers/inav/mission_provider.dart';
import 'inav_web_metrics.dart';
import 'inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

String _t(BuildContext context, String zh, String en) {
  final isZh = Localizations.localeOf(context)
      .languageCode
      .toLowerCase()
      .startsWith('zh');
  return isZh ? zh : en;
}

/// 「多任务」区块（官方 `tabs/mission_control.html:144-182`
/// 的 `#missionPlannerMultiMission`，JS 侧 `mission_control.js:1290-1520`）。
///
/// 官方模型（`:1305-1318` 的注释写得很清楚）：
/// - 多任务不是单独命令，而是**同一条航点流里用 `endMission == 0xA5` 分段**；
/// - `mission` 是「地图上正在显示/编辑的那一份」，`multimission` 是「其余段的仓库」；
/// - 选「ALL」= 把当前段并回仓库再整体展平，此时**禁止编辑**（`:1345-1352`）；
/// - 选「N」= 从整体里截出第 N 段放到地图上，其余进仓库。
///
/// 本区块把这些状态摆成 4 行（顺序同官方 DOM）：
/// 1. 任务信息（`#multimissionInfo`，`N missions (wps/max WPs)`，超限变红）；
/// 2. 活动任务（`#activeNissionIndex` + `ic_save`：官方这个按钮**只改显示的数字**，
///    不切换任何数据，这里如实复刻）；
/// 3. 任务编号下拉（ALL / 1..N）+ 「更新所有」；
/// 4. 「增加新任务」。
class InavMissionMultiSection extends StatefulWidget {
  final InavMissionProvider provider;
  final bool readOnly;

  const InavMissionMultiSection({
    super.key,
    required this.provider,
    this.readOnly = false,
  });

  @override
  State<InavMissionMultiSection> createState() =>
      _InavMissionMultiSectionState();
}

class _InavMissionMultiSectionState extends State<InavMissionMultiSection> {
  /// 官方 `#activeNissionIndex` 的显示值，默认 1（`mission_control.html:162`）。
  /// 只在点「设置活动」时改；选了具体某段时优先显示段号（官方 `editMultimission()`
  /// 之后 `#activeNissionIndex` 仍停在旧值，这里跟随下拉更像用户的预期）。
  int _activeLabel = 1;

  @override
  Widget build(BuildContext context) {
    final p = widget.provider;
    final count = p.missionCount;
    final max = p.info?.maxWaypoints ?? 0;
    final totalWps = p.multimissionTotalWps;
    final infoText = count == 0
        ? _t(context, '未载入多任务', 'No multi missions loaded')
        : p.multimissionInfoText();

    const labelStyle =
        TextStyle(color: InavWebColors.textPrimary, fontSize: AgcType.bodySmall);
    const valueStyle =
        TextStyle(color: InavWebColors.textPrimary, fontSize: AgcType.bodySmall);

    // 官方 `updateMultimissionState()`（`:1324-1362`）的可点条件：
    // - 「更新所有」「设置活动」：存在多任务且当前显示单段；
    // - 「增加新任务」：单段视图且段数 < 9。
    final single = p.singleMissionActive;
    final canUpdateAll = count > 1 && single && !widget.readOnly;
    final canAdd = single && count < kInavMaxMissionCount && !widget.readOnly;

    final over = max > 0 && totalWps > max;

    return InavWebSection(
      title: _t(context, '多任务', 'Multi Missions'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ① 任务信息（官方是两个 span：`missionMultiMissionsInfo` + `#multimissionInfo`）
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_t(context, '任务信息：', 'Missions Info: '),
                  style: labelStyle),
              Flexible(
                child: Text(
                  infoText,
                  key: const Key('inavMissionMultiInfo'),
                  style: valueStyle.copyWith(
                    color: over
                        ? const Color(0xFFD40000)
                        : InavWebColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          // ② 活动任务
          Row(
            children: [
              Text(_t(context, '活动任务：', 'Active Mission: '),
                  style: labelStyle),
              SizedBox(
                width: 36,
                child: Text(
                  '${p.activeMissionIndex != 0 ? p.activeMissionIndex : _activeLabel}',
                  key: const Key('inavMissionActiveLabel'),
                  style: valueStyle,
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints:
                    const BoxConstraints.tightFor(width: 28, height: 28),
                iconSize: 16,
                tooltip: _t(context, '设置活动', 'Set Active'),
                onPressed: widget.readOnly
                    ? null
                    : () {
                        final sel = p.activeMissionIndex == 0
                            ? _activeLabel.clamp(1, count == 0 ? 1 : count)
                            : p.activeMissionIndex;
                        setState(() => _activeLabel = sel);
                      },
                icon: Icon(
                  Icons.check,
                  color: widget.readOnly
                      ? InavWebColors.textSecondary.withValues(alpha: 0.35)
                      : InavWebColors.accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(_t(context, '任务编号', 'Mission No.'), style: labelStyle),
              SizedBox(
                width: 76,
                height: InavWebMetrics.controlHeight,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: widget.readOnly
                        ? const Color(0xFFEFEFEF)
                        : Colors.white,
                    border: Border.all(color: InavWebColors.panelBorder),
                  ),
                  child: DropdownButtonHideUnderline(
                    // 受控下拉（官方 `#multimissionOptionList`）：
                    // 值由 provider 的状态决定，切段后立即回显。
                    child: DropdownButton<int>(
                      key: const Key('inavMissionSelector'),
                      value: p.activeMissionIndex.clamp(0, count == 0 ? 0 : count),
                      isDense: true,
                      isExpanded: true,
                      itemHeight: null,
                      menuMaxHeight: 320,
                      style: const TextStyle(
                          color: InavWebColors.textPrimary,
                          fontSize: 11,
                          height: 1.2),
                      iconSize: 18,
                      items: [
                        DropdownMenuItem<int>(
                            value: 0,
                            child: Text(_t(context, '全部', 'ALL'),
                                style: const TextStyle(fontSize: 11))),
                        for (var i = 1; i <= (count == 0 ? 1 : count); i++)
                          DropdownMenuItem<int>(
                              value: i,
                              child: Text('$i',
                                  style: const TextStyle(fontSize: 11))),
                      ],
                      onChanged: widget.readOnly
                          ? null
                          : (v) {
                              if (v == null) return;
                              p.selectMission(v);
                              if (v != 0) setState(() => _activeLabel = v);
                            },
                    ),
                  ),
                ),
              ),
              // 官方把「更新所有」放在右侧（`mission_control.html:171-174`）。
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_t(context, '更新所有', 'Update All'),
                        style: labelStyle.copyWith(fontSize: 11)),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints.tightFor(width: 28, height: 28),
                      iconSize: 16,
                      tooltip: _t(context, '更新所有', 'Update All'),
                      onPressed: canUpdateAll ? p.updateAllMissions : null,
                      icon: Icon(
                        Icons.save_outlined,
                        color: canUpdateAll
                            ? InavWebColors.accent
                            : InavWebColors.textSecondary
                                .withValues(alpha: 0.35),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Text(_t(context, '增加新任务', 'Add New Mission'),
                  style: labelStyle),
              IconButton(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints:
                    const BoxConstraints.tightFor(width: 28, height: 28),
                iconSize: 16,
                tooltip: _t(context, '增加新任务', 'Add New Mission'),
                onPressed: canAdd ? p.addMission : null,
                icon: Icon(
                  Icons.add,
                  color: canAdd
                      ? InavWebColors.accent
                      : InavWebColors.textSecondary.withValues(alpha: 0.35),
                ),
              ),
            ],
          ),
          // ALL 视图下官方禁用航点编辑，界面上给一句可见说明
          // （官方只把编辑控件灰掉，没有文字提示）。
          if (!single)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                _t(
                    context,
                    '当前显示全部任务：航点只能查看，选具体任务号后才能编辑。',
                    'All missions displayed: waypoints are read-only until you pick a single mission.'),
                style: const TextStyle(
                    color: InavWebColors.textSecondary, fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }
}
