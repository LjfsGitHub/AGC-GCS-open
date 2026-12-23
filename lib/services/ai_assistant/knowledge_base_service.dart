import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:http/http.dart' as http;
import 'package:html/parser.dart' as html_parser;
import '../../services/storage_service.dart';
import '../../models/document_chunk.dart';
import '../../utils/app_text.dart';

/// 知识库条目类型
enum KnowledgeEntryType {
  parameter, // 参数说明
  document, // 文档（Markdown/Text）
  webpage, // 网页内容
  custom, // 自定义内容
}

/// 知识库条目
class KnowledgeEntry {
  final String id;
  final String title;
  final String content;
  final KnowledgeEntryType type;
  final String? source; // 来源（文件路径、URL等）
  final DateTime createdAt;
  final DateTime? updatedAt;
  final List<String> tags; // 标签，用于分类和搜索

  KnowledgeEntry({
    required this.id,
    required this.title,
    required this.content,
    required this.type,
    this.source,
    required this.createdAt,
    this.updatedAt,
    this.tags = const [],
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'content': content,
      'type': type.toString(),
      'source': source,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt?.toIso8601String(),
      'tags': tags,
    };
  }

  factory KnowledgeEntry.fromJson(Map<String, dynamic> json) {
    return KnowledgeEntry(
      id: json['id'] as String,
      title: json['title'] as String,
      content: json['content'] as String,
      type: KnowledgeEntryType.values.firstWhere(
        (e) => e.toString() == json['type'],
        orElse: () => KnowledgeEntryType.custom,
      ),
      source: json['source'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: json['updatedAt'] != null
          ? DateTime.parse(json['updatedAt'] as String)
          : null,
      tags: List<String>.from(json['tags'] ?? []),
    );
  }
}

/// 知识库服务
/// 支持从文档、网页链接等加载知识库内容
class KnowledgeBaseService {
  static KnowledgeBaseService? _instance;
  static KnowledgeBaseService get instance {
    _instance ??= KnowledgeBaseService._();
    return _instance!;
  }

  KnowledgeBaseService._();

  final StorageService _storageService = StorageService();
  final List<KnowledgeEntry> _entries = [];
  bool _isLoaded = false;

  // 后台导入状态
  bool _isAutoImporting = false;
  String? _currentImportUrl;
  int _importProgress = 0;
  int _importTotal = 0;
  String? _importStatusMessage;

  // 导入进度回调
  Function(int current, int total, String? status)? _importProgressCallback;

  /// 获取导入进度
  Map<String, dynamic> getImportProgress() {
    return {
      'isImporting': _isAutoImporting,
      'current': _importProgress,
      'total': _importTotal,
      'status': _importStatusMessage,
      'currentUrl': _currentImportUrl,
    };
  }

  /// 设置导入进度回调
  void setImportProgressCallback(
      Function(int current, int total, String? status)? callback) {
    _importProgressCallback = callback;
  }

  /// 加载知识库
  Future<void> loadKnowledgeBase() async {
    if (_isLoaded) {
      return;
    }

    await _storageService.init();

    // 1. 从存储加载已保存的知识库条目
    await _loadSavedEntries();

    // 2. 从assets/docs目录加载文档（如果存在）
    await _loadAssetsDocuments();

    _isLoaded = true;
    debugPrint('✅ [KnowledgeBase] 知识库加载完成，共 ${_entries.length} 条');
  }

  /// 从存储加载已保存的条目
  Future<void> _loadSavedEntries() async {
    try {
      final entriesJson = _storageService.getString('knowledge_base_entries');
      if (entriesJson != null && entriesJson.isNotEmpty) {
        final List<dynamic> entriesList = jsonDecode(entriesJson);
        _entries.clear();
        for (final entryJson in entriesList) {
          _entries.add(KnowledgeEntry.fromJson(entryJson));
        }
        debugPrint('✅ [KnowledgeBase] 从存储加载 ${_entries.length} 条知识库条目');
      }
    } catch (e) {
      debugPrint('❌ [KnowledgeBase] 加载保存的条目失败: $e');
    }
  }

  /// 从assets/docs目录加载文档
  Future<void> _loadAssetsDocuments() async {
    try {
      // 尝试加载docs目录下的Markdown文件
      // 注意：Flutter assets不支持目录遍历，需要手动列出文件
      final docsFiles = [
        'docs/ARDUPILOT_FRAME_PARAMETERS.md',
        'docs/FAILSAFE_SETTINGS_PARAMETER_MAPPING.md',
        'docs/BASIC_FLIGHT_READINESS_ANALYSIS.md',
        // 可以添加更多文档
      ];

      for (final filePath in docsFiles) {
        try {
          final content = await rootBundle.loadString(filePath);
          final title = _extractTitleFromMarkdown(content) ??
              filePath.split('/').last.replaceAll('.md', '');

          // 检查是否已存在（避免重复）
          if (!_entries.any((e) => e.source == filePath)) {
            _entries.add(KnowledgeEntry(
              id: 'doc_${filePath.hashCode}',
              title: title,
              content: content,
              type: KnowledgeEntryType.document,
              source: filePath,
              createdAt: DateTime.now(),
              tags: _extractTagsFromMarkdown(content),
            ));
          }
        } catch (e) {
          // 文件不存在或加载失败，跳过
          debugPrint('⚠️ [KnowledgeBase] 无法加载文档 $filePath: $e');
        }
      }
    } catch (e) {
      debugPrint('❌ [KnowledgeBase] 加载assets文档失败: $e');
    }
  }

  /// 从Markdown提取标题
  String? _extractTitleFromMarkdown(String content) {
    final lines = content.split('\n');
    for (final line in lines) {
      if (line.startsWith('# ')) {
        return line.substring(2).trim();
      }
    }
    return null;
  }

  /// 从Markdown提取标签（从YAML front matter或内容中）
  List<String> _extractTagsFromMarkdown(String content) {
    final tags = <String>[];

    // 尝试从YAML front matter提取
    if (content.startsWith('---')) {
      final endIndex = content.indexOf('---', 3);
      if (endIndex > 0) {
        final frontMatter = content.substring(3, endIndex);
        final tagMatch = RegExp(r'tags:\s*\[(.*?)\]').firstMatch(frontMatter);
        if (tagMatch != null) {
          final tagStr = tagMatch.group(1)!;
          tags.addAll(
              tagStr.split(',').map((t) => t.trim().replaceAll('"', '')));
        }
      }
    }

    // 从内容中提取关键词（简单实现）
    final keywords = [AppText.ui('参数'), AppText.ui('设置'), AppText.ui('校准'), AppText.ui('故障'), AppText.ui('飞控'), 'ArduPilot'];
    for (final keyword in keywords) {
      if (content.contains(keyword)) {
        tags.add(keyword);
      }
    }

    return tags;
  }

  /// 从网页URL加载内容
  Future<KnowledgeEntry?> loadFromUrl(String url,
      {String? title, List<String>? tags}) async {
    try {
      debugPrint('📡 [KnowledgeBase] 开始从URL加载: $url');

      final response = await http.get(Uri.parse(url)).timeout(
        const Duration(seconds: 30),
        onTimeout: () {
          throw TimeoutException('请求超时');
        },
      );

      if (response.statusCode != 200) {
        throw Exception('HTTP ${response.statusCode}');
      }

      // 解析HTML内容
      final document = html_parser.parse(response.body);

      // 提取标题
      final pageTitle = title ??
          document.querySelector('title')?.text ??
          document.querySelector('h1')?.text ??
          AppText.ui('网页内容');

      // 提取正文内容（优先选择main、article、content等标签）
      String content = '';
      final mainContent = document.querySelector('main') ??
          document.querySelector('article') ??
          document.querySelector('.content') ??
          document.querySelector('body');

      if (mainContent != null) {
        // 移除script和style标签
        mainContent
            .querySelectorAll('script, style')
            .forEach((e) => e.remove());
        content = mainContent.text.trim();
      } else {
        content = document.body?.text.trim() ?? '';
      }

      // 限制内容长度（避免过长）
      if (content.length > 50000) {
        content = content.substring(0, 50000) + AppText.ui('...\n\n[内容已截断]');
      }

      final entry = KnowledgeEntry(
        id: 'web_${url.hashCode}',
        title: pageTitle,
        content: content,
        type: KnowledgeEntryType.webpage,
        source: url,
        createdAt: DateTime.now(),
        tags: tags ?? [],
      );

      // 添加到知识库
      await addEntry(entry);

      debugPrint('✅ [KnowledgeBase] 从URL加载成功: $url');
      return entry;
    } catch (e) {
      debugPrint('❌ [KnowledgeBase] 从URL加载失败: $e');
      rethrow;
    }
  }

  /// 从网站批量加载所有子链接内容
  /// [baseUrl] 基础URL
  /// [maxDepth] 最大深度（默认2层）
  /// [maxPages] 最大页面数（默认100页）
  /// [onProgress] 进度回调 (current, total, currentUrl)
  /// [background] 是否后台导入（不阻塞）
  Future<int> loadFromWebsite(
    String baseUrl, {
    int maxDepth = 2,
    int maxPages = 100,
    Function(int current, int total, String currentUrl)? onProgress,
    bool background = false,
  }) async {
    if (background) {
      // 后台导入，不阻塞
      _startBackgroundImport(baseUrl, maxDepth: maxDepth, maxPages: maxPages);
      return 0; // 立即返回，不等待完成
    }
    final loadedUrls = <String>{};
    final urlsToLoad = <String>[baseUrl];
    int loadedCount = 0;
    int totalFound = 0;

    debugPrint('🌐 [KnowledgeBase] 开始批量加载网站: $baseUrl');

    while (urlsToLoad.isNotEmpty && loadedCount < maxPages) {
      final currentUrl = urlsToLoad.removeAt(0);

      if (loadedUrls.contains(currentUrl)) {
        continue; // 跳过已加载的URL
      }

      try {
        onProgress?.call(loadedCount, totalFound, currentUrl);

        final response = await http.get(Uri.parse(currentUrl)).timeout(
          const Duration(seconds: 30),
          onTimeout: () {
            throw TimeoutException('请求超时');
          },
        );

        if (response.statusCode != 200) {
          debugPrint(
              '⚠️ [KnowledgeBase] 跳过无效URL: $currentUrl (${response.statusCode})');
          continue;
        }

        loadedUrls.add(currentUrl);
        final document = html_parser.parse(response.body);

        // 提取标题
        final pageTitle = document.querySelector('title')?.text ??
            document.querySelector('h1')?.text ??
            currentUrl.split('/').last;

        // 提取正文内容
        String content = '';
        final mainContent = document.querySelector('main') ??
            document.querySelector('article') ??
            document.querySelector('.content') ??
            document.querySelector('body');

        if (mainContent != null) {
          mainContent
              .querySelectorAll('script, style, nav, header, footer')
              .forEach((e) => e.remove());
          content = mainContent.text.trim();
        } else {
          content = document.body?.text.trim() ?? '';
        }

        // 限制内容长度
        if (content.length > 50000) {
          content = content.substring(0, 50000) + AppText.ui('...\n\n[内容已截断]');
        }

        // 如果内容太短，跳过（可能是导航页）
        if (content.length < 100) {
          debugPrint('⚠️ [KnowledgeBase] 跳过内容过短的页面: $currentUrl');
        } else {
          // 提取标签（从URL路径推断）
          final tags = <String>[];
          final urlPath = Uri.parse(currentUrl).path;
          if (urlPath.contains('copter')) tags.add('Copter');
          if (urlPath.contains('plane')) tags.add('Plane');
          if (urlPath.contains('rover')) tags.add('Rover');
          if (urlPath.contains('parameters')) tags.add(AppText.ui('参数'));
          if (urlPath.contains('setup')) tags.add(AppText.ui('设置'));
          if (urlPath.contains('tuning')) tags.add(AppText.ui('调参'));
          if (urlPath.contains('calibration')) tags.add(AppText.ui('校准'));
          if (urlPath.contains('troubleshooting')) tags.add(AppText.ui('故障排查'));
          if (baseUrl.contains('doc.example.com')) tags.add(AppText.ui('飞蛋科技'));
          if (baseUrl.contains('ardupilot.org')) tags.add('ArduPilot');

          final entry = KnowledgeEntry(
            id: 'web_${currentUrl.hashCode}',
            title: pageTitle,
            content: content,
            type: KnowledgeEntryType.webpage,
            source: currentUrl,
            createdAt: DateTime.now(),
            tags: tags,
          );

          await addEntry(entry);
          loadedCount++;
          debugPrint(
              '✅ [KnowledgeBase] 已加载 ($loadedCount/$maxPages): $currentUrl');
        }

        // 提取页面中的链接（用于继续抓取）
        if (loadedUrls.length < maxPages) {
          final links = document.querySelectorAll('a[href]');
          final baseUri = Uri.parse(baseUrl);

          for (final link in links) {
            final href = link.attributes['href'];
            if (href == null || href.isEmpty) continue;

            try {
              final linkUri = Uri.parse(href);
              String? absoluteUrl;

              if (linkUri.isAbsolute) {
                // 绝对URL
                if (linkUri.host == baseUri.host ||
                    (baseUrl.contains('ardupilot.org') &&
                        linkUri.host.contains('ardupilot.org')) ||
                    (baseUrl.contains('example.com') &&
                        linkUri.host.contains('example.com'))) {
                  absoluteUrl = linkUri.toString();
                }
              } else {
                // 相对URL
                absoluteUrl = baseUri.resolve(href).toString();
              }

              if (absoluteUrl != null &&
                  !loadedUrls.contains(absoluteUrl) &&
                  !urlsToLoad.contains(absoluteUrl) &&
                  absoluteUrl.startsWith('http') &&
                  !absoluteUrl.contains('#') && // 跳过锚点链接
                  !absoluteUrl.contains('mailto:') &&
                  !absoluteUrl.contains('javascript:') &&
                  (absoluteUrl.contains(baseUri.host) ||
                      (baseUrl.contains('ardupilot.org') &&
                          absoluteUrl.contains('ardupilot.org')) ||
                      (baseUrl.contains('example.com') &&
                          absoluteUrl.contains('example.com'))) &&
                  !absoluteUrl.endsWith('.pdf') &&
                  !absoluteUrl.endsWith('.zip') &&
                  !absoluteUrl.endsWith('.exe')) {
                urlsToLoad.add(absoluteUrl);
                totalFound++;
              }
            } catch (e) {
              // 忽略无效的URL
            }
          }
        }

        // 添加延迟，避免请求过快
        await Future.delayed(const Duration(milliseconds: 500));
      } catch (e) {
        debugPrint('❌ [KnowledgeBase] 加载URL失败: $currentUrl - $e');
        // 继续处理下一个URL
      }
    }

    debugPrint('✅ [KnowledgeBase] 批量加载完成: 共加载 $loadedCount 个页面');

    // 更新导入状态（如果不是后台模式，说明是正常导入，不需要更新状态）
    // 后台导入的状态更新在_startBackgroundImport中处理

    return loadedCount;
  }

  /// 启动后台导入
  void _startBackgroundImport(
    String baseUrl, {
    int maxDepth = 2,
    int maxPages = 500,
  }) {
    if (_isAutoImporting) {
      debugPrint('⚠️ [KnowledgeBase] 已有导入任务在进行中，跳过');
      return;
    }

    _isAutoImporting = true;
    _importProgress = 0;
    _importTotal = 0;
    _importStatusMessage = AppText.ui('开始导入...');
    _currentImportUrl = baseUrl;

    // 在后台执行导入
    loadFromWebsite(
      baseUrl,
      maxDepth: maxDepth,
      maxPages: maxPages,
      background: false, // 实际执行时不是后台
      onProgress: (current, total, currentUrl) {
        _importProgress = current;
        _importTotal = total;
        _currentImportUrl = currentUrl;
        _importStatusMessage = '${AppText.ui('正在导入 (')}${current}${'/'}${total}${')'}';
        _importProgressCallback?.call(current, total, _importStatusMessage);
      },
    ).then((count) {
      _isAutoImporting = false;
      _importProgress = count;
      _importTotal = count;
      _importStatusMessage = AppText.ui('导入完成');
      _currentImportUrl = null;
      _importProgressCallback?.call(
          _importProgress, _importTotal, _importStatusMessage);
      debugPrint('✅ [KnowledgeBase] 后台导入完成: $count 个页面');
    }).catchError((e) {
      _isAutoImporting = false;
      _importStatusMessage = '${AppText.ui('导入失败: ')}${e}';
      _currentImportUrl = null;
      _importProgressCallback?.call(
          _importProgress, _importTotal, _importStatusMessage);
      debugPrint('❌ [KnowledgeBase] 后台导入失败: $e');
    });
  }

  /// 检查并启动默认文档的自动导入
  Future<void> checkAndStartAutoImport() async {
    await _storageService.init();

    // 检查是否已经导入过默认文档
    final hasImportedAeroEgg =
        _storageService.getBool('kb_auto_imported_aeroegg', false);
    final hasImportedArduPilot =
        _storageService.getBool('kb_auto_imported_ardupilot', false);

    // 检查知识库中是否已有这些网站的条目
    await loadKnowledgeBase();
    final hasAeroEggEntries =
        _entries.any((e) => e.source?.contains('example.com') ?? false);
    final hasArduPilotEntries =
        _entries.any((e) => e.source?.contains('ardupilot.org') ?? false);

    // 如果还没有导入，启动后台导入
    if (!hasImportedAeroEgg || !hasAeroEggEntries) {
      debugPrint('🚀 [KnowledgeBase] 开始自动导入飞蛋科技文档...');
      _startBackgroundImport(
        'https://doc.example.com/',
        maxDepth: 2,
        maxPages: 500,
      );
      // 标记为已启动导入（不等待完成）
      await _storageService.setBool('kb_auto_imported_aeroegg', true);
    }

    if (!hasImportedArduPilot || !hasArduPilotEntries) {
      // 延迟启动第二个导入，避免同时进行太多请求
      Future.delayed(const Duration(seconds: 5), () {
        debugPrint('🚀 [KnowledgeBase] 开始自动导入ArduPilot文档...');
        _startBackgroundImport(
          'https://ardupilot.org/ardupilot/',
          maxDepth: 2,
          maxPages: 500,
        );
        _storageService.setBool('kb_auto_imported_ardupilot', true);
      });
    }
  }

  /// 从本地文件加载内容
  Future<KnowledgeEntry?> loadFromFile(String filePath,
      {String? title, List<String>? tags}) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        throw Exception('文件不存在: $filePath');
      }

      final content = await file.readAsString();
      final fileName = filePath.split(Platform.pathSeparator).last;
      final entryTitle = title ?? fileName.replaceAll(RegExp(r'\.[^.]+$'), '');

      final entry = KnowledgeEntry(
        id: 'file_${filePath.hashCode}',
        title: entryTitle,
        content: content,
        type: KnowledgeEntryType.document,
        source: filePath,
        createdAt: DateTime.now(),
        tags: tags ?? [],
      );

      await addEntry(entry);
      return entry;
    } catch (e) {
      debugPrint('❌ [KnowledgeBase] 从文件加载失败: $e');
      rethrow;
    }
  }

  /// 添加知识库条目
  Future<void> addEntry(KnowledgeEntry entry) async {
    // 检查是否已存在（根据source判断）
    if (entry.source != null) {
      _entries.removeWhere((e) => e.source == entry.source);
    } else {
      // 如果没有source，检查id
      _entries.removeWhere((e) => e.id == entry.id);
    }

    _entries.add(entry);
    await _saveEntries();

    // 注意：已移除自动嵌入功能（Ollama 依赖）
    // 未来如果需要语义搜索，可以考虑使用 TensorFlow Lite 或云端嵌入 API
  }

  /// 删除知识库条目
  Future<void> removeEntry(String id) async {
    _entries.removeWhere((e) => e.id == id);
    await _saveEntries();
  }

  /// 更新知识库条目
  Future<void> updateEntry(String id,
      {String? title, String? content, List<String>? tags}) async {
    final index = _entries.indexWhere((e) => e.id == id);
    if (index >= 0) {
      final oldEntry = _entries[index];
      _entries[index] = KnowledgeEntry(
        id: oldEntry.id,
        title: title ?? oldEntry.title,
        content: content ?? oldEntry.content,
        type: oldEntry.type,
        source: oldEntry.source,
        createdAt: oldEntry.createdAt,
        updatedAt: DateTime.now(),
        tags: tags ?? oldEntry.tags,
      );
      await _saveEntries();
    }
  }

  /// 保存知识库条目到存储
  Future<void> _saveEntries() async {
    try {
      final entriesJson = jsonEncode(_entries.map((e) => e.toJson()).toList());
      await _storageService.setString('knowledge_base_entries', entriesJson);
      debugPrint('✅ [KnowledgeBase] 已保存 ${_entries.length} 条知识库条目');
    } catch (e) {
      debugPrint('❌ [KnowledgeBase] 保存知识库条目失败: $e');
    }
  }

  /// 搜索知识库
  Future<List<KnowledgeEntry>> search(String query,
      {int maxResults = 10}) async {
    if (!_isLoaded) {
      await loadKnowledgeBase();
    }

    if (query.isEmpty) {
      return _entries.take(maxResults).toList();
    }

    // 提取查询关键词（支持中文分词）
    final keywords = _extractKeywords(query);
    debugPrint(
        '🔍 [KnowledgeBase] 搜索关键词: $keywords, 知识库条目数: ${_entries.length}');

    if (keywords.isEmpty) {
      return [];
    }

    final queryLower = query.toLowerCase();
    final results = <KnowledgeEntry>[];

    for (final entry in _entries) {
      int score = 0;
      final titleLower = entry.title.toLowerCase();
      final contentLower = entry.content.toLowerCase();

      // 1. 完整查询匹配（最高权重）
      if (titleLower.contains(queryLower)) {
        score += 20;
      }
      if (contentLower.contains(queryLower)) {
        score += 10;
      }

      // 2. 关键词匹配（每个关键词）
      int matchedKeywords = 0;
      for (final keyword in keywords) {
        final keywordLower = keyword.toLowerCase();
        if (titleLower.contains(keywordLower)) {
          score += 8;
          matchedKeywords++;
        }
        if (contentLower.contains(keywordLower)) {
          score += 4;
          matchedKeywords++;
        }
      }

      // 如果所有关键词都匹配，额外加分
      if (matchedKeywords >= keywords.length) {
        score += 5;
      }

      // 3. 标签匹配
      for (final tag in entry.tags) {
        final tagLower = tag.toLowerCase();
        if (tagLower.contains(queryLower)) {
          score += 5;
        }
        for (final keyword in keywords) {
          if (tagLower.contains(keyword.toLowerCase())) {
            score += 3;
          }
        }
      }

      // 4. 标题开头匹配（额外加分）
      if (titleLower.startsWith(queryLower) ||
          titleLower.startsWith(keywords.first.toLowerCase())) {
        score += 10;
      }

      if (score > 0) {
        results.add(entry);
        debugPrint('✅ [KnowledgeBase] 找到匹配: ${entry.title} (分数: $score)');
      }
    }

    debugPrint('🔍 [KnowledgeBase] 搜索完成，找到 ${results.length} 条结果');

    // 按分数排序
    results.sort((a, b) {
      final scoreA = _calculateScore(a, queryLower, keywords);
      final scoreB = _calculateScore(b, queryLower, keywords);
      return scoreB.compareTo(scoreA);
    });

    return results.take(maxResults).toList();
  }

  /// 提取关键词（支持中文）
  List<String> _extractKeywords(String query) {
    final keywords = <String>[];

    // 移除常见停用词
    final stopWords = [
      '的',
      '了',
      '在',
      '是',
      '我',
      '有',
      '和',
      '就',
      '不',
      '人',
      '都',
      '一',
      '一个',
      '上',
      '也',
      '很',
      '到',
      '说',
      '要',
      '去',
      '你',
      '会',
      '着',
      '没有',
      '看',
      '好',
      '自己',
      '这',
      '怎么',
      '如何',
      '怎样',
      '什么',
      '为什么'
    ];

    // 提取中文词汇（2-4个字符）
    final chinesePattern = RegExp(r'[\u4e00-\u9fa5]{2,4}');
    final chineseMatches = chinesePattern.allMatches(query);
    for (final match in chineseMatches) {
      final word = match.group(0)!;
      if (!stopWords.contains(word)) {
        keywords.add(word);
      }
    }

    // 提取英文单词
    final englishPattern = RegExp(r'[a-zA-Z]{2,}');
    final englishMatches = englishPattern.allMatches(query);
    for (final match in englishMatches) {
      final word = match.group(0)!;
      keywords.add(word);
    }

    // 如果没有提取到关键词，使用整个查询（去除停用词后）
    if (keywords.isEmpty) {
      final words = query.split(RegExp(r'[\s，。、；：！？]'));
      for (final word in words) {
        if (word.length > 1 && !stopWords.contains(word)) {
          keywords.add(word);
        }
      }
    }

    return keywords;
  }

  /// 计算条目与查询的匹配分数
  int _calculateScore(
      KnowledgeEntry entry, String queryLower, List<String> keywords) {
    int score = 0;
    final titleLower = entry.title.toLowerCase();
    final contentLower = entry.content.toLowerCase();

    // 完整查询匹配
    if (titleLower.contains(queryLower)) {
      score += 20;
    }
    if (contentLower.contains(queryLower)) {
      score += 10;
    }

    // 关键词匹配
    int matchedKeywords = 0;
    for (final keyword in keywords) {
      final keywordLower = keyword.toLowerCase();
      if (titleLower.contains(keywordLower)) {
        score += 8;
        matchedKeywords++;
      }
      if (contentLower.contains(keywordLower)) {
        score += 4;
        matchedKeywords++;
      }
    }

    // 所有关键词都匹配，额外加分
    if (matchedKeywords >= keywords.length) {
      score += 5;
    }

    // 标签匹配
    for (final tag in entry.tags) {
      final tagLower = tag.toLowerCase();
      if (tagLower.contains(queryLower)) {
        score += 5;
      }
      for (final keyword in keywords) {
        if (tagLower.contains(keyword.toLowerCase())) {
          score += 3;
        }
      }
    }

    // 标题开头匹配
    if (titleLower.startsWith(queryLower) ||
        (keywords.isNotEmpty &&
            titleLower.startsWith(keywords.first.toLowerCase()))) {
      score += 10;
    }

    return score;
  }

  /// 获取所有条目
  List<KnowledgeEntry> getAllEntries() {
    return List.unmodifiable(_entries);
  }

  /// 根据类型获取条目
  List<KnowledgeEntry> getEntriesByType(KnowledgeEntryType type) {
    return _entries.where((e) => e.type == type).toList();
  }

  /// 根据标签获取条目
  List<KnowledgeEntry> getEntriesByTag(String tag) {
    return _entries.where((e) => e.tags.contains(tag)).toList();
  }

  /// 文档分块
  /// [entry] 知识库条目
  /// [chunkSize] 块大小（字符数，默认约512 tokens，约2000字符）
  /// [overlap] 重叠大小（字符数，默认约50 tokens，约200字符）
  List<DocumentChunk> chunkDocument(
    KnowledgeEntry entry, {
    int chunkSize = 2000,
    int overlap = 200,
  }) {
    final chunks = <DocumentChunk>[];
    final content = entry.content;

    if (content.isEmpty) {
      return chunks;
    }

    // 简单的滑动窗口分块
    int start = 0;
    int chunkIndex = 0;

    while (start < content.length) {
      int end = (start + chunkSize).clamp(0, content.length);

      // 尝试在句号、换行符等位置断开，避免截断句子
      if (end < content.length) {
        // 向后查找合适的断点（句号、换行符、问号、感叹号）
        final breakChars = ['.', '\n', '。', '？', '！', '?', '!'];
        int bestBreak = end;

        for (int i = end - 1; i >= start + chunkSize ~/ 2; i--) {
          if (breakChars.contains(content[i])) {
            bestBreak = i + 1;
            break;
          }
        }

        end = bestBreak;
      }

      final chunkContent = content.substring(start, end).trim();

      if (chunkContent.isNotEmpty) {
        chunks.add(DocumentChunk(
          id: 'chunk_${entry.id}_$chunkIndex',
          knowledgeEntryId: entry.id,
          title: entry.title,
          content: chunkContent,
          chunkIndex: chunkIndex,
          startPosition: start,
          endPosition: end,
          source: entry.source,
          tags: entry.tags,
        ));

        chunkIndex++;
      }

      // 移动到下一个块的起始位置（考虑重叠）
      start = end - overlap;
      if (start < 0) start = 0;

      // 如果已经到达末尾，退出
      if (end >= content.length) {
        break;
      }
    }

    debugPrint(
        '📄 [KnowledgeBase] 文档分块完成: ${entry.title} -> ${chunks.length} 块');
    return chunks;
  }

  /// 文本预处理
  /// 清理和标准化文本
  String preprocessText(String text) {
    // 移除多余的空白字符
    text = text.replaceAll(RegExp(r'\s+'), ' ');

    // 移除HTML标签（如果还有残留）
    text = text.replaceAll(RegExp(r'<[^>]+>'), '');

    // 标准化换行符
    text = text.replaceAll(RegExp(r'\r\n|\r'), '\n');

    // 移除多余的换行符
    text = text.replaceAll(RegExp(r'\n{3,}'), '\n\n');

    return text.trim();
  }

  /// 清除所有条目
  Future<void> clearAll() async {
    _entries.clear();
    await _storageService.setString('knowledge_base_entries', '');
    _isLoaded = false;
  }
}

/// 超时异常
class TimeoutException implements Exception {
  final String message;
  TimeoutException(this.message);
  @override
  String toString() => message;
}
