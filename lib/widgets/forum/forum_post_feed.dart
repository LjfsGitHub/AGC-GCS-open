import 'package:flutter/material.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';

import '../../config/app_breakpoints.dart';
import '../../models/forum_models.dart';
import '../../theme/agc_tokens.dart';
import 'forum_post_card.dart';

/// 根据宽度计算瀑布流列数（朋友圈 / QQ 空间式宽屏多列）。
int forumFeedColumnCount(double width) {
  if (width < AppBreakpoints.phone) return 1;
  if (width < 900) return 2;
  if (width < 1280) return 3;
  if (width < 1680) return 4;
  return 5;
}

/// 多列瀑布流帖子列表（懒加载，仅构建可见区域卡片）。
class ForumPostFeed extends StatelessWidget {
  const ForumPostFeed({
    super.key,
    required this.posts,
    required this.scrollController,
    required this.onPostTap,
    required this.onPostLike,
    this.loadingMore = false,
    this.maxContentWidth = 1400,
  });

  final List<ForumPostSummary> posts;
  final ScrollController scrollController;
  final void Function(ForumPostSummary post) onPostTap;
  final void Function(ForumPostSummary post) onPostLike;
  final bool loadingMore;
  final double maxContentWidth;

  Widget _buildPostCard(
    ForumPostSummary post,
    ForumPostCardVariant variant,
  ) {
    return RepaintBoundary(
      child: ForumPostCard(
        post: post,
        variant: variant,
        onTap: () => onPostTap(post),
        onLike: () => onPostLike(post),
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
            isGrid ? ForumPostCardVariant.grid : ForumPostCardVariant.list;

        final horizontalPad = isGrid ? AgcSpacing.lg : 0.0;
        final columnGap = AgcSpacing.md;

        final contentSliver = columns == 1
            ? SliverList.builder(
                itemCount: posts.length,
                itemBuilder: (context, index) =>
                    _buildPostCard(posts[index], variant),
              )
            : SliverMasonryGrid.count(
                crossAxisCount: columns,
                mainAxisSpacing: AgcSpacing.md,
                crossAxisSpacing: columnGap,
                childCount: posts.length,
                itemBuilder: (context, index) =>
                    _buildPostCard(posts[index], variant),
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
            if (loadingMore)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(AgcSpacing.lg),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ),
          ],
        );

        if (isGrid && width > maxContentWidth) {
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
