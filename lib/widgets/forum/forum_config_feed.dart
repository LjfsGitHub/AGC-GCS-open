import 'package:flutter/material.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';

import '../../models/forum_models.dart';
import '../../services/param_config_upload_service.dart';
import '../../theme/agc_tokens.dart';
import 'forum_config_card.dart';
import 'forum_lazy_config_tile.dart';
import 'forum_post_feed.dart';

/// 网络共享配置瀑布流（懒加载，与帖子列表同列数规则）。
class ForumConfigFeed extends StatelessWidget {
  const ForumConfigFeed({
    super.key,
    required this.configs,
    required this.scrollController,
    required this.service,
    required this.onConfigTap,
    this.configThreads = const {},
    this.onConfigLike,
    this.maxContentWidth = 1400,
  });

  final List<ParamConfigInfo> configs;
  final ScrollController scrollController;
  final ParamConfigUploadService service;
  final void Function(ParamConfigInfo config) onConfigTap;
  final Map<String, ForumConfigThread> configThreads;
  final void Function(ParamConfigInfo config)? onConfigLike;
  final double maxContentWidth;

  Widget _buildConfigTile(
    ParamConfigInfo config,
    ForumConfigCardVariant variant,
  ) {
    final thread = configThreads[config.configKey];
    return RepaintBoundary(
      child: ForumLazyConfigTile(
        config: config,
        service: service,
        variant: variant,
        onTap: () => onConfigTap(config),
        likeCount: thread?.likeCount ?? 0,
        commentCount: thread?.commentCount ?? 0,
        likedByMe: thread?.likedByMe ?? false,
        onLike: onConfigLike == null ? null : () => onConfigLike!(config),
        threadId: thread?.id,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = forumFeedColumnCount(width);
        final isGrid = columns > 1;
        final variant =
            isGrid ? ForumConfigCardVariant.grid : ForumConfigCardVariant.list;
        final horizontalPad = isGrid ? AgcSpacing.lg : 0.0;
        final columnGap = AgcSpacing.md;

        final contentSliver = columns == 1
            ? SliverList.builder(
                itemCount: configs.length,
                itemBuilder: (context, index) =>
                    _buildConfigTile(configs[index], variant),
              )
            : SliverMasonryGrid.count(
                crossAxisCount: columns,
                mainAxisSpacing: AgcSpacing.md,
                crossAxisSpacing: columnGap,
                childCount: configs.length,
                itemBuilder: (context, index) =>
                    _buildConfigTile(configs[index], variant),
              );

        Widget feed = CustomScrollView(
          controller: scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          cacheExtent: 800,
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                horizontalPad,
                AgcSpacing.sm,
                horizontalPad,
                AgcSpacing.lg + 72,
              ),
              sliver: contentSliver,
            ),
          ],
        );

        if (width > maxContentWidth) {
          feed = Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxContentWidth),
              child: feed,
            ),
          );
        }
        return feed;
      },
    );
  }
}
