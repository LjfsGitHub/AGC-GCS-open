import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/forum_models.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../../theme/agc_tokens.dart';
import '../../utils/forum_time_format.dart';
import '../auto_localized_text.dart';
import '../cached_network_image.dart';
import 'forum_moderation_menu.dart';

class ForumCommentTile extends StatelessWidget {
  const ForumCommentTile({
    super.key,
    required this.comment,
    this.onReply,
    this.onDelete,
    this.depth = 0,
  });

  final ForumComment comment;
  final VoidCallback? onReply;
  final void Function(ForumComment comment)? onDelete;
  final int depth;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final avatarUrl = ApiService.forumAvatarUrl(comment.author.avatarUrl);
    return Padding(
      padding: EdgeInsets.only(
        left: depth * AgcSpacing.lg,
        top: AgcSpacing.sm,
        right: AgcSpacing.md,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor:
                Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
            child: avatarUrl.isNotEmpty
                ? ClipOval(
                    child: AppCachedNetworkImage(
                      imageUrl: avatarUrl,
                      width: 28,
                      height: 28,
                      fit: BoxFit.cover,
                    ),
                  )
                : Text(
                    comment.author.nickname.isNotEmpty
                        ? comment.author.nickname[0]
                        : '?',
                    style: TextStyle(
                      fontSize: AgcType.bodySmall,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
          ),
          const SizedBox(width: AgcSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      comment.author.nickname,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            fontWeight: AgcType.medium,
                          ),
                    ),
                    const SizedBox(width: AgcSpacing.sm),
                    Text(
                      formatForumDisplayTime(comment.createdAt, l10n),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AgcSurface.textSecondary(context),
                          ),
                    ),
                    const Spacer(),
                    if (onDelete != null)
                      IconButton(
                        onPressed: () => onDelete!(comment),
                        icon: const Icon(Icons.delete_outline, size: 18),
                        tooltip: l10n.forumDeleteComment,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 28,
                          minHeight: 28,
                        ),
                      ),
                    // Guideline 1.2：评论同样要能举报/屏蔽作者。
                    ForumModerationMenu(
                      author: comment.author,
                      targetType: 'comment',
                      targetId: comment.id,
                      iconSize: 16,
                      isOwnContent: context.watch<AuthProvider>().userId ==
                          comment.author.id,
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                AutoLocalizedText(comment.body),
                if (onReply != null)
                  TextButton(
                    onPressed: onReply,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AgcSpacing.sm,
                        vertical: AgcSpacing.xs,
                      ),
                      minimumSize: const Size(48, 36),
                      tapTargetSize: MaterialTapTargetSize.padded,
                    ),
                    child: Text(l10n.forumReply),
                  ),
                ...comment.replies.map(
                  (r) => ForumCommentTile(
                    comment: r,
                    depth: depth + 1,
                    onReply: onReply,
                    onDelete: onDelete,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
