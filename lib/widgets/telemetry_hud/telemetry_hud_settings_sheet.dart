import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

import '../../theme/agc_tokens.dart';
import '../agc/agc_center_sheet.dart';

/// 手机：遥测 HUD 设置入口；桌面也可复用。
Future<void> showTelemetryHudSettingsSheet(
  BuildContext context, {
  bool useRouter = true,
}) async {
  final l10n = AppLocalizations.of(context)!;
  await showAgcCenterSheet<void>(
    context: context,
    backgroundColor: const Color(0xFF1A1F28),
    builder: (ctx) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _SheetTile(
            icon: Icons.link,
            color: AgcPalette.connection,
            title: l10n.connectionSettings,
            onTap: () {
              Navigator.pop(ctx);
              if (useRouter) {
                context.push('/settings/connection');
              }
            },
          ),
          _SheetTile(
            icon: Icons.tune,
            color: AgcPalette.flightControl,
            title: l10n.flightControlSettings,
            onTap: () {
              Navigator.pop(ctx);
              if (useRouter) context.push('/settings/flight-control');
            },
          ),
          _SheetTile(
            icon: Icons.speed,
            color: AgcPalette.data,
            title: l10n.telemetrySettings,
            onTap: () {
              Navigator.pop(ctx);
              if (useRouter) context.push('/settings/telemetry');
            },
          ),
          _SheetTile(
            icon: Icons.display_settings,
            color: AgcPalette.system,
            title: l10n.interfaceSettings,
            onTap: () {
              Navigator.pop(ctx);
              if (useRouter) context.push('/settings/interface');
            },
          ),
          _SheetTile(
            icon: Icons.language,
            color: AgcPalette.secondary,
            title: l10n.languageSettings,
            onTap: () {
              Navigator.pop(ctx);
              if (useRouter) context.push('/settings/language');
            },
          ),
        ],
      );
    },
  );
}

class _SheetTile extends StatelessWidget {
  const _SheetTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(title, style: const TextStyle(color: Colors.white)),
      onTap: onTap,
    );
  }
}

/// @deprecated 使用 [showTelemetryHudSettingsSheet]
Future<void> showPhoneTelemetrySettingsSheet(BuildContext context) =>
    showTelemetryHudSettingsSheet(context);
