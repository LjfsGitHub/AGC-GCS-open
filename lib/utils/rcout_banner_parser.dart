import '../models/esc_protocol_profile.dart';

/// 解析 ArduPilot STATUSTEXT 中的 `RCOut:` 输出模式 Banner。
class RcOutBannerParser {
  static RcOutBannerModel parse(String text) {
    final trimmed = text.trim();
    if (!trimmed.startsWith('RCOut:')) {
      return RcOutBannerModel(raw: trimmed);
    }

    if (trimmed.contains('Initialising') || trimmed.contains('Initializing')) {
      return RcOutBannerModel(raw: trimmed, initializing: true);
    }

    if (trimmed == 'RCOut: None' || trimmed == 'RCOut:') {
      return RcOutBannerModel(raw: trimmed);
    }

    final body = trimmed.substring('RCOut:'.length).trim();
    if (body.isEmpty) {
      return RcOutBannerModel(raw: trimmed);
    }

    final segments = <RcOutSegment>[];
    // 例：PWM:1-4 DShot300:5-8 PWM:9-16 或 PWM:1-4
    final pattern = RegExp(
      r'([A-Za-z0-9]+):(\d+)(?:-(\d+))?',
    );
    for (final m in pattern.allMatches(body)) {
      final protocol = m.group(1)!;
      final start = int.parse(m.group(2)!);
      final endStr = m.group(3);
      final end = endStr != null ? int.parse(endStr) : start;
      segments.add(
        RcOutSegment(
          protocolLabel: protocol,
          channelStart: start,
          channelEnd: end,
        ),
      );
    }

    return RcOutBannerModel(raw: trimmed, segments: segments);
  }

  /// 查询某逻辑通道在 Banner 中的协议标签。
  static String? protocolForChannel(RcOutBannerModel banner, int channel) {
    for (final s in banner.segments) {
      if (channel >= s.channelStart && channel <= s.channelEnd) {
        return s.protocolLabel;
      }
    }
    return null;
  }

  /// 查询某通道所属的 RCOut 分组标签，如 `PWM 1-6`。
  static String? groupLabelForChannel(RcOutBannerModel banner, int channel) {
    for (final s in banner.segments) {
      if (channel >= s.channelStart && channel <= s.channelEnd) {
        return '${s.protocolLabel} ${s.rangeLabel}';
      }
    }
    return null;
  }

  /// RCOut Banner 是否可作为运行时分组依据。
  static bool isAuthoritative(RcOutBannerModel banner) =>
      !banner.initializing && banner.segments.isNotEmpty;
}
