import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';

import '../config/app_breakpoints.dart';
import '../providers/auth_provider.dart';
import '../providers/telemetry_provider.dart';
import '../services/dtu_cloud_api_service.dart';
import '../services/dtu_gps_service.dart';
import '../theme/agc_tokens.dart';
import '../utils/custom_alert.dart';
import '../utils/find_aircraft_navigation.dart';
import '../utils/map_navigation.dart';
import '../widgets/agc/agc.dart';
import '../widgets/flight_control/fc_settings_ui.dart';
import 'dtu_imei_binding_screen.dart';

enum _FindAircraftMode { dtu4g, currentFlight, manual }

/// 找飞机：选择定位来源（4G 模块 / 当前飞行 / 手动），并一键外部地图导航。
class FindAircraftScreen extends StatefulWidget {
  const FindAircraftScreen({super.key, this.onBack});

  final VoidCallback? onBack;

  @override
  State<FindAircraftScreen> createState() => _FindAircraftScreenState();
}

class _FindAircraftScreenState extends State<FindAircraftScreen> {
  final DtuCloudApiService _dtuApi = DtuCloudApiService();
  final TextEditingController _latCtrl = TextEditingController();
  final TextEditingController _lonCtrl = TextEditingController();

  _FindAircraftMode _mode = _FindAircraftMode.currentFlight;
  List<DtuImeiBinding> _bindings = [];
  String? _selectedImei;
  bool _loadingBindings = false;
  bool _refreshing = false;
  String? _bindingsError;

  double? _resolvedLat;
  double? _resolvedLon;
  String? _resolvedHint;
  DateTime? _resolvedAt;

  @override
  void initState() {
    super.initState();
    _dtuApi.init();
    _latCtrl.addListener(_onManualCoordChanged);
    _lonCtrl.addListener(_onManualCoordChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadBindings();
    });
  }

  @override
  void dispose() {
    _latCtrl.removeListener(_onManualCoordChanged);
    _lonCtrl.removeListener(_onManualCoordChanged);
    _latCtrl.dispose();
    _lonCtrl.dispose();
    super.dispose();
  }

  void _onManualCoordChanged() {
    if (_mode != _FindAircraftMode.manual || !mounted) return;
    final lat = parseManualAircraftCoord(_latCtrl.text);
    final lon = parseManualAircraftCoord(_lonCtrl.text);
    if (lat != null && lon != null && _isValidCoord(lat, lon)) {
      if (_resolvedLat == lat && _resolvedLon == lon) return;
      setState(() {
        _resolvedLat = lat;
        _resolvedLon = lon;
        _resolvedAt = DateTime.now();
        _resolvedHint = AppLocalizations.of(context)!.findAircraftManualCoords;
      });
      return;
    }
    if (_resolvedLat == null && _resolvedLon == null) return;
    setState(() {
      _resolvedLat = null;
      _resolvedLon = null;
      _resolvedHint = null;
      _resolvedAt = null;
    });
  }

  bool _isValidCoord(double lat, double lon) {
    if (lat.abs() < 1e-6 && lon.abs() < 1e-6) return false;
    if (lat < -90 || lat > 90 || lon < -180 || lon > 180) return false;
    return true;
  }

  Future<void> _loadBindings() async {
    final l10n = AppLocalizations.of(context)!;
    final authed = context.read<AuthProvider>().isLoggedIn;
    if (!authed) {
      setState(() {
        _bindings = [];
        _bindingsError = l10n.findAircraftSignInFor4g;
      });
      return;
    }
    setState(() {
      _loadingBindings = true;
      _bindingsError = null;
    });
    try {
      final list = await _dtuApi.listBindings();
      if (!mounted) return;
      setState(() {
        _bindings = list;
        _loadingBindings = false;
        if (list.isEmpty) {
          _bindingsError = l10n.findAircraftNoBinding;
        } else if (_selectedImei == null ||
            !list.any((b) => b.imei == _selectedImei)) {
          _selectedImei = list.first.imei;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingBindings = false;
        _bindingsError = e.toString();
      });
    }
  }

  Future<void> _refreshPosition() async {
    setState(() {
      _refreshing = true;
      _resolvedLat = null;
      _resolvedLon = null;
      _resolvedHint = null;
      _resolvedAt = null;
    });

    try {
      switch (_mode) {
        case _FindAircraftMode.dtu4g:
          await _resolveDtuPosition();
          break;
        case _FindAircraftMode.currentFlight:
          _resolveFlightPosition();
          break;
        case _FindAircraftMode.manual:
          _resolveManualPosition();
          break;
      }
    } catch (e) {
      if (!mounted) return;
      CustomAlert.showWarning(context, e.toString());
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _resolveDtuPosition() async {
    final l10n = AppLocalizations.of(context)!;
    final imei = _selectedImei;
    if (imei == null || imei.length != 15) {
      throw l10n.findAircraftBindSelectFirst;
    }

    DtuGpsFix? cached = DtuGpsService().fixNotifier.value;
    if (cached != null && _isValidCoord(cached.lat, cached.lon)) {
      setState(() {
        _resolvedLat = cached.lat;
        _resolvedLon = cached.lon;
        _resolvedAt = cached.updatedAt;
        _resolvedHint = l10n.findAircraftFromSessionCache;
      });
      return;
    }

    final status = await _dtuApi.getStatus(imei);
    final lat = status.lat;
    final lon = status.lon;
    if (lat == null || lon == null || !_isValidCoord(lat, lon)) {
      throw l10n.findAircraftNoCloudGps;
    }
    if (!mounted) return;
    setState(() {
      _resolvedLat = lat;
      _resolvedLon = lon;
      _resolvedAt = status.gpsUpdatedAt ?? DateTime.now();
      _resolvedHint = status.dtuOnline
          ? l10n.findAircraftCloudPosition
          : l10n.findAircraftOfflineStale;
    });
  }

  void _resolveFlightPosition() {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.read<TelemetryProvider>();
    if (!provider.isConnected) {
      throw l10n.findAircraftConnectFirst;
    }
    final t = provider.telemetryData;
    final lat = t.latitude;
    final lon = t.longitude;
    if (!_isValidCoord(lat, lon)) {
      throw l10n.findAircraftNoGpsData;
    }
    setState(() {
      _resolvedLat = lat;
      _resolvedLon = lon;
      _resolvedAt = DateTime.now();
      final fix = t.gpsFixType;
      _resolvedHint = fix >= 3
          ? l10n.findAircraftTelemetryPosition
          : l10n.findAircraftWeakGpsPosition;
    });
  }

  void _resolveManualPosition() {
    final l10n = AppLocalizations.of(context)!;
    final lat = parseManualAircraftCoord(_latCtrl.text);
    final lon = parseManualAircraftCoord(_lonCtrl.text);
    if (lat == null || lon == null || !_isValidCoord(lat, lon)) {
      throw l10n.findAircraftInvalidCoordsWgs84;
    }
    setState(() {
      _resolvedLat = lat;
      _resolvedLon = lon;
      _resolvedAt = DateTime.now();
      _resolvedHint = l10n.findAircraftManualCoords;
    });
  }

  Future<void> _navigate() async {
    final l10n = AppLocalizations.of(context)!;
    // 手动输入必须按当前输入框重解析，避免沿用上次刷新的旧坐标。
    if (_mode == _FindAircraftMode.manual) {
      try {
        _resolveManualPosition();
      } catch (e) {
        if (!mounted) return;
        CustomAlert.showWarning(context, e.toString());
        return;
      }
    } else if (_resolvedLat == null || _resolvedLon == null) {
      await _refreshPosition();
      if (!mounted) return;
      if (_resolvedLat == null || _resolvedLon == null) return;
    }
    if (!mounted) return;
    await openCoordinateInMapApp(
      context,
      latitudeWgs84: _resolvedLat!,
      longitudeWgs84: _resolvedLon!,
      label: l10n.findAircraftLocationLabel,
    );
  }

  Future<void> _copyCoords() async {
    final l10n = AppLocalizations.of(context)!;
    final lat = _resolvedLat;
    final lon = _resolvedLon;
    if (lat == null || lon == null) {
      CustomAlert.showWarning(
        context,
        l10n.findAircraftRefreshFirst,
      );
      return;
    }
    await copyCoordinateToClipboard(lat, lon);
    if (!mounted) return;
    CustomAlert.showSuccess(
      context,
      l10n.findAircraftCoordsCopied,
      duration: const Duration(seconds: 1),
    );
  }

  void _openImeiBinding() {
    Navigator.of(context)
        .push(
      MaterialPageRoute<void>(
        builder: (ctx) => DtuImeiBindingScreen(
          embedded: false,  // 整页：true 会渲染成 300px 的实色浮层（浅色即一块纯白）
          onBack: () => Navigator.of(ctx).pop(),
        ),
      ),
    )
        .then((_) {
      if (mounted) _loadBindings();
    });
  }

  Widget _modeTile({
    required _FindAircraftMode mode,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color accent,
    bool enabled = true,
  }) {
    final selected = _mode == mode;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled
            ? () {
                setState(() {
                  _mode = mode;
                  _resolvedLat = null;
                  _resolvedLon = null;
                  _resolvedHint = null;
                  _resolvedAt = null;
                });
                if (mode == _FindAircraftMode.manual) {
                  _onManualCoordChanged();
                }
              }
            : null,
        borderRadius: BorderRadius.circular(AgcRadius.md),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AgcRadius.md),
            border: Border.all(
              color: selected
                  ? accent.withValues(alpha: 0.65)
                  : AgcSurface.line(context).withValues(alpha: 0.55),
              width: selected ? 1.5 : 1,
            ),
            color: selected
                ? accent.withValues(alpha: 0.08)
                : AgcSurface.inputCard(context).color,
          ),
          padding: const EdgeInsets.all(AgcSpacing.md),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AgcRadius.sm),
                ),
                child: Icon(icon, color: accent, size: 20),
              ),
              const SizedBox(width: AgcSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurface,
                        fontSize: AgcType.body,
                        fontWeight: AgcType.semibold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: AgcType.caption,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                selected ? Icons.radio_button_checked : Icons.radio_button_off,
                color:
                    selected ? accent : Theme.of(context).colorScheme.outline,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _fieldDecoration(String label) {
    final scheme = Theme.of(context).colorScheme;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AgcRadius.sm),
      borderSide: BorderSide(
        color: AgcSurface.line(context).withValues(alpha: 0.55),
      ),
    );
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(
        color: scheme.onSurfaceVariant,
        fontSize: AgcType.label,
      ),
      border: border,
      enabledBorder: border,
      focusedBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(AgcRadius.sm)),
        borderSide: BorderSide(color: AgcStatus.info, width: 1.5),
      ),
      filled: true,
      fillColor: AgcSurface.inputCard(context).color,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AgcSpacing.md,
        vertical: AgcSpacing.md,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final hasPosition = _resolvedLat != null && _resolvedLon != null;

    final body = SingleChildScrollView(
      padding: const EdgeInsets.all(AgcSpacing.lg),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: AppBreakpoints.isPhone(context) ? double.infinity : 720,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FcSettingsSectionCard(
                title: l10n.findAircraftPositionSource,
                icon: Icons.my_location,
                accentColor: AgcPalette.data,
                margin: EdgeInsets.zero,
                children: [
                  _modeTile(
                    mode: _FindAircraftMode.dtu4g,
                    title: l10n.findAircraft4gModule,
                    subtitle: l10n.findAircraft4gModuleSubtitle,
                    icon: Icons.cell_tower,
                    accent: AgcPalette.connection,
                    enabled: !_loadingBindings,
                  ),
                  const SizedBox(height: AgcSpacing.sm),
                  _modeTile(
                    mode: _FindAircraftMode.currentFlight,
                    title: l10n.findAircraftCurrentFlight,
                    subtitle: l10n.findAircraftCurrentFlightSubtitle,
                    icon: Icons.flight,
                    accent: AgcPalette.mission,
                  ),
                  const SizedBox(height: AgcSpacing.sm),
                  _modeTile(
                    mode: _FindAircraftMode.manual,
                    title: l10n.findAircraftManualInput,
                    subtitle: l10n.findAircraftManualInputSubtitle,
                    icon: Icons.edit_location_alt_outlined,
                    accent: AgcPalette.system,
                  ),
                ],
              ),
              if (_mode == _FindAircraftMode.dtu4g) ...[
                const SizedBox(height: AgcSpacing.md),
                FcSettingsSectionCard(
                  title: l10n.findAircraft4gModuleSection,
                  icon: Icons.sim_card_outlined,
                  accentColor: AgcPalette.connection,
                  margin: EdgeInsets.zero,
                  children: [
                    if (_loadingBindings)
                      const Center(child: CircularProgressIndicator())
                    else if (_bindings.isEmpty) ...[
                      if (_bindingsError != null)
                        FcSettingsInfoBanner(
                          message: _bindingsError!,
                          icon: Icons.info_outline,
                          accent: AgcStatus.warning,
                        ),
                      const SizedBox(height: AgcSpacing.sm),
                      _actionButton(
                        label: l10n.findAircraftBindImei,
                        icon: Icons.add_link_outlined,
                        variant: _ActionButtonVariant.secondary,
                        onPressed: _openImeiBinding,
                      ),
                    ] else ...[
                      DropdownButtonFormField<String>(
                        value: _selectedImei,
                        isExpanded: true,
                        decoration: _fieldDecoration(
                          l10n.findAircraftBoundModule,
                        ),
                        items: _bindings
                            .map(
                              (b) => DropdownMenuItem(
                                value: b.imei,
                                child: Text(
                                  b.displayName,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (v) => setState(() => _selectedImei = v),
                      ),
                      const SizedBox(height: AgcSpacing.sm),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _openImeiBinding,
                          child: Text(l10n.findAircraftManageBindings),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
              if (_mode == _FindAircraftMode.manual) ...[
                const SizedBox(height: AgcSpacing.md),
                FcSettingsSectionCard(
                  title: l10n.findAircraftCoordsSection,
                  icon: Icons.pin_drop_outlined,
                  accentColor: AgcPalette.system,
                  margin: EdgeInsets.zero,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _latCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                              signed: true,
                            ),
                            decoration: _fieldDecoration(
                              l10n.findAircraftLatitudeWgs84,
                            ),
                          ),
                        ),
                        const SizedBox(width: AgcSpacing.md),
                        Expanded(
                          child: TextField(
                            controller: _lonCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                              signed: true,
                            ),
                            decoration: _fieldDecoration(
                              l10n.findAircraftLongitudeWgs84,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
              const SizedBox(height: AgcSpacing.md),
              FcSettingsSectionCard(
                title: l10n.findAircraftResolvedPosition,
                icon: Icons.place_outlined,
                accentColor: AgcPalette.data,
                margin: EdgeInsets.zero,
                titleTrailing: _refreshing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : IconButton(
                        onPressed: _refreshing ? null : _refreshPosition,
                        icon: const Icon(Icons.refresh, size: 20),
                        tooltip: l10n.findAircraftRefreshPosition,
                      ),
                children: [
                  if (!hasPosition)
                    FcSettingsInfoBanner(
                      message: l10n.findAircraftNoCoordsYet,
                      icon: Icons.location_searching_outlined,
                      accent: AgcPalette.data,
                    )
                  else
                    _buildResolvedPositionPanel(context),
                  const SizedBox(height: AgcSpacing.lg),
                  Row(
                    children: [
                      Expanded(
                        child: _actionButton(
                          label: l10n.findAircraftCopyCoords,
                          icon: Icons.copy_outlined,
                          variant: _ActionButtonVariant.secondary,
                          onPressed: hasPosition ? _copyCoords : null,
                        ),
                      ),
                      const SizedBox(width: AgcSpacing.sm),
                      Expanded(
                        flex: 2,
                        child: _actionButton(
                          label: l10n.findAircraftNavigate,
                          icon: Icons.navigation_rounded,
                          variant: _ActionButtonVariant.primary,
                          onPressed: _navigate,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    return AgcPageScaffold(
      title: l10n.hubFindAircraft,
      onBack: widget.onBack,
      accentColor: AgcPalette.data,
      body: body,
    );
  }

  Widget _buildResolvedPositionPanel(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final updated = _resolvedAt?.toLocal();
    final updatedText = updated == null
        ? null
        : '${updated.year}-${updated.month.toString().padLeft(2, '0')}-'
            '${updated.day.toString().padLeft(2, '0')} '
            '${updated.hour.toString().padLeft(2, '0')}:'
            '${updated.minute.toString().padLeft(2, '0')}';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AgcSpacing.md),
      decoration: BoxDecoration(
        color: AgcSurface.carbon(context),
        borderRadius: BorderRadius.circular(AgcRadius.md),
        border: Border.all(color: AgcSurface.line(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_resolvedHint != null) ...[
            Row(
              children: [
                Icon(
                  Icons.check_circle_outline,
                  size: 16,
                  color: AgcStatus.success,
                ),
                const SizedBox(width: AgcSpacing.sm),
                Expanded(
                  child: Text(
                    _resolvedHint!,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: AgcType.label,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AgcSpacing.md),
          ],
          Row(
            children: [
              Expanded(
                child: FcSettingsMetricTile(
                  label: l10n.findAircraftLatitudeShort,
                  value: _resolvedLat!.toStringAsFixed(6),
                  width: double.infinity,
                ),
              ),
              const SizedBox(width: AgcSpacing.sm),
              Expanded(
                child: FcSettingsMetricTile(
                  label: l10n.findAircraftLongitudeShort,
                  value: _resolvedLon!.toStringAsFixed(6),
                  width: double.infinity,
                ),
              ),
            ],
          ),
          if (updatedText != null) ...[
            const SizedBox(height: AgcSpacing.sm),
            Text(
              '${l10n.findAircraftUpdatedAt} · $updatedText',
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: AgcType.caption,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _actionButton({
    required String label,
    required VoidCallback? onPressed,
    IconData? icon,
    required _ActionButtonVariant variant,
  }) {
    final accent = AgcSurface.accent(context);
    final scheme = Theme.of(context).colorScheme;
    final padding = const EdgeInsets.symmetric(vertical: AgcSpacing.md);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AgcRadius.md),
    );

    if (variant == _ActionButtonVariant.primary) {
      final style = FilledButton.styleFrom(
        padding: padding,
        backgroundColor: accent,
        foregroundColor: Colors.white,
        disabledBackgroundColor: accent.withValues(alpha: 0.35),
        disabledForegroundColor: Colors.white.withValues(alpha: 0.7),
        shape: shape,
        elevation: 0,
      );
      if (icon != null) {
        return FilledButton.icon(
          onPressed: onPressed,
          icon: Icon(icon, size: 18),
          label: Text(label),
          style: style,
        );
      }
      return FilledButton(
        onPressed: onPressed,
        style: style,
        child: Text(label),
      );
    }

    final style = OutlinedButton.styleFrom(
      padding: padding,
      foregroundColor: scheme.onSurface,
      disabledForegroundColor: scheme.onSurface.withValues(alpha: 0.38),
      side: BorderSide(
        color: onPressed == null
            ? AgcSurface.line(context).withValues(alpha: 0.5)
            : AgcSurface.lineStrong(context),
      ),
      shape: shape,
    );
    if (icon != null) {
      return OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 18),
        label: Text(label),
        style: style,
      );
    }
    return OutlinedButton(
      onPressed: onPressed,
      style: style,
      child: Text(label),
    );
  }
}

enum _ActionButtonVariant { primary, secondary }
