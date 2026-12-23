import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

import '../models/broadcast_message.dart';
import '../providers/broadcast_ticker_provider.dart';
import '../services/dynamic_content_localizer.dart';
import '../config/app_theme.dart';
import '../theme/agc_tokens.dart';
import 'frosted_glass.dart';

class BroadcastMarqueeBar extends StatelessWidget {
  const BroadcastMarqueeBar({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<BroadcastTickerProvider>(
      builder: (context, provider, _) {
        final message = provider.currentMessage;
        if (message == null) {
          return const SizedBox.shrink();
        }
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 350),
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeIn,
          transitionBuilder: (child, animation) {
            return FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0.06, 0),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            );
          },
          child: _BroadcastMarqueeBarBody(
            key: ValueKey<int>(message.id),
            message: message,
            cycleIndex: provider.cycleIndex,
            visibleCount: provider.visibleCount,
            onDismiss: provider.dismissCurrent,
          ),
        );
      },
    );
  }
}

/// 是否需要跑马灯：文字量得比可视宽更宽才滚。
///
/// 抽成纯函数是为了能单测 —— 之前这里写成了「无条件 repeat()」，文字明明放得下
/// 也一直在转动画，首页空转 15% CPU（release 实测）。
@visibleForTesting
bool marqueeNeedsScroll({
  required double textWidth,
  required double viewportWidth,
  required bool motionDisabled,
}) {
  if (motionDisabled) return false;
  if (viewportWidth <= 0 || textWidth <= 0) return false;
  // 留 0.5px 容差：文字宽度是浮点测量值，几乎等宽时不要来回抖。
  return textWidth > viewportWidth + 0.5;
}

class _BroadcastVisualTheme {
  const _BroadcastVisualTheme({
    required this.accent,
    required this.background,
    required this.border,
    required this.badgeBackground,
    required this.icon,
    required this.label,
  });

  final Color accent;
  final Color background;
  final Color border;
  final Color badgeBackground;
  final IconData icon;
  final String label;
}

class _BroadcastMarqueeBarBody extends StatefulWidget {
  const _BroadcastMarqueeBarBody({
    super.key,
    required this.message,
    required this.cycleIndex,
    required this.visibleCount,
    required this.onDismiss,
  });

  final BroadcastMessage message;
  final int cycleIndex;
  final int visibleCount;
  final Future<void> Function() onDismiss;

  @override
  State<_BroadcastMarqueeBarBody> createState() =>
      _BroadcastMarqueeBarBodyState();
}

class _BroadcastMarqueeBarBodyState extends State<_BroadcastMarqueeBarBody>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _barHeight = 44.0;

  late final AnimationController _scrollController;
  double _textWidth = 0;
  String _displayText = '';

  /// 文本可视宽度（LayoutBuilder 给的真实可用宽）。
  ///
  /// 之前 `_measureAndAnimate()` **无条件** `repeat()`：文字根本不需要滚动时
  /// 动画也在跑，vsync 每帧都来一次 → 首页空转 ~20% CPU（release 实测），
  /// 而且是永久性的（这条公告一直在）。
  double _viewportWidth = 0;

  @override
  void initState() {
    super.initState();
    _scrollController = AnimationController(vsync: this);
    _displayText = widget.message.content.trim();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_resolveDisplayText());
      _measureAndAnimate();
    });
  }

  @override
  void didUpdateWidget(covariant _BroadcastMarqueeBarBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message.id != widget.message.id ||
        oldWidget.message.content != widget.message.content) {
      _textWidth = 0;
      _scrollController.stop();
      _displayText = widget.message.content.trim();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_resolveDisplayText());
        _measureAndAnimate();
      });
    }
  }

  Future<void> _resolveDisplayText() async {
    final raw = widget.message.content.trim();
    if (raw.isEmpty) return;
    final localized =
        await DynamicContentLocalizer.instance.localize(context, raw);
    if (!mounted) return;
    if (localized != _displayText) {
      setState(() => _displayText = localized);
      WidgetsBinding.instance.addPostFrameCallback((_) => _measureAndAnimate());
    }
  }

  TextStyle _textStyle(BuildContext context, Color color) {
    return TextStyle(
      color: color,
      fontSize: 13,
      fontWeight: FontWeight.w500,
      height: 1.2,
      letterSpacing: 0.1,
    );
  }

  _BroadcastVisualTheme _visualTheme(
    BuildContext context,
    BroadcastMessageStyle style,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final isLight = Theme.of(context).brightness == Brightness.light;
    switch (style) {
      case BroadcastMessageStyle.urgent:
        final accent = isLight
            ? AgcDaylightColors.dangerRed
            : AgcSpaceColors.dangerRed;
        return _BroadcastVisualTheme(
          accent: accent,
          background: accent.withValues(alpha: isLight ? 0.08 : 0.14),
          border: accent.withValues(alpha: isLight ? 0.28 : 0.42),
          badgeBackground: accent.withValues(alpha: isLight ? 0.14 : 0.22),
          icon: Icons.campaign_rounded,
          label: l10n.broadcastLabelUrgent,
        );
      case BroadcastMessageStyle.warning:
        final accent = isLight
            ? AgcDaylightColors.warningAmber
            : AgcSpaceColors.warningAmber;
        return _BroadcastVisualTheme(
          accent: accent,
          background: accent.withValues(alpha: isLight ? 0.1 : 0.14),
          border: accent.withValues(alpha: isLight ? 0.3 : 0.42),
          badgeBackground: accent.withValues(alpha: isLight ? 0.16 : 0.22),
          icon: Icons.notifications_active_rounded,
          label: l10n.broadcastLabelWarning,
        );
      case BroadcastMessageStyle.info:
        final accent = AgcSurface.accent(context);
        return _BroadcastVisualTheme(
          accent: accent,
          background: accent.withValues(alpha: isLight ? 0.08 : 0.12),
          border: accent.withValues(alpha: isLight ? 0.24 : 0.38),
          badgeBackground: accent.withValues(alpha: isLight ? 0.12 : 0.2),
          icon: Icons.campaign_outlined,
          label: l10n.broadcastLabelInfo,
        );
    }
  }

  void _measureAndAnimate() {
    if (!mounted) return;
    final text = _displayText.trim();
    if (text.isEmpty) return;
    final textScaler = MediaQuery.textScalerOf(context);
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: _textStyle(context, AgcSurface.textPrimary(context)),
      ),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    final width = painter.width;
    if (width <= 0) return;

    final seconds = math.max(10.0, width / 36.0);
    // 尊重系统「减少动态效果」；文字放得下时也不要转动画。
    final motionDisabled =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;

    setState(() => _textWidth = width);
    if (!marqueeNeedsScroll(
      textWidth: width,
      viewportWidth: _viewportWidth,
      motionDisabled: motionDisabled,
    )) {
      _scrollController
        ..stop()
        ..value = 0;
      return;
    }
    _scrollController
      ..duration = Duration(milliseconds: (seconds * 1000).round())
      ..repeat();
  }

  Future<void> _openLink() async {
    final url = widget.message.linkUrl;
    if (url == null || url.trim().isEmpty) return;
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Widget _buildMarquee(
    BuildContext context,
    double viewportWidth,
    _BroadcastVisualTheme theme,
    String text,
  ) {
    if (text.isEmpty || viewportWidth <= 0) {
      return const SizedBox.shrink();
    }

    final textStyle = _textStyle(context, AgcSurface.textPrimary(context));
    const lineHeight = _barHeight - 2;

    Widget textLine(String value) {
      return Text(value, maxLines: 1, softWrap: false, style: textStyle);
    }

    final needsScroll = marqueeNeedsScroll(
      textWidth: _textWidth,
      viewportWidth: viewportWidth,
      motionDisabled: MediaQuery.maybeOf(context)?.disableAnimations ?? false,
    );

    Widget content;
    if (!needsScroll) {
      content = SizedBox(
        width: viewportWidth,
        height: lineHeight,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textStyle,
          ),
        ),
      );
    } else {
      const gap = 56.0;
      final loopWidth = _textWidth + gap;
      // 两端渐隐：硬裁会让滚动的文字从词中间突然切断（看着像被裁掉一截）。
      // 0.055 约等于 19pt，正好把首尾各一个字的宽度化开。
      content = ShaderMask(
        shaderCallback: (rect) => const LinearGradient(
          colors: <Color>[
            Colors.transparent,
            Colors.white,
            Colors.white,
            Colors.transparent,
          ],
          stops: <double>[0.0, 0.08, 0.92, 1.0],
        ).createShader(rect),
        blendMode: BlendMode.dstIn,
        child: ClipRect(
        clipBehavior: Clip.hardEdge,
        child: SizedBox(
          width: viewportWidth,
          height: lineHeight,
          child: OverflowBox(
            maxWidth: double.infinity,
            alignment: Alignment.centerLeft,
            // 滚动内容单独成层：不然每帧 Transform 会把外面的圆角、两条
            // BoxShadow（blur 12/6）一起重画，60fps 下白烧 10%+ CPU。
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _scrollController,
                builder: (context, child) {
                  return Transform.translate(
                    offset: Offset(-_scrollController.value * loopWidth, 0),
                    child: child,
                  );
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    textLine(text),
                    const SizedBox(width: gap),
                    textLine(text),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      );
    }

    final fadeColor = theme.background;
    return SizedBox(
      width: viewportWidth,
      height: lineHeight,
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          Positioned.fill(child: content),
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 16,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [fadeColor, fadeColor.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            // 28 而不是 20：分页胶囊在右边时，渐隐要够宽才不像"被硬切"
            width: 28,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerRight,
                    end: Alignment.centerLeft,
                    colors: [fadeColor, fadeColor.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      _measureAndAnimate();
    } else {
      // 最小化/失焦时停掉跑马灯：没必要继续 60fps 重绘。
      _scrollController.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final theme = _visualTheme(context, message.style);
    final glass = FrostedGlassTheme.of(context);
    final text = _displayText.trim();
    final pageTotal = widget.visibleCount;
    final linkUrl = message.linkUrl;
    // 语义色（红/黄/蓝）压进玻璃底色：既保留公告等级，又能让背后的内容透出来
    final tint = Color.alphaBlend(theme.background, glass.panelBackground);

    return SafeArea(
      bottom: false,
      child: Padding(
        // 与内容区同一条左基准线（原来是 16，比卡片少 8，整页出现两条竖线）
        padding: const EdgeInsets.fromLTRB(
          20,
          AgcSpacing.sm,
          20,
          AgcSpacing.xs,
        ),
        child: FrostedGlassContainer(
          borderRadius: BorderRadius.circular(AgcRadius.lg),
          backgroundColor: tint,
          borderColor: theme.border.withValues(alpha: 0.55),
          // 单行浮层不加投影，否则会在内容上压出一道黑边
          shadow: const <BoxShadow>[],
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AgcRadius.lg),
            child: SizedBox(
              height: _barHeight,
              child: Row(
                children: [
                  const SizedBox(width: AgcSpacing.md),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AgcSpacing.sm,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: theme.badgeBackground,
                      borderRadius: BorderRadius.circular(AgcRadius.badge),
                      border: Border.all(
                        color: theme.border.withValues(alpha: 0.7),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(theme.icon, size: 14, color: theme.accent),
                        const SizedBox(width: 4),
                        Text(
                          theme.label,
                          style: TextStyle(
                            color: theme.accent,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AgcSpacing.sm),
                  Flexible(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        if ((constraints.maxWidth - _viewportWidth).abs() > 0.5) {
                          _viewportWidth = constraints.maxWidth;
                          WidgetsBinding.instance.addPostFrameCallback(
                              (_) => _measureAndAnimate());
                        }
                        Widget marquee = _buildMarquee(
                          context,
                          constraints.maxWidth,
                          theme,
                          text,
                        );
                        if (linkUrl != null && linkUrl.trim().isNotEmpty) {
                          marquee = GestureDetector(
                            onTap: _openLink,
                            behavior: HitTestBehavior.opaque,
                            child: marquee,
                          );
                        }
                        return marquee;
                      },
                    ),
                  ),
                  // 只有一条公告时不显示 "1/1"：既没有信息量，又会把滚动文字挤窄
                  if (pageTotal > 1)
                    Container(
                      margin: const EdgeInsets.only(left: AgcSpacing.sm, right: 4),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: theme.accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(AgcRadius.badge),
                        border: Border.all(
                          color: theme.border.withValues(alpha: 0.8),
                        ),
                      ),
                      child: Text(
                        '${widget.cycleIndex + 1}/$pageTotal',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: theme.accent,
                        ),
                      ),
                    ),
                  if (linkUrl != null && linkUrl.trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(right: 2),
                      child: Icon(
                        Icons.open_in_new_rounded,
                        size: 14,
                        color: theme.accent.withValues(alpha: 0.85),
                      ),
                    ),
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => widget.onDismiss(),
                      borderRadius: BorderRadius.circular(AgcRadius.pill),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Icon(
                          Icons.close_rounded,
                          size: 16,
                          color: AgcSurface.textTertiary(context),
                        ),
                      ),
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
