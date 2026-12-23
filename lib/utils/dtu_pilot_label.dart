import '../utils/app_text.dart';
/// 极速榜 / 测速展示名：过滤 IMEI，解析昵称优先级。
String kDtuDefaultPilotLabel = AppText.ui('RC飞手');

bool dtuLooksLikeImei(String value) {
  final trimmed = value.trim();
  return RegExp(r'^\d{15}$').hasMatch(trimmed);
}

String dtuSanitizePilotLabel(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty || dtuLooksLikeImei(trimmed)) return '';
  return trimmed;
}

/// 昵称 > 备注(alias) > 展示名 > 默认「RC飞手」。
String dtuResolvePilotLabel({
  String? nickname,
  String? alias,
  String? displayName,
}) {
  for (final candidate in [nickname, alias, displayName]) {
    final label = dtuSanitizePilotLabel(candidate ?? '');
    if (label.isNotEmpty) return label;
  }
  return kDtuDefaultPilotLabel;
}
