import 'package:flutter/material.dart';

import '../../theme/agc_tokens.dart';

/// 扁平 M3 页面壳：全屏（embedded=false）或 300px 侧栏（embedded=true）。
class AgcPageScaffold extends StatelessWidget {
  const AgcPageScaffold({
    super.key,
    required this.title,
    required this.body,
    this.onBack,
    this.embedded = false,
    this.actions,
    this.bottomBar,
    this.accentColor,
    this.compactAppBar = false,
    this.denseBody = false,
    this.titleWidget,
    this.centerTitle,
  });

  final String title;
  final Widget body;
  final VoidCallback? onBack;
  final bool embedded;
  final List<Widget>? actions;
  final Widget? bottomBar;
  final Color? accentColor;
  final bool compactAppBar;
  final bool denseBody;
  /// 自定义标题区（如双行标题 + 连接状态）；提供时替代 [title] 文本。
  final Widget? titleWidget;
  /// 默认：无 [titleWidget] 时居中，有则左对齐便于显示副标题。
  final bool? centerTitle;

  void _handleBack(BuildContext context) {
    if (onBack != null) {
      onBack!();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (embedded) {
      return SizedBox(
        width: 300,
        child: Material(
          color: AgcSurface.deepSpace(context),
          child: Column(
            children: [
              _EmbeddedHeader(
                title: title,
                onBack: () => _handleBack(context),
                accentColor: accentColor,
              ),
              Expanded(child: body),
              if (bottomBar != null) bottomBar!,
            ],
          ),
        ),
      );
    }

    return Scaffold(
      // 透明：背景统一由 App 层的 AgcAppBackdrop 提供。
      // 页面再铺一层自己的光斑会和 App 层叠出两种底色，交界处就成了一条色带。
      backgroundColor: Colors.transparent,
      // 光斑延伸到 AppBar 后面，标题栏才不是一条实色带
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        toolbarHeight: titleWidget != null
            ? 56
            : (compactAppBar ? 44 : kToolbarHeight),
        titleSpacing: compactAppBar ? 0 : null,
        centerTitle: centerTitle ?? (titleWidget == null),
        title: titleWidget ??
            Text(
              title,
              style: compactAppBar
                  ? Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      )
                  : null,
            ),
        leading: BackButton(onPressed: () => _handleBack(context)),
        actions: actions,
      ),
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: denseBody ? AgcSpacing.sm : AgcSpacing.md,
            vertical: denseBody ? AgcSpacing.xs : AgcSpacing.sm,
          ),
          child: body,
        ),
      ),
      bottomNavigationBar: bottomBar,
    );
  }
}

class _EmbeddedHeader extends StatelessWidget {
  const _EmbeddedHeader({
    required this.title,
    required this.onBack,
    this.accentColor,
  });

  final String title;
  final VoidCallback onBack;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AgcSpacing.sm,
        vertical: AgcSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: AgcSurface.deepSpace(context),
        border: Border(
          bottom:
              BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.85)),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: onBack,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
          ),
          const SizedBox(width: AgcSpacing.sm),
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                    color: accentColor ?? scheme.onSurface,
                    letterSpacing: 0.4,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
