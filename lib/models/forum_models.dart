import '../utils/app_text.dart';
class ForumAuthor {
  const ForumAuthor({
    required this.id,
    required this.nickname,
    this.avatarUrl,
  });

  final int id;
  final String nickname;
  final String? avatarUrl;

  factory ForumAuthor.fromJson(Map<String, dynamic> json) {
    final idRaw = json['id'];
    return ForumAuthor(
      id: idRaw is int
          ? idRaw
          : (idRaw is num ? idRaw.toInt() : 0),
      nickname: json['nickname']?.toString().trim().isNotEmpty == true
          ? json['nickname'].toString()
          : AppText.ui('用户'),
      avatarUrl: json['avatar_url']?.toString(),
    );
  }
}

class ForumCategory {
  const ForumCategory({
    required this.id,
    required this.name,
    required this.slug,
    this.description,
    this.sortOrder = 0,
  });

  final int id;
  final String name;
  final String slug;
  final String? description;
  final int sortOrder;

  factory ForumCategory.fromJson(Map<String, dynamic> json) {
    return ForumCategory(
      id: json['id'] is int ? json['id'] as int : (json['id'] as num).toInt(),
      name: json['name']?.toString() ?? '',
      slug: json['slug']?.toString() ?? '',
      description: json['description']?.toString(),
      sortOrder: json['sort_order'] is int
          ? json['sort_order'] as int
          : (json['sort_order'] as num?)?.toInt() ?? 0,
    );
  }
}

class ForumPostSummary {
  const ForumPostSummary({
    required this.id,
    required this.categoryId,
    required this.title,
    required this.body,
    required this.imageUrls,
    required this.isPinned,
    required this.likeCount,
    required this.commentCount,
    required this.createdAt,
    required this.author,
    this.likedByMe = false,
  });

  final int id;
  final int categoryId;
  final String title;
  final String body;
  final List<String> imageUrls;
  final bool isPinned;
  final int likeCount;
  final int commentCount;
  final String createdAt;
  final ForumAuthor author;
  final bool likedByMe;

  factory ForumPostSummary.fromJson(Map<String, dynamic> json) {
    final images = json['image_urls'];
    return ForumPostSummary(
      id: json['id'] is int ? json['id'] as int : (json['id'] as num).toInt(),
      categoryId: json['category_id'] is int
          ? json['category_id'] as int
          : (json['category_id'] as num).toInt(),
      title: json['title']?.toString() ?? '',
      body: json['body']?.toString() ?? '',
      imageUrls:
          images is List ? images.map((e) => e.toString()).toList() : const [],
      isPinned: json['is_pinned'] == true || json['is_pinned'] == 1,
      likeCount: json['like_count'] is int
          ? json['like_count'] as int
          : (json['like_count'] as num?)?.toInt() ?? 0,
      commentCount: json['comment_count'] is int
          ? json['comment_count'] as int
          : (json['comment_count'] as num?)?.toInt() ?? 0,
      createdAt: json['created_at']?.toString() ?? '',
      author: ForumAuthor.fromJson(
        Map<String, dynamic>.from(json['author'] as Map? ?? {}),
      ),
      likedByMe: json['liked_by_me'] == true,
    );
  }

  ForumPostSummary copyWith({
    int? likeCount,
    bool? likedByMe,
    int? commentCount,
  }) {
    return ForumPostSummary(
      id: id,
      categoryId: categoryId,
      title: title,
      body: body,
      imageUrls: imageUrls,
      isPinned: isPinned,
      likeCount: likeCount ?? this.likeCount,
      commentCount: commentCount ?? this.commentCount,
      createdAt: createdAt,
      author: author,
      likedByMe: likedByMe ?? this.likedByMe,
    );
  }
}

class ForumComment {
  const ForumComment({
    required this.id,
    required this.postId,
    required this.body,
    required this.createdAt,
    required this.author,
    this.parentId,
    this.likedByMe = false,
    this.replies = const [],
    this.threadId,
  });

  final int id;
  final int postId;
  final int? parentId;
  final int? threadId;
  final String body;
  final String createdAt;
  final ForumAuthor author;
  final bool likedByMe;
  final List<ForumComment> replies;

  factory ForumComment.fromJson(Map<String, dynamic> json) {
    final repliesRaw = json['replies'];
    return ForumComment(
      id: json['id'] is int ? json['id'] as int : (json['id'] as num).toInt(),
      postId: json['post_id'] is int
          ? json['post_id'] as int
          : (json['post_id'] as num?)?.toInt() ?? 0,
      threadId: json['thread_id'] is int
          ? json['thread_id'] as int
          : (json['thread_id'] as num?)?.toInt(),
      parentId: json['parent_id'] == null
          ? null
          : (json['parent_id'] is int
              ? json['parent_id'] as int
              : (json['parent_id'] as num).toInt()),
      body: json['body']?.toString() ?? '',
      createdAt: json['created_at']?.toString() ?? '',
      author: ForumAuthor.fromJson(
        Map<String, dynamic>.from(json['author'] as Map? ?? {}),
      ),
      likedByMe: json['liked_by_me'] == true,
      replies: repliesRaw is List
          ? repliesRaw
              .map((e) => ForumComment.fromJson(
                    Map<String, dynamic>.from(e as Map),
                  ))
              .toList()
          : const [],
    );
  }

  ForumComment copyWith({List<ForumComment>? replies}) {
    return ForumComment(
      id: id,
      postId: postId,
      parentId: parentId,
      threadId: threadId,
      body: body,
      createdAt: createdAt,
      author: author,
      likedByMe: likedByMe,
      replies: replies ?? this.replies,
    );
  }
}

class ForumConfigThread {
  const ForumConfigThread({
    required this.configKey,
    this.id,
    this.likeCount = 0,
    this.commentCount = 0,
    this.likedByMe = false,
  });

  final String configKey;
  final int? id;
  final int likeCount;
  final int commentCount;
  final bool likedByMe;

  factory ForumConfigThread.fromJson(Map<String, dynamic> json) {
    return ForumConfigThread(
      configKey: json['config_key']?.toString() ?? '',
      id: json['id'] == null
          ? null
          : (json['id'] is int
              ? json['id'] as int
              : (json['id'] as num).toInt()),
      likeCount: json['like_count'] is int
          ? json['like_count'] as int
          : (json['like_count'] as num?)?.toInt() ?? 0,
      commentCount: json['comment_count'] is int
          ? json['comment_count'] as int
          : (json['comment_count'] as num?)?.toInt() ?? 0,
      likedByMe: json['liked_by_me'] == true,
    );
  }

  ForumConfigThread copyWith({
    int? id,
    int? likeCount,
    int? commentCount,
    bool? likedByMe,
  }) {
    return ForumConfigThread(
      configKey: configKey,
      id: id ?? this.id,
      likeCount: likeCount ?? this.likeCount,
      commentCount: commentCount ?? this.commentCount,
      likedByMe: likedByMe ?? this.likedByMe,
    );
  }
}

class ForumConfigDetail {
  const ForumConfigDetail({
    required this.thread,
    required this.comments,
  });

  final ForumConfigThread thread;
  final List<ForumComment> comments;

  factory ForumConfigDetail.fromJson(Map<String, dynamic> json) {
    return ForumConfigDetail(
      thread: ForumConfigThread.fromJson(
        Map<String, dynamic>.from(json['thread'] as Map),
      ),
      comments: (json['comments'] as List<dynamic>? ?? [])
          .map((e) => ForumComment.fromJson(
                Map<String, dynamic>.from(e as Map),
              ))
          .toList(),
    );
  }
}

class ForumPostDetail {
  const ForumPostDetail({
    required this.post,
    required this.comments,
  });

  final ForumPostSummary post;
  final List<ForumComment> comments;

  factory ForumPostDetail.fromJson(Map<String, dynamic> json) {
    return ForumPostDetail(
      post: ForumPostSummary.fromJson(
        Map<String, dynamic>.from(json['post'] as Map),
      ),
      comments: (json['comments'] as List<dynamic>? ?? [])
          .map((e) => ForumComment.fromJson(
                Map<String, dynamic>.from(e as Map),
              ))
          .toList(),
    );
  }

  ForumPostDetail copyWith({
    ForumPostSummary? post,
    List<ForumComment>? comments,
  }) {
    return ForumPostDetail(
      post: post ?? this.post,
      comments: comments ?? this.comments,
    );
  }
}

class ForumPagedPosts {
  const ForumPagedPosts({
    required this.items,
    required this.page,
    required this.total,
    required this.hasMore,
  });

  final List<ForumPostSummary> items;
  final int page;
  final int total;
  final bool hasMore;

  factory ForumPagedPosts.fromJson(Map<String, dynamic> json) {
    final itemsRaw = json['items'] as List<dynamic>? ?? [];
    return ForumPagedPosts(
      items: itemsRaw
          .map((e) => ForumPostSummary.fromJson(
                Map<String, dynamic>.from(e as Map),
              ))
          .toList(),
      page: json['page'] is int
          ? json['page'] as int
          : (json['page'] as num?)?.toInt() ?? 1,
      total: json['total'] is int
          ? json['total'] as int
          : (json['total'] as num?)?.toInt() ?? 0,
      hasMore: json['has_more'] == true,
    );
  }
}

class ForumNotificationSummary {
  const ForumNotificationSummary({
    required this.unreadTotal,
    required this.byType,
    required this.postUnread,
    required this.configUnread,
  });

  final int unreadTotal;
  final Map<String, int> byType;
  final Map<int, int> postUnread;
  final Map<String, int> configUnread;

  static const empty = ForumNotificationSummary(
    unreadTotal: 0,
    byType: {},
    postUnread: {},
    configUnread: {},
  );

  factory ForumNotificationSummary.fromJson(Map<String, dynamic> json) {
    Map<String, int> parseStringIntMap(Object? raw) {
      if (raw is! Map) return {};
      return raw.map(
        (key, value) => MapEntry(
          key.toString(),
          value is int ? value : (value is num ? value.toInt() : 0),
        ),
      );
    }

    final postRaw = parseStringIntMap(json['post_unread']);
    return ForumNotificationSummary(
      unreadTotal: json['unread_total'] is int
          ? json['unread_total'] as int
          : (json['unread_total'] as num?)?.toInt() ?? 0,
      byType: parseStringIntMap(json['by_type']),
      postUnread: postRaw.map(
        (key, value) => MapEntry(int.tryParse(key) ?? -1, value),
      )..remove(-1),
      configUnread: parseStringIntMap(json['config_unread']),
    );
  }
}
