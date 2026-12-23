import 'package:flutter/material.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';

import '../../models/forum_models.dart';
import '../../services/param_config_upload_service.dart';
import '../../theme/agc_tokens.dart';
import '../../utils/app_text.dart';
import '../../utils/forum_time_format.dart';
import 'forum_config_card.dart';
import 'forum_lazy_config_tile.dart';
import 'forum_post_card.dart';
import 'forum_post_feed.dart';

sealed class _ForumFeedEntry {
  const _ForumFeedEntry(this.sortTime);

  final DateTime sortTime;
}

class _ForumFeedPost extends _ForumFeedEntry {
  _ForumFeedPost(this.post) : super(_time(post.createdAt));

  final ForumPostSummary post;

  static DateTime _time(String raw) =>
      parseForumServerTime(raw) ?? DateTime.fromMillisecondsSinceEpoch(0);
}

class _ForumFeedConfig extends _ForumFeedEntry {
  _ForumFeedConfig(this.config) : super(_time(config.uploadTime));

  final ParamConfigInfo config;

  static DateTime _time(String raw) =>
      parseForumServerTime(raw) ?? DateTime.fromMillisecondsSinceEpoch(0);
}

/// 「全部」瀑布流：帖子 + 网络配置按时间混排（懒加载）。
class ForumMixedFeed extends StatefulWidget {
  const ForumMixedFeed({
    super.key,
    required this.posts,
    required this.configs,
    required this.scrollController,
    required this.service,
    required this.onPostTap,
    required this.onPostLike,
    required this.onConfigTap,
    this.onConfigLike,
    this.configThreads = const {},
    this.loadingMore = false,
    this.configsLoading = false,
    this.configsFailureCount = 0,
    this.onRetryConfigs,
    this.maxContentWidth = 1400,
    this.bottomInset = 0,
  });

  final List<ForumPostSummary> posts;
  final List<ParamConfigInfo> configs;
  final ScrollController scrollController;
  final ParamConfigUploadService service;
  final void Function(ForumPostSummary post) onPostTap;
  final void Function(ForumPostSummary post) onPostLike;
  final void Function(ParamConfigInfo config) onConfigTap;
  final void Function(ParamConfigInfo config)? onConfigLike;
  final Map<String, ForumConfigThread> configThreads;
  final bool loadingMore;

  /// 「配置分享」这部分是否还在加载（混排视图里帖子先出来，配置后到）
  final bool configsLoading;

  /// 上次拉配置列表失败的条目数，>0 时提示可重试
  final int configsFailureCount;

  /// 点击「加载失败，重试」
  final VoidCallback? onRetryConfigs;

  final double maxContentWidth;

  /// 列表底部额外留白：给悬浮按钮（如「发帖」FAB）让位，
  /// 否则最后一张卡的互动行会被压在按钮下面。
  final double bottomInset;

  @override
  State<ForumMixedFeed> createState() => _ForumMixedFeedState();
}

class _ForumMixedFeedState extends State<ForumMixedFeed> {
  // 混排排序结果缓存：仅在 posts/configs 真正变化时重排，避免每次 build（含
  // LayoutBuilder 频繁回调 / Consumer 通知）都对全量列表做 O(n log n) 排序。
  List<_ForumFeedEntry> _entries = const [];

  @override
  void initState() {
    super.initState();
    _rebuildEntries();
  }

  @override
  void didUpdateWidget(covariant ForumMixedFeed oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.posts != widget.posts || oldWidget.configs != widget.configs) {
      _rebuildEntries();
    }
  }

  void _rebuildEntries() {
    final entries = <_ForumFeedEntry>[
      ...widget.posts.map(_ForumFeedPost.new),
      ...widget.configs.map(_ForumFeedConfig.new),
    ];
    entries.sort((a, b) => b.sortTime.compareTo(a.sortTime));
    _entries = entries;
  }

  Widget _buildEntry(
    _ForumFeedEntry entry,
    ForumPostCardVariant postVariant,
    ForumConfigCardVariant configVariant,
  ) {
    return switch (entry) {
      _ForumFeedPost(:final post) => RepaintBoundary(
          child: ForumPostCard(
            post: post,
            variant: postVariant,
            onTap: () => widget.onPostTap(post),
            onLike: () => widget.onPostLike(post),
          ),
        ),
      _ForumFeedConfig(:final config) => RepaintBoundary(
          child: ForumLazyConfigTile(
            config: config,
            service: widget.service,
            variant: configVariant,
            onTap: () => widget.onConfigTap(config),
            likeCount: widget.configThreads[config.configKey]?.likeCount ?? 0,
            commentCount:
                widget.configThreads[config.configKey]?.commentCount ?? 0,
            likedByMe:
                widget.configThreads[config.configKey]?.likedByMe ?? false,
            onLike: widget.onConfigLike == null
                ? null
                : () => widget.onConfigLike!(config),
            threadId: widget.configThreads[config.configKey]?.id,
          ),
        ),
    };
  }

  /// 「配置分享」加载状态条。
  ///
  /// 以前配置列表在后台单独拉取，未完成或部分失败时混排视图只剩帖子，
  /// 用户会以为配置分享没了。这里显式区分「加载中」和「N 项失败可重试」。
  Widget? _buildConfigsBanner() {
    final empty = widget.configs.isEmpty;
    if (widget.configsLoading && empty) {
      return ForumConfigsLoadBanner(
        message: AppText.tr('配置分享加载中…', 'Loading shared configs…'),
        loading: true,
      );
    }
    if (widget.configsFailureCount > 0) {
      final n = widget.configsFailureCount;
      return ForumConfigsLoadBanner(
        message: empty
            ? AppText.tr('配置分享加载失败（$n 项），点击重试',
                '$n shared config(s) failed to load, tap to retry')
            : AppText.tr('有 $n 项配置分享加载失败，点击重试',
                '$n shared config(s) failed, tap to retry'),
        onTap: widget.onRetryConfigs,
      );
    }
    if (widget.configsLoading && !empty) {
      return ForumConfigsLoadBanner(
        message: AppText.tr('正在刷新配置分享…', 'Refreshing shared configs…'),
        loading: true,
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final entries = _entries;
    final banner = _buildConfigsBanner();

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = forumFeedColumnCount(width);
        final isGrid = columns > 1;
        final postVariant =
            isGrid ? ForumPostCardVariant.grid : ForumPostCardVariant.list;
        final configVariant =
            isGrid ? ForumConfigCardVariant.grid : ForumConfigCardVariant.list;
        final horizontalPad = isGrid ? AgcSpacing.lg : 0.0;
        final columnGap = AgcSpacing.md;

        final contentSliver = columns == 1
            ? SliverList.builder(
                itemCount: entries.length,
                itemBuilder: (context, index) =>
                    _buildEntry(entries[index], postVariant, configVariant),
              )
            : SliverMasonryGrid.count(
                crossAxisCount: columns,
                mainAxisSpacing: AgcSpacing.md,
                crossAxisSpacing: columnGap,
                childCount: entries.length,
                itemBuilder: (context, index) =>
                    _buildEntry(entries[index], postVariant, configVariant),
              );

        Widget feed = CustomScrollView(
          controller: widget.scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          cacheExtent: 800,
          slivers: [
            if (banner != null)
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  horizontalPad,
                  AgcSpacing.sm,
                  horizontalPad,
                  0,
                ),
                sliver: SliverToBoxAdapter(child: banner),
              ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                horizontalPad,
                AgcSpacing.sm,
                horizontalPad,
                AgcSpacing.lg,
              ),
              sliver: contentSliver,
            ),
            if (widget.bottomInset > 0)
              SliverToBoxAdapter(
                child: SizedBox(height: widget.bottomInset),
              ),
            if (widget.loadingMore)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(AgcSpacing.lg),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ),
          ],
        );

        if (isGrid && width > widget.maxContentWidth) {
          feed = Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: widget.maxContentWidth),
              child: feed,
            ),
          );
        }
        return feed;
      },
    );
  }
}

/// 配置分享加载状态条（混排视图与「配置分享」列表共用）。
///
/// 作用：配置列表是后台异步拉的，弱网下要十几秒；期间/失败时如果什么都不显示，
/// 用户会误以为「配置分享丢了」。这里把状态显式化，并给一个可点的重试入口。
class ForumConfigsLoadBanner extends StatelessWidget {
  const ForumConfigsLoadBanner({
    super.key,
    required this.message,
    this.loading = false,
    this.onTap,
  });

  final String message;
  final bool loading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(10);
    return Material(
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(
            children: [
              if (loading)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(
                  Icons.wifi_off_rounded,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: AgcType.bodySmall,
                    height: 1.3,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: 6),
                Icon(Icons.refresh_rounded, size: 16, color: scheme.primary),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
