import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/forum_models.dart';
import '../services/api_service.dart';
import '../services/param_config_upload_service.dart';
import '../services/user_block_service.dart';

class ForumProvider with ChangeNotifier {
  ForumProvider() {
    _block.addListener(_onBlockListChanged);
    unawaited(_block.ensureLoaded());
  }

  final ApiService _api = ApiService();
  final ParamConfigUploadService _configService = ParamConfigUploadService();
  final UserBlockService _block = UserBlockService.instance;

  void _onBlockListChanged() => notifyListeners();

  @override
  void dispose() {
    _block.removeListener(_onBlockListChanged);
    super.dispose();
  }

  /// 当前本地黑名单（屏蔽用户后立即用于过滤 feed / 评论）。
  Set<int> get blockedUserIds => _block.blockedIds;

  bool isUserBlocked(int? userId) => _block.isBlocked(userId);

  /// 屏蔽滥用用户：本地立即生效（内容从信息流消失），
  /// 同时调 /forum/report 把该内容通知开发者 —— App Store
  /// Guideline 1.2 的括号要求。上报失败不影响屏蔽本身。
  Future<void> blockUser({
    required int userId,
    required String nickname,
  }) async {
    await _block.block(userId: userId, nickname: nickname);
    try {
      await _api.reportForumContent(
        targetType: 'user',
        targetId: userId,
        reason: 'block_abusive_user:${nickname.trim()}',
      );
    } catch (e) {
      debugPrint('ForumProvider block report: $e');
    }
    notifyListeners();
  }

  Future<void> unblockUser(int userId) async {
    await _block.unblock(userId);
    notifyListeners();
  }

  /// 剔除被屏蔽作者的帖子。返回新 List，避免外部原地改动内部缓存。
  List<ForumPostSummary> _filterBlockedPosts(List<ForumPostSummary> source) {
    final blocked = _block.blockedIds;
    if (blocked.isEmpty) return source;
    return source.where((p) => !blocked.contains(p.author.id)).toList();
  }

  /// 递归剔除被屏蔽作者的评论。无变化时返回原 List（避免无谓重建）。
  List<ForumComment> _filterBlockedComments(List<ForumComment> source) {
    final blocked = _block.blockedIds;
    if (blocked.isEmpty || source.isEmpty) return source;
    var changed = false;
    final out = <ForumComment>[];
    for (final c in source) {
      if (blocked.contains(c.author.id)) {
        changed = true;
        continue;
      }
      final replies = _filterBlockedComments(c.replies);
      if (!identical(replies, c.replies)) changed = true;
      out.add(identical(replies, c.replies) ? c : c.copyWith(replies: replies));
    }
    return changed ? out : source;
  }

  bool _initialized = false;
  Future<void>? _initializing;
  int _refreshGeneration = 0;
  List<ForumCategory> _categories = [];
  int? _selectedCategoryId;
  bool _configShareMode = false;
  List<ForumPostSummary> _posts = [];
  int _page = 1;
  bool _hasMore = true;
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;

  ForumPostDetail? _currentPost;
  bool _detailLoading = false;
  String? _detailError;

  List<ForumPostSummary> _searchResults = [];
  int _searchPage = 1;
  bool _searchHasMore = false;
  bool _searchLoading = false;
  String? _searchError;
  String _lastSearchQuery = '';

  List<ParamConfigInfo> _sharedConfigs = [];
  bool _sharedConfigsLoading = false;
  bool _configReloadScheduled = false;
  String? _configError;
  final Map<String, ForumConfigThread> _configThreads = {};
  ForumConfigDetail? _currentConfigDetail;
  ForumNotificationSummary _notificationSummary =
      ForumNotificationSummary.empty;

  bool get initialized => _initialized;
  List<ForumCategory> get categories => _categories;
  int? get selectedCategoryId => _selectedCategoryId;
  bool get configShareMode => _configShareMode;
  bool get includeSharedConfigsInFeed =>
      !_configShareMode && _selectedCategoryId == null;
  List<ParamConfigInfo> get sharedConfigs => _sharedConfigs;
  bool get sharedConfigsLoading => _sharedConfigsLoading;
  String? get configError => _configError;

  /// 上次拉配置列表时失败的条目数（目录级 + 元数据级），0 表示完整。
  int get configsFailureCount => _configService.lastLoadStats.failures;

  /// 是否因为网络原因只拿到部分配置（UI 提示「N 项加载失败，点击重试」）。
  bool get configsPartial => configsFailureCount > 0;
  Map<String, ForumConfigThread> get configThreads => _configThreads;
  ForumConfigDetail? get currentConfigDetail {
    final detail = _currentConfigDetail;
    if (detail == null) return null;
    final comments = _filterBlockedComments(detail.comments);
    if (identical(comments, detail.comments)) return detail;
    return ForumConfigDetail(thread: detail.thread, comments: comments);
  }

  ForumNotificationSummary get notificationSummary => _notificationSummary;
  int get unreadNotificationCount => _notificationSummary.unreadTotal;
  bool get hasUnreadNotifications => unreadNotificationCount > 0;
  int unreadForPost(int postId) => _notificationSummary.postUnread[postId] ?? 0;
  int unreadForConfig(String configKey) =>
      _notificationSummary.configUnread[configKey] ?? 0;

  ForumConfigThread configThreadFor(ParamConfigInfo config) {
    return _configThreads[config.configKey] ??
        ForumConfigThread(configKey: config.configKey);
  }

  List<ForumPostSummary> get posts => _filterBlockedPosts(_posts);
  bool get loading => _loading;
  bool get loadingMore => _loadingMore;
  bool get hasMore => _hasMore;
  String? get error => _error;

  ForumPostDetail? get currentPost {
    final detail = _currentPost;
    if (detail == null) return null;
    final comments = _filterBlockedComments(detail.comments);
    if (identical(comments, detail.comments)) return detail;
    return ForumPostDetail(post: detail.post, comments: comments);
  }

  bool get detailLoading => _detailLoading;
  String? get detailError => _detailError;

  List<ForumPostSummary> get searchResults =>
      _filterBlockedPosts(_searchResults);
  bool get searchLoading => _searchLoading;
  bool get searchHasMore => _searchHasMore;
  String? get searchError => _searchError;

  /// 上次初始化失败的时间，用于短时间冷却，避免快速进出页面反复打接口。
  DateTime? _lastInitFailureAt;
  static const Duration _initRetryCooldown = Duration(seconds: 8);

  Future<void> ensureInitialized() async {
    if (_initialized) return;
    final lastFailure = _lastInitFailureAt;
    if (lastFailure != null &&
        DateTime.now().difference(lastFailure) < _initRetryCooldown) {
      return;
    }
    final inFlight = _initializing;
    if (inFlight != null) return inFlight;
    _initializing = _ensureInitialized();
    try {
      await _initializing;
    } finally {
      _initializing = null;
    }
  }

  Future<void> _ensureInitialized() async {
    await _loadCategories();
    unawaited(refreshNotificationSummary());
    await refresh();
    // 只有本轮真的拉成功才标记「已初始化」。以前无条件置 true，
    // 首次进论坛时网络抖一下就永远不再自动重试，用户只看到空白页。
    final ok = _error == null && _configError == null;
    _initialized = ok;
    _lastInitFailureAt = ok ? null : DateTime.now();
  }

  Future<void> refreshNotificationSummary() async {
    try {
      _notificationSummary = await _api.getForumNotificationSummary();
      notifyListeners();
    } catch (e) {
      debugPrint('ForumProvider notification summary: $e');
    }
  }

  Future<void> markPostNotificationsRead(int postId) async {
    if (unreadForPost(postId) <= 0) return;
    try {
      _notificationSummary = await _api.markForumNotificationsRead(
        targetType: 'post',
        postId: postId,
      );
      notifyListeners();
    } catch (e) {
      debugPrint('ForumProvider mark post read: $e');
    }
  }

  Future<void> markConfigNotificationsRead(String configKey) async {
    if (unreadForConfig(configKey) <= 0) return;
    try {
      _notificationSummary = await _api.markForumNotificationsRead(
        targetType: 'config',
        configKey: configKey,
      );
      notifyListeners();
    } catch (e) {
      debugPrint('ForumProvider mark config read: $e');
    }
  }

  Future<void> _loadCategories() async {
    try {
      _categories = await _api.getForumCategories();
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    }
  }

  Future<void> selectCategory(int? categoryId) async {
    if (_configShareMode) _configShareMode = false;
    if (_selectedCategoryId == categoryId && !_configShareMode) return;
    _selectedCategoryId = categoryId;
    await refresh();
  }

  Future<void> selectConfigShare() async {
    if (_configShareMode) return;
    _configShareMode = true;
    _selectedCategoryId = null;
    await refresh();
  }

  Future<void> refresh() async {
    if (_configShareMode) {
      await _refreshSharedConfigs();
      return;
    }
    final generation = ++_refreshGeneration;
    _loading = true;
    _error = null;
    _configError = null;
    _page = 1;
    _hasMore = true;
    final loadConfigs = _selectedCategoryId == null;
    notifyListeners();
    try {
      final result = await _api.getForumPosts(
        categoryId: _selectedCategoryId,
        page: 1,
      );
      if (generation != _refreshGeneration) return;
      _posts = result.items;
      _page = result.page;
      _hasMore = result.hasMore;
      _error = null;
    } catch (e) {
      if (generation != _refreshGeneration) return;
      _error = e.toString();
      _posts = [];
    } finally {
      if (generation == _refreshGeneration) {
        _loading = false;
        notifyListeners();
      }
    }

    if (generation != _refreshGeneration) return;

    if (loadConfigs) {
      unawaited(_refreshSharedConfigsInBackground(generation));
    } else {
      _sharedConfigs = [];
      _configError = null;
      _sharedConfigsLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadMore() async {
    if (_configShareMode) return;
    if (_loadingMore || !_hasMore || _loading) return;
    _loadingMore = true;
    notifyListeners();
    try {
      final nextPage = _page + 1;
      final result = await _api.getForumPosts(
        categoryId: _selectedCategoryId,
        page: nextPage,
      );
      _posts = [..._posts, ...result.items];
      _page = result.page;
      _hasMore = result.hasMore;
    } catch (e) {
      _error = e.toString();
    } finally {
      _loadingMore = false;
      notifyListeners();
    }
  }

  Future<void> _refreshSharedConfigs() async {
    final generation = ++_refreshGeneration;
    _loading = true;
    _configError = null;
    notifyListeners();
    try {
      // 用户主动进入「配置分享」/下拉刷新，跳过缓存拿最新数据。
      _sharedConfigs = await _configService.listAllConfigs(forceRefresh: true);
      _configError = null;
      await _loadConfigThreadStats(_sharedConfigs);
    } catch (e) {
      _configError = e.toString();
      // 保留上一次成功结果，别把整页清空；错误单独显示。
    } finally {
      if (generation == _refreshGeneration) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> _refreshSharedConfigsInBackground(int generation,
      {bool force = false}) async {
    if (_sharedConfigsLoading) return;
    _sharedConfigsLoading = true;
    notifyListeners();
    try {
      final configs = await _configService.listAllConfigs(forceRefresh: force);
      if (generation != _refreshGeneration) {
        // 这批结果已作废（用户中途切了分类或进了「配置分享」）。旧实现直接丢弃：
        // 回到「全部」时 sharedConfigs 仍为空，界面只剩帖子，看起来像配置分享
        // 全没了。这里补一次重拉，保证混排视图最终一定拿到配置。
        _scheduleConfigsReloadIfNeeded();
        return;
      }
      _sharedConfigs = configs;
      _configError = null;
      await _loadConfigThreadStats(configs);
    } catch (e) {
      if (generation != _refreshGeneration) {
        _scheduleConfigsReloadIfNeeded();
        return;
      }
      _configError = e.toString();
      // 同样保留上次列表，避免一次网络抖动让首页配置区整片空白。
    } finally {
      // 必须无条件复位：以前只在 generation 匹配时才清，用户中途切分类
      // 触发新一轮 refresh 后，旧任务早退会把标志永远留在 true，
      // 之后所有配置刷新都被 `if (_sharedConfigsLoading) return` 挡掉。
      _sharedConfigsLoading = false;
      notifyListeners();
    }
  }

  /// 结果因切换标签被作废时，若仍处于「全部」混排视图就补拉一次。
  /// 短延时 + 去重标志：避免与正在进行的 refresh 抢跑，也不会无限自触发。
  void _scheduleConfigsReloadIfNeeded() {
    if (!includeSharedConfigsInFeed) return;
    if (_configReloadScheduled) return;
    _configReloadScheduled = true;
    Future<void>.delayed(const Duration(milliseconds: 400), () {
      _configReloadScheduled = false;
      if (!includeSharedConfigsInFeed) return;
      if (_sharedConfigs.isNotEmpty) return;
      unawaited(_refreshSharedConfigsInBackground(_refreshGeneration));
    });
  }

  /// 手动重试配置列表（UI 上「N 项加载失败，点击重试」）。
  /// 必须强制刷新，否则 5 分钟内会直接命中缓存、失败计数清不掉。
  Future<void> retryConfigs() async {
    if (_sharedConfigsLoading) return;
    if (_configShareMode) {
      await _refreshSharedConfigs();
      return;
    }
    await _refreshSharedConfigsInBackground(_refreshGeneration, force: true);
  }

  Future<void> _loadConfigThreadStats(List<ParamConfigInfo> configs) async {
    if (configs.isEmpty) {
      _configThreads.clear();
      return;
    }
    try {
      const chunkSize = 80;
      for (var i = 0; i < configs.length; i += chunkSize) {
        final chunk = configs.skip(i).take(chunkSize).toList();
        final keys = chunk.map((c) => c.configKey).toList();
        final stats = await _api.getForumConfigThreadStats(keys);
        for (final entry in stats.entries) {
          _configThreads[entry.key] = entry.value;
        }
      }
    } catch (e) {
      debugPrint('ForumProvider config thread stats: $e');
    }
  }

  final Set<int> _postLikeInFlight = {};
  final Set<String> _configLikeInFlight = {};

  Future<void> loadPostDetail(int id, {bool keepVisible = false}) async {
    final keep = keepVisible && _currentPost?.post.id == id;
    _detailLoading = true;
    _detailError = null;
    if (!keep) _currentPost = null;
    notifyListeners();
    try {
      _currentPost = await _api.getForumPost(id);
      unawaited(markPostNotificationsRead(id));
      _detailError = null;
    } catch (e) {
      _detailError = e.toString();
    } finally {
      _detailLoading = false;
      notifyListeners();
    }
  }

  void clearDetail() {
    _currentPost = null;
    _detailError = null;
    _detailLoading = false;
    _currentConfigDetail = null;
  }

  Future<void> loadConfigDetail(
    ParamConfigInfo config, {
    bool keepVisible = false,
  }) async {
    final keep = keepVisible &&
        _currentConfigDetail?.thread.configKey == config.configKey;
    _detailLoading = true;
    _detailError = null;
    if (!keep) _currentConfigDetail = null;
    notifyListeners();
    try {
      _currentConfigDetail = await _api.getForumConfigDetail(
        fullPath: config.fullPath,
        baseName: config.baseName,
      );
      _configThreads[config.configKey] = _currentConfigDetail!.thread;
      unawaited(markConfigNotificationsRead(config.configKey));
      _detailError = null;
    } catch (e) {
      _detailError = e.toString();
    } finally {
      _detailLoading = false;
      notifyListeners();
    }
  }

  Future<bool> toggleConfigLike(ParamConfigInfo config) async {
    if (_configLikeInFlight.contains(config.configKey)) {
      return configThreadFor(config).likedByMe;
    }
    _configLikeInFlight.add(config.configKey);
    var thread = configThreadFor(config);
    final threadId = thread.id;
    // 以前这里要求 threadId 非空才继续，而 discussion thread 只在被评论过之后
    // 才存在 → 从没人评论的配置点赞一律静默 return false（界面「点了没反应」）。
    // 现在把 config_key/路径一起发给后端，由后端兜底建串并回传 thread_id。
    final optimistic = thread.copyWith(
      likedByMe: !thread.likedByMe,
      likeCount: thread.likedByMe
          ? (thread.likeCount > 0 ? thread.likeCount - 1 : 0)
          : thread.likeCount + 1,
    );
    _configThreads[config.configKey] = optimistic;
    if (_currentConfigDetail?.thread.configKey == config.configKey) {
      _currentConfigDetail = ForumConfigDetail(
        thread: optimistic,
        comments: _currentConfigDetail!.comments,
      );
    }
    notifyListeners();
    try {
      final result = await _api.toggleForumConfigLike(
        threadId,
        configKey: config.configKey,
        fullPath: config.fullPath,
        baseName: config.baseName,
      );
      final updated = thread.copyWith(
        id: result.threadId ?? threadId,
        likedByMe: result.liked,
        likeCount: result.likeCount,
      );
      _configThreads[config.configKey] = updated;
      if (_currentConfigDetail?.thread.configKey == config.configKey) {
        _currentConfigDetail = ForumConfigDetail(
          thread: updated,
          comments: _currentConfigDetail!.comments,
        );
      }
      notifyListeners();
      return result.liked;
    } catch (e) {
      _configThreads[config.configKey] = thread;
      if (_currentConfigDetail?.thread.configKey == config.configKey) {
        _currentConfigDetail = ForumConfigDetail(
          thread: thread,
          comments: _currentConfigDetail!.comments,
        );
      }
      notifyListeners();
      rethrow;
    } finally {
      _configLikeInFlight.remove(config.configKey);
    }
  }

  Future<void> addConfigComment({
    required ParamConfigInfo config,
    required String body,
    int? parentId,
  }) async {
    final out = await _api.createForumConfigComment(
      fullPath: config.fullPath,
      baseName: config.baseName,
      body: body,
      parentId: parentId,
    );
    _configThreads[config.configKey] = out.thread;
    if (_currentConfigDetail?.thread.configKey == config.configKey) {
      final existing = _currentConfigDetail!.comments;
      final inserted = parentId == null
          ? null
          : _insertReply(existing, parentId, out.comment);
      final comments = parentId == null
          ? [...existing, out.comment]
          : (inserted ?? [...existing, out.comment]);
      _currentConfigDetail = ForumConfigDetail(
        thread: out.thread,
        comments: comments,
      );
    }
    notifyListeners();
  }

  Future<void> deleteComment({
    required int commentId,
    required int postId,
  }) async {
    await _api.deleteForumComment(commentId);
    if (_currentPost != null && _currentPost!.post.id == postId) {
      final updated = _removeCommentFromTree(
        _currentPost!.comments,
        commentId,
      );
      _currentPost = _currentPost!.copyWith(
        post: _currentPost!.post.copyWith(
          commentCount: _currentPost!.post.commentCount > 0
              ? _currentPost!.post.commentCount - 1
              : 0,
        ),
        comments: updated,
      );
    }
    final idx = _posts.indexWhere((p) => p.id == postId);
    if (idx >= 0) {
      _posts[idx] = _posts[idx].copyWith(
        commentCount:
            _posts[idx].commentCount > 0 ? _posts[idx].commentCount - 1 : 0,
      );
    }
    notifyListeners();
  }

  List<ForumComment> _removeCommentFromTree(
    List<ForumComment> comments,
    int commentId,
  ) {
    final out = <ForumComment>[];
    for (final c in comments) {
      if (c.id == commentId) continue;
      out.add(
        ForumComment(
          id: c.id,
          postId: c.postId,
          parentId: c.parentId,
          threadId: c.threadId,
          body: c.body,
          createdAt: c.createdAt,
          author: c.author,
          likedByMe: c.likedByMe,
          replies: _removeCommentFromTree(c.replies, commentId),
        ),
      );
    }
    return out;
  }

  Future<ForumPostSummary> createPost({
    required int categoryId,
    required String title,
    required String body,
    List<File> images = const [],
  }) async {
    return _api.createForumPost(
      categoryId: categoryId,
      title: title,
      body: body,
      images: images,
    );
  }

  Future<ForumComment?> addComment({
    required int postId,
    required String body,
    int? parentId,
  }) async {
    final comment = await _api.createForumComment(
      postId: postId,
      body: body,
      parentId: parentId,
    );
    if (_currentPost != null && _currentPost!.post.id == postId) {
      final existing = _currentPost!.comments;
      final inserted =
          parentId == null ? null : _insertReply(existing, parentId, comment);
      final updatedComments = parentId == null
          ? [...existing, comment]
          : (inserted ?? [...existing, comment]);
      _currentPost = _currentPost!.copyWith(
        post: _currentPost!.post.copyWith(
          commentCount: _currentPost!.post.commentCount + 1,
        ),
        comments: updatedComments,
      );
    }
    final idx = _posts.indexWhere((p) => p.id == postId);
    if (idx >= 0) {
      _posts[idx] = _posts[idx].copyWith(
        commentCount: _posts[idx].commentCount + 1,
      );
    }
    notifyListeners();
    return comment;
  }

  Future<bool> togglePostLike(int postId) async {
    if (_postLikeInFlight.contains(postId)) {
      final idx = _posts.indexWhere((p) => p.id == postId);
      if (idx >= 0) return _posts[idx].likedByMe;
      return _currentPost?.post.likedByMe ?? false;
    }
    _postLikeInFlight.add(postId);
    final idx = _posts.indexWhere((p) => p.id == postId);
    final previousList = idx >= 0 ? _posts[idx] : null;
    final previousDetail =
        _currentPost?.post.id == postId ? _currentPost!.post : null;
    void apply(bool liked, int likeCount) {
      if (idx >= 0) {
        // 必须换一个新的 List 实例：ForumMixedFeed 用 `oldWidget.posts != widget.posts`
        // 判断要不要重建混排缓存，原地 `_posts[idx] = ...` 列表身份不变，缓存里的
        // 还是旧对象，表现为「点了赞没反应，下拉刷新后才显示」。
        final next = List<ForumPostSummary>.of(_posts);
        next[idx] = next[idx].copyWith(
          likedByMe: liked,
          likeCount: likeCount,
        );
        _posts = next;
      }
      if (_currentPost != null && _currentPost!.post.id == postId) {
        _currentPost = _currentPost!.copyWith(
          post: _currentPost!.post.copyWith(
            likedByMe: liked,
            likeCount: likeCount,
          ),
        );
      }
    }

    final base = previousList ?? previousDetail;
    if (base != null) {
      apply(
        !base.likedByMe,
        base.likedByMe
            ? (base.likeCount > 0 ? base.likeCount - 1 : 0)
            : base.likeCount + 1,
      );
      notifyListeners();
    }
    try {
      final result = await _api.toggleForumLike(
        targetType: 'post',
        targetId: postId,
      );
      apply(result.liked, result.likeCount);
      notifyListeners();
      return result.liked;
    } catch (e) {
      if (previousList != null) {
        final next = List<ForumPostSummary>.of(_posts);
        final i = next.indexWhere((p) => p.id == postId);
        if (i >= 0) {
          next[i] = previousList;
          _posts = next;
        }
      }
      if (previousDetail != null &&
          _currentPost != null &&
          _currentPost!.post.id == postId) {
        _currentPost = _currentPost!.copyWith(post: previousDetail);
      }
      notifyListeners();
      rethrow;
    } finally {
      _postLikeInFlight.remove(postId);
    }
  }

  List<ForumComment>? _insertReply(
    List<ForumComment> comments,
    int parentId,
    ForumComment reply,
  ) {
    var found = false;
    final next = <ForumComment>[];
    for (final c in comments) {
      if (c.id == parentId) {
        found = true;
        next.add(c.copyWith(replies: [...c.replies, reply]));
        continue;
      }
      final nested = _insertReply(c.replies, parentId, reply);
      if (nested != null) {
        found = true;
        next.add(c.copyWith(replies: nested));
      } else {
        next.add(c);
      }
    }
    return found ? next : null;
  }

  Future<void> search(String query, {bool reset = true}) async {
    final q = query.trim();
    if (q.isEmpty) {
      _searchResults = [];
      _searchError = null;
      _lastSearchQuery = '';
      notifyListeners();
      return;
    }
    if (reset) {
      _searchPage = 1;
      _searchHasMore = false;
      _searchLoading = true;
      _searchError = null;
      _lastSearchQuery = q;
      notifyListeners();
    }
    try {
      final result = await _api.searchForumPosts(query: q, page: _searchPage);
      if (reset) {
        _searchResults = result.items;
      } else {
        _searchResults = [..._searchResults, ...result.items];
      }
      _searchPage = result.page;
      _searchHasMore = result.hasMore;
      _searchError = null;
    } catch (e) {
      _searchError = e.toString();
      if (reset) _searchResults = [];
    } finally {
      _searchLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadMoreSearch() async {
    if (_searchLoading || !_searchHasMore || _lastSearchQuery.isEmpty) return;
    _searchLoading = true;
    _searchPage += 1;
    notifyListeners();
    await search(_lastSearchQuery, reset: false);
  }

  Future<void> report({
    required String targetType,
    required int targetId,
    String? reason,
    Map<String, dynamic>? extra,
  }) async {
    await _api.reportForumContent(
      targetType: targetType,
      targetId: targetId,
      reason: reason,
      extra: extra,
    );
  }

  Future<void> deletePost(int postId) async {
    await _api.deleteForumPost(postId);
    _posts.removeWhere((p) => p.id == postId);
    _searchResults.removeWhere((p) => p.id == postId);
    if (_currentPost?.post.id == postId) {
      _currentPost = null;
    }
    notifyListeners();
  }
}
