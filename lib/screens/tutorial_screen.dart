import 'dart:async';

import 'package:flutter/material.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

import '../config/app_breakpoints.dart';
import '../config/tutorial_layout.dart';
import '../models/feidan_doc_catalog.dart';
import '../services/tutorial_catalog_service.dart';
import '../services/tutorial_display_catalog.dart';
import '../services/tutorial_recent_store.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc_glyph.dart';
import '../utils/tutorial_strings.dart';
import '../utils/app_text.dart';
import '../widgets/auto_localized_text.dart';
import 'tutorial_library_screen.dart';
import 'tutorial_open_helper.dart';

/// 方案 B 的首页教程区：只保留入口与「回到上次」，不再铺 18 本书 / 111 篇章节。
///
/// 目录本身仍由 [TutorialCatalogService] 提供（本地 asset + 文档中心后台刷新），
/// 分组、显示标题、固件标签一律走展示层映射；完整的搜索 / 机型筛选 / 文档列表
/// 已移到 [TutorialLibraryScreen]。首页不新增任何模块，只在教程区内部做减法。
class TutorialCatalogPanel extends StatefulWidget {
  const TutorialCatalogPanel({super.key});

  @override
  State<TutorialCatalogPanel> createState() => _TutorialCatalogPanelState();
}

/// 最近查看里的一条可展示条目（文档或应用内教程）。
class _RecentItem {
  const _RecentItem({
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final VoidCallback onTap;
}

class _TutorialCatalogPanelState extends State<TutorialCatalogPanel> {
  List<TutorialDisplayGroup> _groups = const <TutorialDisplayGroup>[];
  List<TutorialRecentEntry> _recent = const <TutorialRecentEntry>[];
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    final svc = TutorialCatalogService.instance;
    svc.addListener(_onCatalogUpdated);
    svc.scheduleBackgroundRefresh();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_load());
    });
  }

  Future<void> _load() async {
    final svc = TutorialCatalogService.instance;
    try {
      await svc.loadDisplayMapping();
      final catalog = await svc.loadCatalog();
      final recent = await TutorialRecentStore.load();
      if (!mounted) return;
      setState(() {
        _groups = svc.displayGroups(catalog);
        _recent = recent;
        _loading = false;
      });
    } catch (e) {
      debugPrint('TutorialCatalogPanel: 目录加载失败: $e');
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _refreshRecent() async {
    final recent = await TutorialRecentStore.load();
    if (!mounted) return;
    setState(() => _recent = recent);
  }

  @override
  void dispose() {
    TutorialCatalogService.instance.removeListener(_onCatalogUpdated);
    super.dispose();
  }

  void _onCatalogUpdated() {
    if (!mounted) return;
    final catalog = TutorialCatalogService.instance.cachedCatalog;
    if (catalog == null || _loading) return;
    setState(() {
      _groups = TutorialCatalogService.instance.displayGroups(catalog);
    });
  }

  int get _totalBooks =>
      _groups.fold(0, (sum, group) => sum + group.books.length);

  Future<void> _openLibrary() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const TutorialLibraryScreen(),
      ),
    );
    // 从资料库返回后刷新「最近查看」。
    if (mounted) await _refreshRecent();
  }

  List<_RecentItem> _buildRecentItems(
    BuildContext context,
    AppLocalizations l10n,
    TutorialStrings strings,
    String languageCode,
  ) {
    final localItems = TutorialCatalogService.instance.localItemsFor(l10n);
    final bySlug = <String, TutorialDisplayBook>{
      for (final group in _groups)
        for (final book in group.books) book.book.slug: book,
    };
    final result = <_RecentItem>[];
    for (final entry in _recent) {
      final key = entry.key;
      if (key.startsWith(TutorialRecentStore.localPrefix)) {
        final index = int.tryParse(
          key.substring(TutorialRecentStore.localPrefix.length),
        );
        if (index == null || index < 0 || index >= localItems.length) continue;
        final item = localItems[index];
        result.add(_RecentItem(
          title: item.title,
          subtitle: item.subtitle,
          onTap: () async {
            await openLocalTutorial(context, item, recentKey: key);
            if (mounted) await _refreshRecent();
          },
        ));
      } else {
        final display = bySlug[key];
        if (display == null) continue;
        final tag = display.tagFor(languageCode);
        result.add(_RecentItem(
          title: display.title,
          subtitle: tag.isEmpty
              ? strings.pageCount(display.pages.length)
              : '$tag  ·  ${strings.pageCount(display.pages.length)}',
          onTap: () async {
            await openTutorialDocument(
              context,
              url: display.book.url,
              title: display.title,
              recentKey: key,
            );
            if (mounted) await _refreshRecent();
          },
        ));
      }
      if (result.length >= TutorialRecentStore.homeItems) break;
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final strings = TutorialStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final languageCode = Localizations.localeOf(context).languageCode;
    final isPhone = AppBreakpoints.isPhone(context);

    Widget child;
    if (_loading) {
      child = const _HomeSkeleton();
    } else if (_error != null) {
      // 不把 FormatException 原文（可能是一整串 0）直接铺到界面上。
      child = Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                AppText.tr(
                  '教程目录读取失败，已尝试自动恢复',
                  'Tutorial catalog unavailable; recovery was attempted',
                ),
                style:
                    TextStyle(fontSize: AgcType.label, color: scheme.onSurfaceVariant),
              ),
            ),
            TextButton(
              onPressed: () {
                setState(() {
                  _error = null;
                  _loading = true;
                });
                unawaited(_load());
              },
              child: Text(l10n.retry),
            ),
          ],
        ),
      );
    } else {
      final localItems = TutorialCatalogService.instance.localItemsFor(l10n);
      final recentItems =
          _buildRecentItems(context, l10n, strings, languageCode);
      child = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 一级标题：深色加粗，取代原先复用 AgcSectionHeader 的灰色小字方块。
          // 统计只在这里显示一次；极窄屏隐藏，避免标题与数字互相挤压。
          LayoutBuilder(
            builder: (context, constraints) {
              final showSummary =
                  TutorialLayout.showHeaderSummary(constraints.maxWidth);
              return Row(
                children: [
                  Flexible(
                    child: Text(
                      strings.sectionTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: AgcType.subtitle,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  // 「快速开始」贴着标题在同一行：它只是分组标签，
                  // 单独占一行会把大标题和内容推远，区块感反而散了。
                  const SizedBox(width: 10),
                  Text(
                    strings.quickStart,
                    style: TextStyle(
                      fontSize: AgcType.caption,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  if (showSummary)
                    Text(
                      strings.summary(_totalBooks, _groups.length),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: AgcType.caption,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: AgcSpacing.md),
          LayoutBuilder(
            builder: (context, constraints) {
              final twoColumns =
                  TutorialLayout.useTwoColumns(constraints.maxWidth);
              final cards = <Widget>[
                for (var i = 0; i < localItems.length; i++)
                  _QuickStartCard(
                    index: i,
                    item: localItems[i],
                    onTap: () async {
                      await openLocalTutorial(
                        context,
                        localItems[i],
                        recentKey:
                            '${TutorialRecentStore.localPrefix}$i',
                      );
                      if (mounted) await _refreshRecent();
                    },
                  ),
              ];
              if (!twoColumns) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < cards.length; i++) ...[
                      if (i > 0) const SizedBox(height: AgcSpacing.sm),
                      cards[i],
                    ],
                  ],
                );
              }
              return Row(
                children: [
                  for (var i = 0; i < cards.length; i++) ...[
                    if (i > 0) const SizedBox(width: AgcSpacing.md),
                    Expanded(child: cards[i]),
                  ],
                ],
              );
            },
          ),
          if (recentItems.isNotEmpty) ...[
            const SizedBox(height: AgcSpacing.xl),
            _SubHeader(label: strings.recentlyViewed),
            const SizedBox(height: AgcSpacing.sm),
            for (final item in recentItems)
              _RecentRow(item: item, strings: strings),
          ],
          const SizedBox(height: AgcSpacing.lg),
          _ViewAllButton(
            strings: strings,
            onTap: _openLibrary,
          ),
        ],
      );
    }

    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          20,
          0,
          20,
          AgcSpacing.xxl,
        ),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: isPhone ? double.infinity : 920,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _SubHeader extends StatelessWidget {
  const _SubHeader({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: TextStyle(
        fontSize: AgcType.label,
        fontWeight: FontWeight.w600,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }
}

class _QuickStartCard extends StatelessWidget {
  const _QuickStartCard({
    required this.index,
    required this.item,
    required this.onTap,
  });

  final int index;
  final LocalTutorialItem item;
  final Future<void> Function() onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // 和标签栏/快捷格同一套线稿图标：教程 = 书，视频 = 播放勾（用盾勾表示认证）
    final glyph = index == 0 ? AgcGlyph.book : AgcGlyph.shieldCheck;
    final isLight = Theme.of(context).brightness == Brightness.light;
    return Material(
      // 跟主卡同一套材质：暗色用白色薄霜（提亮），浅色用高透白。
      // 用 scheme.surface 会把背景盖暗，在有色背景上就是一块深板。
      // 与主卡同一套透明度基线（否则一张更透一张更实，看着像两种材质）
      color: isLight
          ? Color.alphaBlend(
              scheme.primary.withValues(alpha: 0.05),
              const Color(0x8AFFFFFF))
          : Color.alphaBlend(
              scheme.primary.withValues(alpha: 0.12),
              Colors.white.withValues(alpha: 0.10)),
      borderRadius: BorderRadius.circular(AgcRadius.card),
      child: InkWell(
        borderRadius: BorderRadius.circular(AgcRadius.md),
        onTap: () => unawaited(onTap()),
        // 高度完全由内容 + padding 决定，不设 minHeight。
        // 之前 minHeight 96 扣掉 28 padding 后 Column 只剩 68，而内容约 69.6，
        // debug 模式在卡片底部画出黄黑「BOTTOM OVERFLOWED BY 1.60 PIXELS」，
        // 副标题也被挤掉；系统大字体下现在会自动长高，不会再溢出。
        child: Container(
          padding: const EdgeInsets.fromLTRB(13, 13, 13, 15),
          // 教程卡是「信息列表」，走薄玻璃：亮边 0.55、无投影。
          // 手抄一遍 agcGlassCard 的装饰是上一轮留下的重复定义，顺手收掉。
          decoration: agcGlassCard(
            context,
            radius: AgcRadius.md,
            tier: AgcCardTier.quiet,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(AgcRadius.badge),
                    ),
                    child: AgcGlyphIcon(
                        glyph: glyph, color: scheme.primary, size: 17),
                  ),
                  const Spacer(),
                  Icon(Icons.chevron_right, size: 17, color: scheme.primary),
                ],
              ),
              const SizedBox(height: 10),
              AutoLocalizedText(
                item.title,
                style: TextStyle(
                  fontSize: AgcType.label,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 3),
              Text(
                item.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: AgcType.caption,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecentRow extends StatelessWidget {
  const _RecentRow({required this.item, required this.strings});

  final _RecentItem item;
  final TutorialStrings strings;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final showLabel =
        TutorialLayout.showTrailingLabel(MediaQuery.sizeOf(context).width);
    // 「最近查看」这类行也用同一套白霜材质。
    // 原来走 Card 的 cardTheme.color（不透明 #111A24），在浅色/彩色背景上
    // 就是一条突兀的黑条——同屏出现两种材质，玻璃感立刻崩。
    return Padding(
      padding: const EdgeInsets.only(bottom: AgcSpacing.sm),
      child: Material(
        // 与教程卡同档：薄玻璃（0.55 亮边、填充更透），
        // 它是列表行，不该和上方的欢迎卡抢注意力。
        color: isLight
            ? const Color(0x78FFFFFF)
            : Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AgcRadius.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(AgcRadius.md),
          onTap: item.onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AgcRadius.md),
              border: Border.all(
                color: isLight
                    ? Colors.white.withValues(alpha: 0.55)
                    : Colors.white.withValues(alpha: 0.08),
              ),
            ),
            child: ListTile(
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        leading: AgcGlyphIcon(
            glyph: AgcGlyph.history, color: scheme.onSurfaceVariant, size: 18),
        title: AutoLocalizedText(
          item.title,
          style: const TextStyle(
              fontSize: AgcType.label, fontWeight: FontWeight.w600),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          item.subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
              fontSize: AgcType.caption, color: scheme.onSurfaceVariant),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showLabel)
              Text(
                strings.open,
                style: TextStyle(fontSize: AgcType.caption, color: scheme.primary),
              ),
            Icon(Icons.chevron_right, size: 16, color: scheme.primary),
          ],
        ),
              ),
            ),
          ),
        ),
      );
  }
}

class _ViewAllButton extends StatelessWidget {
  const _ViewAllButton({
    required this.strings,
    required this.onTap,
  });

  final TutorialStrings strings;
  final Future<void> Function() onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.primary.withValues(alpha: 0.07),
      borderRadius: BorderRadius.circular(AgcRadius.md),
      child: InkWell(
        borderRadius: BorderRadius.circular(AgcRadius.md),
        onTap: () => unawaited(onTap()),
        // 同样不设 minHeight，避免大字体下 Row 被固定高度压出溢出错觉条。
        // 「共 N 本 · M 个分类」只留一级标题右侧一处，按钮上不再重复。
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AgcRadius.md),
            border: Border.all(color: scheme.primary.withValues(alpha: 0.35)),
          ),
          child: Row(
            children: [
              Icon(Icons.library_books_outlined,
                  size: 19, color: scheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  strings.viewAllDocuments,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: AgcType.label,
                    fontWeight: FontWeight.w700,
                    color: scheme.primary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.arrow_forward, size: 17, color: scheme.primary),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton();

  @override
  Widget build(BuildContext context) {
    final base = agcGlassFill(context);
    Widget bar({double height = 52, double? width}) => Container(
          height: height,
          width: width,
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: base,
            borderRadius: BorderRadius.circular(AgcRadius.md),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        bar(height: 18, width: 120),
        const SizedBox(height: 12),
        bar(height: 96),
        bar(),
      ],
    );
  }
}
