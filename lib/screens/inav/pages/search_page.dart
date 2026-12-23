import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/inav/search_provider.dart';
import '../../../providers/inav_capabilities_provider.dart';
import '../../../utils/inav_search_index.dart';
import '../widgets/inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

/// 全站搜索页，对齐官方 `tabs/search.html` + `tabs/search.js`。
///
/// 官方结构就一个灰盒子：
/// ```
/// div.tab-search > div.content_wrapper
///   div.options-section.gui_box.grey
///     div.gui_box_titlebar > div.spacer_box_title[data-i18n=search]
///     div.spacer_box.settings
///       div: input#search-keyword(style="border: solid 1px black")
///            label#search-label[for=search-keyword] 🔎
///       div#search-results
/// ```
/// 结果项是 `<li><button class="searchResult" tabName="…">{page} tab</button>: {上下文}</li>`
/// （`search.js:67-87`），点按钮直接切到那个 tab（`simClick`）。没有「无结果」
/// 文案，也没有加载态——纯静态索引，命中即渲染。
class InavSearchPage extends StatefulWidget {
  /// 点击结果时切页。传入 `InavConfiguratorScreen._selectTabById`。
  final ValueChanged<String>? onNavigate;

  const InavSearchPage({super.key, this.onNavigate});

  @override
  State<InavSearchPage> createState() => _InavSearchPageState();
}

class _InavSearchPageState extends State<InavSearchPage> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  /// 官方 `search.js:180-184` 的 `keyup`：长度 > 2 才自动搜。
  /// 这里加 150ms 去抖，避免每敲一个字母就整页重建。
  void _onChanged(String value, InavSearchProvider p) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 150), () {
      if (!mounted) return;
      if (value.trim().length > InavSearchProvider.minAutoSearchLength - 1) {
        p.search(value);
      } else if (value.trim().isEmpty) {
        p.clear();
      }
    });
  }

  void _runNow(InavSearchProvider p) {
    _debounce?.cancel();
    final v = _controller.text;
    if (v.trim().isEmpty) {
      p.clear();
      return;
    }
    p.search(v);
  }

  @override
  Widget build(BuildContext context) {
    final cap = context.watch<InavCapabilitiesProvider>().stateOf('search');

    final l10n = AppLocalizations.of(context)!;
    final p = context.watch<InavSearchProvider>();
    final layout = InavLayout.of(context);

    return Container(
      color: InavWebColors.pageBg,
      child: SingleChildScrollView(
        padding: layout.pagePadding,
        child: Align(
          alignment: Alignment.topLeft,
          child: InavWebGuiBox(
            title: l10n.inavTabSearch,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildSearchRow(l10n, p),
                const SizedBox(height: 8),
                if (p.hits.isNotEmpty)
                  _buildResults(context, p)
                else if (p.hasSearched)
                  Text(
                    l10n.inavSearchResultsEmpty,
                    style: const TextStyle(
                        color: InavWebColors.textSecondary, fontSize: 11),
                  )
                else
                  Text(
                    l10n.inavSearchTypeHint,
                    style: const TextStyle(
                        color: InavWebColors.textSecondary, fontSize: 11),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSearchRow(AppLocalizations l10n, InavSearchProvider p) {
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 26,
            child: TextField(
              controller: _controller,
              focusNode: _focusNode,
              autofocus: false,
              style: const TextStyle(
                  color: InavWebColors.textPrimary, fontSize: AgcType.bodySmall),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: Colors.white,
                hintText: l10n.inavSearchPlaceholder,
                hintStyle: const TextStyle(
                    color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                // 官方是行内 `style="border: solid 1px black"`，无圆角。
                enabledBorder: const OutlineInputBorder(
                  borderRadius: BorderRadius.zero,
                  borderSide: BorderSide(color: Colors.black),
                ),
                focusedBorder: const OutlineInputBorder(
                  borderRadius: BorderRadius.zero,
                  borderSide: BorderSide(color: Colors.black),
                ),
              ),
              textInputAction: TextInputAction.search,
              onChanged: (v) => _onChanged(v, p),
              onSubmitted: (_) => _runNow(p),
            ),
          ),
        ),
        const SizedBox(width: 6),
        // 官方 `<label for="search-keyword" id="search-label">🔎</label>`：
        // 点它等同于再搜一次（不受 3 字符限制）。
        Tooltip(
          message: l10n.inavTabSearch,
          child: InkWell(
            onTap: () => _runNow(p),
            borderRadius: BorderRadius.circular(3),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Text('🔎', style: TextStyle(fontSize: 14)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildResults(BuildContext context, InavSearchProvider p) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final hit in p.hits) _SearchResultRow(hit: hit, onTap: _onNavigate),
      ],
    );
  }

  void _onNavigate(String pageId) {
    final cb = widget.onNavigate;
    if (cb == null) return;
    cb(pageId);
  }
}

/// 一行结果：`[<page> tab]: <上下文>`（官方 `search.js:69` 的 li 内容）。
class _SearchResultRow extends StatelessWidget {
  final InavSearchHit hit;
  final ValueChanged<String> onTap;

  const _SearchResultRow({required this.hit, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 4,
        runSpacing: 2,
        children: [
          // 官方是浏览器默认样式的 `<button class="searchResult">`：无圆角、
          // 灰底细边、11px。这里按同一观感画一个。
          Material(
            color: const Color(0xFFEFEFEF),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(2),
              side: const BorderSide(color: Color(0xFFADADAD)),
            ),
            child: InkWell(
              onTap: () => onTap(hit.pageId),
              borderRadius: BorderRadius.circular(2),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Text(
                  '${hit.pageId} tab',
                  style: const TextStyle(
                    color: Color(0xFF1B1B1B),
                    fontSize: 11,
                    height: 1.2,
                  ),
                ),
              ),
            ),
          ),
          Text(
            ': ${hit.context}',
            style: TextStyle(
              color: InavWebColors.textPrimary,
              fontSize: AgcType.bodySmall,
              // 页面名命中时官方显示的是 locale 文案，用正体区分一下。
              fontStyle:
                  hit.fromPageTitle ? FontStyle.italic : FontStyle.normal,
            ),
          ),
        ],
      ),
    );
  }
}
