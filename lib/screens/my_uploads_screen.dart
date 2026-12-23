import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:agc_flutter/l10n/app_localizations.dart';

import '../models/forum_models.dart';
import '../providers/auth_provider.dart';
import '../providers/forum_provider.dart';
import '../services/api_service.dart';
import '../theme/agc_tokens.dart';
import '../utils/forum_time_format.dart';
import '../widgets/agc/agc.dart';
import '../widgets/forum/forum_login_gate.dart';
import 'forum_post_detail_screen.dart';
import 'my_uploaded_configs_screen.dart';
import '../utils/app_text.dart';

bool _isZhLocale(BuildContext context) =>
    Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');

String _t(BuildContext context,
        {required String zh, required String en}) =>
    AppText.pick(context, zh: zh, en: en);

/// 我的上传配置 / 论坛帖子：设置页统一入口。
class MyUploadsScreen extends StatefulWidget {
  const MyUploadsScreen({super.key});

  @override
  State<MyUploadsScreen> createState() => _MyUploadsScreenState();
}

class _MyUploadsScreenState extends State<MyUploadsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final Set<int> _visitedTabs = {0};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(_onTabChanged);
  }

  void _onTabChanged() {
    final index = _tabController.index;
    if (_visitedTabs.contains(index)) return;
    setState(() => _visitedTabs.add(index));
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, auth, _) {
        if (!auth.isLoggedIn) {
          return AgcPageScaffold(
            title: _t(context, zh: '我的上传配置/论坛', en: 'My uploads & forum'),
            accentColor: AgcPalette.system,
            body: ForumLoginGate(
              message: _t(
                context,
                zh: AppText.ui('登录后查看与管理你发布的配置与论坛帖子'),
                en: 'Sign in to view and manage your shared configs and forum posts',
              ),
            ),
          );
        }

        return Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            title: Text(_t(context, zh: '我的上传配置/论坛', en: 'My uploads & forum')),
            bottom: TabBar(
              controller: _tabController,
              tabs: [
                _UploadsTabLabel(
                  text: _t(context, zh: '配置', en: 'Configs'),
                  showBadge: context.select<ForumProvider, bool>(
                    (forum) => forum.notificationSummary.configUnread.values
                        .any((count) => count > 0),
                  ),
                ),
                _UploadsTabLabel(
                  text: _t(context, zh: '论坛', en: 'Forum'),
                  showBadge: context.select<ForumProvider, bool>(
                    (forum) => forum.notificationSummary.postUnread.values
                        .any((count) => count > 0),
                  ),
                ),
              ],
            ),
          ),
          body: AnimatedBuilder(
            animation: _tabController,
            builder: (context, _) {
              return IndexedStack(
                index: _tabController.index,
                children: [
                  const MyUploadedConfigsTab(),
                  _visitedTabs.contains(1)
                      ? const MyForumPostsTab()
                      : const SizedBox.shrink(),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

class MyForumPostsTab extends StatefulWidget {
  const MyForumPostsTab({super.key});

  @override
  State<MyForumPostsTab> createState() => _MyForumPostsTabState();
}

class _MyForumPostsTabState extends State<MyForumPostsTab> {
  final _api = ApiService();
  final _scrollController = ScrollController();
  final List<ForumPostSummary> _posts = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;
  int _page = 1;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _load(refresh: true);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_hasMore || _loadingMore || _loading) return;
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _load();
    }
  }

  Future<void> _load({bool refresh = false}) async {
    if (refresh) {
      setState(() {
        _loading = true;
        _error = null;
        _page = 1;
        _hasMore = true;
      });
    } else {
      if (!_hasMore || _loadingMore) return;
      setState(() => _loadingMore = true);
    }

    try {
      final result = await _api.getMyForumPosts(
        page: refresh ? 1 : _page,
      );
      if (!mounted) return;
      setState(() {
        if (refresh) {
          _posts
            ..clear()
            ..addAll(result.items);
        } else {
          _posts.addAll(result.items);
        }
        _hasMore = result.hasMore;
        _page = (refresh ? 1 : _page) + 1;
        _loading = false;
        _loadingMore = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (refresh) _error = e.toString();
      });
    }
  }

  Future<void> _editPost(ForumPostSummary post) async {
    final titleController = TextEditingController(text: post.title);
    final bodyController = TextEditingController(text: post.body);
    var saving = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            Future<void> submit() async {
              setLocal(() => saving = true);
              try {
                await _api.updateForumPost(
                  id: post.id,
                  title: titleController.text.trim(),
                  body: bodyController.text.trim(),
                );
                if (ctx.mounted) Navigator.pop(ctx, true);
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('$e')),
                  );
                }
              } finally {
                if (ctx.mounted) setLocal(() => saving = false);
              }
            }

            return AlertDialog(
              title: Text(_t(context, zh: '编辑帖子', en: 'Edit post')),
              content: SizedBox(
                width: 480,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: titleController,
                        decoration: InputDecoration(
                          labelText: _t(context, zh: '标题', en: 'Title'),
                        ),
                        maxLength: 100,
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: bodyController,
                        decoration: InputDecoration(
                          labelText: _t(context, zh: '正文', en: 'Body'),
                        ),
                        minLines: 6,
                        maxLines: 12,
                        maxLength: 5000,
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(ctx, false),
                  child: Text(_t(context, zh: '取消', en: 'Cancel')),
                ),
                FilledButton(
                  onPressed: saving ? null : submit,
                  child: Text(saving
                      ? _t(context, zh: '保存中...', en: 'Saving...')
                      : _t(context, zh: '保存', en: 'Save')),
                ),
              ],
            );
          },
        );
      },
    );

    titleController.dispose();
    bodyController.dispose();
    if (ok == true) {
      await _load(refresh: true);
    }
  }

  Future<void> _deletePost(ForumPostSummary post) async {
    final l10n = AppLocalizations.of(context)!;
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
    if (ok != true) return;

    try {
      await _api.deleteForumPost(post.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.forumDeleteSuccess)),
      );
      await _load(refresh: true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${l10n.forumDeleteFailed}: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;

    if (_loading && _posts.isEmpty) {
      return Center(
        child: CircularProgressIndicator(color: scheme.onSurface),
      );
    }

    if (_error != null && _posts.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, style: TextStyle(color: scheme.error)),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => _load(refresh: true),
              child: Text(l10n.retry),
            ),
          ],
        ),
      );
    }

    if (_posts.isEmpty) {
      return Center(
        child: Text(
          _t(context, zh: '暂无论坛帖子', en: 'No forum posts yet'),
          style: TextStyle(color: scheme.onSurfaceVariant),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _load(refresh: true),
      child: ListView.separated(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        itemCount: _posts.length + (_loadingMore ? 1 : 0),
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          if (index >= _posts.length) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final post = _posts[index];
          final unreadCount =
              context.watch<ForumProvider>().unreadForPost(post.id);
          return Material(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(AgcRadius.md),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ForumPostDetailScreen(postId: post.id),
                  ),
                );
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            post.title,
                            style: TextStyle(
                              color: scheme.onSurface,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (unreadCount > 0) ...[
                            const SizedBox(height: 6),
                            _UnreadPill(
                              text: _t(
                                context,
                                zh: AppText.ui('有新互动'),
                                en: 'New activity',
                              ),
                            ),
                          ],
                          if (post.body.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              post.body,
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontSize: 13,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Text(
                                formatForumDisplayTime(post.createdAt, l10n),
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                  fontSize: 11,
                                ),
                              ),
                              const SizedBox(width: 8),
                              // 以前是「时间 · 2 · 0」纯数字，分不清赞还是评论，
                              // 容易把点赞当成有人回复。这里加图标区分。
                              Icon(Icons.favorite_border,
                                  size: 12, color: scheme.onSurfaceVariant),
                              const SizedBox(width: 2),
                              Text(
                                '${post.likeCount}',
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                  fontSize: 11,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(Icons.chat_bubble_outline,
                                  size: 12, color: scheme.onSurfaceVariant),
                              const SizedBox(width: 2),
                              Text(
                                '${post.commentCount}',
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    PopupMenuButton<String>(
                      onSelected: (value) {
                        if (value == 'edit') {
                          _editPost(post);
                        } else if (value == 'delete') {
                          _deletePost(post);
                        }
                      },
                      itemBuilder: (ctx) => [
                        PopupMenuItem(
                          value: 'edit',
                          child: Text(_t(context, zh: '编辑', en: 'Edit')),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text(_t(context, zh: '删除', en: 'Delete')),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _UploadsTabLabel extends StatelessWidget {
  const _UploadsTabLabel({required this.text, required this.showBadge});

  final String text;
  final bool showBadge;

  @override
  Widget build(BuildContext context) {
    return Tab(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text),
          if (showBadge) const SizedBox(width: 6),
          if (showBadge) const _UnreadDot(),
        ],
      ),
    );
  }
}

class _UnreadPill extends StatelessWidget {
  const _UnreadPill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: scheme.error.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AgcRadius.pill),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: scheme.error,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _UnreadDot extends StatelessWidget {
  const _UnreadDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.error,
        shape: BoxShape.circle,
      ),
    );
  }
}
