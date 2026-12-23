import '../l10n/app_localizations.dart';

/// 解析论坛 API 返回的时间（SQLite `datetime('now')` 为 UTC，无时区后缀）。
DateTime? parseForumServerTime(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return null;

  if (_hasTimezoneOffset(s) || s.endsWith('Z')) {
    return DateTime.tryParse(s)?.toLocal();
  }

  final iso = s.contains('T') ? s : s.replaceFirst(' ', 'T');
  final utc = DateTime.tryParse('${iso}Z');
  return utc?.toLocal();
}

bool _hasTimezoneOffset(String s) {
  return RegExp(r'[+-]\d{2}:?\d{2}$').hasMatch(s);
}

String _pad2(int n) => n.toString().padLeft(2, '0');

/// 转为本地时间；近 7 天内用相对时间，否则显示 `yyyy-MM-dd HH:mm`。
String formatForumDisplayTime(String raw, AppLocalizations l10n) {
  final local = parseForumServerTime(raw);
  if (local == null) return raw;

  final now = DateTime.now();
  final diff = now.difference(local);
  if (!diff.isNegative) {
    if (diff.inMinutes < 1) return l10n.justNow;
    if (diff.inMinutes < 60) return l10n.minutesAgo(diff.inMinutes);
    if (diff.inHours < 24 && _isSameDay(local, now)) {
      return l10n.hoursAgo(diff.inHours);
    }
    if (diff.inDays < 7) return l10n.daysAgo(diff.inDays);
  }

  return '${local.year}-${_pad2(local.month)}-${_pad2(local.day)} '
      '${_pad2(local.hour)}:${_pad2(local.minute)}';
}

bool _isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;
