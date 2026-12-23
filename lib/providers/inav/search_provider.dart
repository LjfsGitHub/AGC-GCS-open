import 'package:flutter/foundation.dart';

import '../../utils/inav_search_index.dart';

/// 全站索引搜索的页面状态。
///
/// 官方 `tabs/search.js` 是**纯前端静态索引**：不向飞控发任何 MSP 请求，
/// 索引来自各 tab 的 HTML/JS 里的 `data-i18n` / `data-setting` 属性。所以我方
/// 这里也不碰 MSP，只是把 [inavSearchRun] 的匹配结果和输入状态装起来。
///
/// （旧实现是「遍历 MSP 设置索引 0~400 逐个取名比对」，既不忠实于官方，
/// 又会把单队列 MSP 链路堵住十几秒——已移除。）
class InavSearchProvider extends ChangeNotifier {
  String _keyword = '';
  List<InavSearchHit> _hits = const <InavSearchHit>[];
  bool _hasSearched = false;

  /// 官方 `search.js:180`：输入长度 > 2 才自动搜（点 🔎 不受限）。
  static const int minAutoSearchLength = 3;

  String get keyword => _keyword;
  List<InavSearchHit> get hits => _hits;
  bool get hasSearched => _hasSearched;

  /// 当前关键字是否够长到可以搜（用于提示「至少 3 个字符」）。
  bool get isKeywordTooShort =>
      _keyword.trim().length < minAutoSearchLength;

  void search(String keyword) {
    _keyword = keyword;
    _hits = inavSearchRun(keyword);
    _hasSearched = keyword.trim().isNotEmpty;
    notifyListeners();
  }

  void clear() {
    if (_keyword.isEmpty && _hits.isEmpty && !_hasSearched) return;
    _keyword = '';
    _hits = const <InavSearchHit>[];
    _hasSearched = false;
    notifyListeners();
  }
}
