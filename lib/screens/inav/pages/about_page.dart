import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../config/app_theme.dart';
import '../../../providers/inav_capabilities_provider.dart';
import '../../../providers/msp_provider.dart';
import '../../../utils/app_text.dart';
import '../../../theme/agc_tokens.dart';

String _aboutText(BuildContext context, {required String zh, required String en}) {
  final isZh =
      Localizations.localeOf(context).languageCode.toLowerCase().startsWith('zh');
  return isZh ? zh : en;
}

class InavAboutPage extends StatelessWidget {
  const InavAboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    return Consumer2<MspProvider, InavCapabilitiesProvider>(
      builder: (context, msp, cap, _) {
        final inRange =
            InavCapabilitiesProvider.isInVerifiedRange(msp.fcVersion);
        final entries = cap.all.entries.toList()
          ..sort((a, b) => a.key.compareTo(b.key));
        return ListView(
          children: [
            Text(_aboutText(context, zh: AppText.tr('固件信息', 'Firmware info'), en: 'Firmware information'),
                style: TextStyle(
                    color: glass.onSurface, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            _kv(glass, 'FC', '${msp.fcVariant ?? '-'} ${msp.fcVersion ?? '-'}'),
            _kv(glass, 'Target', msp.target ?? '-'),
            _kv(glass, 'API', msp.apiVersion ?? '-'),
            _kv(glass, 'Board',
                '${msp.boardId ?? '-'} / ${msp.boardVersion ?? '-'}'),
            const SizedBox(height: 8),
            Text(_aboutText(context, zh: AppText.tr('兼容模式', 'Compatibility mode'), en: 'Compatibility mode'),
                style: TextStyle(
                    color: glass.onSurface, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(
              inRange
                  ? _aboutText(
                      context,
                      zh: AppText.ui('已验证范围：9.x 及以上（含 10.x），启用完整功能（含任务控制可写）'),
                      en: 'Verified range: 9.x and above (including 10.x), full features enabled (including writable Mission Control).')
                  : _aboutText(
                      context,
                      zh: AppText.ui('兼容模式：7.x/8.x 等版本，部分功能只读或不可用（以能力协商结果为准；任务控制仅 9.x 及以上可写）。'),
                      en: 'Compatibility mode: versions such as 7.x/8.x have some features read-only or unavailable (subject to capability negotiation; Mission Control is writable only on 9.x and above).'),
              style: TextStyle(
                  color: inRange ? glass.onSurfaceVariant : AppTheme.warningColor,
                  fontSize: AgcType.bodySmall),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(_aboutText(context, zh: AppText.tr('能力协商结果', 'Capability negotiation result'), en: 'Capability negotiation result'),
                    style: TextStyle(
                        color: glass.onSurface, fontWeight: FontWeight.w700)),
                const Spacer(),
                TextButton.icon(
                  onPressed: cap.isLoading ? null : () => cap.refresh(),
                  icon: const Icon(Icons.verified, size: 16),
                  label: Text(_aboutText(context, zh: AppText.tr('重新检测', 'Re-detect'), en: 'Re-detect')),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final e in entries) _capRow(context, glass, e.key, e.value),
            const SizedBox(height: 8),
            Text(_aboutText(context, zh: AppText.tr('提示', 'Notice'), en: 'Tip'),
                style: TextStyle(
                    color: glass.onSurface, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(
              AppText.ui('如果某些页面被隐藏/只读，通常是固件不支持对应 MSP 命令或版本不在验证范围。建议在“能力协商”里查看原因，并在升级固件后重试。'),
              style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
            ),
          ],
        );
      },
    );
  }

  Widget _kv(ColorScheme glass, String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
              width: 90,
              child: Text(k, style: TextStyle(color: glass.onSurfaceVariant))),
          Expanded(child: Text(v, style: TextStyle(color: glass.onSurface))),
        ],
      ),
    );
  }

  Widget _capRow(
      BuildContext context, ColorScheme glass, String id, CapabilityState s) {
    String label;
    Color color;
    switch (s.visibility) {
      case CapabilityVisibility.supported:
        label = _aboutText(context, zh: AppText.tr('支持', 'Supported'), en: 'supported');
        color = AppTheme.successColor;
        break;
      case CapabilityVisibility.readOnly:
        label = _aboutText(context, zh: AppText.tr('只读', 'Read-only'), en: 'readonly');
        color = AppTheme.warningColor;
        break;
      case CapabilityVisibility.hidden:
        label = _aboutText(context, zh: AppText.tr('隐藏', 'Hidden'), en: 'hidden');
        color = AppTheme.errorColor;
        break;
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
              width: 140,
              child: Text(id, style: TextStyle(color: glass.onSurface))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10)),
            child: Text(label, style: TextStyle(color: color, fontSize: AgcType.bodySmall)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              s.reason,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: glass.onSurfaceVariant, fontSize: AgcType.bodySmall),
            ),
          ),
        ],
      ),
    );
  }
}
