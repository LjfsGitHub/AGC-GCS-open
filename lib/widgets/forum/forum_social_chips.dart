import 'package:flutter/material.dart';

import '../../theme/agc_tokens.dart';

/// 论坛卡片底部点赞 / 评论计数。
class ForumSocialChips extends StatelessWidget {
  const ForumSocialChips({
    super.key,
    required this.likeCount,
    required this.commentCount,
    this.likedByMe = false,
    this.onLike,
    this.onCommentTap,
  });

  final int likeCount;
  final int commentCount;
  final bool likedByMe;
  final VoidCallback? onLike;
  final VoidCallback? onCommentTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        _Chip(
          icon: likedByMe ? Icons.favorite : Icons.favorite_border,
          label: '$likeCount',
          color: likedByMe
              ? scheme.error
              : AgcSurface.textSecondary(context),
          onTap: onLike,
        ),
        const SizedBox(width: AgcSpacing.md),
        _Chip(
          icon: Icons.chat_bubble_outline,
          label: '$commentCount',
          color: AgcSurface.textSecondary(context),
          onTap: onCommentTap,
        ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.icon,
    required this.label,
    required this.color,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AgcRadius.sm),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 40),
        child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AgcSpacing.sm,
          vertical: AgcSpacing.xs,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color),
            ),
          ],
        ),
        ),
      ),
    );
  }
}
