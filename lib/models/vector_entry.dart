/// 向量条目
/// 存储文档块的嵌入向量和元数据
class VectorEntry {
  final String id;
  final String chunkId; // 关联的文档块ID
  final String knowledgeEntryId; // 关联的知识库条目ID
  final List<double> vector; // 嵌入向量
  final String title; // 文档标题
  final String content; // 文档内容（用于检索后显示）
  final String? source; // 来源
  final List<String> tags; // 标签
  final DateTime createdAt;

  VectorEntry({
    required this.id,
    required this.chunkId,
    required this.knowledgeEntryId,
    required this.vector,
    required this.title,
    required this.content,
    this.source,
    this.tags = const [],
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  /// 从JSON创建
  factory VectorEntry.fromJson(Map<String, dynamic> json) {
    return VectorEntry(
      id: json['id'] as String,
      chunkId: json['chunkId'] as String,
      knowledgeEntryId: json['knowledgeEntryId'] as String,
      vector: List<double>.from(json['vector'] as List),
      title: json['title'] as String,
      content: json['content'] as String,
      source: json['source'] as String?,
      tags: List<String>.from(json['tags'] ?? []),
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }

  /// 转换为JSON
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'chunkId': chunkId,
      'knowledgeEntryId': knowledgeEntryId,
      'vector': vector,
      'title': title,
      'content': content,
      'source': source,
      'tags': tags,
      'createdAt': createdAt.toIso8601String(),
    };
  }
}
