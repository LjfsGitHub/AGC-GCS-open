import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

import '../config/app_breakpoints.dart';
import '../config/app_theme.dart';
import '../models/dtu_connect_mode.dart';
import '../providers/auth_provider.dart';
import '../services/connection_service.dart';
import '../services/dtu_cloud_api_service.dart';
import '../services/dtu_gps_track_overlay.dart';
import '../services/storage_service.dart';
import '../theme/agc_tokens.dart';
import '../utils/dtu_cloud_error_localization.dart';
import '../utils/dtu_link_health.dart';
import '../widgets/dtu/dtu_serial_bridge_panel.dart';
import '../widgets/dtu_module_config_panel.dart';
import '../widgets/agc/agc.dart';
import 'dtu_imei_binding_screen.dart';
import 'dtu_remote_assist_screen.dart';
import '../utils/app_text.dart';

/// 4G 数传 / 定位器（主菜单入口）。
class Dtu4gSettingsScreen extends StatefulWidget {
  final VoidCallback? onBack;

  /// 遥测 HUD 侧栏等窄容器：仅渲染设置正文，无 [AgcPageScaffold] 顶栏。
  final bool contentOnly;

  const Dtu4gSettingsScreen({
    super.key,
    this.onBack,
    this.contentOnly = false,
  });

  @override
  State<Dtu4gSettingsScreen> createState() => _Dtu4gSettingsScreenState();
}

class _Dtu4gSettingsScreenState extends State<Dtu4gSettingsScreen> {
  final ConnectionService _connectionService = ConnectionService();
  final DtuCloudApiService _dtuApi = DtuCloudApiService();
  final StorageService _storageService = StorageService();

  List<DtuImeiBinding> _bindings = [];
  String? _selectedImei;
  DtuCloudConnectMode _connectMode = DtuCloudConnectMode.telemetry;
  bool _loadingBindings = false;
  String? _bindingsError;
  bool _connecting = false;
  bool _disconnecting = false;
  bool _showBindingScreen = false;
  bool _showRemoteAssistScreen = false;

  DateTime _trackFrom = DateTime.now().subtract(const Duration(hours: 24));
  DateTime _trackTo = DateTime.now();
  List<DtuTrackPoint> _trackPoints = [];
  bool _trackLoading = false;
  String? _trackError;

  @override
  void initState() {
    super.initState();
    _dtuApi.init();
    final saved = _storageService.loadDtuCloudSettings();
    _selectedImei = (saved['imei'] as String?)?.trim();
    if ((_selectedImei ?? '').length != 15) _selectedImei = null;
    _connectMode = DtuCloudConnectModeStorage.fromStorage(
      saved['mode'] as String?,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_loadBindings());
    });
  }

  @override
  void dispose() {
    super.dispose();
  }

  String _formatBindingError(Object e) {
    return localizeDtuCloudError(AppLocalizations.of(context)!, e);
  }

  Future<void> _loadBindings() async {
    if (_loadingBindings) return;
    final auth = context.read<AuthProvider>();
    if (!auth.isLoggedIn) {
      if (mounted) {
        setState(() {
          _bindings = [];
          _selectedImei = null;
        });
      }
      return;
    }
    setState(() {
      _loadingBindings = true;
      _bindingsError = null;
    });
    try {
      final list = await _dtuApi.listBindings();
      String? selected = _selectedImei;
      if (selected == null || !list.any((b) => b.imei == selected)) {
        if (list.isNotEmpty) {
          selected = list.first.imei;
        } else {
          selected = null;
        }
      }
      if (mounted) {
        setState(() {
          _bindings = list;
          _selectedImei = selected;
          _loadingBindings = false;
          _bindingsError = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loadingBindings = false;
          _bindingsError = _formatBindingError(e);
        });
      }
    }
  }

  bool get _isDtuConnected {
    if (_connectMode == DtuCloudConnectMode.locatorOnly) {
      return _connectionService.isDtuLocatorActive;
    }
    return _connectionService.isConnected &&
        _connectionService.currentType == ConnectionType.dtuCloud;
  }

  DtuImeiBinding? get _selectedBinding {
    final imei = _selectedImei;
    if (imei == null) return null;
    for (final b in _bindings) {
      if (b.imei == imei) return b;
    }
    return null;
  }

  String _connectionTypeLabel(AppLocalizations l10n, ConnectionType type) {
    switch (type) {
      case ConnectionType.bluetooth:
        return l10n.bluetooth;
      case ConnectionType.tcp:
        return l10n.tcpConnectionTitle;
      case ConnectionType.udp:
        return l10n.udpConnectionTitle;
      case ConnectionType.usb:
        return l10n.usbConnectionShort;
      case ConnectionType.dtuCloud:
        return l10n.dtuCloudConnectionTitle;
      case ConnectionType.dtuLocator:
        return l10n.dtu4gModeLocatorOnly;
      case ConnectionType.mavlinkRemote:
        return 'MAVLink';
      case ConnectionType.none:
        return l10n.notConnected;
    }
  }

  Future<bool> _confirmSwitchFromExistingLink() async {
    if (_connectMode == DtuCloudConnectMode.locatorOnly) return true;

    final l10n = AppLocalizations.of(context)!;
    final cs = _connectionService;
    final active = cs.isConnected || cs.status == ConnectionStatus.connecting;
    if (!active) return true;

    final current = cs.currentType;
    if (current == ConnectionType.dtuCloud ||
        current == ConnectionType.dtuLocator ||
        current == ConnectionType.none) {
      return true;
    }

    final linkName = _connectionTypeLabel(l10n, current);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.dtu4gSwitchConnectionTitle),
        content: Text(l10n.dtu4gSwitchConnectionMessage(linkName)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<bool> _confirmReplaceAgcSession() async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.dtu4gAgcSessionInUseTitle),
        content: Text(l10n.dtu4gAgcSessionInUseMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.dtu4gAgcSessionReplace),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _connect() async {
    final l10n = AppLocalizations.of(context)!;
    final imei = _selectedImei;
    if (imei == null || imei.length != 15) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.dtuCloudNoBinding)),
      );
      return;
    }
    if (!await _confirmSwitchFromExistingLink()) return;

    var replaceExisting = false;
    if (_connectMode == DtuCloudConnectMode.telemetry && !_isDtuConnected) {
      try {
        final st = await _dtuApi.getStatus(imei);
        if (st.agcOnline) {
          if (!mounted) return;
          if (!await _confirmReplaceAgcSession()) return;
          replaceExisting = true;
        }
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() => _connecting = true);
    try {
      var ok = await _connectionService.connectDtuCloud(
        imei,
        mode: _connectMode,
        replaceExistingAgc: replaceExisting,
      );
      if (!ok &&
          !replaceExisting &&
          _connectionService.lastDtuCloudConnectErrorCode ==
              ConnectionService.dtuCloudErrorImeiInUse) {
        if (!mounted) return;
        if (await _confirmReplaceAgcSession()) {
          ok = await _connectionService.connectDtuCloud(
            imei,
            mode: _connectMode,
            replaceExistingAgc: true,
          );
        }
      }
      if (!mounted) return;
      final inUse = !ok &&
          _connectionService.lastDtuCloudConnectErrorCode ==
              ConnectionService.dtuCloudErrorImeiInUse;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? l10n.dtuCloudConnectionSuccess
                : (inUse
                    ? l10n.dtu4gAgcSessionInUse
                    : l10n.dtuCloudConnectionFailed),
          ),
        ),
      );
      if (ok) {
        final binding = _selectedBinding;
        final alias = binding?.alias.trim() ?? '';
        final displayName = alias.isNotEmpty
            ? alias
            : '${l10n.dtuCloudConnectionTitle} · ${imei.substring(imei.length - 4)}';
        await _storageService.addPreviouslyConnectedDevice(
          displayName,
          'DTU:$imei',
        );
        widget.onBack?.call();
      }
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  Future<void> _disconnect() async {
    setState(() => _disconnecting = true);
    try {
      if (_connectMode == DtuCloudConnectMode.locatorOnly) {
        await _connectionService.disconnectDtuLocator();
      } else {
        await _connectionService.disconnect();
      }
    } finally {
      if (mounted) setState(() => _disconnecting = false);
    }
  }

  Future<void> _queryTrack() async {
    final l10n = AppLocalizations.of(context)!;
    final imei = _selectedImei;
    if (imei == null || imei.length != 15) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.dtuModuleSelectImeiFirst)),
      );
      return;
    }
    setState(() {
      _trackLoading = true;
      _trackError = null;
    });
    try {
      final points = await _dtuApi.getTrack(
        imei,
        from: _trackFrom,
        to: _trackTo,
        orderAsc: true,
      );
      if (!mounted) return;
      setState(() {
        _trackPoints = points;
        _trackLoading = false;
      });
      if (points.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.dtu4gTrackEmpty)),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _trackLoading = false;
        _trackError = localizeDtuCloudError(l10n, e);
      });
    }
  }

  void _showTrackOnMainMap() {
    final l10n = AppLocalizations.of(context)!;
    final imei = _selectedImei;
    if (imei == null || _trackPoints.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.dtu4gTrackEmpty)),
      );
      return;
    }
    DtuGpsTrackOverlayController.instance.setTrack(imei, _trackPoints);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.dtu4gTrackShownOnMap)),
    );
    widget.onBack?.call();
  }

  Future<void> _pickTrackFrom() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _trackFrom,
      firstDate: DateTime.now().subtract(const Duration(days: 90)),
      lastDate: _trackTo,
    );
    if (picked == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_trackFrom),
    );
    if (time == null || !mounted) return;
    setState(() {
      _trackFrom = DateTime(
        picked.year,
        picked.month,
        picked.day,
        time.hour,
        time.minute,
      );
    });
  }

  Future<void> _pickTrackTo() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _trackTo,
      firstDate: _trackFrom,
      lastDate: DateTime.now(),
    );
    if (picked == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_trackTo),
    );
    if (time == null || !mounted) return;
    setState(() {
      _trackTo = DateTime(
        picked.year,
        picked.month,
        picked.day,
        time.hour,
        time.minute,
      );
    });
  }

  InputDecoration _fieldDecoration(String label) {
    final scheme = Theme.of(context).colorScheme;
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(
        color: scheme.onSurfaceVariant,
        fontSize: AgcType.caption,
      ),
      filled: true,
      fillColor: scheme.surfaceContainerLow,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AgcSpacing.md,
        vertical: AgcSpacing.md,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AgcRadius.md),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AgcRadius.md),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AgcRadius.md),
        borderSide: BorderSide(color: scheme.primary),
      ),
    );
  }

  TextStyle _dropdownItemStyle(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return TextStyle(
      color: scheme.onSurface,
      fontSize: AgcType.body,
    );
  }

  String _imeiDropdownLabel(DtuImeiBinding b, AppLocalizations l10n) {
    return '${b.displayName} · ${DtuLinkHealth.fromBinding(dtuOnline: b.dtuOnline, dtuStale: b.dtuStale).label(l10n)}';
  }

  void _openBindingScreen() {
    if (widget.contentOnly) {
      Navigator.of(context)
          .push<void>(
        MaterialPageRoute<void>(
          builder: (_) => DtuImeiBindingScreen(
            onBack: () => Navigator.of(context).pop(),
          ),
        ),
      )
          .then((_) {
        if (mounted) _loadBindings();
      });
      return;
    }
    setState(() => _showBindingScreen = true);
  }

  void _openRemoteAssistScreen() {
    if (widget.contentOnly) {
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => DtuRemoteAssistScreen(
            onBack: () => Navigator.of(context).pop(),
            initialMode: RemoteAssistMode.dtu4g,
          ),
        ),
      );
      return;
    }
    setState(() => _showRemoteAssistScreen = true);
  }

  Widget _buildSettingsBody(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final auth = context.watch<AuthProvider>();
    final embedded = widget.onBack != null || widget.contentOnly;
    final hPad =
        widget.contentOnly ? 4.0 : (embedded ? AgcSpacing.sm : AgcSpacing.lg);
    final wide = !widget.contentOnly &&
        (AppBreakpoints.isTablet(context) || AppBreakpoints.isDesktop(context));
    final maxWidth = embedded
        ? double.infinity
        : (AppBreakpoints.isDesktop(context) ? 1200.0 : 720.0);

    Widget? moduleSection;
    if (_selectedImei != null && _selectedImei!.length == 15) {
      moduleSection = AgcSettingsSection(
        title: _localText(zh: AppText.tr('模块状态', 'Module status'), en: 'Module status'),
        accentColor: AgcPalette.mission,
        children: [
          DtuModuleConfigPanel(
            key: ValueKey(_selectedImei),
            imei: _selectedImei!,
            binding: _selectedBinding,
            bareLayout: true,
          ),
        ],
      );
    }

    final connectionSection = _buildConnectionSection(context, l10n);
    final serialBridgeSection =
        Platform.isWindows ? _buildSerialBridgeSection(context) : null;
    final trackSection = _buildTrackSection(context, l10n);

    final List<Widget> loggedInChildren;
    if (wide && serialBridgeSection != null) {
      loggedInChildren = [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: connectionSection),
            const SizedBox(width: AgcSpacing.md),
            Expanded(child: serialBridgeSection),
          ],
        ),
        if (moduleSection != null) ...[
          const SizedBox(height: AgcSpacing.md),
          moduleSection,
        ],
        const SizedBox(height: AgcSpacing.md),
        trackSection,
      ];
    } else {
      loggedInChildren = [
        connectionSection,
        if (serialBridgeSection != null) ...[
          const SizedBox(height: AgcSpacing.md),
          serialBridgeSection,
        ],
        if (moduleSection != null) ...[
          const SizedBox(height: AgcSpacing.md),
          moduleSection,
        ],
        const SizedBox(height: AgcSpacing.md),
        trackSection,
      ];
    }

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            hPad,
            widget.contentOnly ? 4 : AgcSpacing.md,
            hPad,
            widget.contentOnly ? 8 : AgcSpacing.xxl,
          ),
          children: [
            if (!auth.isLoggedIn)
              AgcFlatPanel(
                radius: AgcRadius.lg,
                child: Padding(
                  padding: const EdgeInsets.all(AgcSpacing.lg),
                  child: Text(
                    l10n.dtuCloudLoginRequired,
                    style: TextStyle(
                      color: AgcSurface.textSecondary(context),
                      fontSize: AgcType.body,
                      height: 1.4,
                    ),
                  ),
                ),
              )
            else
              ...loggedInChildren,
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_showBindingScreen && !widget.contentOnly) {
      return DtuImeiBindingScreen(
        onBack: () async {
          setState(() => _showBindingScreen = false);
          await _loadBindings();
        },
      );
    }
    if (_showRemoteAssistScreen && !widget.contentOnly) {
      return DtuRemoteAssistScreen(
        onBack: () => setState(() => _showRemoteAssistScreen = false),
        initialMode: RemoteAssistMode.dtu4g,
      );
    }

    final body = _buildSettingsBody(context);
    if (widget.contentOnly) {
      return body;
    }

    final l10n = AppLocalizations.of(context)!;
    final embedded = widget.onBack != null;

    return AgcPageScaffold(
      title: l10n.dtu4gSettingsTitle,
      onBack: widget.onBack,
      embedded: embedded,
      accentColor: AgcPalette.mission,
      body: body,
    );
  }

  String _localText({required String zh, required String en}) {
    return Localizations.localeOf(context)
            .languageCode
            .toLowerCase()
            .startsWith('zh')
        ? zh
        : en;
  }

  Widget _buildConnectionSection(BuildContext context, AppLocalizations l10n) {
    final connected = _isDtuConnected;
    final modeLabel = _connectMode == DtuCloudConnectMode.locatorOnly
        ? l10n.dtu4gModeLocatorOnly
        : l10n.dtu4gModeTelemetry;

    return AgcSettingsSection(
      title: l10n.dtu4gConnectionSection,
      accentColor: AgcPalette.mission,
      subtitle: connected ? l10n.dtu4gConnectedSummary(modeLabel) : null,
      children: [
        if (_loadingBindings)
          const Padding(
            padding: EdgeInsets.all(AgcSpacing.lg),
            child: LinearProgressIndicator(minHeight: 2),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AgcSpacing.lg,
              AgcSpacing.sm,
              AgcSpacing.lg,
              AgcSpacing.sm,
            ),
            child: DropdownButtonFormField<String>(
              value: _bindings.any((b) => b.imei == _selectedImei)
                  ? _selectedImei
                  : null,
              isExpanded: true,
              decoration: _fieldDecoration(l10n.dtuCloudSelectImei),
              dropdownColor: AppTheme.dropdownMenuBackground(context),
              iconEnabledColor: Theme.of(context).colorScheme.onSurfaceVariant,
              style: _dropdownItemStyle(context),
              selectedItemBuilder: (context) => _bindings
                  .map(
                    (b) => Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        _imeiDropdownLabel(b, l10n),
                        overflow: TextOverflow.ellipsis,
                        style: _dropdownItemStyle(context),
                      ),
                    ),
                  )
                  .toList(),
              items: _bindings
                  .map(
                    (b) => DropdownMenuItem(
                      value: b.imei,
                      child: Text(
                        _imeiDropdownLabel(b, l10n),
                        overflow: TextOverflow.ellipsis,
                        style: _dropdownItemStyle(context),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: _bindings.isEmpty
                  ? null
                  : (v) => setState(() => _selectedImei = v),
            ),
          ),
        if (_bindingsError != null && !_loadingBindings)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AgcSpacing.lg,
              0,
              AgcSpacing.lg,
              AgcSpacing.sm,
            ),
            child: Text(
              _bindingsError!,
              style: TextStyle(
                color: AgcSpaceColors.warningAmber.withValues(alpha: 0.95),
                fontSize: AgcType.caption,
              ),
            ),
          ),
        if (_bindings.isEmpty && !_loadingBindings && _bindingsError == null)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AgcSpacing.lg,
              0,
              AgcSpacing.lg,
              AgcSpacing.sm,
            ),
            child: Text(
              l10n.dtuCloudNoBinding,
              style: TextStyle(
                color: AgcSurface.textSecondary(context),
                fontSize: AgcType.body,
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AgcSpacing.lg,
            AgcSpacing.sm,
            AgcSpacing.lg,
            AgcSpacing.sm,
          ),
          child: IgnorePointer(
            ignoring: connected,
            child: Opacity(
              opacity: connected ? 0.55 : 1,
              child: AgcSegmentedControl<DtuCloudConnectMode>(
                accentColor: AgcPalette.mission,
                selected: _connectMode,
                onChanged: (mode) => setState(() => _connectMode = mode),
                segments: [
                  AgcSegment(
                    value: DtuCloudConnectMode.telemetry,
                    label: l10n.dtu4gModeTelemetry,
                    icon: Icons.swap_horiz,
                  ),
                  AgcSegment(
                    value: DtuCloudConnectMode.locatorOnly,
                    label: l10n.dtu4gModeLocatorOnly,
                    icon: Icons.location_on_outlined,
                  ),
                ],
              ),
            ),
          ),
        ),
        AgcSettingsTile(
          title: l10n.dtuCloudManageImei,
          icon: Icons.sim_card_outlined,
          accentColor: AgcPalette.mission,
          trailing: const Icon(Icons.chevron_right),
          onTap: _openBindingScreen,
        ),
        AgcSettingsTile(
          title: l10n.dtuRemoteAssistOpenFrom4g,
          icon: Icons.screen_share_outlined,
          accentColor: AgcPalette.mission,
          trailing: const Icon(Icons.chevron_right),
          onTap: _openRemoteAssistScreen,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AgcSpacing.lg,
            AgcSpacing.sm,
            AgcSpacing.lg,
            AgcSpacing.lg,
          ),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: connected
                    ? AgcSpaceColors.dangerRed.withValues(alpha: 0.18)
                    : AgcSpaceColors.electricBlue.withValues(alpha: 0.22),
                foregroundColor:
                    connected ? AgcSpaceColors.dangerRed : AgcSpaceColors.cyan,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: connected
                  ? (_disconnecting ? null : _disconnect)
                  : (_connecting ? null : _connect),
              child: Text(
                connected
                    ? (_disconnecting ? l10n.disconnecting : l10n.disconnect)
                    : (_connecting ? l10n.connecting : l10n.connect),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSerialBridgeSection(BuildContext context) {
    return AgcSettingsSection(
      title: _localText(zh: AppText.tr('串口桥接', 'Serial bridge'), en: 'Serial bridge'),
      accentColor: AgcPalette.connection,
      subtitle: _localText(
        zh: AppText.ui('Windows 虚拟 COM 透传至地面站'),
        en: 'Windows virtual COM passthrough',
      ),
      children: const [
        DtuSerialBridgePanel(bareLayout: true),
      ],
    );
  }

  Widget _buildTrackSection(BuildContext context, AppLocalizations l10n) {
    return AgcSettingsSection(
      title: l10n.dtu4gTrackHistory,
      accentColor: AgcPalette.data,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AgcSpacing.lg,
            AgcSpacing.md,
            AgcSpacing.lg,
            AgcSpacing.sm,
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 480;
              final fromBtn = OutlinedButton(
                onPressed: _pickTrackFrom,
                child: Text(l10n.dtu4gTrackFrom),
              );
              final toBtn = OutlinedButton(
                onPressed: _pickTrackTo,
                child: Text(l10n.dtu4gTrackTo),
              );
              if (wide) {
                return Row(
                  children: [
                    Expanded(child: fromBtn),
                    const SizedBox(width: AgcSpacing.sm),
                    Expanded(child: toBtn),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  fromBtn,
                  const SizedBox(height: AgcSpacing.sm),
                  toBtn,
                ],
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AgcSpacing.lg,
            0,
            AgcSpacing.lg,
            AgcSpacing.sm,
          ),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor:
                    AgcSpaceColors.electricBlue.withValues(alpha: 0.18),
                foregroundColor: AgcSpaceColors.cyan,
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              onPressed: _trackLoading ? null : _queryTrack,
              icon: _trackLoading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.timeline, size: 18),
              label: Text(l10n.dtu4gTrackQuery),
            ),
          ),
        ),
        if (_trackError != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AgcSpacing.lg,
              0,
              AgcSpacing.lg,
              AgcSpacing.sm,
            ),
            child: Text(
              _trackError!,
              style: const TextStyle(
                color: AgcSpaceColors.dangerRed,
                fontSize: AgcType.caption,
              ),
            ),
          ),
        if (_trackPoints.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AgcSpacing.lg,
              0,
              AgcSpacing.lg,
              AgcSpacing.sm,
            ),
            child: Text(
              l10n.dtu4gTrackPointCount(_trackPoints.length),
              style: const TextStyle(
                color: AgcSpaceColors.textSecondary,
                fontSize: AgcType.caption,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AgcSpacing.lg,
              0,
              AgcSpacing.lg,
              AgcSpacing.lg,
            ),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _showTrackOnMainMap,
                icon: const Icon(Icons.map_outlined, size: 18),
                label: Text(l10n.dtu4gTrackShowOnMap),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
