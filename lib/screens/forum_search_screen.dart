import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../providers/forum_provider.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc_empty_state.dart';
import '../widgets/forum/forum_post_feed.dart';
import 'forum_post_detail_screen.dart';

class ForumSearchScreen extends StatefulWidget {
  const ForumSearchScreen({super.key});

  @override
  State<ForumSearchScreen> createState() => _ForumSearchScreenState();
}

class _ForumSearchScreenState extends State<ForumSearchScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scrollController.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      context.read<ForumProvider>().loadMoreSearch();
    }
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      context.read<ForumProvider>().search(value);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final forum = context.watch<ForumProvider>();

    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _controller,
          autofocus: true,
          decoration: InputDecoration(
            hintText: l10n.forumSearchHint,
            border: InputBorder.none,
          ),
          onChanged: _onQueryChanged,
          onSubmitted: (v) => context.read<ForumProvider>().search(v),
        ),
      ),
      body: _buildBody(context, forum, l10n),
    );
  }

  Widget _buildBody(
    BuildContext context,
    ForumProvider forum,
    AppLocalizations l10n,
  ) {
    if (forum.searchLoading && forum.searchResults.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (forum.searchError != null && forum.searchResults.isEmpty) {
      return AgcEmptyState(
        icon: Icons.error_outline,
        title: l10n.forumLoadFailed,
        message: forum.searchError,
        actionLabel: l10n.retry,
        onAction: () => context.read<ForumProvider>().search(_controller.text),
      );
    }
    if (_controller.text.trim().isEmpty) {
      return Center(
        child: Text(
          l10n.forumSearchHint,
          style: TextStyle(color: AgcSurface.textSecondary(context)),
        ),
      );
    }
    if (forum.searchResults.isEmpty) {
      return AgcEmptyState(
        icon: Icons.search_off,
        title: l10n.forumNoResults,
      );
    }
    return ForumPostFeed(
      posts: forum.searchResults,
      scrollController: _scrollController,
      loadingMore: forum.searchLoading && forum.searchHasMore,
      onPostTap: (post) => Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => ForumPostDetailScreen(postId: post.id),
        ),
      ),
      onPostLike: (_) {},
    );
  }
}
