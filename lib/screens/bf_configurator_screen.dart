import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_theme.dart';
import '../providers/msp_provider.dart';
import '../widgets/agc/agc.dart';
import 'bf/pages/bf_placeholder_page.dart';
import '../theme/agc_tokens.dart';

/// Betaflight 配置器主界面（方案二：MSP 接入，参考 BF 源码移植）。
///
/// 入口：飞控设置路由在检测到 MSP 且 fcVariant 为 "BTFL" 时进入本页。
/// 参考源码：D:\betaflight-configurator（请自行下载或从 GitHub 克隆到 D 盘）。
class BfConfiguratorScreen extends StatefulWidget {
  final VoidCallback? onBack;

  const BfConfiguratorScreen({super.key, this.onBack});

  @override
  State<BfConfiguratorScreen> createState() => _BfConfiguratorScreenState();
}

class _BfConfiguratorScreenState extends State<BfConfiguratorScreen> {
  int _selectedIndex = 0;
  late final MspProvider _mspProvider = MspProvider();

  List<_BfTab> _tabs(AppLocalizations l10n) => [
        _BfTab(
            id: 'setup',
            icon: Icons.settings_input_component,
            title: l10n.bfTabSetup),
        _BfTab(id: 'ports', icon: Icons.usb, title: l10n.bfTabPorts),
        _BfTab(
            id: 'configuration',
            icon: Icons.settings,
            title: l10n.bfTabConfiguration),
        _BfTab(id: 'receiver', icon: Icons.sensors, title: l10n.bfTabReceiver),
        _BfTab(id: 'modes', icon: Icons.layers, title: l10n.bfTabModes),
        _BfTab(id: 'pid', icon: Icons.tune, title: l10n.bfTabPidTuning),
        _BfTab(id: 'cli', icon: Icons.terminal, title: l10n.bfTabCli),
      ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _mspProvider.refreshBasicInfo();
    });
  }

  @override
  void dispose() {
    _mspProvider.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme glass = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final tabs = _tabs(l10n);
    final currentTab = tabs[_selectedIndex.clamp(0, tabs.length - 1)];

    return ChangeNotifierProvider<MspProvider>.value(
      value: _mspProvider,
      child: AgcFlatContainer(
        borderRadius: BorderRadius.zero,
        backgroundColor:
            Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.92),
        child: SafeArea(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              elevation: 0,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => widget.onBack?.call(),
              ),
              title: Row(
                children: [
                  Text('Betaflight',
                      style: TextStyle(
                          color: glass.onSurface,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(width: 8),
                  Consumer<MspProvider>(
                    builder: (_, msp, __) => Text(
                      msp.fcVersion != null
                          ? '${msp.fcVariant ?? ''} ${msp.fcVersion}'
                          : '',
                      style:
                          TextStyle(color: glass.onSurfaceVariant, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
            body: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                NavigationRail(
                  selectedIndex: _selectedIndex,
                  onDestinationSelected: (i) =>
                      setState(() => _selectedIndex = i),
                  labelType: NavigationRailLabelType.all,
                  destinations: tabs
                      .map((t) => NavigationRailDestination(
                            icon: Icon(t.icon, color: glass.onSurfaceVariant),
                            selectedIcon:
                                Icon(t.icon, color: AppTheme.accentColor),
                            label: Text(t.title,
                                style: TextStyle(
                                    fontSize: AgcType.bodySmall, color: glass.onSurfaceVariant)),
                          ))
                      .toList(),
                ),
                Expanded(
                  child: BfPlaceholderPage(tabId: currentTab.id),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BfTab {
  final String id;
  final IconData icon;
  final String title;
  const _BfTab({required this.id, required this.icon, required this.title});
}
