import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../models/forum_models.dart';
import '../providers/auth_provider.dart';
import '../providers/forum_provider.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc_center_sheet.dart';
import '../utils/api_error_localizer.dart';
import '../utils/forum_image_compress.dart';
import '../utils/ugc_content_filter.dart';
import '../widgets/forum/forum_login_gate.dart';

/// 微信朋友圈风格发帖弹窗（半透明遮罩 + 居中白卡片）。
class ForumCreatePostScreen extends StatefulWidget {
  const ForumCreatePostScreen({super.key});

  static Future<bool?> show(BuildContext context) {
    return Navigator.of(context).push<bool>(
      PageRouteBuilder<bool>(
        opaque: false,
        barrierDismissible: true,
        pageBuilder: (_, __, ___) => const ForumCreatePostScreen(),
        transitionsBuilder: (_, animation, __, child) {
          return FadeTransition(opacity: animation, child: child);
        },
      ),
    );
  }

  @override
  State<ForumCreatePostScreen> createState() => _ForumCreatePostScreenState();
}

class _ForumCreatePostScreenState extends State<ForumCreatePostScreen> {
  static const int _maxImages = 4;
  static const int _titleMaxLen = 100;
  static const int _bodyMaxLen = 5000;

  final _titleController = TextEditingController();
  final _bodyController = TextEditingController();
  final _bodyFocus = FocusNode();
  int? _categoryId;
  final List<File> _images = [];
  bool _submitting = false;

  bool get _canSubmit {
    if (_submitting || _categoryId == null) return false;
    return _titleController.text.trim().isNotEmpty &&
        _bodyController.text.trim().isNotEmpty;
  }

  @override
  void initState() {
    super.initState();
    _titleController.addListener(_onFormChanged);
    _bodyController.addListener(_onFormChanged);
  }

  void _onFormChanged() => setState(() {});

  void _close() {
    if (_submitting) return;
    Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _titleController
      ..removeListener(_onFormChanged)
      ..dispose();
    _bodyController
      ..removeListener(_onFormChanged)
      ..dispose();
    _bodyFocus.dispose();
    super.dispose();
  }

  Future<void> _pickImages() async {
    if (_images.length >= _maxImages) return;
    final picker = ImagePicker();
    final files = await picker.pickMultiImage(imageQuality: 80, maxWidth: 1920);
    if (!mounted) return;
    setState(() {
      for (final f in files) {
        if (_images.length >= _maxImages) break;
        _images.add(File(f.path));
      }
    });
  }

  void _removeImage(File file) => setState(() => _images.remove(file));

  Future<void> _pickCategory(List<ForumCategory> categories) async {
    final selected = await showAgcCenterSheet<int>(
      context: context,
      builder: (ctx) {
        final l10n = AppLocalizations.of(ctx)!;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AgcSpacing.lg,
                AgcSpacing.lg,
                AgcSpacing.lg,
                AgcSpacing.sm,
              ),
              child: Text(
                l10n.forumCategory,
                style: Theme.of(ctx).textTheme.titleSmall?.copyWith(
                      fontWeight: AgcType.semibold,
                    ),
              ),
            ),
            for (final c in categories)
              ListTile(
                title: Text(c.name),
                trailing: _categoryId == c.id
                    ? Icon(
                        Icons.check,
                        color: Theme.of(ctx).colorScheme.primary,
                        size: 20,
                      )
                    : null,
                onTap: () => Navigator.pop(ctx, c.id),
              ),
            const SizedBox(height: AgcSpacing.sm),
          ],
        );
      },
    );
    if (selected != null && mounted) setState(() => _categoryId = selected);
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context)!;
    final categoryId = _categoryId;
    if (categoryId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.forumSelectCategory)),
      );
      return;
    }
    final title = _titleController.text.trim();
    final body = _bodyController.text.trim();
    if (title.isEmpty || body.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.forumTitleBodyRequired)),
      );
      return;
    }
    // Guideline 1.2：发布前做一次本地过滤，避免明显违规内容进入社区。
    final rejected =
        UgcContentFilter.checkTitle(title) ?? UgcContentFilter.checkBody(body);
    if (rejected != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(rejected)),
      );
      return;
    }
    setState(() => _submitting = true);
    final forumProvider = context.read<ForumProvider>();
    try {
      final preparedImages = await compressForumImagesForUpload(_images);
      await forumProvider.createPost(
        categoryId: categoryId,
        title: title,
        body: body,
        images: preparedImages,
      );
      if (!mounted) return;
      await forumProvider.refresh();
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.forumPostCreated)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${l10n.forumPostFailed}: ${localizeUserApiError(l10n, e)}',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final auth = context.watch<AuthProvider>();
    final forum = context.watch<ForumProvider>();

    if (!auth.isLoggedIn) {
      return Scaffold(
        backgroundColor: Colors.black54,
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Material(
              borderRadius: BorderRadius.circular(AgcRadius.lg),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppBar(
                    title: Text(l10n.forumCreatePost),
                    automaticallyImplyLeading: false,
                    actions: [
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: _close,
                      ),
                    ],
                  ),
                  ForumLoginGate(message: l10n.forumLoginToPost),
                ],
              ),
            ),
          ),
        ),
      );
    }

    if (_categoryId == null && forum.categories.isNotEmpty) {
      _categoryId = forum.categories.first.id;
    }

    final selectedCategory = forum.categories
        .where((c) => c.id == _categoryId)
        .map((c) => c.name)
        .firstOrNull;

    final size = MediaQuery.sizeOf(context);
    final cardWidth = (size.width - AgcSpacing.xl * 2).clamp(280.0, 420.0);

    return Scaffold(
      backgroundColor: Colors.black54,
      body: GestureDetector(
        onTap: _close,
        behavior: HitTestBehavior.opaque,
        child: Center(
          child: GestureDetector(
            onTap: () {},
            child: Container(
              width: cardWidth,
              constraints: BoxConstraints(maxHeight: size.height * 0.82),
              margin: const EdgeInsets.symmetric(horizontal: AgcSpacing.xl),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(AgcRadius.lg),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.18),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(
                        AgcSpacing.lg,
                        AgcSpacing.lg,
                        AgcSpacing.lg,
                        AgcSpacing.sm,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _WechatTextField(
                            controller: _titleController,
                            hint: l10n.forumPostTitle,
                            maxLength: _titleMaxLen,
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(
                                  fontWeight: AgcType.medium,
                                  color:
                                      Theme.of(context).colorScheme.onSurface,
                                ),
                            minLines: 1,
                            maxLines: 2,
                          ),
                          const SizedBox(height: AgcSpacing.sm),
                          _WechatTextField(
                            controller: _bodyController,
                            focusNode: _bodyFocus,
                            hint: l10n.forumPostBody,
                            maxLength: _bodyMaxLen,
                            style:
                                Theme.of(context).textTheme.bodyLarge?.copyWith(
                                      height: 1.5,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface,
                                    ),
                            minLines: 5,
                            maxLines: 12,
                          ),
                          const SizedBox(height: AgcSpacing.sm),
                          IconButton(
                            onPressed: () => _bodyFocus.requestFocus(),
                            padding: EdgeInsets.zero,
                            alignment: Alignment.centerLeft,
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                            icon: Icon(
                              Icons.emoji_emotions_outlined,
                              size: 26,
                              color: Colors.grey.shade500,
                            ),
                          ),
                          const SizedBox(height: AgcSpacing.xs),
                          _WechatImageGrid(
                            cardWidth: cardWidth,
                            images: _images,
                            maxImages: _maxImages,
                            onAdd: _pickImages,
                            onRemove: _removeImage,
                          ),
                          const SizedBox(height: AgcSpacing.md),
                          const Divider(height: 1, thickness: 0.5),
                          _WechatSettingRow(
                            icon: Icons.grid_view_rounded,
                            iconColor:
                                Theme.of(context).colorScheme.primary,
                            label: l10n.forumCategory,
                            trailing: selectedCategory,
                            onTap: forum.categories.isEmpty
                                ? null
                                : () => _pickCategory(forum.categories),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AgcSpacing.lg,
                      AgcSpacing.sm,
                      AgcSpacing.lg,
                      AgcSpacing.lg,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _WechatActionButton(
                            label: l10n.forumPublish,
                            backgroundColor: AgcSurface.accent(context),
                            foregroundColor: Colors.white,
                            enabled: _canSubmit,
                            loading: _submitting,
                            onPressed: _submit,
                          ),
                        ),
                        const SizedBox(width: AgcSpacing.md),
                        Expanded(
                          child: _WechatActionButton(
                            label: l10n.cancel,
                            // 次要按钮：底色走容器色，并显式声明 tonal —— 原来靠
                            // 「backgroundColor == 0xFFF2F2F2」判断自己是不是次要按钮，
                            // 一换色判断就恒假、禁用态会直接变半透明。
                            // 用 Highest 而不是 High：亮色主题里 High 就是纯白，
                            // 按钮会和页面底色糊在一起直接消失。
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest,
                            foregroundColor:
                                Theme.of(context).colorScheme.onSurface,
                            tonal: true,
                            enabled: !_submitting,
                            onPressed: _close,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WechatTextField extends StatelessWidget {
  const _WechatTextField({
    required this.controller,
    required this.hint,
    required this.maxLength,
    required this.style,
    this.focusNode,
    this.minLines = 1,
    this.maxLines,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String hint;
  final int maxLength;
  final TextStyle? style;
  final int minLines;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(
          color: Colors.grey.shade400,
          fontWeight: FontWeight.w400,
          fontSize: style?.fontSize ?? 16,
        ),
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        contentPadding: EdgeInsets.zero,
        isDense: true,
        counterText: '',
      ),
      style: style,
      minLines: minLines,
      maxLines: maxLines,
      maxLength: maxLength,
      keyboardType:
          maxLines == 1 ? TextInputType.text : TextInputType.multiline,
      textInputAction:
          maxLines == 1 ? TextInputAction.next : TextInputAction.newline,
    );
  }
}

class _WechatSettingRow extends StatelessWidget {
  const _WechatSettingRow({
    required this.icon,
    required this.iconColor,
    required this.label,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AgcSpacing.md + 2),
          child: Row(
            children: [
              Icon(icon, size: 22, color: iconColor),
              const SizedBox(width: AgcSpacing.sm),
              Text(
                label,
                style: TextStyle(
                  fontSize: AgcType.body,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              const Spacer(),
              if (trailing != null)
                Text(
                  trailing!,
                  style: TextStyle(
                    fontSize: AgcType.body,
                    color: Colors.grey.shade500,
                  ),
                ),
              Icon(
                Icons.chevron_right,
                size: 20,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WechatImageGrid extends StatelessWidget {
  const _WechatImageGrid({
    required this.cardWidth,
    required this.images,
    required this.maxImages,
    required this.onAdd,
    required this.onRemove,
  });

  final double cardWidth;
  final List<File> images;
  final int maxImages;
  final VoidCallback onAdd;
  final void Function(File) onRemove;

  @override
  Widget build(BuildContext context) {
    const pad = AgcSpacing.lg;
    const gap = AgcSpacing.sm;
    const columns = 3;
    final innerWidth = cardWidth - pad * 2;
    final cellSize = (innerWidth - gap * (columns - 1)) / columns;

    final tiles = <Widget>[
      for (final img in images)
        _WechatImageTile(
          size: cellSize,
          file: img,
          onRemove: () => onRemove(img),
        ),
      if (images.length < maxImages)
        _WechatAddImageTile(size: cellSize, onTap: onAdd),
    ];

    return Wrap(
      spacing: gap,
      runSpacing: gap,
      children: tiles,
    );
  }
}

class _WechatImageTile extends StatelessWidget {
  const _WechatImageTile({
    required this.size,
    required this.file,
    required this.onRemove,
  });

  final double size;
  final File file;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AgcRadius.sm),
            child:
                Image.file(file, width: size, height: size, fit: BoxFit.cover),
          ),
          Positioned(
            top: -5,
            right: -5,
            child: GestureDetector(
              onTap: onRemove,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.close, size: 12, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WechatAddImageTile extends StatelessWidget {
  const _WechatAddImageTile({
    required this.size,
    required this.onTap,
  });

  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(AgcRadius.sm),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(
            Icons.add,
            size: 36,
            color: Colors.grey.shade400,
          ),
        ),
      ),
    );
  }
}

class _WechatActionButton extends StatelessWidget {
  const _WechatActionButton({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.onPressed,
    this.enabled = true,
    this.loading = false,
    this.tonal = false,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final VoidCallback onPressed;
  final bool enabled;
  final bool loading;

  /// 次要（tonal）按钮：禁用时保持不透明，只淡化文字；
  /// 主按钮：禁用时整体降到 45%。原来靠比较颜色字面量判断这件事。
  final bool tonal;

  @override
  Widget build(BuildContext context) {
    final active = enabled && !loading;
    return Material(
      color: active
          ? backgroundColor
          : backgroundColor.withValues(alpha: tonal ? 1 : 0.45),
      borderRadius: BorderRadius.circular(AgcRadius.pill),
      child: InkWell(
        onTap: active ? onPressed : null,
        borderRadius: BorderRadius.circular(AgcRadius.pill),
        child: SizedBox(
          height: 44,
          child: Center(
            child: loading
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: foregroundColor,
                    ),
                  )
                : Text(
                    label,
                    style: TextStyle(
                      fontSize: AgcType.subtitle,
                      fontWeight: AgcType.medium,
                      color: active
                          ? foregroundColor
                          : foregroundColor.withValues(alpha: 0.45),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
