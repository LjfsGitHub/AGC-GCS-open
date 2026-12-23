import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../models/forum_models.dart';
import '../providers/auth_provider.dart';
import '../providers/forum_provider.dart';
import '../theme/agc_tokens.dart';
import '../utils/api_error_localizer.dart';
import '../utils/app_text.dart';
import '../widgets/agc/agc_empty_state.dart';
import '../widgets/auto_localized_text.dart';
import '../services/dynamic_content_localizer.dart';
import '../widgets/forum/forum_config_feed.dart';
import '../widgets/forum/forum_login_gate.dart';
import '../widgets/forum/forum_mixed_feed.dart';
import '../widgets/forum/forum_post_feed.dart';
import '../services/param_config_upload_service.dart';
import 'forum_config_detail_screen.dart';
import 'forum_create_post_screen.dart';
import 'forum_post_detail_screen.dart';
import 'forum_search_screen.dart';

class ForumHomeScreen extends StatefulWidget {
  const ForumHomeScreen({super.key});

  @override
  State<ForumHomeScreen> createState() => _ForumHomeScreenState();
}

class _ForumHomeScreenState extends State<ForumHomeScreen>
    with AutomaticKeepAliveClientMixin {
  final _scrollController = ScrollController();
  final _configService = ParamConfigUploadService();

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<ForumProvider>().ensureInitialized();
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      context.read<ForumProvider>().loadMore();
    }
  }

  void _openCreatePost() {
    final l10n = AppLocalizations.of(context)!;
    final auth = context.read<AuthProvider>();
    if (!auth.isLoggedIn) {
      forumRequireLogin(
        context,
        message: l10n.forumLoginToPost,
        onLoggedIn: () {},
      );
      return;
    }
    ForumCreatePostScreen.show(context);
  }

  void _onLike(int postId) {
    final l10n = AppLocalizations.of(context)!;
    final auth = context.read<AuthProvider>();
    if (!auth.isLoggedIn) {
      forumRequireLogin(
        context,
        message: l10n.forumLoginToLike,
        onLoggedIn: () {},
      );
      return;
    }
    context.read<ForumProvider>().togglePostLike(postId).catchError((Object e) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            localizeUserApiError(l10n, e, fallback: l10n.operationFailed),
          ),
        ),
      );
      return false;
    });
  }

  void _onConfigLike(ParamConfigInfo config) {
    final l10n = AppLocalizations.of(context)!;
    final auth = context.read<AuthProvider>();
    if (!auth.isLoggedIn) {
      forumRequireLogin(
        context,
        message: l10n.forumLoginToLike,
        onLoggedIn: () {},
      );
      return;
    }
    context
        .read<ForumProvider>()
        .toggleConfigLike(config)
        .catchError((Object e) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            localizeUserApiError(l10n, e, fallback: l10n.operationFailed),
          ),
        ),
      );
      return false;
    });
  }

  void _openConfigDetail(ParamConfigInfo config) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ForumConfigDetailScreen(
          config: config,
          service: _configService,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreatePost,
        icon: const Icon(Icons.edit_outlined),
        label: Text(l10n.forumCreatePost),
      ),
      body: Stack(
        children: [
          SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Selector<ForumProvider, (List<ForumCategory>, bool, int?)>(
              selector: (_, forum) => (
                forum.categories,
                forum.configShareMode,
                forum.selectedCategoryId,
              ),
              builder: (context, data, _) {
                final (categories, configShareMode, selectedCategoryId) = data;
                return SizedBox(
                  height: 48,
                  child: Row(
                    children: [
                      if (categories.isNotEmpty)
                        Expanded(
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            // 原来只有 left：最后一个分类会被搜索按钮贴着硬切，
                            // 补 right 让它可以完整滚出来
                            padding: const EdgeInsets.only(
                              left: AgcSpacing.md,
                              right: AgcSpacing.md,
                            ),
                            children: [
                              Padding(
                                padding:
                                    const EdgeInsets.only(right: AgcSpacing.sm),
                                child: FilterChip(
                                  label: Text(l10n.forumAllCategories),
                                  selected: !configShareMode &&
                                      selectedCategoryId == null,
                                  onSelected: (_) => context
                                      .read<ForumProvider>()
                                      .selectCategory(null),
                                ),
                              ),
                              Padding(
                                padding:
                                    const EdgeInsets.only(right: AgcSpacing.sm),
                                child: FilterChip(
                                  label: Text(l10n.forumConfigShare),
                                  selected: configShareMode,
                                  onSelected: (_) => context
                                      .read<ForumProvider>()
                                      .selectConfigShare(),
                                ),
                              ),
                              for (final cat in categories)
                                Padding(
                                  padding: const EdgeInsets.only(
                                      right: AgcSpacing.sm),
                                  child: FilterChip(
                                    label: _ForumCategoryChipLabel(
                                      category: cat,
                                    ),
                                    selected: !configShareMode &&
                                        selectedCategoryId == cat.id,
                                    onSelected: (_) => context
                                        .read<ForumProvider>()
                                        .selectCategory(cat.id),
                                  ),
                                ),
                            ],
                          ),
                        )
                      else
                        const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.search),
                        tooltip: l10n.forumSearch,
                        onPressed: () => Navigator.of(context).push<void>(
                          MaterialPageRoute<void>(
                            builder: (_) => const ForumSearchScreen(),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            Expanded(
              child: Consumer<ForumProvider>(
                builder: (context, forum, _) =>
                    _buildFeed(context, forum, l10n),
              ),
            ),
          ],
        ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeed(
    BuildContext context,
    ForumProvider forum,
    AppLocalizations l10n,
  ) {
    if (forum.configShareMode) {
      return _buildConfigFeed(context, forum, l10n);
    }
    final includeConfigs = forum.includeSharedConfigsInFeed;
    final hasPosts = forum.posts.isNotEmpty;
    final hasConfigs = includeConfigs && forum.sharedConfigs.isNotEmpty;
    final hasAny = hasPosts || hasConfigs;

    if (forum.loading && !hasAny) {
      return const Center(child: CircularProgressIndicator());
    }
    if (forum.error != null && !hasPosts && !forum.loading) {
      return AgcEmptyState(
        icon: Icons.error_outline,
        title: l10n.forumLoadFailed,
        message: forum.error,
        actionLabel: l10n.retry,
        onAction: () => context.read<ForumProvider>().refresh(),
      );
    }
    if (!hasAny) {
      return AgcEmptyState(
        icon: Icons.forum_outlined,
        title: l10n.forumEmpty,
        message: l10n.forumEmptyHint,
        actionLabel: l10n.forumCreatePost,
        onAction: _openCreatePost,
      );
    }
    return RefreshIndicator(
      onRefresh: () => context.read<ForumProvider>().refresh(),
      child: includeConfigs
          ? ForumMixedFeed(
              // 发帖 FAB 悬浮在右下，列表底部留出它的高度，
              // 否则最后一张卡的点赞/评论行会被压在按钮下面
              bottomInset: 88,
              posts: forum.posts,
              configs: forum.sharedConfigs,
              scrollController: _scrollController,
              service: _configService,
              loadingMore: forum.loadingMore,
              onPostTap: (post) => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => ForumPostDetailScreen(postId: post.id),
                ),
              ),
              onPostLike: (post) => _onLike(post.id),
              configThreads: forum.configThreads,
              configsLoading: forum.sharedConfigsLoading,
              configsFailureCount: forum.configsFailureCount,
              onRetryConfigs: () =>
                  context.read<ForumProvider>().retryConfigs(),
              onConfigLike: _onConfigLike,
              onConfigTap: _openConfigDetail,
            )
          : ForumPostFeed(
              posts: forum.posts,
              scrollController: _scrollController,
              loadingMore: forum.loadingMore,
              onPostTap: (post) => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => ForumPostDetailScreen(postId: post.id),
                ),
              ),
              onPostLike: (post) => _onLike(post.id),
            ),
    );
  }

  Widget _buildConfigFeed(
    BuildContext context,
    ForumProvider forum,
    AppLocalizations l10n,
  ) {
    if (forum.loading && forum.sharedConfigs.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (forum.configError != null && forum.sharedConfigs.isEmpty) {
      return AgcEmptyState(
        icon: Icons.error_outline,
        title: l10n.forumConfigLoadFailed,
        message: forum.configError,
        actionLabel: l10n.retry,
        onAction: () => context.read<ForumProvider>().refresh(),
      );
    }
    if (forum.sharedConfigs.isEmpty) {
      return AgcEmptyState(
        icon: Icons.cloud_off_outlined,
        title: l10n.forumConfigEmpty,
        message: l10n.paramConfigNoConfigs,
      );
    }
    final partial = forum.configsFailureCount > 0;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(AgcSpacing.md, AgcSpacing.sm,
              AgcSpacing.md, AgcSpacing.xs),
          child: Row(
            children: [
              Text(
                AppText.tr(
                  '共 ${forum.sharedConfigs.length} 条配置分享',
                  '${forum.sharedConfigs.length} shared configs',
                ),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
              const Spacer(),
              if (forum.sharedConfigsLoading)
                const SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
        ),
        if (partial)
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AgcSpacing.md, 0, AgcSpacing.md, AgcSpacing.xs),
            child: ForumConfigsLoadBanner(
              message: AppText.tr(
                '有 ${forum.configsFailureCount} 项加载失败，点击重试',
                '${forum.configsFailureCount} item(s) failed, tap to retry',
              ),
              onTap: () => context.read<ForumProvider>().retryConfigs(),
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => context.read<ForumProvider>().refresh(),
            child: ForumConfigFeed(
              configs: forum.sharedConfigs,
              scrollController: _scrollController,
              service: _configService,
              configThreads: forum.configThreads,
              onConfigLike: _onConfigLike,
              onConfigTap: _openConfigDetail,
            ),
          ),
        ),
      ],
    );
  }
}

class _ForumCategoryChipLabel extends StatelessWidget {
  const _ForumCategoryChipLabel({required this.category});

  final ForumCategory category;

  @override
  Widget build(BuildContext context) {
    final mapped = DynamicContentLocalizer.instance
        .forumCategoryLabel(context, category.slug);
    if (mapped != null) {
      return Text(mapped);
    }
    return AutoLocalizedText(category.name);
  }
}
