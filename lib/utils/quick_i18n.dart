import 'package:flutter/widgets.dart';

/// 轻量双语取值：在不新增 l10n 生成键的前提下，为少量新增 UI 文案提供中英文。
///
/// 约定：当前 locale 语言为 `zh`（含 zh / zh_TW）时返回 [zh]，否则返回 [en]。
String tr(BuildContext context, String zh, String en) {
  final code = Localizations.maybeLocaleOf(context)?.languageCode;
  return code == 'zh' ? zh : en;
}
