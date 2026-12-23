import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/forum_models.dart';
import '../../providers/auth_provider.dart';
import '../../services/param_config_upload_service.dart';
import '../../theme/agc_tokens.dart';
import '../auto_localized_text.dart';
import '../cached_network_image.dart';
import 'forum_moderation_menu.dart';
import 'forum_social_chips.dart';

class ForumConfigCard extends StatelessWidget {
  const ForumConfigCard({
    super.key,
    required this.config,
    this.imageBytes,
    required this.onTap,
    this.variant = ForumConfigCardVariant.grid,
    this.likeCount = 0,
    this.commentCount = 0,
    this.likedByMe = false,
    this.onLike,
    this.threadId,
  });

  final ParamConfigInfo config;
  final Uint8List? imageBytes;
  final VoidCallback onTap;
  final ForumConfigCardVariant variant;
  final int likeCount;
  final int commentCount;
  final bool likedByMe;
  final VoidCallback? onLike;

  /// 该配置对应讨论串的 ID（用于举报定位）。未产生过互动时为 null。
  final int? threadId;

  bool get _isGrid => variant == ForumConfigCardVariant.grid;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final title = config.aircraftModel.isNotEmpty
        ? config.aircraftModel
        : config.frameType;
    final translatableSubtitle = [
      config.subDir,
      if (config.flightControllerModel.isNotEmpty)
        config.flightControllerModel,
    ].where((s) => s.isNotEmpty).join(' · ');

    return Card(
      margin: _isGrid
          ? const EdgeInsets.only(bottom: AgcSpacing.md)
          : const EdgeInsets.symmetric(
              horizontal: AgcSpacing.md,
              vertical: AgcSpacing.xs,
            ),
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      // 与「综合讨论」的帖子卡同一套玻璃：白霜底 + 亮边。
      // 之前这里是实色 panel，配置分享整页看起来比另一边暗一档。
      color: Theme.of(context).brightness == Brightness.light
          ? const Color(0x8AFFFFFF)
          : Colors.white.withValues(alpha: 0.10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AgcRadius.lg),
        side: BorderSide(
          color: Theme.of(context).brightness == Brightness.light
              ? Colors.white.withValues(alpha: 0.9)
              : Colors.white.withValues(alpha: 0.13),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (imageBytes != null)
              // 按原图比例显示，避免固定 4:3 把照片裁掉一半
              AdaptiveMemoryImage(
                bytes: imageBytes!,
                fallbackAspectRatio: _isGrid ? 4 / 3 : 16 / 9,
              )
            else
              AspectRatio(
                aspectRatio: _isGrid ? 4 / 3 : 16 / 9,
                child: ColoredBox(
                  color: scheme.surfaceContainerHighest,
                  child: Icon(
                    Icons.tune_rounded,
                    size: 48,
                    color: scheme.primary.withValues(alpha: 0.45),
                  ),
                ),
              ),
            Padding(
              padding: EdgeInsets.all(_isGrid ? AgcSpacing.sm : AgcSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.cloud_download_outlined,
                          size: 16, color: scheme.primary),
                      const SizedBox(width: 4),
                      Expanded(
                        child: AutoLocalizedText(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.titleSmall?.copyWith(
                                    fontWeight: AgcType.semibold,
                                  ),
                        ),
                      ),
                      // Guideline 1.2：配置分享同样是 UGC，必须有举报/屏蔽入口。
                      // 自己的配置不显示（删除入口在别处），与帖子卡片保持一致。
                      ForumModerationMenu(
                        author: ForumAuthor(
                          id: config.uploaderId,
                          nickname: config.uploader,
                        ),
                        targetType: 'config',
                        targetId: threadId ?? 0,
                        extraReportData: {'config_key': config.configKey},
                        isOwnContent: () {
                          final uid = context.watch<AuthProvider>().userId;
                          return uid != null &&
                              config.uploaderId > 0 &&
                              uid == config.uploaderId;
                        }(),
                        iconSize: _isGrid ? 16 : 20,
                      ),
                    ],
                  ),
                  if (config.uploader.isNotEmpty ||
                      translatableSubtitle.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    _ConfigCardSubtitle(
                      uploader: config.uploader,
                      translatable: translatableSubtitle,
                    ),
                  ],
                  if (config.description.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    AutoLocalizedText(
                      config.description,
                      maxLines: _isGrid ? 2 : 3,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: AgcSurface.textSecondary(context),
                            fontSize: _isGrid ? AgcType.label : null,
                            height: 1.35,
                          ),
                    ),
                  ],
                  const SizedBox(height: AgcSpacing.sm),
                  Row(
                    children: [
                      Icon(Icons.download_outlined,
                          size: 14, color: AgcSurface.textSecondary(context)),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          '${config.downloadCount}${l10n.paramConfigDownloadsSuffix}',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: AgcSurface.textSecondary(context),
                              ),
                        ),
                      ),
                      Text(
                        '${config.paramCount}${l10n.paramConfigParamCount}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AgcSurface.textSecondary(context),
                            ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AgcSpacing.xs),
                ],
              ),
            ),
          ],
        ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              _isGrid ? AgcSpacing.sm : AgcSpacing.md,
              0,
              _isGrid ? AgcSpacing.sm : AgcSpacing.md,
              _isGrid ? AgcSpacing.sm : AgcSpacing.md,
            ),
            child: Column(
              children: [
                Divider(
                  height: 1,
                  color: AgcSurface.line(context).withValues(alpha: 0.5),
                ),
                ForumSocialChips(
                  likeCount: likeCount,
                  commentCount: commentCount,
                  likedByMe: likedByMe,
                  onLike: onLike,
                  onCommentTap: onTap,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

enum ForumConfigCardVariant { list, grid }

/// 配置卡片副标题：上传者昵称为原文，其余字段可自动翻译。
class _ConfigCardSubtitle extends StatelessWidget {
  const _ConfigCardSubtitle({
    required this.uploader,
    required this.translatable,
  });

  final String uploader;
  final String translatable;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: AgcSurface.textSecondary(context),
        );

    if (uploader.isEmpty) {
      return AutoLocalizedText(
        translatable,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }

    if (translatable.isEmpty) {
      return Text(
        uploader,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(
          fit: FlexFit.loose,
          child: Text(
            uploader,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
        Text(' · ', style: style),
        Expanded(
          child: AutoLocalizedText(
            translatable,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
      ],
    );
  }
}
