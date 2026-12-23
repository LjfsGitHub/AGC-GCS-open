import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import '../../models/vector_entry.dart';
import 'dart:math' as math;

/// 向量数据库服务
/// 使用sqflite存储向量和元数据，支持余弦相似度搜索
class VectorDatabaseService {
  static VectorDatabaseService? _instance;
  static VectorDatabaseService get instance {
    _instance ??= VectorDatabaseService._();
    return _instance!;
  }

  VectorDatabaseService._();

  Database? _database;
  bool _isInitialized = false;

  /// 初始化数据库
  Future<void> initialize() async {
    if (_isInitialized) {
      return;
    }

    try {
      final documentsDirectory = await getApplicationDocumentsDirectory();
      final dbPath = join(documentsDirectory.path, 'vector_database.db');

      _database = await openDatabase(
        dbPath,
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE vector_entries (
              id TEXT PRIMARY KEY,
              chunk_id TEXT NOT NULL,
              knowledge_entry_id TEXT NOT NULL,
              vector TEXT NOT NULL,
              title TEXT NOT NULL,
              content TEXT NOT NULL,
              source TEXT,
              tags TEXT,
              created_at TEXT NOT NULL
            )
          ''');

          // 创建索引
          await db.execute(
              'CREATE INDEX idx_knowledge_entry_id ON vector_entries(knowledge_entry_id)');
          await db
              .execute('CREATE INDEX idx_chunk_id ON vector_entries(chunk_id)');
        },
      );

      _isInitialized = true;
      debugPrint('✅ [VectorDB] 数据库初始化完成');
    } catch (e) {
      debugPrint('❌ [VectorDB] 数据库初始化失败: $e');
      rethrow;
    }
  }

  /// 确保数据库已初始化
  Future<void> _ensureInitialized() async {
    if (!_isInitialized) {
      await initialize();
    }
  }

  /// 添加向量条目
  Future<void> addEntry(VectorEntry entry) async {
    await _ensureInitialized();

    try {
      await _database!.insert(
        'vector_entries',
        {
          'id': entry.id,
          'chunk_id': entry.chunkId,
          'knowledge_entry_id': entry.knowledgeEntryId,
          'vector': entry.vector.join(','), // 将向量存储为逗号分隔的字符串
          'title': entry.title,
          'content': entry.content,
          'source': entry.source,
          'tags': entry.tags.join(','),
          'created_at': entry.createdAt.toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (e) {
      debugPrint('❌ [VectorDB] 添加条目失败: $e');
      rethrow;
    }
  }

  /// 批量添加向量条目
  Future<void> addEntries(List<VectorEntry> entries) async {
    await _ensureInitialized();

    final batch = _database!.batch();
    for (final entry in entries) {
      batch.insert(
        'vector_entries',
        {
          'id': entry.id,
          'chunk_id': entry.chunkId,
          'knowledge_entry_id': entry.knowledgeEntryId,
          'vector': entry.vector.join(','),
          'title': entry.title,
          'content': entry.content,
          'source': entry.source,
          'tags': entry.tags.join(','),
          'created_at': entry.createdAt.toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  /// 删除向量条目
  Future<void> deleteEntry(String id) async {
    await _ensureInitialized();
    await _database!.delete(
      'vector_entries',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// 根据知识库条目ID删除所有相关向量
  Future<void> deleteByKnowledgeEntryId(String knowledgeEntryId) async {
    await _ensureInitialized();
    await _database!.delete(
      'vector_entries',
      where: 'knowledge_entry_id = ?',
      whereArgs: [knowledgeEntryId],
    );
  }

  /// 计算余弦相似度
  double _cosineSimilarity(List<double> vec1, List<double> vec2) {
    if (vec1.length != vec2.length) {
      return 0.0;
    }

    double dotProduct = 0.0;
    double norm1 = 0.0;
    double norm2 = 0.0;

    for (int i = 0; i < vec1.length; i++) {
      dotProduct += vec1[i] * vec2[i];
      norm1 += vec1[i] * vec1[i];
      norm2 += vec2[i] * vec2[i];
    }

    if (norm1 == 0.0 || norm2 == 0.0) {
      return 0.0;
    }

    return dotProduct / (math.sqrt(norm1) * math.sqrt(norm2));
  }

  /// 向量相似度搜索
  /// [queryVector] 查询向量
  /// [topK] 返回Top-K结果
  /// [minSimilarity] 最小相似度阈值
  Future<List<VectorEntry>> search(
    List<double> queryVector, {
    int topK = 5,
    double minSimilarity = 0.0,
  }) async {
    await _ensureInitialized();

    try {
      // 获取所有条目
      final results = await _database!.query('vector_entries');

      // 计算相似度并排序
      final scoredResults = <({VectorEntry entry, double score})>[];

      for (final row in results) {
        final vectorStr = row['vector'] as String;
        final vector =
            vectorStr.split(',').map((s) => double.parse(s)).toList();

        final similarity = _cosineSimilarity(queryVector, vector);

        if (similarity >= minSimilarity) {
          final entry = VectorEntry(
            id: row['id'] as String,
            chunkId: row['chunk_id'] as String,
            knowledgeEntryId: row['knowledge_entry_id'] as String,
            vector: vector,
            title: row['title'] as String,
            content: row['content'] as String,
            source: row['source'] as String?,
            tags: (row['tags'] as String? ?? '')
                .split(',')
                .where((t) => t.isNotEmpty)
                .toList(),
            createdAt: DateTime.parse(row['created_at'] as String),
          );

          scoredResults.add((entry: entry, score: similarity));
        }
      }

      // 按相似度降序排序
      scoredResults.sort((a, b) => b.score.compareTo(a.score));

      // 返回Top-K
      return scoredResults.take(topK).map((r) => r.entry).toList();
    } catch (e) {
      debugPrint('❌ [VectorDB] 搜索失败: $e');
      return [];
    }
  }

  /// 获取所有向量条目数量
  Future<int> getEntryCount() async {
    await _ensureInitialized();
    final result = await _database!
        .rawQuery('SELECT COUNT(*) as count FROM vector_entries');
    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// 清空所有向量
  Future<void> clearAll() async {
    await _ensureInitialized();
    await _database!.delete('vector_entries');
  }

  /// 关闭数据库
  Future<void> close() async {
    await _database?.close();
    _isInitialized = false;
  }
}
