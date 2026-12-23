import 'package:flutter/material.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

/// 进入遥测全屏后展示；须点击确认后方可操作。
Future<void> showFlightComplianceReminderDialog(BuildContext context) {
  final l10n = AppLocalizations.of(context)!;
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (dialogContext) {
      return PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text(l10n.friendlyReminderTitle),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Text(
                l10n.flightComplianceReminderMessage,
                style: Theme.of(dialogContext).textTheme.bodyLarge,
              ),
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => _popComplianceReminderDialog(dialogContext),
              child: Text(l10n.flightComplianceConfirm),
            ),
          ],
        ),
      );
    },
  );
}

/// 与 [showDialog(..., useRootNavigator: true)] 成对：必须用根 Navigator 关闭对话框本身，
/// 勿用全局 [NavigatorState.pop] 盲 pop 栈顶，否则 go_router 下可能误退 /telemetry。
void _popComplianceReminderDialog(BuildContext dialogContext) {
  if (!dialogContext.mounted) return;
  try {
    final navigator = Navigator.of(dialogContext, rootNavigator: true);
    if (navigator.canPop()) {
      navigator.pop();
    }
  } catch (e) {
    debugPrint('⚠️ [FlightComplianceReminder] Failed to close dialog: $e');
  }
}
