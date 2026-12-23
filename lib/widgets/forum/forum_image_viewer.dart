import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../cached_network_image.dart';

/// 全屏查看论坛图片，支持双指/滚轮缩放与多图左右滑动。
void showForumImageViewer(
  BuildContext context, {
  required List<String> relativeUrls,
  int initialIndex = 0,
}) {
  if (relativeUrls.isEmpty) return;
  final index = initialIndex.clamp(0, relativeUrls.length - 1);
  final urls = relativeUrls.map(ApiService.forumImageUrl).toList();

  Navigator.of(context).push(
    PageRouteBuilder<void>(
      opaque: false,
      barrierColor: Colors.black87,
      pageBuilder: (context, animation, secondaryAnimation) {
        return FadeTransition(
          opacity: animation,
          child: _ForumImageViewerPage(
            imageUrls: urls,
            initialIndex: index,
          ),
        );
      },
    ),
  );
}

class _ForumImageViewerPage extends StatefulWidget {
  const _ForumImageViewerPage({
    required this.imageUrls,
    required this.initialIndex,
  });

  final List<String> imageUrls;
  final int initialIndex;

  @override
  State<_ForumImageViewerPage> createState() => _ForumImageViewerPageState();
}

class _ForumImageViewerPageState extends State<_ForumImageViewerPage> {
  late final PageController _pageController;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final multi = widget.imageUrls.length > 1;

    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.black54,
        foregroundColor: Colors.white,
        elevation: 0,
        title: multi
            ? Text('${_currentIndex + 1} / ${widget.imageUrls.length}')
            : null,
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: PageView.builder(
        controller: _pageController,
        itemCount: widget.imageUrls.length,
        onPageChanged: (i) => setState(() => _currentIndex = i),
        itemBuilder: (context, index) {
          return InteractiveViewer(
            minScale: 0.5,
            maxScale: 4.0,
            child: Center(
              child: AppCachedNetworkImage(
                imageUrl: widget.imageUrls[index],
                fit: BoxFit.contain,
                placeholder: const Center(
                  child: CircularProgressIndicator(color: Colors.white54),
                ),
                errorWidget: const Icon(
                  Icons.broken_image_outlined,
                  color: Colors.white54,
                  size: 48,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
