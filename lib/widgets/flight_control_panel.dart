import 'package:flutter/material.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../config/app_theme.dart';
import 'frosted_glass.dart';
import '../theme/agc_tokens.dart';

/// 飞控设置面板
class FlightControlPanel extends StatelessWidget {
  final VoidCallback? onBack;
  final VoidCallback? onParameterConfig;
  final String? parameterStatus;

  const FlightControlPanel({
    super.key,
    this.onBack,
    this.onParameterConfig,
    this.parameterStatus,
  });

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);
    return FrostedGlassPanel(
      radius: AgcRadius.md,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 标题栏
            Row(
              children: [
                if (onBack != null)
                  IconButton(
                    icon: Icon(Icons.arrow_back, color: glass.iconColor),
                    onPressed: onBack,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                if (onBack != null) const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    AppLocalizations.of(context)!.flightControlSettings,
                    style: TextStyle(
                      color: glass.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Parameter configuration
            Text(
              AppLocalizations.of(context)!.parameterSettings,
              style: TextStyle(
                color: glass.textSecondary,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 8),

            _buildMenuItem(
              context: context,
              icon: Icons.tune,
              title: AppLocalizations.of(context)!.parameterSettings,
              subtitle: parameterStatus ?? AppLocalizations.of(context)!.enabled,
              onTap: onParameterConfig,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMenuItem({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String subtitle,
    int maxSubtitleLines = 1,
    VoidCallback? onTap,
  }) {
    final glass = FrostedGlassTheme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(AgcRadius.sm),
            border: Border.all(
              color: glass.panelBorder,
              width: 1,
            ),
          ),
          child: Row(
            children: [
              // 图标放在浅灰色方块背景中
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: glass.iconBackground,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(icon, size: 24, color: glass.iconColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: glass.textPrimary,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: maxSubtitleLines,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: glass.textSecondary,
                        fontSize: maxSubtitleLines > 1 ? 11 : 12,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                color: glass.textSecondary,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
