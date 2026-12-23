/// 文档块
/// 用于存储分块后的文档片段
class DocumentChunk {
  final String id;
  final String knowledgeEntryId; // 关联的知识库条目ID
  final String title;
  final String content;
  final int chunkIndex; // 块索引
  final int startPosition; // 在原文档中的起始位置
  final int endPosition; // 在原文档中的结束位置
  final String? source; // 来源（URL或文件路径）
  final List<String> tags; // 标签
  final DateTime createdAt;

  DocumentChunk({
    required this.id,
    required this.knowledgeEntryId,
    required this.title,
    required this.content,
    required this.chunkIndex,
    required this.startPosition,
    required this.endPosition,
    this.source,
    this.tags = const [],
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  /// 从JSON创建
  factory DocumentChunk.fromJson(Map<String, dynamic> json) {
    return DocumentChunk(
      id: json['id'] as String,
      knowledgeEntryId: json['knowledgeEntryId'] as String,
      title: json['title'] as String,
      content: json['content'] as String,
      chunkIndex: json['chunkIndex'] as int,
      startPosition: json['startPosition'] as int,
      endPosition: json['endPosition'] as int,
      source: json['source'] as String?,
      tags: List<String>.from(json['tags'] ?? []),
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }

  /// 转换为JSON
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'knowledgeEntryId': knowledgeEntryId,
      'title': title,
      'content': content,
      'chunkIndex': chunkIndex,
      'startPosition': startPosition,
      'endPosition': endPosition,
      'source': source,
      'tags': tags,
      'createdAt': createdAt.toIso8601String(),
    };
  }
}
