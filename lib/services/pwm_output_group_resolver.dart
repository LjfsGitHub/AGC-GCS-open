import 'package:flutter/material.dart';

import '../models/esc_protocol_profile.dart';
import '../utils/rcout_banner_parser.dart';
import '../utils/app_text.dart';

/// 解析 RCOut Banner 为定时器分组视图。
class PwmOutputGroupResolver {
  PwmOutputGroupResolver._();
  static final PwmOutputGroupResolver instance = PwmOutputGroupResolver._();

  void _appendIomcuDshotWarning(
    List<String> warnings,
    RcOutBannerModel rcOut,
    bool isZh,
  ) {
    for (final s in rcOut.segments) {
      final p = s.protocolLabel.toLowerCase();
      if (p.contains('dshot') && s.channelStart <= 8) {
        warnings.add(
          isZh
              ? AppText.ui('MAIN 1-8（IOMCU）通常不支持 DShot，请检查接线与参数。')
              : 'MAIN 1-8 (IOMCU) usually does not support DShot.',
        );
        break;
      }
    }
  }

  Future<PwmOutputGroupViewModel> resolve({
    required RcOutBannerModel rcOut,
    Locale? locale,
  }) async {
    final warnings = <String>[];
    final isZh = locale?.languageCode.startsWith('zh') == true;
    final rcOutPrimary = RcOutBannerParser.isAuthoritative(rcOut);

    if (!rcOutPrimary) {
      warnings.add(
        isZh
            ? AppText.ui('等待飞控发送 RCOut 消息以显示定时器分组。')
            : 'Waiting for RCOut STATUSTEXT to show timer groups.',
      );
    }

    _appendIomcuDshotWarning(warnings, rcOut, isZh);

    return PwmOutputGroupViewModel(
      rcOut: rcOut,
      warnings: warnings,
    );
  }
}
