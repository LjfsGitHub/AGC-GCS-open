import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../theme/agc_tokens.dart';
import '../../widgets/flight_control/fc_settings_ui.dart';
import '../../firmware/px4/px4_param_manifest.dart';
import '../../l10n/app_localizations.dart';
import '../../models/fc_quick_settings_ports.dart';
import '../../models/frame_parameter_config.dart';
import '../../models/gps_parameter_preset.dart';
import '../../protocol/mavlink_command_builder.dart';
import '../../providers/telemetry_provider.dart';
import '../../screens/flight_control_settings/px4/px4_param_tile.dart';
import '../../services/connection_service.dart';
import '../../services/fc_settings_param_manifest.dart';
import '../../services/storage_service.dart';
import '../../utils/custom_alert.dart';
import '../../utils/app_text.dart';

/// 快速设置 - GPS 设置 Tab
class GpsSettings extends StatefulWidget {
  final Future<bool> Function(String, double) setParameterSync;

  const GpsSettings({
    super.key,
    required this.setParameterSync,
  });

  @override
  State<GpsSettings> createState() => _GpsSettingsState();
}

class _GpsSettingsState extends State<GpsSettings> {
  final StorageService _storageService = StorageService();

  GpsSetupMode _gpsMode = GpsSetupMode.serial;
  int _selectedSerialPort = 1;
  int _selectedCanBus = 1;
  bool _didSyncFromParameters = false;

  @override
  void initState() {
    super.initState();
    _loadGpsSettings();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _requestGpsParamsIfNeeded();
      _trySyncFromParameters();
    });
  }

  void _requestGpsParamsIfNeeded() {
    if (!mounted) return;
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    if (!provider.isConnected) return;
    final manifest = FcSettingsParamManifest.forScreen(
      FcSettingsScreenId.gps,
      provider.telemetryData.mavType,
    );
    final hasAny = manifest.any((n) => provider.parameters.containsKey(n));
    if (!hasAny) {
      provider.requestParamsForFcUi(FcSettingsScreenId.gps);
    }
  }

  void _trySyncFromParameters() {
    if (_didSyncFromParameters || !mounted) return;
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    if (provider.parameters.isEmpty) return;

    final displayParameters =
        provider.parameters.map((key, value) => MapEntry(key.toString(), value));
    _syncFromParameters(displayParameters);
    _didSyncFromParameters = true;
    if (mounted) setState(() {});
  }

  Future<void> _loadGpsSettings() async {
    final savedMode = _storageService.getString('gps_mode');
    if (savedMode == 'can') {
      _gpsMode = GpsSetupMode.can;
    } else if (savedMode == 'serial') {
      _gpsMode = GpsSetupMode.serial;
    }
    final fcModel = FlightControllerModel.fromString(
            _storageService.getString('flight_controller_model')) ??
        FlightControllerModel.aetH743Basic;
    final defaultGpsPort = FcQuickSettingsPorts.forModel(fcModel).gpsPort;
    final perModelPort =
        _storageService.getInt(FcQuickSettingsPorts.gpsPortKey(fcModel), -1);
    if (perModelPort > 0) {
      _selectedSerialPort = perModelPort;
    } else {
      _selectedSerialPort =
          _storageService.getInt('gps_serial_port', defaultGpsPort);
    }
    _selectedCanBus = _storageService.getInt('gps_can_bus', 1);
    if (mounted) setState(() {});
  }

  void _syncFromParameters(Map<String, dynamic> parameters) {
    if (parameters.isEmpty) return;

    final detectedMode = GpsParameterPreset.detectModeFromParameters(parameters);
    if (detectedMode != null) {
      _gpsMode = detectedMode;
    }

    final detectedPort =
        GpsParameterPreset.detectSerialPortFromParameters(parameters);
    if (detectedPort != null) {
      _selectedSerialPort = detectedPort;
    }

    if (_gpsMode == GpsSetupMode.can) {
      _selectedCanBus =
          GpsParameterPreset.detectCanBusFromParameters(parameters);
    }
  }

  Future<void> _saveGpsSettings() async {
    await _storageService.setString(
      'gps_mode',
      _gpsMode == GpsSetupMode.can ? 'can' : 'serial',
    );
    final fcModel = FlightControllerModel.fromString(
            _storageService.getString('flight_controller_model')) ??
        FlightControllerModel.aetH743Basic;
    await _storageService.setInt(
        FcQuickSettingsPorts.gpsPortKey(fcModel), _selectedSerialPort);
    await _storageService.setInt('gps_serial_port', _selectedSerialPort);
    await _storageService.setInt('gps_can_bus', _selectedCanBus);
  }

  Future<void> _showApplyConfirmDialog(BuildContext context) async {
    final loc = AppLocalizations.of(context)!;
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final parameters = provider.parameters;

    String? conflictWarning;
    String? clearSerialHint;
    String? revertCanHint;
    final displayParams =
        parameters.map((k, v) => MapEntry(k.toString(), v));

    if (_gpsMode == GpsSetupMode.serial) {
      final conflict = GpsParameterPreset.detectPortConflict(
        displayParams,
        _selectedSerialPort,
      );
      if (conflict != null) {
        conflictWarning = '${AppText.ui('串口 ')}${_selectedSerialPort}${AppText.ui(' 与已启用的 GPS 端口 ')}${conflict}${AppText.ui(' 冲突')}';
      }
      if (GpsParameterPreset.isCanGpsActive(displayParams)) {
        revertCanHint = AppText.ui('检测到 CAN GPS 已激活，切换串口模式前建议禁用 CAN GPS 相关参数');
      }
    } else {
      final serialGpsPorts = GpsParameterPreset.findSerialGpsPorts(displayParams);
      if (serialGpsPorts.isNotEmpty) {
        clearSerialHint = '${AppText.ui('检测到串口 GPS 端口已激活：')}${serialGpsPorts.map((p) => "SERIAL$p").join("、")}${AppText.ui('，切换 CAN 模式前建议清理')}';
      }
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final scheme = Theme.of(context).colorScheme;
        return AlertDialog(
          backgroundColor: Theme.of(context).brightness == Brightness.dark
              ? const Color(0xFF2C2C2C)
              : Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Row(
            children: [
              Icon(Icons.info_outline, color: scheme.onSurface, size: 24),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  AppText.ui('确认设置 GPS 参数'),
                  style: TextStyle(color: scheme.onSurface, fontSize: 18),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _gpsMode == GpsSetupMode.serial
                    ? '${AppText.ui('将为串口 ')}${_selectedSerialPort}${AppText.ui(' 配置 GPS 参数（重启后生效）')}'
                    : '${AppText.ui('将为 CAN 总线 ')}${_selectedCanBus == 1 ? "GPS1" : "GPS2"}${AppText.ui(' 配置 GPS 参数（重启后生效）')}',
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 14),
              ),
              if (conflictWarning != null) ...[
                const SizedBox(height: 8),
                Text(
                  conflictWarning,
                  style: const TextStyle(color: AgcStatus.warning, fontSize: 13),
                ),
              ],
              if (clearSerialHint != null) ...[
                const SizedBox(height: 8),
                Text(
                  clearSerialHint,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 13,
                  ),
                ),
              ],
              if (revertCanHint != null) ...[
                const SizedBox(height: 8),
                Text(
                  revertCanHint,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 13,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Text(
                loc.confirmApplySettings,
                style: TextStyle(
                  color: scheme.onSurface,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(
                loc.cancel,
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(loc.confirm, style: const TextStyle(color: AgcPalette.connection)),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      await _saveGpsSettings();
      if (_gpsMode == GpsSetupMode.serial) {
        await _applySerialGpsSettings();
      } else {
        await _applyCanGpsSettings();
      }
    }
  }

  Future<void> _applySerialGpsSettings() async {
    final loc = AppLocalizations.of(context)!;
    final provider = Provider.of<TelemetryProvider>(context, listen: false);

    if (!provider.isConnected) {
      if (mounted) {
        CustomAlert.showWarning(
          context,
          AppText.ui('未连接，无法设置 GPS 参数'),
          duration: const Duration(seconds: 2),
        );
      }
      return;
    }

    final existing = provider.parameters;
    final preset = GpsParameterPreset.serialGpsParameters(
      _selectedSerialPort,
      existing,
    );
    final toWrite = GpsParameterPreset.filterExisting(preset, existing);

    for (final entry in toWrite.entries) {
      await widget.setParameterSync(entry.key, entry.value);
    }

    if (mounted) {
      CustomAlert.showSuccess(
        context,
        '${AppText.ui('已为串口 ')}${_selectedSerialPort}${AppText.ui(' 设置 GPS 参数（建议重启飞控）')}',
        duration: const Duration(seconds: 5),
      );
      setState(() {});
    }
  }

  Future<void> _applyCanGpsSettings() async {
    final loc = AppLocalizations.of(context)!;
    final provider = Provider.of<TelemetryProvider>(context, listen: false);

    if (!provider.isConnected) {
      if (mounted) {
        CustomAlert.showWarning(
          context,
          AppText.ui('未连接，无法设置 GPS 参数'),
          duration: const Duration(seconds: 2),
        );
      }
      return;
    }

    final existing = provider.parameters;
    final preset = GpsParameterPreset.canGpsParameters(
      _selectedCanBus,
      existing,
    );
    final toWrite = GpsParameterPreset.filterExisting(preset, existing);

    for (final entry in toWrite.entries) {
      await widget.setParameterSync(entry.key, entry.value);
    }

    if (mounted) {
      final canLabel = _selectedCanBus == 1 ? 'GPS1(CAN)' : 'GPS2(CAN)';
      CustomAlert.showSuccess(
        context,
        '${AppText.ui('已为 ')}${canLabel}${AppText.ui(' 设置 GPS 参数（建议重启飞控）')}',
        duration: const Duration(seconds: 5),
      );
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return Selector<TelemetryProvider, Set<String>>(
      selector: (context, provider) {
        final names = <String>{};
        final isPx4Sel = provider.telemetryData.autopilotType ==
            MavlinkCommandBuilder.MAV_AUTOPILOT_PX4;
        for (final paramName in provider.parameters.keys) {
          final k = paramName.toString();
          if (k.startsWith('SERIAL') ||
              k.startsWith('GPS') ||
              k.startsWith('CAN_') ||
              k.startsWith('COMPASS_') ||
              k.startsWith('EKF2_') ||
              k.startsWith('SER_')) {
            names.add(k);
          }
        }
        return names;
      },
      shouldRebuild: (prev, next) {
        if (prev.length != next.length) return true;
        if (prev.difference(next).isNotEmpty) return true;
        if (next.difference(prev).isNotEmpty) return true;
        return false;
      },
      builder: (context, paramNames, child) {
        final provider = Provider.of<TelemetryProvider>(context, listen: false);
        final isPx4 = provider.telemetryData.autopilotType ==
            MavlinkCommandBuilder.MAV_AUTOPILOT_PX4;
        if (isPx4) {
          return _buildPx4GpsView(context, provider);
        }

        final parameters = provider.parameters;
        final displayParameters =
            parameters.map((key, value) => MapEntry(key.toString(), value));

        if (!_didSyncFromParameters && displayParameters.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _trySyncFromParameters();
          });
        }

        final scheme = Theme.of(context).colorScheme;
        final loc = AppLocalizations.of(context)!;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(AgcSpacing.lg),
          child: FcSettingsSectionCard(
            title: loc.gpsSettings,
            icon: Icons.gps_fixed,
            accentColor: AgcPalette.mission,
            margin: EdgeInsets.zero,
            children: [
              _buildModeSelector(scheme, loc),
              const SizedBox(height: AgcSpacing.md),
              Container(
                padding: const EdgeInsets.all(AgcSpacing.md),
                decoration: AgcSurface.inputCard(context),
                child: _gpsMode == GpsSetupMode.serial
                    ? _buildSerialPortSelector(displayParameters, scheme, loc)
                    : _buildCanBusSelector(scheme, loc),
              ),
              const SizedBox(height: AgcSpacing.lg),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => _showApplyConfirmDialog(context),
                  icon: const Icon(Icons.check, size: 18),
                  label: Text(loc.confirmApplySettings),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildModeSelector(ColorScheme scheme, AppLocalizations loc) {
    return Container(
      padding: const EdgeInsets.all(AgcSpacing.md),
      decoration: AgcSurface.inputCard(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppText.ui('GPS 连接模式'),
            style: TextStyle(
              color: scheme.onSurface,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          FcSettingsResponsiveRow(
            spacing: 12,
            children: [
              _buildModeCard(
                scheme: scheme,
                label: AppText.tr('串口 (SER)', 'Serial (SER)'),
                icon: Icons.usb,
                isSelected: _gpsMode == GpsSetupMode.serial,
                onTap: () => setState(() => _gpsMode = GpsSetupMode.serial),
              ),
              _buildModeCard(
                scheme: scheme,
                label: 'CAN (UAVCAN/Cyphal)',
                icon: Icons.cable,
                isSelected: _gpsMode == GpsSetupMode.can,
                onTap: () => setState(() => _gpsMode = GpsSetupMode.can),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildModeCard({
    required ColorScheme scheme,
    required String label,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? AgcPalette.connection.withValues(alpha: 0.3)
              : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          border: Border.all(
            color: isSelected
                ? AgcPalette.connection.withValues(alpha: 0.8)
                : scheme.outlineVariant.withValues(alpha: 0.3),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            Icon(
              icon,
              size: 32,
              color: isSelected ? AgcPalette.connection : scheme.onSurfaceVariant,
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? AgcPalette.connection : scheme.onSurface,
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSerialPortSelector(
    Map<String, dynamic> parameters,
    ColorScheme scheme,
    AppLocalizations loc,
  ) {
    int maxSerialPort = GpsParameterPreset.detectMaxSerialPort(parameters);
    if (_selectedSerialPort > maxSerialPort) {
      maxSerialPort = _selectedSerialPort;
    }

    final portOptions = List.generate(maxSerialPort, (index) => index + 1);
    final validValue =
        portOptions.contains(_selectedSerialPort) ? _selectedSerialPort : 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppText.ui('串口号 (SERIALx)'),
          style: TextStyle(
            color: scheme.onSurface,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<int>(
          value: validValue,
          isDense: true,
          decoration: InputDecoration(
            filled: true,
            fillColor: scheme.surfaceContainerHighest,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
              borderSide: BorderSide(color: scheme.outlineVariant),
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          ),
          dropdownColor: scheme.surfaceContainerHighest,
          style: TextStyle(color: scheme.onSurface, fontSize: 14),
          items: portOptions
              .map(
                (port) => DropdownMenuItem(
                  value: port,
                  child: Text(loc.portNumber(port)),
                ),
              )
              .toList(),
          onChanged: (value) {
            if (value != null) {
              setState(() => _selectedSerialPort = value);
            }
          },
        ),
      ],
    );
  }

  Widget _buildCanBusSelector(
    ColorScheme scheme,
    AppLocalizations loc,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppText.ui('CAN 总线'),
          style: TextStyle(
            color: scheme.onSurface,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        FcSettingsResponsiveRow(
          spacing: 12,
          children: [
            _buildCanBusCard(
              scheme: scheme,
              label: 'CAN1 (GPS1)',
              isSelected: _selectedCanBus == 1,
              onTap: () => setState(() => _selectedCanBus = 1),
            ),
            _buildCanBusCard(
              scheme: scheme,
              label: 'CAN2 (GPS2)',
              isSelected: _selectedCanBus == 2,
              onTap: () => setState(() => _selectedCanBus = 2),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCanBusCard({
    required ColorScheme scheme,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? AgcPalette.connection.withValues(alpha: 0.3)
              : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          border: Border.all(
            color: isSelected
                ? AgcPalette.connection.withValues(alpha: 0.8)
                : scheme.outlineVariant.withValues(alpha: 0.3),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            Icon(
              Icons.settings_input_hdmi,
              size: 28,
              color: isSelected ? AgcPalette.connection : scheme.onSurfaceVariant,
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? AgcPalette.connection : scheme.onSurface,
                fontSize: 14,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// PX4 专用 GPS 参数视图：直接列出 manifest 中的 GPS_1_*/SER_GPS1_*/EKF2_* 等可编辑项。
  /// 隐藏 AP 专用的串口/CAN 预设向导（使用 SYS_AUTOSTART + GPS_1_CONFIG 等）。
  Widget _buildPx4GpsView(BuildContext context, TelemetryProvider provider) {
    final mavType = provider.telemetryData.mavType;
    final autopilot = provider.telemetryData.autopilotType;
    final parameters = provider.parameters
        .map((k, v) => MapEntry(k.toString(), v));
    final names = Px4ParamManifest.forScreen(FcSettingsScreenId.gps, mavType);
    final scheme = Theme.of(context).colorScheme;
    final loc = AppLocalizations.of(context)!;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                AppText.ui('PX4 GPS / 定位参数'),
                style: TextStyle(
                  color: scheme.onSurface,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: provider.isConnected
                    ? () {
                        // 触发刷新：复用 provider 请求
                        provider.requestFcScreenParameters(
                          FcSettingsScreenId.gps,
                          mavType: mavType,
                        );
                      }
                    : null,
                child: Text(loc.refresh),
              ),
            ],
          ),
          const SizedBox(height: 8),
                Text(
                  AppText.ui('使用 PX4 参数（GPS_1_*/SER_GPS1_*/EKF2_GPS_* 等）。完整 GPS 配置推荐通过 SYS_AUTOSTART 机架 + GPS_1_CONFIG。'),
                  style: TextStyle(color: scheme.onSurfaceVariant, fontSize: AgcType.bodySmall),
                ),
                const SizedBox(height: 12),
                ...px4ParamTiles(
                  context,
                  names: names,
                  parameters: parameters,
                  mavType: mavType,
                  autopilotType: autopilot,
                  setParameterSync: widget.setParameterSync,
                  emptyMessage: AppText.ui('参数未加载，请刷新'),
                ),
        ],
      ),
    );
  }
}
