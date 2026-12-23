import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

import '../../../config/app_theme.dart';
import '../../../theme/agc_tokens.dart';
import '../../../services/connection_service.dart'; // ProtocolType

/// BF 配置器占位页：各 Tab 尚未按 betaflight-configurator 源码移植时的统一占位。
///
/// 参考源码路径（下载到 D 盘后）：D:\betaflight-configurator
/// - MSP 相关：src/main/msp、src/bf/msp 等
/// - 各 Tab 对应：Setup / Ports / Configuration / Receiver / Modes / PID / CLI
class BfPlaceholderPage extends StatelessWidget {
  final String tabId;

  const BfPlaceholderPage({super.key, required this.tabId});

  @override
  Widget build(BuildContext context) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final cs = ConnectionService();
    final isMsp = cs.isConnected && cs.detectedProtocol == ProtocolType.msp;

    final tabTitles = <String, String>{
      'setup': l10n.bfTabSetup,
      'ports': l10n.bfTabPorts,
      'configuration': l10n.bfTabConfiguration,
      'receiver': l10n.bfTabReceiver,
      'modes': l10n.bfTabModes,
      'pid': l10n.bfTabPidTuning,
      'cli': l10n.bfTabCli,
    };
    final title = tabTitles[tabId] ?? tabId;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: glass.onSurface,
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: glass.surface.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                  border: Border.all(
                      color: glass.outlineVariant.withValues(alpha: 0.5)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isMsp
                          ? l10n.bfPlaceholderMspBody
                          : l10n.bfPlaceholderNotMspBody,
                      style: TextStyle(
                          color: glass.onSurfaceVariant,
                          fontSize: 13,
                          height: 1.4),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      l10n.bfPlaceholderRefNote,
                      style: TextStyle(
                          color: glass.onSurfaceVariant.withValues(alpha: 0.9),
                          fontSize: AgcType.bodySmall,
                          height: 1.35),
                    ),
                    if (tabId == 'cli') ...[
                      const SizedBox(height: 12),
                      Text(
                        l10n.bfPlaceholderCliNote,
                        style: TextStyle(
                            color: glass.onSurfaceVariant,
                            fontSize: AgcType.bodySmall,
                            height: 1.35),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),
              OutlinedButton.icon(
                onPressed: () {},
                icon: const Icon(Icons.code, size: 18),
                label: Text(l10n.bfPlaceholderRefButtonLabel),
                style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.accentColor),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
