import 'package:flutter/material.dart';
import '../services/flight_safety/emergency_control_service.dart';
import '../l10n/app_localizations.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc.dart';

/// 紧急控制日志界面（AGC 扁平实色）。
class EmergencyControlLogScreen extends StatelessWidget {
  const EmergencyControlLogScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final logEntries = EmergencyControlService.instance.getControlLog();
    final l10n = AppLocalizations.of(context)!;

    return AgcPageScaffold(
      title: l10n.emergencyControlLog,
      accentColor: AgcStatus.danger,
      actions: [
        IconButton(
          icon: const Icon(Icons.delete_outline),
          onPressed: () {
            EmergencyControlService.instance.clearLog();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(l10n.logCleared)),
            );
          },
          tooltip: l10n.clear,
        ),
      ],
      body: logEntries.isEmpty
          ? AgcEmptyState(
              icon: Icons.history,
              title: l10n.noEmergencyControlRecords,
            )
          : ListView.builder(
              padding: const EdgeInsets.all(AgcSpacing.md),
              itemCount: logEntries.length,
              itemBuilder: (context, index) {
                final entry = logEntries[logEntries.length - 1 - index];
                return _buildLogEntry(context, entry);
              },
            ),
    );
  }

  Widget _buildLogEntry(BuildContext context, EmergencyControlLogEntry entry) {
    final localizations = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    String actionText;
    IconData actionIcon;
    Color actionColor;
    switch (entry.action) {
      case EmergencyControlAction.rtl:
        actionText = localizations.returnToLaunch;
        actionIcon = Icons.home;
        actionColor = AgcStatus.info;
        break;
      case EmergencyControlAction.land:
        actionText = localizations.land;
        actionIcon = Icons.landscape;
        actionColor = AgcStatus.warning;
        break;
      case EmergencyControlAction.disarm:
        actionText = localizations.disarm;
        actionIcon = Icons.lock_open;
        actionColor = AgcStatus.danger;
        break;
    }
    final stateColor = entry.success ? AgcStatus.success : AgcStatus.danger;

    return Container(
      margin: const EdgeInsets.only(bottom: AgcSpacing.md),
      padding: const EdgeInsets.all(AgcSpacing.lg),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AgcRadius.md),
        border: Border.all(color: stateColor.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(actionIcon, color: actionColor, size: 20),
              const SizedBox(width: 8),
              Text(
                actionText,
                style: TextStyle(
                  color: actionColor,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: stateColor.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(AgcRadius.xs),
                ),
                child: Text(
                  entry.success ? localizations.success : localizations.failed,
                  style: TextStyle(
                    color: stateColor,
                    fontSize: AgcType.bodySmall,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${localizations.reason}: ${entry.reason}',
            style: TextStyle(color: scheme.onSurface, fontSize: 14),
          ),
          if (entry.errorMessage != null) ...[
            const SizedBox(height: 4),
            Text(
              '${localizations.error}: ${entry.errorMessage}',
              style: TextStyle(
                  color: AgcStatus.danger.withValues(alpha: 0.85), fontSize: AgcType.bodySmall),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            _formatTimestamp(context, entry.timestamp),
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: AgcType.bodySmall),
          ),
        ],
      ),
    );
  }

  String _formatTimestamp(BuildContext context, DateTime timestamp) {
    final localizations = AppLocalizations.of(context)!;
    final now = DateTime.now();
    final diff = now.difference(timestamp);

    if (diff.inDays > 0) {
      return localizations.daysAgo(diff.inDays);
    } else if (diff.inHours > 0) {
      return localizations.hoursAgo(diff.inHours);
    } else if (diff.inMinutes > 0) {
      return localizations.minutesAgo(diff.inMinutes);
    } else {
      return localizations.justNow;
    }
  }
}
