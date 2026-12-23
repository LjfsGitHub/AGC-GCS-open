import 'app_text.dart';

/// UGC 内容前置过滤。
///
/// App Store Guideline 1.2 的四项要求之一是「采用相应的方法过滤令人反感的
/// 内容，以免这些内容在 App 中发布」。举报与屏蔽都是事后机制，这里补上前置拦截，
/// 与 [ForumModerationMenu] 的举报/屏蔽共同构成完整链路。
///
/// 设计原则：只拦截「结构性垃圾」与「明确的违法推广组合」，
/// 不做语义判断，避免误伤正常技术讨论——「炸机」「失控」「干扰」「黑飞」
/// 「电池鼓包」这类词全部放行。
abstract final class UgcContentFilter {
  static const int maxTitleLength = 80;
  static const int maxBodyLength = 8000;
  static const int maxCommentLength = 2000;

  /// 明确用于违法宣传、灰产推广的短语。
  /// 只做短语匹配（不做单字、单词匹配），把误伤降到最低。
  static const List<String> _blockedPhrases = [
    // 中文：灰产/违法推广
    '加微信', '加qq', '微信号', '代开发票', '办理证件', '办证刷单',
    '网络博彩', '六合彩', '时时彩', '博彩代理',
    '成人视频', '裸聊', '约炮', '上门服务',
    '冰毒', '海洛因', '枪支买卖', '炸药配方',
    // 英文：同类内容
    'buy cocaine', 'buy heroin', 'porn video', 'online casino',
    'fake passport', 'buy guns online',
  ];

  /// 返回 null 表示通过；否则返回可直接展示给用户的提示文案。
  static String? checkTitle(String raw) =>
      _check(raw, maxTitleLength, zhLabel: '标题', enLabel: 'Title');

  static String? checkBody(String raw) =>
      _check(raw, maxBodyLength, zhLabel: '正文', enLabel: 'Body');

  static String? checkComment(String raw) =>
      _check(raw, maxCommentLength, zhLabel: '评论', enLabel: 'Comment');

  static String? _check(
    String raw,
    int maxLength, {
    required String zhLabel,
    required String enLabel,
  }) {
    final text = raw.trim();
    if (text.isEmpty) {
      return AppText.tr('$zhLabel不能为空', '$enLabel cannot be empty');
    }
    if (text.length > maxLength) {
      return AppText.tr(
        '$zhLabel过长，最多 $maxLength 字',
        '$enLabel is too long (max $maxLength characters)',
      );
    }
    // 必须含至少一个中文、字母或数字，拦截纯符号/纯表情刷屏。
    if (!RegExp(r'[\u4e00-\u9fa5A-Za-z0-9]').hasMatch(text)) {
      return AppText.tr(
        '请填写有意义的内容',
        'Please enter meaningful content',
      );
    }
    // 同一字符连续出现 10 次以上，视为刷屏。
    if (RegExp(r'(.)\1{9,}').hasMatch(text)) {
      return AppText.tr(
        '请勿重复刷屏',
        'Please avoid repeating the same character',
      );
    }
    final lower = text.toLowerCase();
    for (final phrase in _blockedPhrases) {
      if (lower.contains(phrase)) {
        return AppText.tr(
          '内容包含不允许发布的词汇，请修改后再提交',
          'Your content contains prohibited wording. Please revise it and try again.',
        );
      }
    }
    return null;
  }
}
