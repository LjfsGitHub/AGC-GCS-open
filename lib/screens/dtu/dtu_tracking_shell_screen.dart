import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/dtu_tracking_provider.dart';
import '../../services/connection_service.dart';
import '../../theme/agc_tokens.dart';
import '../../screens/dtu_imei_binding_screen.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../../screens/dtu_remote_assist_screen.dart';
import '../../widgets/dtu/dtu_connection_settings_panel.dart';
import 'dtu_live_map_tab.dart';
import 'dtu_speed_leaderboard_tab.dart';
import 'dtu_speedometer_tab.dart';
import 'dtu_track_history_tab.dart';
import '../../utils/app_text.dart';

/// 4G 追踪紧凑底栏（4 Tab，非全屏，地图保持可见）。
/// [embedded] 为 true 时嵌入右侧菜单面板（横屏），不占地图下半屏。
class DtuTrackingShellScreen extends StatefulWidget {
  final VoidCallback onClose;
  final bool embedded;

  DtuTrackingShellScreen({
    super.key,
    required this.onClose,
    this.embedded = false,
  });

  @override
  State<DtuTrackingShellScreen> createState() => _DtuTrackingShellScreenState();
}

class _DtuTrackingShellScreenState extends State<DtuTrackingShellScreen> {
  int _tabIndex = 0;
  int _leaderboardKey = 0;
  _ShellSubPage _subPage = _ShellSubPage.main;
  _ShellSubPage _remoteAssistBackTarget = _ShellSubPage.main;

  static final _tabs = [
    _TabDef(Icons.my_location, AppText.ui('实时定位')),
    _TabDef(Icons.leaderboard, AppText.ui('极速榜')),
    _TabDef(Icons.speed, AppText.ui('测速仪表')),
    _TabDef(Icons.timeline, AppText.ui('历史轨迹')),
  ];

  DtuTrackingProvider? _tracking;
  bool _sessionStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isLoggedIn = context.watch<AuthProvider>().isLoggedIn;
    if (isLoggedIn && !_sessionStarted) {
      _sessionStarted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !context.read<AuthProvider>().isLoggedIn) {
          _sessionStarted = false;
          return;
        }
        final p = context.read<DtuTrackingProvider>();
        if (!identical(_tracking, p)) {
          _tracking?.removeListener(_onTrackingProviderChanged);
          _tracking = p;
          p.addListener(_onTrackingProviderChanged);
        }
        p.bindTelemetryProvider(context);
        unawaited(p.startSession());
      });
    } else if (!isLoggedIn && _sessionStarted) {
      _sessionStarted = false;
      _tracking?.stopSession();
    }
  }

  @override
  void dispose() {
    _tracking?.removeListener(_onTrackingProviderChanged);
    _tracking?.stopSession();
    super.dispose();
  }

  void _onTrackingProviderChanged() {
    if (!mounted || _tracking == null) return;
    if (!_tracking!.consumeHostRemoteAlert()) return;
    final l10n = AppLocalizations.of(context)!;
    final guestId = _tracking!.hostRemoteGuestId?.toString() ?? '?';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: Text(l10n.dtuRemoteAssistHostWarningTitle),
          content: Text(l10n.dtuRemoteAssistHostWarningMessage(guestId)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l10n.confirm),
            ),
          ],
        ),
      );
    });
  }

  void _openSettings() {
    setState(() => _subPage = _ShellSubPage.settings);
  }

  void _closeSettings() {
    setState(() => _subPage = _ShellSubPage.main);
  }

  void _openImeiBinding() {
    setState(() => _subPage = _ShellSubPage.imeiBinding);
  }

  void _closeImeiBinding() {
    context.read<DtuTrackingProvider>().loadBindings();
    setState(() => _subPage = _ShellSubPage.settings);
  }

  void _openRemoteAssist({bool fromSettings = false}) {
    _remoteAssistBackTarget =
        fromSettings ? _ShellSubPage.settings : _ShellSubPage.main;
    setState(() => _subPage = _ShellSubPage.remoteAssist);
  }

  void _closeRemoteAssist() {
    setState(() => _subPage = _remoteAssistBackTarget);
  }

  void _onRemoteAssistConnected(String displayName, String deviceId) {
    context.read<DtuTrackingProvider>().notifyConnectionUiChanged();
    setState(() => _subPage = _ShellSubPage.settings);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final panelMaxH = MediaQuery.sizeOf(context).height * 0.42;

    final body = switch (_subPage) {
      _ShellSubPage.main => _buildTabBody(),
      _ShellSubPage.settings => DtuConnectionSettingsPanel(
          compact: true,
          onConnected: _closeSettings,
          onManageImei: _openImeiBinding,
          onOpenRemoteAssist: () => _openRemoteAssist(fromSettings: true),
        ),
      _ShellSubPage.imeiBinding => DtuImeiBindingScreen(
          embedded: true,
          onBack: _closeImeiBinding,
        ),
      _ShellSubPage.remoteAssist => Consumer<DtuTrackingProvider>(
          builder: (context, p, _) => DtuRemoteAssistScreen(
            embedded: true,
            initialHostImei: p.selectedImei,
            onBack: _closeRemoteAssist,
            onRemoteConnected: _onRemoteAssistConnected,
          ),
        ),
    };

    final shellColumn = Column(
      children: [
        switch (_subPage) {
          _ShellSubPage.main => _CompactHeader(
              onClose: widget.onClose,
              onSettings: _openSettings,
              onRemoteAssist: () => _openRemoteAssist(fromSettings: false),
              embedded: widget.embedded,
            ),
          _ShellSubPage.settings => _SettingsHeader(
              title: AppText.tr('4G 连接设置', '4G connection settings'),
              onBack: _closeSettings,
            ),
          _ShellSubPage.imeiBinding => _SettingsHeader(
              title: AppText.tr('IMEI 绑定管理', 'IMEI binding management'),
              onBack: _closeImeiBinding,
            ),
          _ShellSubPage.remoteAssist => _SettingsHeader(
              title: AppText.tr('远程协助', 'Remote assistance'),
              onBack: _closeRemoteAssist,
            ),
        },
        if (_subPage == _ShellSubPage.main)
          _RemoteBridgeHintBanner(onOpenSettings: _openSettings),
        Expanded(child: body),
        if (_subPage == _ShellSubPage.main)
          _CompactBottomNav(
            tabs: _tabs,
            selectedIndex: _tabIndex,
            bottomInset: bottomInset,
            onSelected: (i) {
              if (_tabIndex == i) return;
              setState(() {
                _tabIndex = i;
                if (i == 1) _leaderboardKey++;
              });
            },
          ),
      ],
    );

    final shell = Material(
      color: widget.embedded
          ? Colors.transparent
          : Theme.of(context).colorScheme.surface,
      elevation: widget.embedded ? 0 : 12,
      borderRadius: widget.embedded
          ? BorderRadius.zero
          : const BorderRadius.vertical(top: Radius.circular(12)),
      clipBehavior: Clip.antiAlias,
      child: widget.embedded
          ? shellColumn
          : ConstrainedBox(
              constraints: BoxConstraints(maxHeight: panelMaxH),
              child: shellColumn,
            ),
    );

    if (widget.embedded) return shell;
    return Align(
      alignment: Alignment.bottomCenter,
      child: shell,
    );
  }

  Widget _buildTabBody() {
    switch (_tabIndex) {
      case 0:
        return const Column(
          children: [
            DtuHostRemoteWarningBanner(),
            Expanded(child: DtuLiveMapTab()),
          ],
        );
      case 1:
        return DtuSpeedLeaderboardTab(
          key: ValueKey('leaderboard-$_leaderboardKey'),
          compact: true,
        );
      case 2:
        return const DtuSpeedometerTab(compact: true);
      case 3:
        return const DtuTrackHistoryTab(compact: true);
      default:
        return const SizedBox.shrink();
    }
  }
}

enum _ShellSubPage { main, settings, imeiBinding, remoteAssist }

/// 远程协助控制端：提示串口桥接入口（Windows）。
class _RemoteBridgeHintBanner extends StatelessWidget {
  final VoidCallback onOpenSettings;

  const _RemoteBridgeHintBanner({required this.onOpenSettings});

  @override
  Widget build(BuildContext context) {
    if (!Platform.isWindows) return const SizedBox.shrink();
    return Consumer<DtuTrackingProvider>(
      builder: (context, p, _) {
        if (!p.isRemoteControlActive) return const SizedBox.shrink();
        final l10n = AppLocalizations.of(context)!;
        return Material(
          color: Colors.blue.shade900.withValues(alpha: 0.85),
          child: InkWell(
            onTap: onOpenSettings,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              child: Row(
                children: [
                  const Icon(Icons.settings_input_component,
                      color: Colors.white, size: 16),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      l10n.dtu4gSerialBridgeTitle,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: AgcType.micro,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    l10n.settings,
                    style: const TextStyle(color: Colors.white70, fontSize: AgcType.micro),
                  ),
                  const Icon(Icons.chevron_right,
                      color: Colors.white70, size: 16),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TabDef {
  final IconData icon;
  final String label;
  const _TabDef(this.icon, this.label);
}

class _CompactHeader extends StatelessWidget {
  final VoidCallback onClose;
  final VoidCallback onSettings;
  final VoidCallback onRemoteAssist;
  final bool embedded;

  const _CompactHeader({
    required this.onClose,
    required this.onSettings,
    required this.onRemoteAssist,
    this.embedded = false,
  });

  @override
  Widget build(BuildContext context) {
    return Consumer2<DtuTrackingProvider, AuthProvider>(
      builder: (context, p, auth, _) {
        final cs = ConnectionService();
        final remoteControl = p.isRemoteControlActive;
        final binding = p.selectedBinding;
        final online =
            binding != null && binding.dtuOnline && !binding.dtuStale;
        final title = remoteControl
            ? (cs.dtuCloudAssistImei ?? p.selectedImei ?? AppText.ui('远程设备'))
            : (p.deviceDisplayName.isNotEmpty
                ? p.deviceDisplayName
                : (p.selectedImei ?? AppText.ui('未选择设备')));
        final remoteId = auth.userId?.toString() ?? '-';

        return Container(
          padding: const EdgeInsets.fromLTRB(6, 4, 4, 2),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: Theme.of(context).dividerColor.withValues(alpha: 0.35),
              ),
            ),
          ),
          child: Row(
            children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                icon: Icon(embedded ? Icons.arrow_back : Icons.close, size: 18),
                onPressed: onClose,
              ),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: AgcType.bodySmall,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (remoteControl) ...[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade700,
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Text(
                    AppLocalizations.of(context)!.dtuRemoteOnline,
                    style: const TextStyle(color: Colors.white, fontSize: 9),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  AppLocalizations.of(context)!.dtuRemoteIdLabel(remoteId),
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ] else
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: online
                        ? AgcStatus.success
                        : AgcSpaceColors.textTertiary,
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Text(
                    online ? '在线' : AppText.ui('离线'),
                    style: const TextStyle(color: Colors.white, fontSize: 9),
                  ),
                ),
              if (remoteControl)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 28, minHeight: 28),
                  icon: const Icon(Icons.link_off,
                      size: 17, color: AgcStatus.warning),
                  tooltip: AppLocalizations.of(context)!
                      .dtuRemoteAssistDisconnectRemote,
                  onPressed: () async {
                    final l10n = AppLocalizations.of(context)!;
                    await cs.disconnectDtuCloudAssist();
                    p.notifyConnectionUiChanged();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                            content: Text(l10n.dtuRemoteAssistDisconnected)),
                      );
                    }
                  },
                ),
              IconButton(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                icon: const Icon(Icons.screen_share_outlined, size: 17),
                tooltip: AppText.tr('远程协助', 'Remote assistance'),
                onPressed: onRemoteAssist,
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                icon: const Icon(Icons.settings, size: 17),
                tooltip: AppText.tr('4G 连接设置', '4G connection settings'),
                onPressed: onSettings,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SettingsHeader extends StatelessWidget {
  final String title;
  final VoidCallback onBack;

  const _SettingsHeader({
    required this.title,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 4, 4, 2),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: 0.35),
          ),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            icon: const Icon(Icons.arrow_back, size: 18),
            onPressed: onBack,
          ),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: AgcType.bodySmall,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// 被控端：远程方已连接时的醒目提示条。
class DtuHostRemoteWarningBanner extends StatelessWidget {
  const DtuHostRemoteWarningBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<DtuTrackingProvider>(
      builder: (context, p, _) {
        if (!p.hostRemoteBannerVisible ||
            !p.hostRemoteActive ||
            p.isRemoteControlActive) {
          return const SizedBox.shrink();
        }
        final l10n = AppLocalizations.of(context)!;
        final guestId = p.hostRemoteGuestId?.toString() ?? '?';
        return Material(
          color: Colors.orange.shade800,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.warning_amber_rounded,
                    color: Colors.white, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    l10n.dtuRemoteAssistHostWarningBanner(guestId),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: AgcType.micro,
                      height: 1.25,
                    ),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () async {
                    try {
                      await p.revokeHostRemoteSession();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content:
                                Text(l10n.dtuRemoteAssistRevokeRemoteSession),
                          ),
                        );
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(e.toString())),
                        );
                      }
                    }
                  },
                  child: Text(
                    l10n.dtuRemoteAssistRevokeRemoteSession,
                    style: const TextStyle(color: Colors.white, fontSize: AgcType.micro),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 24, minHeight: 24),
                  icon: const Icon(Icons.close, color: Colors.white, size: 16),
                  onPressed: p.dismissHostRemoteBanner,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CompactBottomNav extends StatelessWidget {
  final List<_TabDef> tabs;
  final int selectedIndex;
  final double bottomInset;
  final ValueChanged<int> onSelected;

  const _CompactBottomNav({
    required this.tabs,
    required this.selectedIndex,
    required this.bottomInset,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Container(
      padding: EdgeInsets.only(bottom: bottomInset > 0 ? bottomInset : 4),
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest
            .withValues(alpha: 0.5),
        border: Border(
          top: BorderSide(
            color: Theme.of(context).dividerColor.withValues(alpha: 0.35),
          ),
        ),
      ),
      child: Row(
        children: List.generate(tabs.length, (i) {
          final t = tabs[i];
          final selected = i == selectedIndex;
          return Expanded(
            child: InkWell(
              onTap: () => onSelected(i),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      t.icon,
                      size: 20,
                      color: selected ? primary : Colors.grey.shade600,
                    ),
                    const SizedBox(height: 1),
                    Text(
                      t.label,
                      style: TextStyle(
                        fontSize: 9,
                        color: selected ? primary : Colors.grey.shade700,
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.normal,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}
