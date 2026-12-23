import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../models/forum_models.dart';
import '../providers/auth_provider.dart';
import '../providers/forum_provider.dart';
import '../services/api_service.dart';
import '../theme/agc_tokens.dart';
import '../utils/forum_time_format.dart';
import '../utils/ugc_content_filter.dart';
import '../widgets/agc/agc_empty_state.dart';
import '../widgets/cached_network_image.dart';
import '../widgets/forum/forum_comment_tile.dart';
import '../widgets/forum/forum_image_viewer.dart';
import '../widgets/forum/forum_login_gate.dart';
import '../widgets/forum/forum_moderation_menu.dart';
import '../utils/app_text.dart';

class ForumPostDetailScreen extends StatefulWidget {
  const ForumPostDetailScreen({super.key, required this.postId});

  final int postId;

  @override
  State<ForumPostDetailScreen> createState() => _ForumPostDetailScreenState();
}

class _ForumPostDetailScreenState extends State<ForumPostDetailScreen> {
  final _commentController = TextEditingController();
  final _commentFocus = FocusNode();
  int? _replyParentId;
  bool _submittingComment = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<ForumProvider>().loadPostDetail(widget.postId);
    });
  }

  @override
  void dispose() {
    _commentController.dispose();
    _commentFocus.dispose();
    super.dispose();
  }

  Future<void> _toggleLike() async {
    final auth = context.read<AuthProvider>();
    final l10n = AppLocalizations.of(context)!;
    if (!auth.isLoggedIn) {
      forumRequireLogin(context,
          message: l10n.forumLoginToLike, onLoggedIn: () {});
      return;
    }
    try {
      await context.read<ForumProvider>().togglePostLike(widget.postId);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e')),
      );
    }
  }

  Future<void> _submitComment() async {
    final auth = context.read<AuthProvider>();
    final l10n = AppLocalizations.of(context)!;
    if (!auth.isLoggedIn) {
      forumRequireLogin(context,
          message: l10n.forumLoginToReply, onLoggedIn: () {});
      return;
    }
    final body = _commentController.text.trim();
    if (body.isEmpty) return;
    // Guideline 1.2：评论同样做发布前过滤。
    final rejected = UgcContentFilter.checkComment(body);
    if (rejected != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(rejected)),
      );
      return;
    }
    setState(() => _submittingComment = true);
    final forumProvider = context.read<ForumProvider>();
    try {
      await forumProvider.addComment(
        postId: widget.postId,
        body: body,
        parentId: _replyParentId,
      );
      if (!mounted) return;
      _commentController.clear();
      setState(() => _replyParentId = null);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${l10n.forumReplyFailed}: $e')),
      );
    } finally {
      if (mounted) setState(() => _submittingComment = false);
    }
  }

  Future<void> _deletePost() async {
    final auth = context.read<AuthProvider>();
    final l10n = AppLocalizations.of(context)!;
    if (!auth.isLoggedIn) return;

    final detail = context.read<ForumProvider>().currentPost;
    if (detail == null) return;
    if (auth.userId != detail.post.author.id) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.forumDelete),
        content: Text(l10n.forumDeleteConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.forumDelete),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    try {
      await context.read<ForumProvider>().deletePost(widget.postId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.forumDeleteSuccess)),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${l10n.forumDeleteFailed}: $e')),
      );
    }
  }

  Future<void> _reportPost() async {
    final auth = context.read<AuthProvider>();
    final l10n = AppLocalizations.of(context)!;
    if (!auth.isLoggedIn) {
      forumRequireLogin(context,
          message: l10n.forumLoginToReport, onLoggedIn: () {});
      return;
    }
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final c = TextEditingController();
        return AlertDialog(
          title: Text(l10n.forumReport),
          content: TextField(
            controller: c,
            decoration: InputDecoration(hintText: l10n.forumReportReason),
            maxLines: 3,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, c.text.trim()),
              child: Text(l10n.forumReport),
            ),
          ],
        );
      },
    );
    if (reason == null) return;
    if (!mounted) return;
    final forumProvider = context.read<ForumProvider>();
    try {
      await forumProvider.report(
        targetType: 'post',
        targetId: widget.postId,
        reason: reason,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.forumReportSubmitted)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e')),
      );
    }
  }

  Future<void> _deleteComment(int commentId) async {
    final l10n = AppLocalizations.of(context)!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          Localizations.localeOf(context).languageCode.startsWith('zh')
              ? AppText.ui('删除评论')
              : 'Delete comment',
        ),
        content: Text(
          Localizations.localeOf(context).languageCode.startsWith('zh')
              ? AppText.ui('确定删除这条评论？')
              : 'Delete this comment?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.forumDelete),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await context.read<ForumProvider>().deleteComment(
            commentId: commentId,
            postId: widget.postId,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            Localizations.localeOf(context).languageCode.startsWith('zh')
                ? AppText.ui('评论已删除')
                : 'Comment deleted',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${l10n.forumDeleteFailed}: $e')),
      );
    }
  }

  bool _canDeleteComment(ForumComment comment, int? postAuthorId) {
    final auth = context.read<AuthProvider>();
    if (!auth.isLoggedIn || auth.userId == null) return false;
    if (auth.userId == comment.author.id) return true;
    if (postAuthorId != null && auth.userId == postAuthorId) return true;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final forum = context.watch<ForumProvider>();
    final auth = context.watch<AuthProvider>();
    final detail = forum.currentPost;

    if (forum.detailLoading && detail == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.forumPostDetail)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (forum.detailError != null && detail == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.forumPostDetail)),
        body: AgcEmptyState(
          icon: Icons.error_outline,
          title: l10n.forumLoadFailed,
          message: forum.detailError,
          actionLabel: l10n.retry,
          onAction: () =>
              context.read<ForumProvider>().loadPostDetail(widget.postId),
        ),
      );
    }

    if (detail == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.forumPostDetail)),
        body: AgcEmptyState(
            icon: Icons.forum_outlined, title: l10n.forumNotFound),
      );
    }

    final post = detail.post;
    final avatarUrl = ApiService.forumAvatarUrl(post.author.avatarUrl);
    final isOwnPost =
        auth.isLoggedIn && auth.userId != null && auth.userId == post.author.id;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.forumPostDetail),
        actions: [
          if (isOwnPost)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: _deletePost,
              tooltip: l10n.forumDelete,
            )
          else
            IconButton(
              icon: const Icon(Icons.flag_outlined),
              onPressed: _reportPost,
              tooltip: l10n.forumReport,
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                      AgcSpacing.lg, AgcSpacing.lg, AgcSpacing.lg, 0),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: AgcRadius.lg,
                              child: avatarUrl.isNotEmpty
                                  ? ClipOval(
                                      child: AppCachedNetworkImage(
                                        imageUrl: avatarUrl,
                                        width: 36,
                                        height: 36,
                                        fit: BoxFit.cover,
                                      ),
                                    )
                                  : Text(post.author.nickname.isNotEmpty
                                      ? post.author.nickname[0]
                                      : '?'),
                            ),
                            const SizedBox(width: AgcSpacing.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    post.author.nickname,
                                    style:
                                        Theme.of(context).textTheme.titleSmall,
                                  ),
                                  Text(
                                    formatForumDisplayTime(
                                        post.createdAt, l10n),
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                          color:
                                              AgcSurface.textSecondary(context),
                                        ),
                                  ),
                                ],
                              ),
                            ),
                            ForumModerationMenu(
                              author: post.author,
                              targetType: 'post',
                              targetId: post.id,
                              isOwnContent: isOwnPost,
                              // 屏蔽后该帖子已从信息流移除，直接退回列表。
                              onBlocked: () {
                                if (Navigator.of(context).canPop()) {
                                  Navigator.of(context).pop();
                                }
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: AgcSpacing.md),
                        Text(
                          post.title,
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(
                                fontWeight: AgcType.semibold,
                              ),
                        ),
                        const SizedBox(height: AgcSpacing.sm),
                        Text(post.body),
                        if (post.imageUrls.isNotEmpty) ...[
                          const SizedBox(height: AgcSpacing.md),
                          for (var i = 0; i < post.imageUrls.length; i++)
                            Padding(
                              padding: EdgeInsets.only(
                                bottom: i == post.imageUrls.length - 1
                                    ? 0
                                    : AgcSpacing.sm,
                              ),
                              child: GestureDetector(
                                onTap: () => showForumImageViewer(
                                  context,
                                  relativeUrls: post.imageUrls,
                                  initialIndex: i,
                                ),
                                child: ClipRRect(
                                  borderRadius:
                                      BorderRadius.circular(AgcRadius.md),
                                  // 按原图比例铺满正文宽度（以前固定 160×120 裁切，
                                  // 竖幅/超宽照片比例失真）。超高图限制最大高度。
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxHeight: 320,
                                    ),
                                    child: AppCachedNetworkImage(
                                      imageUrl: ApiService.forumImageUrl(
                                        post.imageUrls[i],
                                      ),
                                      fit: BoxFit.cover,
                                      adaptiveAspectRatio: true,
                                      fallbackAspectRatio: 4 / 3,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                        const SizedBox(height: AgcSpacing.md),
                        Row(
                          children: [
                            IconButton(
                              onPressed: _toggleLike,
                              icon: Icon(
                                post.likedByMe
                                    ? Icons.favorite
                                    : Icons.favorite_border,
                                color: post.likedByMe
                                    ? Theme.of(context).colorScheme.error
                                    : null,
                              ),
                            ),
                            Text('${post.likeCount}'),
                            const SizedBox(width: AgcSpacing.lg),
                            IconButton(
                              onPressed: auth.isLoggedIn
                                  ? () => _commentFocus.requestFocus()
                                  : () => forumRequireLogin(
                                        context,
                                        message: l10n.forumLoginToReply,
                                        onLoggedIn: () {},
                                      ),
                              icon: const Icon(Icons.chat_bubble_outline),
                              tooltip: l10n.forumComments,
                            ),
                            Text('${post.commentCount}'),
                          ],
                        ),
                        const Divider(),
                        Text(
                          l10n.forumComments,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        if (detail.comments.isEmpty)
                          Padding(
                            padding:
                                const EdgeInsets.only(top: AgcSpacing.sm),
                            child: Text(
                              AppText.tr(
                                '还没有评论，来说两句',
                                'No comments yet. Be the first!',
                              ),
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: AgcSurface.textSecondary(context),
                                  ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                // 评论列表懒加载：避免评论很多时一帧内构建整棵评论树导致卡顿。
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                      AgcSpacing.lg, 0, AgcSpacing.lg, AgcSpacing.lg),
                  sliver: SliverList.builder(
                    itemCount: detail.comments.length,
                    itemBuilder: (context, index) {
                      final c = detail.comments[index];
                      return ForumCommentTile(
                        comment: c,
                        onReply: auth.isLoggedIn
                            ? () {
                                setState(() => _replyParentId = c.id);
                                _commentController.text =
                                    '@${c.author.nickname} ';
                              }
                            : null,
                        onDelete: _canDeleteComment(c, post.author.id)
                            ? (comment) => _deleteComment(comment.id)
                            : null,
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          if (!auth.isLoggedIn)
            ForumLoginGate(
              message: l10n.forumLoginToReply,
              compact: true,
            )
          else
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(AgcSpacing.sm),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _commentController,
                        focusNode: _commentFocus,
                        decoration: InputDecoration(
                          hintText: l10n.forumReplyHint,
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                        maxLines: 3,
                        minLines: 1,
                      ),
                    ),
                    const SizedBox(width: AgcSpacing.sm),
                    IconButton(
                      onPressed: _submittingComment ? null : _submitComment,
                      icon: _submittingComment
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.send),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
