import 'package:flutter/material.dart';

import '../../theme/agc_tokens.dart';

/// 统一设置行：彩色 icon badge + 标题/副标题 + 选中态。
class AgcSettingsTile extends StatelessWidget {
  const AgcSettingsTile({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.accentColor,
    this.isSelected = false,
    this.onTap,
    this.trailing,
    this.showRadio = false,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color? accentColor;
  final bool isSelected;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool showRadio;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = accentColor ?? scheme.primary;
    final bg = isSelected ? accent.withValues(alpha: 0.10) : Colors.transparent;

    return Material(
      color: bg,
      child: InkWell(
        onTap: onTap,
        splashColor: accent.withValues(alpha: 0.08),
        highlightColor: accent.withValues(alpha: 0.05),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AgcSpacing.lg,
            vertical: AgcSpacing.md,
          ),
          child: Row(
            children: [
              if (icon != null) ...[
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AgcPalette.badgeBackground(accent),
                    borderRadius: BorderRadius.circular(AgcRadius.badge),
                    border: Border.all(color: accent.withValues(alpha: 0.35)),
                  ),
                  child: Icon(icon, size: 22, color: accent),
                ),
                const SizedBox(width: AgcSpacing.md),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            fontWeight:
                                isSelected ? FontWeight.w500 : FontWeight.w400,
                            color: isSelected ? accent : scheme.onSurface,
                            letterSpacing: 0.1,
                          ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        subtitle!,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant
                                  .withValues(alpha: 0.82),
                            ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null)
                trailing!
              else if (showRadio)
                _RadioIndicator(isSelected: isSelected, accent: accent)
              else if (isSelected)
                Icon(Icons.check_circle, color: accent, size: 22),
            ],
          ),
        ),
      ),
    );
  }
}

class _RadioIndicator extends StatelessWidget {
  const _RadioIndicator({required this.isSelected, required this.accent});

  final bool isSelected;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: isSelected ? accent : Theme.of(context).colorScheme.outline,
          width: 2,
        ),
        color: isSelected ? accent : Colors.transparent,
      ),
      child: isSelected
          ? const Icon(Icons.check, size: 14, color: Colors.white)
          : null,
    );
  }
}
