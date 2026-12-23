import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import '../services/ai_assistant/knowledge_base_service.dart';
import '../services/ai_assistant/ai_assistant_service.dart';
import '../utils/custom_alert.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc.dart';
import '../utils/app_text.dart';

/// 知识库管理界面
class KnowledgeBaseManagementScreen extends StatefulWidget {
  final VoidCallback? onBack;

  const KnowledgeBaseManagementScreen({
    super.key,
    this.onBack,
  });

  @override
  State<KnowledgeBaseManagementScreen> createState() =>
      _KnowledgeBaseManagementScreenState();
}

class _KnowledgeBaseManagementScreenState
    extends State<KnowledgeBaseManagementScreen> {
  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  final KnowledgeBaseService _knowledgeBase = KnowledgeBaseService.instance;
  final AIAssistantService _aiService = AIAssistantService.instance;
  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _tagsController = TextEditingController();
  final TextEditingController _maxPagesController =
      TextEditingController(text: '500'); // 默认500页

  List<KnowledgeEntry> _entries = [];
  bool _isLoading = false;
  String? _loadingMessage;
  final TextEditingController _websiteUrlController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadEntries();
  }

  @override
  void dispose() {
    _urlController.dispose();
    _titleController.dispose();
    _tagsController.dispose();
    _maxPagesController.dispose();
    _websiteUrlController.dispose();
    super.dispose();
  }

  /// 加载知识库条目
  Future<void> _loadEntries() async {
    setState(() {
      _isLoading = true;
    });

    try {
      await _knowledgeBase.loadKnowledgeBase();
      if (!mounted) return;
      setState(() {
        _entries = _knowledgeBase.getAllEntries();
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
      });
      if (mounted) {
        CustomAlert.showError(context,
            '${AppLocalizations.of(context)!.loadKnowledgeBaseFailed}: $e');
      }
    }
  }

  /// 从URL添加知识库
  Future<void> _addFromUrl() async {
    final url = _urlController.text.trim();
    if (url.isEmpty) {
      CustomAlert.showWarning(
          context, AppLocalizations.of(context)!.pleaseEnterUrl);
      return;
    }

    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      CustomAlert.showWarning(
          context, AppLocalizations.of(context)!.urlFormatIncorrect);
      return;
    }

    setState(() {
      _isLoading = true;
      _loadingMessage = AppLocalizations.of(context)!.loadingContentFromUrl;
    });

    try {
      final tags = _tagsController.text
          .trim()
          .split(',')
          .map((t) => t.trim())
          .where((t) => t.isNotEmpty)
          .toList();
      await _aiService.addKnowledgeFromUrl(
        url,
        title: _titleController.text.trim().isEmpty
            ? null
            : _titleController.text.trim(),
        tags: tags.isEmpty ? null : tags,
      );

      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadingMessage = null;
      });

      _urlController.clear();
      _titleController.clear();
      _tagsController.clear();

      await _loadEntries();

      if (mounted) {
        CustomAlert.showSuccess(
            context, AppLocalizations.of(context)!.successfullyAddedFromUrl);
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
        _loadingMessage = null;
      });

      if (mounted) {
        CustomAlert.showError(
            context, '${AppLocalizations.of(context)!.loadFromUrlFailed}: $e');
      }
    }
  }

  /// 批量导入网站内容
  Future<void> _importWebsite() async {
    final url = _websiteUrlController.text.trim();
    if (url.isEmpty) {
      CustomAlert.showWarning(
          context, AppLocalizations.of(context)!.pleaseEnterWebsiteUrl);
      return;
    }

    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      CustomAlert.showWarning(
          context, AppLocalizations.of(context)!.urlFormatIncorrect);
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.confirmBatchImport),
        content: Text(
          AppLocalizations.of(context)!.batchImportFullDescription,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(AppLocalizations.of(context)!.continueAction,
                style: const TextStyle(color: AgcStatus.info)),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      return;
    }

    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _loadingMessage = AppLocalizations.of(context)!.batchImportInProgress;
    });

    try {
      // 解析最大页面数
      int maxPages = 500; // 默认500页
      try {
        final maxPagesStr = _maxPagesController.text.trim();
        if (maxPagesStr.isNotEmpty) {
          final parsed = int.parse(maxPagesStr);
          if (parsed > 0 && parsed <= 10000) {
            // 限制最大10000页
            maxPages = parsed;
          } else if (parsed > 10000) {
            maxPages = 10000; // 最大限制10000页
          }
        }
      } catch (e) {
        // 解析失败，使用默认值
        debugPrint('⚠️ [KnowledgeBase] 最大页面数解析失败，使用默认值500: $e');
      }

      // 后台导入，不阻塞UI
      _knowledgeBase.loadFromWebsite(
        url,
        maxDepth: 2,
        maxPages: maxPages,
        background: true, // 后台导入
        onProgress: (current, total, currentUrl) {
          // 进度会通过回调更新
        },
      );

      // 立即返回，不等待完成
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadingMessage = null;
      });

      _websiteUrlController.clear();

      if (mounted) {
        CustomAlert.showSuccess(
          context,
          AppLocalizations.of(context)!.backgroundImportStarted,
        );
      }

      // 刷新条目列表（显示已有内容）
      await _loadEntries();

      return; // 提前返回，不等待导入完成
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadingMessage = null;
      });

      if (mounted) {
        CustomAlert.showError(
            context, '${AppLocalizations.of(context)!.batchImportFailed}: $e');
      }
    }
  }

  /// 从文件添加知识库
  Future<void> _addFromFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['md', 'txt', 'json'],
      );

      if (result == null || result.files.single.path == null) {
        return;
      }

      if (!mounted) return;
      setState(() {
        _isLoading = true;
        _loadingMessage = AppLocalizations.of(context)!.loadingContentFromFile;
      });

      try {
        final tags = _tagsController.text
            .trim()
            .split(',')
            .map((t) => t.trim())
            .where((t) => t.isNotEmpty)
            .toList();
        await _aiService.addKnowledgeFromFile(
          result.files.single.path!,
          title: _titleController.text.trim().isEmpty
              ? null
              : _titleController.text.trim(),
          tags: tags.isEmpty ? null : tags,
        );

        if (!mounted) return;
        setState(() {
          _isLoading = false;
          _loadingMessage = null;
        });

        _titleController.clear();
        _tagsController.clear();

        await _loadEntries();

        if (mounted) {
          CustomAlert.showSuccess(
              context, AppLocalizations.of(context)!.successfullyAddedFromFile);
        }
      } catch (e) {
        setState(() {
          _isLoading = false;
          _loadingMessage = null;
        });

        if (mounted) {
          CustomAlert.showError(context,
              '${AppLocalizations.of(context)!.loadFromFileFailed}: $e');
        }
      }
    } catch (e) {
      if (mounted) {
        CustomAlert.showError(
            context, '${AppLocalizations.of(context)!.selectFileFailed}: $e');
      }
    }
  }

  /// 删除知识库条目
  Future<void> _deleteEntry(String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.confirmDelete),
        content:
            Text(AppLocalizations.of(context)!.confirmDeleteKnowledgeBaseEntry),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(AppLocalizations.of(context)!.delete,
                style: const TextStyle(color: AgcStatus.danger)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await _knowledgeBase.removeEntry(id);
        await _loadEntries();
        if (mounted) {
          CustomAlert.showSuccess(
              context, AppLocalizations.of(context)!.knowledgeBaseEntryDeleted);
        }
      } catch (e) {
        if (mounted) {
          CustomAlert.showError(
              context, '${AppLocalizations.of(context)!.deleteFailed}: $e');
        }
      }
    }
  }

  /// 获取类型显示名称
  String _getTypeName(KnowledgeEntryType type) {
    switch (type) {
      case KnowledgeEntryType.parameter:
        return AppLocalizations.of(context)!.parameter;
      case KnowledgeEntryType.document:
        return AppLocalizations.of(context)!.document;
      case KnowledgeEntryType.webpage:
        return AppLocalizations.of(context)!.webpage;
      case KnowledgeEntryType.custom:
        return AppLocalizations.of(context)!.custom;
    }
  }

  /// 获取类型图标
  IconData _getTypeIcon(KnowledgeEntryType type) {
    switch (type) {
      case KnowledgeEntryType.parameter:
        return Icons.settings;
      case KnowledgeEntryType.document:
        return Icons.description;
      case KnowledgeEntryType.webpage:
        return Icons.language;
      case KnowledgeEntryType.custom:
        return Icons.edit;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return SizedBox(
      width: 400,
      child: AgcFlatPanel(
        radius: AgcRadius.md,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 600),
          child: Column(
            children: [
              // 标题栏
              _buildHeader(),
              // 内容区域
              Expanded(
                child: _isLoading
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const CircularProgressIndicator(),
                            if (_loadingMessage != null) ...[
                              const SizedBox(height: 16),
                              Text(
                                _loadingMessage!,
                                style: TextStyle(color: glass.onSurfaceVariant),
                              ),
                            ],
                          ],
                        ),
                      )
                    : SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // 添加知识库区域
                            _buildAddSection(),
                            const SizedBox(height: 24),
                            // 知识库列表
                            _buildEntriesList(),
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 构建标题栏
  Widget _buildHeader() {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: glass.outlineVariant.withOpacity(0.3),
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          if (widget.onBack != null)
            IconButton(
              icon: Icon(Icons.arrow_back, color: glass.onSurface),
              onPressed: widget.onBack,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
          if (widget.onBack != null) const SizedBox(width: 8),
          Expanded(
            child: Text(
              AppLocalizations.of(context)!.knowledgeBaseManagement,
              style: TextStyle(
                color: glass.onSurface,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          IconButton(
            icon: Icon(Icons.refresh, color: glass.onSurface),
            onPressed: _loadEntries,
            tooltip: AppLocalizations.of(context)!.refresh,
          ),
        ],
      ),
    );
  }

  /// 构建添加区域
  Widget _buildAddSection() {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: glass.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppLocalizations.of(context)!.addKnowledgeBaseContent,
            style: TextStyle(
              color: glass.onSurface,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          // URL输入
          TextField(
            controller: _urlController,
            style: TextStyle(color: glass.onSurface, fontSize: 14),
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context)!.webUrl,
              hintText: _t(
                  zh: AppText.ui('示例：https://example.com/doc'),
                  en: 'Example: https://example.com/doc'),
              labelStyle: TextStyle(color: glass.onSurfaceVariant),
              hintStyle: TextStyle(color: glass.onSurfaceVariant),
              filled: true,
              fillColor: glass.surfaceContainerHigh,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                borderSide:
                    BorderSide(color: glass.outlineVariant.withOpacity(0.3)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                borderSide:
                    BorderSide(color: glass.outlineVariant.withOpacity(0.3)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                borderSide: const BorderSide(color: AgcStatus.info, width: 2),
              ),
            ),
          ),
          const SizedBox(height: 12),
          // 标题输入（可选）
          TextField(
            controller: _titleController,
            style: TextStyle(color: glass.onSurface, fontSize: 14),
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context)!.titleOptional,
              labelStyle: TextStyle(color: glass.onSurfaceVariant),
              filled: true,
              fillColor: glass.surfaceContainerHigh,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                borderSide: BorderSide(
                    color: glass.outlineVariant.withValues(alpha: 0.3)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                borderSide: BorderSide(
                    color: glass.outlineVariant.withValues(alpha: 0.3)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                borderSide: const BorderSide(color: AgcStatus.info, width: 2),
              ),
            ),
          ),
          const SizedBox(height: 12),
          // 标签输入（可选）
          TextField(
            controller: _tagsController,
            style: TextStyle(color: glass.onSurface, fontSize: 14),
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context)!.tagsOptional,
              hintText: AppLocalizations.of(context)!.tagsHint,
              labelStyle: TextStyle(color: glass.onSurfaceVariant),
              hintStyle: TextStyle(
                  color: glass.onSurfaceVariant.withValues(alpha: 0.7)),
              filled: true,
              fillColor: glass.surfaceContainerHigh,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                borderSide: BorderSide(
                    color: glass.outlineVariant.withValues(alpha: 0.3)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                borderSide: BorderSide(
                    color: glass.outlineVariant.withValues(alpha: 0.3)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                borderSide: const BorderSide(color: AgcStatus.info, width: 2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          // 按钮组
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _isLoading ? null : _addFromUrl,
                  icon: const Icon(Icons.link, size: 18),
                  label: Text(AppLocalizations.of(context)!.addFromUrl),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AgcStatus.info,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _isLoading ? null : _addFromFile,
                  icon: const Icon(Icons.file_upload, size: 18),
                  label: Text(AppLocalizations.of(context)!.addFromFile),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AgcStatus.success,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // 批量导入网站区域
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AgcStatus.warning.withOpacity(0.1),
              borderRadius: BorderRadius.circular(AgcRadius.sm),
              border: Border.all(
                color: AgcStatus.warning.withOpacity(0.3),
                width: 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.cloud_download,
                        color: AgcStatus.warning, size: 18),
                    const SizedBox(width: 8),
                    Text(
                      AppLocalizations.of(context)!.batchImportWebsite,
                      style: const TextStyle(
                        color: AgcStatus.warning,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _websiteUrlController,
                  style: TextStyle(color: glass.onSurface, fontSize: 14),
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context)!.websiteUrl,
                    hintText: _t(
                        zh: AppText.ui('示例：https://doc.example.com/'),
                        en: 'Example: https://doc.example.com/'),
                    labelStyle: TextStyle(color: glass.onSurfaceVariant),
                    hintStyle: TextStyle(
                        color: glass.onSurfaceVariant.withValues(alpha: 0.7)),
                    filled: true,
                    fillColor: glass.surfaceContainerHigh,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AgcRadius.sm),
                      borderSide: BorderSide(
                          color: glass.outlineVariant.withValues(alpha: 0.3)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AgcRadius.sm),
                      borderSide: BorderSide(
                          color: glass.outlineVariant.withValues(alpha: 0.3)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AgcRadius.sm),
                      borderSide:
                          const BorderSide(color: AgcStatus.warning, width: 2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                // 最大页面数设置
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: Text(
                        AppLocalizations.of(context)!.maxPages,
                        style: TextStyle(
                          color: glass.onSurfaceVariant,
                          fontSize: AgcType.bodySmall,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _maxPagesController,
                        style: TextStyle(color: glass.onSurface, fontSize: 14),
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          hintText: '500',
                          hintStyle: TextStyle(
                              color: glass.onSurfaceVariant
                                  .withValues(alpha: 0.7)),
                          filled: true,
                          fillColor: glass.surfaceContainerHigh,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AgcRadius.sm),
                            borderSide: BorderSide(
                                color: glass.outlineVariant
                                    .withValues(alpha: 0.3)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AgcRadius.sm),
                            borderSide: BorderSide(
                                color: glass.outlineVariant
                                    .withValues(alpha: 0.3)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AgcRadius.sm),
                            borderSide: const BorderSide(
                                color: AgcStatus.warning, width: 2),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: _isLoading ? null : _importWebsite,
                  icon: const Icon(Icons.cloud_download, size: 18),
                  label: Text(AppLocalizations.of(context)!.startBatchImport),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AgcStatus.warning,
                    minimumSize: const Size(double.infinity, 40),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  AppLocalizations.of(context)!.batchImportTip,
                  style: TextStyle(color: glass.onSurfaceVariant, fontSize: 11),
                ),
                const SizedBox(height: 12),
                // 快速导入按钮
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _isLoading
                            ? null
                            : () {
                                _websiteUrlController.text =
                                    'https://doc.example.com/';
                                _importWebsite();
                              },
                        icon: const Icon(Icons.flash_on, size: 16),
                        label: Text(
                            AppLocalizations.of(context)!.quickImportFeidan),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AgcStatus.warning,
                          side: BorderSide(
                              color: AgcStatus.warning.withOpacity(0.5)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _isLoading
                            ? null
                            : () {
                                _websiteUrlController.text =
                                    'https://ardupilot.org/ardupilot/';
                                _importWebsite();
                              },
                        icon: const Icon(Icons.flash_on, size: 16),
                        label: Text(
                            AppLocalizations.of(context)!.quickImportArduPilot),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AgcStatus.warning,
                          side: BorderSide(
                              color: AgcStatus.warning.withOpacity(0.5)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  AppLocalizations.of(context)!.batchImportTip,
                  style: TextStyle(color: glass.onSurfaceVariant, fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            AppLocalizations.of(context)!.knowledgeBaseTip,
            style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
          ),
        ],
      ),
    );
  }

  /// 构建条目列表
  Widget _buildEntriesList() {
    if (_entries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Text(
            AppLocalizations.of(context)!.noKnowledgeBaseEntries,
            textAlign: TextAlign.center,
            style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 14),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${AppLocalizations.of(context)!.knowledgeBaseEntries} (${_entries.length})',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        ..._entries.map((entry) => _buildEntryCard(entry)),
      ],
    );
  }

  /// 构建条目卡片
  Widget _buildEntryCard(KnowledgeEntry entry) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: glass.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: glass.outlineVariant.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                _getTypeIcon(entry.type),
                color: AgcStatus.info,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  entry.title,
                  style: TextStyle(
                    color: glass.onSurface,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                icon:
                    const Icon(Icons.delete, color: AgcStatus.danger, size: 20),
                onPressed: () => _deleteEntry(entry.id),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AgcStatus.info.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(AgcRadius.xs),
                ),
                child: Text(
                  _getTypeName(entry.type),
                  style: const TextStyle(
                    color: AgcStatus.info,
                    fontSize: 11,
                  ),
                ),
              ),
              if (entry.tags.isNotEmpty) ...[
                const SizedBox(width: 8),
                ...entry.tags.take(3).map((tag) => Container(
                      margin: const EdgeInsets.only(right: 4),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AgcStatus.success.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(AgcRadius.xs),
                      ),
                      child: Text(
                        tag,
                        style: const TextStyle(
                          color: AgcStatus.success,
                          fontSize: AgcType.micro,
                        ),
                      ),
                    )),
              ],
            ],
          ),
          if (entry.source != null) ...[
            const SizedBox(height: 8),
            Text(
              entry.source!,
              style: TextStyle(
                color: glass.onSurfaceVariant,
                fontSize: 11,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          const SizedBox(height: 8),
          Text(
            '${AppLocalizations.of(context)!.contentLength}: ${entry.content.length} ${AppLocalizations.of(context)!.characters}',
            style: TextStyle(
              color: glass.onSurfaceVariant.withValues(alpha: 0.8),
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}
