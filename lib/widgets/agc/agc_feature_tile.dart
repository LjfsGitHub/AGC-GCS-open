import 'package:flutter/material.dart';

import '../../theme/agc_tokens.dart';
import 'agc_glyph.dart';

enum AgcFeatureTileStyle { compact, premium }

enum AgcFeatureTileLayout { vertical, horizontal }

/// Hub / 分类宫格任务模块：深色面板 + 冷色边框 + 小面积强调色。
class AgcFeatureTile extends StatelessWidget {
  const AgcFeatureTile({
    super.key,
    required this.title,
    required this.icon,
    required this.gradient,
    this.subtitle,
    this.onTap,
    this.showArrow = true,
    this.enabled = true,
    this.style = AgcFeatureTileStyle.compact,
    this.layout = AgcFeatureTileLayout.vertical,
    this.dense = false,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final List<Color> gradient;
  final VoidCallback? onTap;
  final bool showArrow;
  final bool enabled;
  final AgcFeatureTileStyle style;
  final AgcFeatureTileLayout layout;
  final bool dense;

  Color get _accent => enabled ? gradient.first : AgcSpaceColors.textTertiary;

  @override
  Widget build(BuildContext context) {
    if (style == AgcFeatureTileStyle.premium) {
      return _PremiumTile(
        title: title,
        subtitle: subtitle,
        icon: icon,
        accent: _accent,
        onTap: enabled ? onTap : null,
        showArrow: showArrow,
        enabled: enabled,
        layout: layout,
        dense: dense,
      );
    }
    return _CompactTile(
      title: title,
      subtitle: subtitle,
      icon: icon,
      accent: _accent,
      onTap: onTap,
      showArrow: showArrow,
      enabled: enabled,
    );
  }
}

class _CompactTile extends StatelessWidget {
  const _CompactTile({
    required this.title,
    required this.icon,
    required this.accent,
    this.subtitle,
    this.onTap,
    this.showArrow = true,
    this.enabled = true,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final Color accent;
  final VoidCallback? onTap;
  final bool showArrow;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(AgcRadius.lg),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AgcRadius.lg),
        child: Ink(
          // 同上：玻璃底 + 亮边，强调色只保留在图标徽标里，
          // 不再给整块卡上彩色描边和彩色外发光。
          decoration: agcGlassCard(context, radius: AgcRadius.lg),
          child: Padding(
            padding: const EdgeInsets.all(AgcSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(AgcRadius.badge),
                    border: Border.all(color: accent.withValues(alpha: 0.42)),
                  ),
                  child: Icon(icon, color: accent, size: 22),
                ),
                // 固定间距而不是 Spacer：系统字体放大到 200% 时 Spacer 会被压成 0，
                // 内容仍超出卡片高度（当时溢出 35pt）。高度改由外层按 textScale 给。
                const SizedBox(height: 12),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AgcSurface.textPrimary(context),
                    fontSize: AgcType.subtitle,
                    fontWeight: AgcType.medium,
                    letterSpacing: 0.2,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AgcSurface.textSecondary(context)
                                .withValues(alpha: 0.9),
                            fontSize: AgcType.caption,
                          ),
                        ),
                      ),
                      if (showArrow)
                        AgcGlyphIcon(
                            glyph: AgcGlyph.chevron,
                            color: AgcSurface.textSecondary(context),
                            size: 18),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PremiumTile extends StatelessWidget {
  const _PremiumTile({
    required this.title,
    required this.icon,
    required this.accent,
    this.subtitle,
    this.onTap,
    this.showArrow = true,
    this.enabled = true,
    this.layout = AgcFeatureTileLayout.vertical,
    this.dense = false,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final Color accent;
  final VoidCallback? onTap;
  final bool showArrow;
  final bool enabled;
  final AgcFeatureTileLayout layout;
  final bool dense;

  static const _stripeWidth = 2.0;

  double get _contentPadding => dense ? AgcSpacing.sm : AgcSpacing.md;

  double get _iconSize => dense ? 36 : 40;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AgcRadius.lg);
    final pad = _contentPadding;

    return Material(
      color: Colors.transparent,
      borderRadius: radius,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        splashColor: AgcSurface.accent(context).withValues(alpha: 0.10),
        highlightColor: AgcSurface.accent(context).withValues(alpha: 0.05),
        child: Ink(
          // 与首页主卡同一套玻璃材质：白霜渐变 + 亮边 + 轻投影。
          // 原来是不透明 panel + 灰描边，放在有色背景上就是一块深板。
          decoration: agcGlassCard(context, radius: AgcRadius.lg),
          child: ClipRRect(
            borderRadius: radius,
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  child: Container(
                    width: _stripeWidth,
                    color: accent.withValues(alpha: enabled ? 0.92 : 0.40),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    pad + _stripeWidth,
                    pad,
                    pad,
                    pad,
                  ),
                  child: layout == AgcFeatureTileLayout.horizontal
                      ? _buildHorizontalContent(context)
                      : _buildVerticalContent(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildIconBadge(BuildContext context) {
    return Container(
      width: _iconSize,
      height: _iconSize,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AgcRadius.badge),
        border: Border.all(color: AgcSurface.line(context)),
      ),
      child: Icon(
        icon,
        color: enabled ? accent : AgcSurface.textTertiary(context),
        size: dense ? 20 : 22,
      ),
    );
  }

  Widget _buildTitleBlock(BuildContext context, {bool expanded = false}) {
    final titleWidget = Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: enabled
            ? AgcSurface.textPrimary(context)
            : AgcSurface.textSecondary(context),
        fontSize: AgcType.subtitle,
        fontWeight: AgcType.medium,
        letterSpacing: 0.15,
      ),
    );

    if (subtitle == null) {
      return expanded ? Expanded(child: titleWidget) : titleWidget;
    }

    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        titleWidget,
        const SizedBox(height: 2),
        Text(
          subtitle!,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: AgcSurface.textSecondary(context)
                .withValues(alpha: enabled ? 1.0 : 0.72),
            fontSize: AgcType.caption,
          ),
        ),
      ],
    );

    return expanded ? Expanded(child: column) : column;
  }

  Widget _buildHorizontalContent(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _buildIconBadge(context),
        SizedBox(width: dense ? AgcSpacing.sm : AgcSpacing.md),
        _buildTitleBlock(context, expanded: true),
        if (showArrow)
          AgcGlyphIcon(
            glyph: AgcGlyph.chevron,
            color: AgcSurface.textTertiary(context),
            size: 18,
          ),
      ],
    );
  }

  Widget _buildVerticalContent(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildIconBadge(context),
        // 固定小间距而非 Spacer：卡片变高时不会再把图标和文字拉开，
        // 手机端配合固定行高（108）使用，避免中间大片空白。
        SizedBox(height: dense ? 10 : 12),
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: enabled
                ? AgcSurface.textPrimary(context)
                : AgcSurface.textSecondary(context),
            fontSize: AgcType.subtitle,
            fontWeight: AgcType.medium,
            letterSpacing: 0.15,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Row(
            // 副标题放开到两行后，箭头对齐首行而不是垂直居中，
            // 否则短文案时箭头会漂到卡片中段。
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  subtitle!,
                  // 两行：一行截断会让每张卡都以「…」收尾，
                  // 那比字号小一号更伤质感。行高 1.35 保证两行不顶到箭头。
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AgcSurface.textSecondary(context)
                        .withValues(alpha: enabled ? 1.0 : 0.72),
                    fontSize: AgcType.caption,
                    height: 1.35,
                  ),
                ),
              ),
              if (showArrow)
                AgcGlyphIcon(
                  glyph: AgcGlyph.chevron,
                  color: AgcSurface.textTertiary(context),
                  size: 18,
                ),
            ],
          ),
        ] else if (showArrow) ...[
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: AgcGlyphIcon(
              glyph: AgcGlyph.chevron,
              color: AgcSurface.textTertiary(context),
              size: 18,
            ),
          ),
        ],
      ],
    );
  }
}
