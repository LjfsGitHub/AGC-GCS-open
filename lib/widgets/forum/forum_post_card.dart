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

/// 论坛帖子卡片布局：列表（窄屏）/ 网格（宽屏多列）。
enum ForumPostCardVariant { list, grid }

class ForumPostCard extends StatelessWidget {
  const ForumPostCard({
    super.key,
    required this.post,
    required this.onTap,
    this.onLike,
    this.onCommentTap,
    this.variant = ForumPostCardVariant.list,
  });

  final ForumPostSummary post;
  final VoidCallback onTap;
  final VoidCallback? onLike;
  final VoidCallback? onCommentTap;
  final ForumPostCardVariant variant;

  bool get _isGrid => variant == ForumPostCardVariant.grid;

  Widget _buildImagePreview() {
    final urls = post.imageUrls;
    if (urls.isEmpty) return const SizedBox.shrink();

    if (urls.length == 1) {
      // 单图按原图比例显示（以前固定 4:3/16:9 + cover，竖幅或超宽照片会被裁掉大半）
      return _imageCell(urls.first, adaptive: true);
    }

    return AspectRatio(
      aspectRatio: 1,
      child: _ForumImageGrid(urls: urls.take(4).toList()),
    );
  }

  Widget _imageCell(String url, {bool adaptive = false}) {
    return AppCachedNetworkImage(
      imageUrl: ApiService.forumImageUrl(url),
      width: adaptive ? null : double.infinity,
      height: adaptive ? null : double.infinity,
      fit: BoxFit.cover,
      adaptiveAspectRatio: adaptive,
      fallbackAspectRatio: _isGrid ? 4 / 3 : 16 / 9,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final avatarUrl = ApiService.forumAvatarUrl(post.author.avatarUrl);
    final hasImage = post.imageUrls.isNotEmpty;

    return Card(
      margin: _isGrid
          ? const EdgeInsets.only(bottom: AgcSpacing.md)
          : const EdgeInsets.symmetric(
              horizontal: AgcSpacing.md,
              vertical: AgcSpacing.xs,
            ),
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      // 与首页/工具页同一套玻璃：白霜底 + 亮边。
      // Card 不支持渐变，这里用等价的平铺半透明白。
      color: Theme.of(context).brightness == Brightness.light
          ? const Color(0x8AFFFFFF)
          : Colors.white.withValues(alpha: 0.10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AgcRadius.lg),
        side: BorderSide(color: agcGlassEdge(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
            if (hasImage) _buildImagePreview(),
            Padding(
              padding: EdgeInsets.fromLTRB(
                _isGrid ? AgcSpacing.sm : AgcSpacing.md,
                _isGrid ? AgcSpacing.sm : AgcSpacing.md,
                _isGrid ? AgcSpacing.sm : AgcSpacing.md,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: _isGrid ? 13 : 16,
                        backgroundColor:
                            scheme.primary.withValues(alpha: 0.12),
                        child: avatarUrl.isNotEmpty
                            ? ClipOval(
                                child: AppCachedNetworkImage(
                                  imageUrl: avatarUrl,
                                  width: _isGrid ? 26 : 32,
                                  height: _isGrid ? 26 : 32,
                                  fit: BoxFit.cover,
                                ),
                              )
                            : Text(
                                post.author.nickname.isNotEmpty
                                    ? post.author.nickname[0]
                                    : '?',
                                style: TextStyle(
                                  color: scheme.primary,
                                  fontSize: _isGrid ? AgcType.caption : AgcType.body,
                                ),
                              ),
                      ),
                      const SizedBox(width: AgcSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              post.author.nickname,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelLarge
                                  ?.copyWith(fontSize: _isGrid ? AgcType.label : null),
                            ),
                            Text(
                              formatForumDisplayTime(post.createdAt, l10n),
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: AgcSurface.textSecondary(context),
                                    fontSize: _isGrid ? AgcType.caption : null,
                                  ),
                            ),
                          ],
                        ),
                      ),
                      if (post.isPinned)
                        Icon(Icons.push_pin, size: 14, color: scheme.primary),
                      // Guideline 1.2：每条 UGC 都提供举报与屏蔽入口。
                      // 自己的帖子不显示（删除入口在详情页）。
                      ForumModerationMenu(
                        author: post.author,
                        targetType: 'post',
                        targetId: post.id,
                        iconSize: _isGrid ? 16 : 20,
                        isOwnContent: context.watch<AuthProvider>().userId ==
                            post.author.id,
                      ),
                    ],
                  ),
                  SizedBox(height: _isGrid ? AgcSpacing.sm : AgcSpacing.md),
                  AutoLocalizedText(
                    post.title,
                    maxLines: _isGrid ? 2 : 3,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: AgcType.semibold,
                          fontSize: _isGrid ? AgcType.subtitle : null,
                          height: 1.25,
                        ),
                  ),
                  if (post.body.isNotEmpty) ...[
                    const SizedBox(height: AgcSpacing.xs),
                    AutoLocalizedText(
                      post.body,
                      maxLines: _isGrid ? 2 : 3,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: AgcSurface.textSecondary(context),
                            fontSize: _isGrid ? AgcType.label : null,
                            height: 1.35,
                          ),
                    ),
                  ],
                  const SizedBox(height: AgcSpacing.sm),
                ],
              ),
            ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              _isGrid ? AgcSpacing.sm : AgcSpacing.md,
              AgcSpacing.xs,
              _isGrid ? AgcSpacing.sm : AgcSpacing.md,
              _isGrid ? AgcSpacing.sm : AgcSpacing.md,
            ),
            child: Column(
              children: [
                Divider(
                  height: 1,
                  color: AgcSurface.line(context).withValues(alpha: 0.5),
                ),
                const SizedBox(height: AgcSpacing.xs),
                Row(
                  children: [
                    _ActionChip(
                      icon: post.likedByMe
                          ? Icons.favorite
                          : Icons.favorite_border,
                      label: '${post.likeCount}',
                      color: post.likedByMe
                          ? scheme.error
                          : AgcSurface.textSecondary(context),
                      onTap: onLike,
                    ),
                    const SizedBox(width: AgcSpacing.md),
                    _ActionChip(
                      icon: Icons.chat_bubble_outline,
                      label: '${post.commentCount}',
                      color: AgcSurface.textSecondary(context),
                      onTap: onCommentTap ?? onTap,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 多图宫格：2 张横排，3 张上二下一，4 张 2×2。
class _ForumImageGrid extends StatelessWidget {
  const _ForumImageGrid({required this.urls});

  final List<String> urls;

  static const _gap = 2.0;

  @override
  Widget build(BuildContext context) {
    final n = urls.length;
    if (n == 2) {
      return Row(
        children: [
          Expanded(child: _cell(urls[0])),
          const SizedBox(width: _gap),
          Expanded(child: _cell(urls[1])),
        ],
      );
    }
    if (n == 3) {
      return Column(
        children: [
          Expanded(
            child: Row(
              children: [
                Expanded(child: _cell(urls[0])),
                const SizedBox(width: _gap),
                Expanded(child: _cell(urls[1])),
              ],
            ),
          ),
          const SizedBox(height: _gap),
          Expanded(child: _cell(urls[2])),
        ],
      );
    }
    return Column(
      children: [
        Expanded(
          child: Row(
            children: [
              Expanded(child: _cell(urls[0])),
              const SizedBox(width: _gap),
              Expanded(child: _cell(urls[1])),
            ],
          ),
        ),
        const SizedBox(height: _gap),
        Expanded(
          child: Row(
            children: [
              Expanded(child: _cell(urls[2])),
              const SizedBox(width: _gap),
              Expanded(child: _cell(urls[3])),
            ],
          ),
        ),
      ],
    );
  }

  Widget _cell(String url) {
    return ClipRect(
      child: AppCachedNetworkImage(
        imageUrl: ApiService.forumImageUrl(url),
        width: double.infinity,
        height: double.infinity,
        fit: BoxFit.cover,
      ),
    );
  }
}

class _ActionChip extends StatelessWidget {
  const _ActionChip({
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
