import 'package:flutter/material.dart';

import '../../theme/agc_tokens.dart';
import 'agc_glyph.dart';

/// 首页 Mission Status Hero 卡。
class AgcHeroCard extends StatelessWidget {
  const AgcHeroCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onTap,
    this.gradient = AgcBrand.heroLight,
    this.artworkAsset,
    this.fallbackIcon = Icons.flight_takeoff,
  });

  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback onTap;
  final List<Color> gradient;
  final String? artworkAsset;
  final IconData fallbackIcon;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(AgcRadius.lg),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AgcRadius.lg),
        child: Ink(
          decoration: BoxDecoration(
            // 实心面板：0.96 的近透明只会让底色透上来一点，
            // 既不像玻璃也不像实心，是整份代码里最难解释的一个 alpha。
            color: AgcSurface.panel(context),
            borderRadius: BorderRadius.circular(AgcRadius.lg),
            border: Border.all(color: AgcSurface.lineStrong(context)),
            boxShadow: [
              BoxShadow(
                color: AgcSurface.accent(context).withValues(alpha: 0.10),
                blurRadius: 28,
                offset: const Offset(0, 16),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(AgcSpacing.xl),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: AgcSurface.textPrimary(context),
                          fontSize: AgcType.display,
                          fontWeight: AgcType.medium,
                          letterSpacing: 0.4,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: AgcSurface.textSecondary(context),
                          letterSpacing: 0.15,
                          fontSize: AgcType.body,
                        ),
                      ),
                      const SizedBox(height: AgcSpacing.lg),
                      _GoButton(label: actionLabel, onTap: onTap),
                    ],
                  ),
                ),
                _Artwork(asset: artworkAsset, fallbackIcon: fallbackIcon),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GoButton extends StatelessWidget {
  const _GoButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AgcSurface.accent(context).withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(AgcRadius.pill),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AgcRadius.pill),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: AgcSurface.cyan(context),
                  fontSize: AgcType.subtitle,
                  fontWeight: AgcType.medium,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(width: 6),
              AgcGlyphIcon(glyph: AgcGlyph.chevron,
                  color: AgcSurface.cyan(context), size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _Artwork extends StatelessWidget {
  const _Artwork({required this.asset, required this.fallbackIcon});

  final String? asset;
  final IconData fallbackIcon;

  @override
  Widget build(BuildContext context) {
    if (asset != null) {
      return SizedBox(
        width: 120,
        height: 110,
        child: Image.asset(
          asset!,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => _glowIcon(context),
        ),
      );
    }
    return _glowIcon(context);
  }

  Widget _glowIcon(BuildContext context) {
    return Container(
      width: 96,
      height: 96,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            AgcSurface.accent(context).withValues(alpha: 0.24),
            AgcSurface.accent(context).withValues(alpha: 0.0),
          ],
        ),
      ),
      child: Icon(fallbackIcon, color: AgcSurface.cyan(context), size: 52),
    );
  }
}
