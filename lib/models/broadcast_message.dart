enum BroadcastMessageStyle {
  info,
  warning,
  urgent;

  static BroadcastMessageStyle fromApi(String? raw) {
    switch (raw) {
      case 'warning':
        return BroadcastMessageStyle.warning;
      case 'urgent':
        return BroadcastMessageStyle.urgent;
      default:
        return BroadcastMessageStyle.info;
    }
  }

  String get apiValue {
    switch (this) {
      case BroadcastMessageStyle.warning:
        return 'warning';
      case BroadcastMessageStyle.urgent:
        return 'urgent';
      case BroadcastMessageStyle.info:
        return 'info';
    }
  }
}

class BroadcastMessage {
  const BroadcastMessage({
    required this.id,
    required this.content,
    required this.style,
    this.linkUrl,
    this.priority = 0,
    this.startAt,
    this.endAt,
    this.isActive = true,
    this.updatedAt,
  });

  final int id;
  final String content;
  final BroadcastMessageStyle style;
  final String? linkUrl;
  final int priority;
  final String? startAt;
  final String? endAt;
  final bool isActive;
  final String? updatedAt;

  factory BroadcastMessage.fromJson(Map<String, dynamic> json) {
    return BroadcastMessage(
      id: json['id'] as int? ?? 0,
      content: json['content']?.toString() ?? '',
      style: BroadcastMessageStyle.fromApi(json['style']?.toString()),
      linkUrl: json['link_url']?.toString(),
      priority: json['priority'] as int? ?? 0,
      startAt: json['start_at']?.toString(),
      endAt: json['end_at']?.toString(),
      isActive: json['is_active'] == true || json['is_active'] == 1,
      updatedAt: json['updated_at']?.toString(),
    );
  }
}
