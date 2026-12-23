import 'dart:async';

import 'package:flutter/material.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

import '../config/tutorial_layout.dart';
import '../models/feidan_doc_catalog.dart';
import '../services/tutorial_catalog_service.dart';
import '../services/tutorial_display_catalog.dart';
import '../theme/agc_tokens.dart';
import '../utils/tutorial_strings.dart';
import '../widgets/auto_localized_text.dart';
import 'tutorial_open_helper.dart';

/// 方案 B：文档库独立页。
///
/// 首页不再铺整份目录；这里用「搜索 + 按分类筛选 + 紧凑文档行」
/// 承接全部内容。章节收进 BottomSheet 二级层，点整行直接打开整本书。
class TutorialLibraryScreen extends StatefulWidget {
  const TutorialLibraryScreen({super.key});

  @override
  State<TutorialLibraryScreen> createState() => _TutorialLibraryScreenState();
}

class _TutorialLibraryScreenState extends State<TutorialLibraryScreen> {
  FeidanDocCatalog? _catalog;
  List<TutorialDisplayGroup> _groups = const <TutorialDisplayGroup>[];
  Object? _error;
  bool _loading = true;

  String _query = '';
  String? _selectedGroupId;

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
      if (!mounted) return;
      final groups = svc.displayGroups(catalog);
      setState(() {
        _catalog = catalog;
        _groups = groups;
        _selectedGroupId = groups.isEmpty ? null : groups.first.id;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    TutorialCatalogService.instance.removeListener(_onCatalogUpdated);
    super.dispose();
  }

  void _onCatalogUpdated() {
    if (!mounted) return;
    final catalog = TutorialCatalogService.instance.cachedCatalog;
    if (catalog == null || identical(catalog, _catalog) || _loading) return;
    final groups = TutorialCatalogService.instance.displayGroups(catalog);
    setState(() {
      _catalog = catalog;
      _groups = groups;
      if (_selectedGroupId != null &&
          !groups.any((g) => g.id == _selectedGroupId)) {
        _selectedGroupId = groups.isEmpty ? null : groups.first.id;
      }
    });
  }

  int get _totalBooks =>
      _groups.fold(0, (sum, group) => sum + group.books.length);

  List<TutorialDisplayBook> _visibleBooks() {
    final query = _query.trim().toLowerCase();
    if (query.isNotEmpty) {
      final result = <TutorialDisplayBook>[];
      for (final group in _groups) {
        for (final book in group.books) {
          if (_matches(book, query)) result.add(book);
        }
      }
      return result;
    }
    if (_selectedGroupId == null) {
      return <TutorialDisplayBook>[
        for (final group in _groups) ...group.books,
      ];
    }
    for (final group in _groups) {
      if (group.id == _selectedGroupId) return group.books;
    }
    return const <TutorialDisplayBook>[];
  }

  bool _matches(TutorialDisplayBook display, String query) {
    if (display.title.toLowerCase().contains(query)) return true;
    if (display.book.title.toLowerCase().contains(query)) return true;
    if (display.book.slug.toLowerCase().contains(query)) return true;
    if (display.tag.toLowerCase().contains(query)) return true;
    if (display.tagEn.toLowerCase().contains(query)) return true;
    for (final page in display.pages) {
      if (page.title.toLowerCase().contains(query)) return true;
    }
    return false;
  }

  void _openBook(TutorialDisplayBook display) {
    unawaited(openTutorialDocument(
      context,
      url: display.book.url,
      title: display.title,
      recentKey: display.book.slug,
    ));
  }

  void _openPage(TutorialDisplayBook display, FeidanDocPage page) {
    unawaited(openTutorialDocument(
      context,
      url: page.url,
      title: page.title,
      recentKey: display.book.slug,
    ));
  }

  void _showContents(TutorialDisplayBook display) {
    final strings = TutorialStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: scheme.surface,
      builder: (sheetContext) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        minChildSize: 0.3,
        maxChildSize: 0.9,
        builder: (context, scrollController) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AutoLocalizedText(
                          display.title,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurface,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${strings.contents} · ${strings.pageCount(display.pages.length)}',
                          style: TextStyle(
                            fontSize: AgcType.bodySmall,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.of(sheetContext).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: EdgeInsets.zero,
                children: [
                  ListTile(
                    leading: Icon(Icons.menu_book_outlined,
                        size: 20, color: scheme.primary),
                    title: Text(
                      strings.openFullBook,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: scheme.primary,
                      ),
                    ),
                    trailing: const Icon(Icons.open_in_new, size: 16),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      _openBook(display);
                    },
                  ),
                  for (final page in display.pages)
                    ListTile(
                      dense: true,
                      title: AutoLocalizedText(
                        page.title,
                        style: const TextStyle(fontSize: 13),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: const Icon(Icons.chevron_right, size: 16),
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        _openPage(display, page);
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final strings = TutorialStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final languageCode = Localizations.localeOf(context).languageCode;

    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error != null) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('${l10n.loadFailed}: $_error'),
        ),
      );
    } else {
      final books = _visibleBooks();
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
            child: TextField(
              onChanged: (value) => setState(() => _query = value),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: strings.searchHint,
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => setState(() => _query = ''),
                      ),
                isDense: true,
                filled: true,
                fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AgcRadius.md),
                  borderSide: BorderSide(color: scheme.outlineVariant),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AgcRadius.md),
                  borderSide: BorderSide(color: scheme.outlineVariant),
                ),
              ),
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                // 手机横屏是「宽但矮」，只按宽度判断会挤出一条侧栏，
                // 所以宽高同时达标才用左侧机型竖排筛选。
                final wide = TutorialLayout.useSideRail(
                  constraints.maxWidth,
                  constraints.maxHeight,
                );
                final list = _DocList(
                  books: books,
                  title: _query.trim().isEmpty
                      ? (_selectedGroupId == null
                          ? strings.allModels
                          : _groupLabel(_selectedGroupId!, languageCode))
                      : strings.searchResults,
                  subtitle: _query.trim().isEmpty
                      ? strings.summary(_totalBooks, _groups.length)
                      : strings.bookCount(books.length),
                  languageCode: languageCode,
                  onOpenBook: _openBook,
                  onShowContents: _showContents,
                );
                if (!wide) {
                  return Column(
                    children: [
                      _GroupChips(
                        groups: _groups,
                        total: _totalBooks,
                        selectedId: _selectedGroupId,
                        languageCode: languageCode,
                        onSelected: (id) =>
                            setState(() => _selectedGroupId = id),
                      ),
                      Expanded(child: list),
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: TutorialLayout.railWidth(constraints.maxWidth),
                      child: _GroupRail(
                        groups: _groups,
                        total: _totalBooks,
                        selectedId: _selectedGroupId,
                        languageCode: languageCode,
                        onSelected: (id) =>
                            setState(() => _selectedGroupId = id),
                      ),
                    ),
                    VerticalDivider(
                      width: 1,
                      thickness: 1,
                      color: scheme.outlineVariant,
                    ),
                    Expanded(child: list),
                  ],
                );
              },
            ),
          ),
        ],
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(
          strings.libraryTitle,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      body: SafeArea(child: body),
    );
  }

  String _groupLabel(String id, String languageCode) {
    for (final group in _groups) {
      if (group.id == id) return group.labelFor(languageCode);
    }
    return TutorialStrings.of(context).allModels;
  }
}

class _GroupRail extends StatelessWidget {
  const _GroupRail({
    required this.groups,
    required this.total,
    required this.selectedId,
    required this.languageCode,
    required this.onSelected,
  });

  final List<TutorialDisplayGroup> groups;
  final int total;
  final String? selectedId;
  final String languageCode;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    final strings = TutorialStrings.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 4, 8, 16),
      children: [
        _railTile(
          context,
          label: strings.allModels,
          count: total,
          selected: selectedId == null,
          onTap: () => onSelected(null),
        ),
        for (final group in groups)
          _railTile(
            context,
            label: group.labelFor(languageCode),
            count: group.books.length,
            selected: group.id == selectedId,
            onTap: () => onSelected(group.id),
          ),
      ],
    );
  }

  Widget _railTile(
    BuildContext context, {
    required String label,
    required int count,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected
            ? scheme.primary.withValues(alpha: 0.10)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              children: [
                if (selected)
                  Container(
                    width: 3,
                    height: 16,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight:
                          selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? scheme.primary : scheme.onSurface,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '$count',
                  style: TextStyle(
                    fontSize: AgcType.bodySmall,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GroupChips extends StatelessWidget {
  const _GroupChips({
    required this.groups,
    required this.total,
    required this.selectedId,
    required this.languageCode,
    required this.onSelected,
  });

  final List<TutorialDisplayGroup> groups;
  final int total;
  final String? selectedId;
  final String languageCode;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    final strings = TutorialStrings.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(
        children: [
          _chip(context,
              label: '${strings.allModels} $total',
              selected: selectedId == null,
              onTap: () => onSelected(null)),
          for (final group in groups)
            _chip(
              context,
              label: '${group.labelFor(languageCode)} ${group.books.length}',
              selected: group.id == selectedId,
              onTap: () => onSelected(group.id),
            ),
        ],
      ),
    );
  }

  Widget _chip(
    BuildContext context, {
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label, style: const TextStyle(fontSize: AgcType.bodySmall)),
        selected: selected,
        showCheckmark: false,
        selectedColor: scheme.primary.withValues(alpha: 0.12),
        backgroundColor: scheme.surface,
        side: BorderSide(
          color: selected ? scheme.primary : scheme.outlineVariant,
        ),
        onSelected: (_) => onTap(),
      ),
    );
  }
}

class _DocList extends StatelessWidget {
  const _DocList({
    required this.books,
    required this.title,
    required this.subtitle,
    required this.languageCode,
    required this.onOpenBook,
    required this.onShowContents,
  });

  final List<TutorialDisplayBook> books;
  final String title;
  final String subtitle;
  final String languageCode;
  final ValueChanged<TutorialDisplayBook> onOpenBook;
  final ValueChanged<TutorialDisplayBook> onShowContents;

  @override
  Widget build(BuildContext context) {
    final strings = TutorialStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    if (books.isEmpty) {
      return Center(
        child: Text(
          strings.noResult,
          style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        // 用列表自身的实际宽度（桌面已扣掉侧栏），不是整屏宽度。
        final showOpenLabel =
            TutorialLayout.showTrailingLabel(constraints.maxWidth);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.only(bottom: 16),
                itemCount: books.length,
                itemBuilder: (context, index) => _DocRow(
                  display: books[index],
                  languageCode: languageCode,
                  showOpenLabel: showOpenLabel,
                  onOpenBook: () => onOpenBook(books[index]),
                  onShowContents: () => onShowContents(books[index]),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _DocRow extends StatelessWidget {
  const _DocRow({
    required this.display,
    required this.languageCode,
    required this.showOpenLabel,
    required this.onOpenBook,
    required this.onShowContents,
  });

  final TutorialDisplayBook display;
  final String languageCode;
  final bool showOpenLabel;
  final VoidCallback onOpenBook;
  final VoidCallback onShowContents;

  @override
  Widget build(BuildContext context) {
    final strings = TutorialStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final tag = display.tagFor(languageCode);
    final subtitle = tag.isEmpty
        ? strings.pageCount(display.pages.length)
        : '$tag  ·  ${strings.pageCount(display.pages.length)}';

    return Card(
      margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AgcRadius.md),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        leading: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(Icons.library_books_outlined,
              color: scheme.primary, size: 18),
        ),
        title: AutoLocalizedText(
          display.title,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (display.pages.isNotEmpty)
              IconButton(
                tooltip: strings.contents,
                icon: const Icon(Icons.list_alt_outlined, size: 19),
                color: scheme.onSurfaceVariant,
                onPressed: onShowContents,
              ),
            if (showOpenLabel)
              Text(
                strings.open,
                style: TextStyle(fontSize: AgcType.bodySmall, color: scheme.primary),
              ),
            Icon(Icons.chevron_right, size: 18, color: scheme.primary),
          ],
        ),
        onTap: onOpenBook,
      ),
    );
  }
}
