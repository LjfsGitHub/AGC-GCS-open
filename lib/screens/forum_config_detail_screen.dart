import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../models/forum_models.dart';
import '../providers/auth_provider.dart';
import '../providers/forum_provider.dart';
import '../providers/telemetry_provider.dart';
import '../services/fc_settings_param_manifest.dart';
import '../services/image_cache_service.dart';
import '../services/param_config_upload_service.dart';
import '../theme/agc_tokens.dart';
import '../utils/api_error_localizer.dart';
import '../utils/custom_alert.dart';
import '../utils/forum_time_format.dart';
import '../utils/param_config_category_label.dart';
import '../utils/ugc_content_filter.dart';
import '../widgets/forum/forum_comment_tile.dart';
import '../widgets/forum/forum_login_gate.dart';
import '../widgets/forum/forum_moderation_menu.dart';
import '../widgets/auto_localized_text.dart';

/// 论坛「配置分享」详情：布局与帖子详情一致，并保留参数分类等配置信息。
class ForumConfigDetailScreen extends StatefulWidget {
  const ForumConfigDetailScreen({
    super.key,
    required this.config,
    required this.service,
    this.initialImageBytes,
  });

  final ParamConfigInfo config;
  final ParamConfigUploadService service;
  final Uint8List? initialImageBytes;

  @override
  State<ForumConfigDetailScreen> createState() =>
      _ForumConfigDetailScreenState();
}

class _ForumConfigDetailScreenState extends State<ForumConfigDetailScreen> {
  final _commentController = TextEditingController();
  final _commentFocus = FocusNode();
  int? _replyParentId;
  bool _submittingComment = false;
  bool _imageLoading = true;
  String? _imageError;
  Uint8List? _imageBytes;

  @override
  void initState() {
    super.initState();
    _imageBytes = widget.initialImageBytes;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<ForumProvider>().loadConfigDetail(widget.config);
      _loadImage();
    });
  }

  @override
  void dispose() {
    _commentController.dispose();
    _commentFocus.dispose();
    super.dispose();
  }

  Future<void> _loadImage() async {
    if (_imageBytes != null) {
      setState(() => _imageLoading = false);
      return;
    }
    setState(() {
      _imageLoading = true;
      _imageError = null;
    });
    try {
      if (widget.config.imagePath != null) {
        final cache = ImageCacheService();
        await cache.init();
        final timeKey = widget.config.uploadTime.isNotEmpty
            ? widget.config.uploadTime
            : '0';
        final cacheKey =
            '${widget.config.fullPath}/${widget.config.baseName}_$timeKey';
        var bytes = await cache.getCachedImage(cacheKey);
        bytes ??= await () async {
          final downloaded =
              await widget.service.downloadFile(widget.config.imagePath!);
          if (downloaded == null || downloaded.isEmpty) return null;
          final data = Uint8List.fromList(downloaded);
          await cache.saveImageToCache(cacheKey, data);
          return data;
        }();
        _imageBytes = bytes;
      }
      if (!mounted) return;
      setState(() => _imageLoading = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _imageError = e.toString();
        _imageLoading = false;
      });
    }
  }

  void _showImagePreview() {
    if (_imageBytes == null) return;
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.black87,
        pageBuilder: (context, animation, secondaryAnimation) {
          return FadeTransition(
            opacity: animation,
            child: Scaffold(
              backgroundColor: Colors.black,
              extendBodyBehindAppBar: true,
              appBar: AppBar(
                backgroundColor: Colors.black54,
                foregroundColor: Colors.white,
                elevation: 0,
                leading: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
              body: InteractiveViewer(
                minScale: 0.5,
                maxScale: 4.0,
                child: Center(
                  child: Image.memory(_imageBytes!, fit: BoxFit.contain),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _toggleLike() async {
    final auth = context.read<AuthProvider>();
    final l10n = AppLocalizations.of(context)!;
    if (!auth.isLoggedIn) {
      forumRequireLogin(context,
          message: l10n.forumLoginToLike, onLoggedIn: () {});
      return;
    }
    try {
      await context.read<ForumProvider>().toggleConfigLike(widget.config);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            localizeUserApiError(l10n, e, fallback: l10n.operationFailed),
          ),
        ),
      );
    }
  }

  Future<void> _submitComment() async {
    final auth = context.read<AuthProvider>();
    final l10n = AppLocalizations.of(context)!;
    if (!auth.isLoggedIn) {
      forumRequireLogin(context,
          message: l10n.forumLoginToReply, onLoggedIn: () {});
      return;
    }
    final body = _commentController.text.trim();
    if (body.isEmpty) return;
    // Guideline 1.2：配置分享的评论同样做发布前过滤。
    final rejected = UgcContentFilter.checkComment(body);
    if (rejected != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(rejected)),
      );
      return;
    }
    setState(() => _submittingComment = true);
    try {
      await context.read<ForumProvider>().addConfigComment(
            config: widget.config,
            body: body,
            parentId: _replyParentId,
          );
      if (!mounted) return;
      _commentController.clear();
      setState(() => _replyParentId = null);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${l10n.forumReplyFailed}: $e')),
      );
    } finally {
      if (mounted) setState(() => _submittingComment = false);
    }
  }

  void _openImportConfigFlow() {
    final l10n = AppLocalizations.of(context)!;
    final telemetry = context.read<TelemetryProvider>();
    if (!telemetry.isConnected) {
      CustomAlert.showWarning(context, l10n.paramConfigRequireConnection);
      return;
    }
    context.push(
      '/settings/flight-control'
      '?screen=${FcSettingsScreenId.quickSettings}'
      '&action=${FcSettingsEntryAction.downloadConfig}',
    );
  }

  List<Widget> _buildBodyWidgets(AppLocalizations l10n, ParamConfigInfo info) {
    final scheme = Theme.of(context).colorScheme;
    final labelStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: AgcSurface.textSecondary(context),
        );
    final widgets = <Widget>[];

    void addLabeledValue(String label, String value) {
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$label: ', style: labelStyle),
              Expanded(
                child: AutoLocalizedText(
                  value,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (info.subDir.isNotEmpty) {
      addLabeledValue(l10n.paramConfigCategory, info.subDir);
    }
    if (info.flightControllerModel.isNotEmpty) {
      addLabeledValue(
        l10n.paramConfigFlightControllerModel,
        info.flightControllerModel,
      );
    }
    if (info.firmwareVersion.isNotEmpty) {
      addLabeledValue(l10n.paramConfigVersion, info.firmwareVersion);
    }
    if (info.wingspan.isNotEmpty) {
      addLabeledValue(l10n.paramConfigWingspan, info.wingspan);
    }
    widgets.add(
      Text(
        '${l10n.downloadParamConfig}: ${info.downloadCount}${l10n.paramConfigDownloadsSuffix}',
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: scheme.onSurface,
            ),
      ),
    );
    if (info.description.isNotEmpty) {
      widgets.add(const SizedBox(height: AgcSpacing.sm));
      widgets.add(
        AutoLocalizedText(
          info.description,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                height: 1.4,
              ),
        ),
      );
    }
    return widgets;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final forum = context.watch<ForumProvider>();
    final auth = context.watch<AuthProvider>();
    final info = widget.config;
    final detail = forum.currentConfigDetail;
    final thread = detail?.thread ?? forum.configThreadFor(info);
    final title =
        info.aircraftModel.isNotEmpty ? info.aircraftModel : info.frameType;
    final uploader = info.uploader.isNotEmpty
        ? info.uploader
        : l10n.forumDefaultUser;

    if (forum.detailLoading && detail == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.paramConfigDetail)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n.paramConfigDetail)),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(AgcSpacing.lg),
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: AgcRadius.lg,
                      backgroundColor: Theme.of(context)
                          .colorScheme
                          .primary
                          .withValues(alpha: 0.12),
                      child: Text(
                        uploader.isNotEmpty ? uploader[0] : '?',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: AgcSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            uploader,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          if (info.uploadTime.isNotEmpty)
                            Text(
                              formatForumDisplayTime(info.uploadTime, l10n),
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: AgcSurface.textSecondary(context),
                                  ),
                            ),
                        ],
                      ),
                    ),
                    // Guideline 1.2：配置分享详情同样要有举报/屏蔽入口。
                    ForumModerationMenu(
                      author: ForumAuthor(
                        id: info.uploaderId,
                        nickname: info.uploader,
                      ),
                      targetType: 'config',
                      targetId: thread.id ?? 0,
                      extraReportData: {'config_key': info.configKey},
                      isOwnContent: () {
                        final uid = context.watch<AuthProvider>().userId;
                        return uid != null &&
                            info.uploaderId > 0 &&
                            uid == info.uploaderId;
                      }(),
                      onBlocked: () {
                        if (Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: AgcSpacing.md),
                AutoLocalizedText(
                  title,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: AgcType.semibold,
                      ),
                ),
                const SizedBox(height: AgcSpacing.sm),
                ..._buildBodyWidgets(l10n, info),
                const SizedBox(height: AgcSpacing.md),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    onPressed: _openImportConfigFlow,
                    icon: const Icon(Icons.file_download_done, size: 18),
                    label: Text(l10n.forumConfigImport),
                  ),
                ),
                if (_imageLoading) ...[
                  const SizedBox(height: AgcSpacing.md),
                  const SizedBox(
                    height: 120,
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ] else if (_imageBytes != null) ...[
                  const SizedBox(height: AgcSpacing.md),
                  Wrap(
                    spacing: AgcSpacing.sm,
                    runSpacing: AgcSpacing.sm,
                    children: [
                      GestureDetector(
                        onTap: _showImagePreview,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(AgcRadius.md),
                          child: SizedBox(
                            width: 160,
                            height: 120,
                            child: Image.memory(
                              _imageBytes!,
                              width: double.infinity,
                              height: double.infinity,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ] else if (_imageError != null) ...[
                  const SizedBox(height: AgcSpacing.sm),
                  Text(
                    _imageError!,
                    style: TextStyle(color: AgcSurface.textSecondary(context)),
                  ),
                ],
                const SizedBox(height: AgcSpacing.md),
                Row(
                  children: [
                    IconButton(
                      onPressed: _toggleLike,
                      icon: Icon(
                        thread.likedByMe
                            ? Icons.favorite
                            : Icons.favorite_border,
                        color: thread.likedByMe
                            ? Theme.of(context).colorScheme.error
                            : null,
                      ),
                    ),
                    Text('${thread.likeCount}'),
                    const SizedBox(width: AgcSpacing.lg),
                    IconButton(
                      onPressed: auth.isLoggedIn
                          ? () => _commentFocus.requestFocus()
                          : () => forumRequireLogin(
                                context,
                                message: l10n.forumLoginToReply,
                                onLoggedIn: () {},
                              ),
                      icon: const Icon(Icons.chat_bubble_outline),
                      tooltip: l10n.forumComments,
                    ),
                    Text('${thread.commentCount}'),
                  ],
                ),
                if (info.paramCategoryCounts.isNotEmpty) ...[
                  const SizedBox(height: AgcSpacing.sm),
                  Text(
                    l10n.paramConfigParamCategory,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: AgcSpacing.sm),
                  ...info.paramCategoryCounts.entries.map(
                    (e) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              paramConfigCategoryLabel(l10n, e.key),
                            ),
                          ),
                          Text(
                            '${e.value}',
                            style: TextStyle(
                              color: AgcSurface.textSecondary(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AgcSpacing.xs),
                  Text(
                    '${l10n.paramConfigParamCount}: ${info.paramCount}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AgcSurface.textSecondary(context),
                        ),
                  ),
                ],
                const Divider(),
                Text(
                  l10n.forumComments,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (detail == null && forum.detailError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: AgcSpacing.sm),
                    child: Text(forum.detailError!),
                  )
                else if (detail != null && detail.comments.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: AgcSpacing.sm),
                    child: Text(
                      l10n.forumEmpty,
                      style: TextStyle(
                        color: AgcSurface.textSecondary(context),
                      ),
                    ),
                  )
                else
                  ...?detail?.comments.map(
                    (c) => ForumCommentTile(
                      comment: c,
                      onReply: auth.isLoggedIn
                          ? () {
                              setState(() => _replyParentId = c.id);
                              _commentController.text =
                                  '@${c.author.nickname} ';
                            }
                          : null,
                    ),
                  ),
              ],
            ),
          ),
          if (!auth.isLoggedIn)
            ForumLoginGate(
              message: l10n.forumLoginToReply,
              compact: true,
            )
          else
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(AgcSpacing.sm),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _commentController,
                        focusNode: _commentFocus,
                        decoration: InputDecoration(
                          hintText: l10n.forumReplyHint,
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                        maxLines: 3,
                        minLines: 1,
                      ),
                    ),
                    const SizedBox(width: AgcSpacing.sm),
                    IconButton(
                      onPressed: _submittingComment ? null : _submitComment,
                      icon: _submittingComment
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.send),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
