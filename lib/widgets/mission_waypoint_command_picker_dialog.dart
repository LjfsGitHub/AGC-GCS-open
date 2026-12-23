import 'package:flutter/material.dart';

import '../utils/mavlink_mission_command_catalog.dart';
import '../utils/app_text.dart';

/// 插入航点前选择 [MAV_CMD] 类型（与航点编辑对话框下拉一致）。
Future<int?> showMissionWaypointCommandPickerDialog(BuildContext context) {
  String t({required String zh, required String en}) {
    final isZh =
        Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');
    return isZh ? zh : en;
  }

  final entries =
      mavlinkMissionPlannerStyleCommands.where((e) => e.id != 0).toList();

  final localeName = Localizations.localeOf(context).toString();

  return showDialog<int>(
    context: context,
    builder: (ctx) {
      return AlertDialog(
        title: Text(t(zh: AppText.tr('选择航点类型', 'Select waypoint type'), en: 'Select Waypoint Type')),
        content: SizedBox(
          width: double.maxFinite,
          height: 420,
          child: Scrollbar(
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: entries.length,
              itemBuilder: (c, i) {
                final e = entries[i];
                return ListTile(
                  dense: true,
                  title: Text(e.localizedLabel(localeName)),
                  subtitle: Text(
                    '${e.mavName}  (${e.id})',
                    style: const TextStyle(fontSize: 11),
                  ),
                  onTap: () => Navigator.of(ctx).pop(e.id),
                );
              },
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(t(zh: AppText.tr('取消', 'Cancel'), en: 'Cancel')),
          ),
        ],
      );
    },
  );
}
