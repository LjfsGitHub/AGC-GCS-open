import '../utils/app_text.dart';
import 'package:flutter/widgets.dart';

/// 教程区 / 资料库页新增文案。
///
/// 与主 l10n 生成链解耦：新增 key 需要同步 3 个 arb 并重跑 gen-l10n，
/// 而这一块界面还在快速迭代，所以集中放在这里，支持简体 / 繁体 / 英文，
/// 其余语言回退英文。以后文案稳定了可以整体并回 app_*.arb。
class TutorialStrings {
  const TutorialStrings._(this._code);

  final String _code;

  static TutorialStrings of(BuildContext context) {
    final locale = Localizations.localeOf(context);
    final tag = locale.toLanguageTag().toLowerCase();
    if (locale.languageCode.toLowerCase() != 'zh') {
      return const TutorialStrings._('en');
    }
    final traditional = tag.contains('hant') ||
        tag.contains('tw') ||
        tag.contains('hk') ||
        tag.contains('mo');
    return TutorialStrings._(traditional ? 'tw' : 'zh');
  }

  String _pick(String zh, String tw, String en) => switch (_code) {
        'tw' => tw,
        'en' => en,
        _ => zh,
      };

  String get sectionTitle =>
      _pick(AppText.ui('教程与文档'), AppText.ui('教程與文檔'), 'Tutorials & Docs');
  String get quickStart => _pick(AppText.ui('快速开始'), AppText.ui('快速開始'), 'Quick start');
  String get recentlyViewed =>
      _pick(AppText.ui('最近查看'), AppText.ui('最近檢視'), 'Recently viewed');
  String get viewAllDocuments =>
      _pick(AppText.ui('查看全部文档'), AppText.ui('檢視全部文件'), 'View all documents');
  String get libraryTitle => _pick(AppText.ui('资料库'), AppText.ui('資料庫'), 'Library');
  String get searchHint => _pick(
        AppText.ui('搜索文档、机型或固件'),
        AppText.ui('搜尋文件、機型或韌體'),
        'Search docs, models or firmware',
      );
  String get allModels => _pick(AppText.ui('全部'), AppText.ui('全部'), 'All');
  String get noResult =>
      _pick(AppText.ui('没有匹配的文档'), AppText.ui('沒有符合的文件'), 'No matching documents');
  String get searchResults =>
      _pick(AppText.ui('搜索结果'), AppText.ui('搜尋結果'), 'Search results');
  String get contents => _pick(AppText.ui('章节目录'), AppText.ui('章節目錄'), 'Contents');
  String get openFullBook =>
      _pick(AppText.ui('打开整本书'), AppText.ui('開啟整本書'), 'Open full book');
  String get open => _pick(AppText.ui('打开'), AppText.ui('開啟'), 'Open');
  String get inAppTutorial =>
      _pick(AppText.ui('应用内教程'), AppText.ui('應用程式內教程'), 'In-app guide');
  String get externalVideo =>
      _pick(AppText.ui('外部视频'), AppText.ui('外部影片'), 'External video');
  String get recentlyOpened =>
      _pick(AppText.ui('最近打开'), AppText.ui('最近開啟'), 'Recently opened');

  String pageCount(int count) => _pick(
        '${count}${AppText.ui(' 篇')}',
        '${count}${AppText.ui(' 篇')}',
        '$count page${count == 1 ? '' : 's'}',
      );

  String bookCount(int count) => _pick(
        '${count}${AppText.ui(' 本')}',
        '${count}${AppText.ui(' 本')}',
        '$count book${count == 1 ? '' : 's'}',
      );

  String groupCount(int count) => _pick(
        '${count}${AppText.ui(' 个分类')}',
        '${count}${AppText.ui(' 個分類')}',
        '$count categor${count == 1 ? 'y' : 'ies'}',
      );

  String summary(int books, int groups) => _pick(
        '${AppText.ui('共 ')}${books}${AppText.ui(' 本 · ')}${groups}${AppText.ui(' 个分类')}',
        '${AppText.ui('共 ')}${books}${AppText.ui(' 本 · ')}${groups}${AppText.ui(' 個分類')}',
        '$books books · $groups categories',
      );
}
