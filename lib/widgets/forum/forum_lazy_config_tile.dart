import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../services/image_cache_service.dart';
import '../../services/param_config_upload_service.dart';
import 'forum_config_card.dart';

/// 单条配置卡片：图片异步加载只重建自身，避免整页 feed setState。
class ForumLazyConfigTile extends StatefulWidget {
  const ForumLazyConfigTile({
    super.key,
    required this.config,
    required this.service,
    required this.onTap,
    this.variant = ForumConfigCardVariant.list,
    this.likeCount = 0,
    this.commentCount = 0,
    this.likedByMe = false,
    this.onLike,
    this.threadId,
  });

  final ParamConfigInfo config;
  final ParamConfigUploadService service;
  final VoidCallback onTap;
  final ForumConfigCardVariant variant;
  final int likeCount;
  final int commentCount;
  final bool likedByMe;
  final VoidCallback? onLike;

  /// 该配置对应讨论串的 ID（举报定位用，未产生互动时为 null）。
  final int? threadId;

  @override
  State<ForumLazyConfigTile> createState() => _ForumLazyConfigTileState();
}

class _ForumLazyConfigTileState extends State<ForumLazyConfigTile> {
  static final ImageCacheService _cacheService = ImageCacheService();

  Uint8List? _imageBytes;
  bool _loading = false;

  String get _cacheKey {
    final timeKey =
        widget.config.uploadTime.isNotEmpty ? widget.config.uploadTime : '0';
    return '${widget.config.fullPath}/${widget.config.baseName}_$timeKey';
  }

  @override
  void initState() {
    super.initState();
    _maybeLoadImage();
  }

  @override
  void didUpdateWidget(covariant ForumLazyConfigTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.config != widget.config) {
      _imageBytes = null;
      _loading = false;
      _maybeLoadImage();
    }
  }

  void _maybeLoadImage() {
    final path = widget.config.imagePath;
    if (path == null || _loading || _imageBytes != null) return;
    unawaited(_loadImage(path));
  }

  Future<void> _loadImage(String path) async {
    if (_loading) return;
    _loading = true;
    try {
      await _cacheService.init();
      final key = _cacheKey;
      Uint8List? bytes = await _cacheService.getCachedImage(key);
      bytes ??= await () async {
        final downloaded = await widget.service.downloadFile(path);
        if (downloaded == null || downloaded.isEmpty) return null;
        final data = Uint8List.fromList(downloaded);
        await _cacheService.saveImageToCache(key, data);
        return data;
      }();
      if (!mounted) return;
      setState(() => _imageBytes = bytes);
    } finally {
      _loading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ForumConfigCard(
      config: widget.config,
      variant: widget.variant,
      imageBytes: _imageBytes,
      onTap: widget.onTap,
      likeCount: widget.likeCount,
      commentCount: widget.commentCount,
      likedByMe: widget.likedByMe,
      onLike: widget.onLike,
      threadId: widget.threadId,
    );
  }
}
