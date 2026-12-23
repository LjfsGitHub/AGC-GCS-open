import 'package:flutter/material.dart';

import '../../../utils/app_text.dart';
import 'inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

/// 任务页左栏顶部两块：官方 `tabs/mission_control.html` 的
/// 「Action Menu」（8-53 行）与「Total information」（55-89 行）。
///
/// 这一对是官方 12 个 `gui_box_titlebar` 里的第 1、2 块，顺序固定在最上方，
/// 因此单独成文件、由 `mission_page.dart` 统一摆放，避免和 Safehome/Geozone
/// 那几块（官方第 7、8 块）混在一起。
String _t(BuildContext context, String zh, String en) {
  final isZh =
      Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');
  return isZh ? zh : en;
}

/// 「任务动作」区块。
///
/// 官方布局（`mission_control.html:15-52`）是两组 28×28 图标按钮：
/// 组 1 = 从文件读 / 存到文件；组 2 = 从飞控读 / 写到飞控 / 从 EEPROM 读 /
/// 存到 EEPROM；`<hr>` 之后组 3 = 删除全部（危险色）/ 搜索地址 / 居中到飞机。
/// 按钮样式见 `src/css/tabs/mission_planer.css:1-33`（28×28、`#37a8db`、
/// 边框 `#3394b5`、圆角 3、图标 24px、间距 5），危险色见
/// `src/css/main.css:1384-1387`（`#db250e` / `#b5480e`）。
class InavMissionActionSection extends StatelessWidget {
  final bool readOnly;
  final bool busy;
  final bool canCenterOnDrone;
  final VoidCallback? onLoadFile;
  final VoidCallback? onSaveFile;
  final VoidCallback? onLoadFc;
  final VoidCallback? onSaveFc;
  final VoidCallback? onLoadEeprom;
  final VoidCallback? onSaveEeprom;
  final VoidCallback? onRemoveAll;
  final VoidCallback? onSearchAddress;
  final VoidCallback? onCenterOnDrone;

  const InavMissionActionSection({
    super.key,
    required this.readOnly,
    required this.busy,
    this.canCenterOnDrone = true,
    this.onLoadFile,
    this.onSaveFile,
    this.onLoadFc,
    this.onSaveFc,
    this.onLoadEeprom,
    this.onSaveEeprom,
    this.onRemoveAll,
    this.onSearchAddress,
    this.onCenterOnDrone,
  });

  @override
  Widget build(BuildContext context) {
    // 手机端把图标按钮放大到 40dp（官方 28px，但 28 不满足触控目标要求，
    // 见计划 A6「触控目标 ≥ 40dp（手机）」）。
    final phone = MediaQuery.sizeOf(context).width < InavWebBreakpoints.phone;
    final size = phone ? 40.0 : 28.0;

    return InavWebSection(
      title: _t(context, '任务动作', 'Action Menu'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            runSpacing: 4,
            children: [
              _action(context, size,
                  icon: Icons.folder_open,
                  tip: _t(context, '载入任务文件', 'Load Mission File'),
                  onTap: readOnly ? null : onLoadFile),
              _action(context, size,
                  icon: Icons.save_alt,
                  tip: _t(context, '保存任务文件', 'Save Mission File'),
                  onTap: onSaveFile),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            runSpacing: 4,
            children: [
              _action(context, size,
                  icon: Icons.download,
                  tip: _t(context, '从飞控载入任务', 'Load mission from FC'),
                  onTap: busy ? null : onLoadFc),
              _action(context, size,
                  icon: Icons.upload,
                  tip: _t(context, '保存任务到飞控', 'Save mission to FC'),
                  onTap: (readOnly || busy) ? null : onSaveFc),
              _action(context, size,
                  icon: Icons.memory,
                  tip: _t(context, '从 EEPROM 载入任务', 'Load Eeprom mission'),
                  onTap: busy ? null : onLoadEeprom),
              _action(context, size,
                  icon: Icons.save,
                  tip: _t(context, '保存任务到 EEPROM', 'Save Eeprom mission'),
                  onTap: (readOnly || busy) ? null : onSaveEeprom),
            ],
          ),
          const Divider(height: 12, thickness: 1),
          Wrap(
            runSpacing: 4,
            children: [
              _action(context, size,
                  icon: Icons.delete_forever,
                  tip: _t(context, '删除全部', 'Remove all'),
                  danger: true,
                  onTap: (readOnly || busy) ? null : onRemoveAll),
              _action(context, size,
                  icon: Icons.search,
                  tip: _t(context, '搜索地址', 'Search for address'),
                  onTap: onSearchAddress),
              _action(context, size,
                  icon: Icons.my_location,
                  tip: _t(context, '地图居中到飞机', 'Center map on latest GPS fix'),
                  onTap: canCenterOnDrone ? onCenterOnDrone : null),
            ],
          ),
        ],
      ),
    );
  }

  Widget _action(
    BuildContext context,
    double size, {
    required IconData icon,
    required String tip,
    VoidCallback? onTap,
    bool danger = false,
  }) {
    final enabled = onTap != null;
    final bg = danger ? const Color(0xFFDB250E) : const Color(0xFF37A8DB);
    final border = danger ? const Color(0xFFB5480E) : const Color(0xFF3394B5);
    return Padding(
      padding: const EdgeInsets.only(right: 6, bottom: 2),
      child: Tooltip(
        message: tip,
        child: SizedBox(
          width: size,
          height: size,
          child: Material(
            // 官方 `.btn a.disabled` 用 #AFAFAF + opacity .5（main.css:1374-1382）。
            color: enabled ? bg : const Color(0xFFAFAFAF),
            borderRadius: BorderRadius.circular(3),
            child: InkWell(
              borderRadius: BorderRadius.circular(3),
              onTap: onTap,
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(
                      color: enabled ? border : const Color(0xFFAFAFAF)),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: Opacity(
                  opacity: enabled ? 1 : 0.5,
                  child: Icon(icon,
                      size: size >= 40 ? 22 : 18, color: Colors.white),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 「任务总览」区块（`mission_control.html:55-89`）。
///
/// 六行纯文本，行距 `padding-bottom: 2px`：文件名、距离、可用航点、任务是否有效，
/// 以及两条红色告警（任务与围栏并存提示、非法围栏清单）。
/// 数值颜色：文件名 `#3394b5`（HTML 行内样式 65），告警前缀文字 `red`。
class InavMissionTotalInfoSection extends StatelessWidget {
  final String? filename;
  final String distanceText;
  final String availablePointsText;
  final bool? missionValid;
  final bool showGeozoneMissionWarning;
  final List<({int zoneNumber, List<String> reasons})> geozoneIssues;

  const InavMissionTotalInfoSection({
    super.key,
    required this.filename,
    required this.distanceText,
    required this.availablePointsText,
    required this.missionValid,
    required this.showGeozoneMissionWarning,
    required this.geozoneIssues,
  });

  @override
  Widget build(BuildContext context) {
    return InavWebSection(
      title: _t(context, '任务总览', 'Total information'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _row(context,
              _t(context, '已载入文件名：', 'Filename loaded:'),
              value: filename ?? '',
              valueColor: const Color(0xFF3394B5)),
          _row(context, _t(context, '距离（米）：', 'Distance (m):'),
              value: distanceText),
          _row(context, _t(context, '可用航点：', 'Available Points'),
              value: availablePointsText),
          _row(
            context,
            _t(context, '任务有效：', 'Mission valid'),
            trailing: missionValid == null
                ? null
                : Icon(
                    missionValid! ? Icons.check : Icons.close,
                    size: 15,
                    color: missionValid!
                        ? const Color(0xFF2E9E4F)
                        : const Color(0xFFD0021B),
                  ),
          ),
          if (showGeozoneMissionWarning)
            _warning(context,
                _t(
                    context,
                    '已同时配置任务与围栏，请确认任务不会侵入围栏。',
                    'At least one mission and one geozone are configured, please ensure that the mission does not violate the geozone.')),
          if (geozoneIssues.isNotEmpty)
            _geozoneInvalid(context),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, String label,
      {String? value, Color? valueColor, Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              label,
              style: const TextStyle(
                  fontSize: AgcType.bodySmall, color: InavWebColors.textPrimary),
            ),
          ),
          if (value != null)
            Flexible(
              child: Text(
                value,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: AgcType.bodySmall,
                    color: valueColor ?? InavWebColors.textPrimary),
              ),
            ),
          if (trailing != null) ...[const SizedBox(width: 4), trailing],
        ],
      ),
    );
  }

  /// 官方 `<span style="color: red">Warning</span>` + 正文（HTML 79-87）。
  Widget _warning(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(fontSize: AgcType.bodySmall, color: InavWebColors.textPrimary),
          children: [
            TextSpan(
                text: '${_t(context, '警告', 'Warning')} ',
                style: const TextStyle(color: Color(0xFFD0021B))),
            TextSpan(text: text),
          ],
        ),
      ),
    );
  }

  /// 非法围栏：`Invalid Geozone(s) detected:` + 每个围栏一行原因。
  Widget _geozoneInvalid(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RichText(
            text: TextSpan(
              style:
                  const TextStyle(fontSize: AgcType.bodySmall, color: InavWebColors.textPrimary),
              children: [
                TextSpan(
                    text: '${_t(context, '警告', 'Warning')} ',
                    style: const TextStyle(color: Color(0xFFD0021B))),
                TextSpan(
                    text: _t(context, '检测到非法围栏：', 'Invalid Geozone(s) detected:')),
              ],
            ),
          ),
          for (final issue in geozoneIssues)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                '${_t(context, '围栏', 'Geozone')} ${issue.zoneNumber}: '
                '${issue.reasons.map((r) => _reasonText(context, r)).join(', ')}',
                style: const TextStyle(
                    fontSize: AgcType.bodySmall, color: InavWebColors.textSecondary),
              ),
            ),
        ],
      ),
    );
  }

  /// 官方三条原因文案（`locale/*/messages.json`：
  /// gezoneInvalidReasonNotCC / gezoneInvalidReasonComplex /
  /// gezoneInvalidReasonMinMaxAlt）。
  String _reasonText(BuildContext context, String key) {
    switch (key) {
      case 'notCounterClockwise':
        return _t(context, '非逆时针', 'Not counter clockwise');
      case 'complex':
        return _t(context, '自交', 'Complex');
      case 'minMaxAltitude':
        return _t(context, '最大高度 ≤ 最小高度', 'Max. Alt <= Min. Alt');
      default:
        return AppText.tr('未知原因', 'Unknown');
    }
  }
}
