import 'package:flutter/material.dart';
import '../../config/app_theme.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/agc_tokens.dart';
import '../../utils/ap_vtx_freq_table.dart';
import '../../widgets/flight_control/fc_settings_ui.dart';

/// 模拟图传 SmartAudio VTX 功率/频率控制面板（ArduPilot VTX_* 参数）。
class AnalogVtxSettings extends StatelessWidget {
  const AnalogVtxSettings({
    super.key,
    required this.parameters,
    required this.isConnected,
    required this.selectedPort,
    required this.maxSerialPort,
    required this.onPortChanged,
    required this.setParameterSync,
    required this.onApplySmartAudioPort,
  });

  final Map<String, dynamic> parameters;
  final bool isConnected;
  final int selectedPort;
  final int maxSerialPort;
  final ValueChanged<int> onPortChanged;
  final Future<bool> Function(String paramName, double value) setParameterSync;
  final Future<void> Function(int port) onApplySmartAudioPort;

  bool get _supportsVtx => parameters.containsKey('VTX_ENABLE');

  double _param(String name, [double fallback = 0]) =>
      parameters[name]?.toDouble() ?? fallback;

  String _frequencyLabel(AppLocalizations l10n) {
    final band = _param('VTX_BAND').toInt();
    final channel = _param('VTX_CHANNEL').toInt();
    final freqParam = _param('VTX_FREQ');
    if (freqParam > 0) {
      return '${freqParam.toInt()} MHz';
    }
    final local = ApVtxFreqTable.frequencyMhz(band, channel);
    if (local != null) {
      return ApVtxFreqTable.labelForBandChannel(band, channel);
    }
    return 'CH${channel + 1}';
  }

  int _maxPowerMw() {
    final max = _param('VTX_MAX_POWER', 800).toInt();
    return max.clamp(25, 1000);
  }

  InputDecoration _dropdownDecoration(
    BuildContext context,
    ColorScheme scheme,
    bool isDark,
    String label,
  ) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(color: scheme.onSurfaceVariant),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        borderSide: BorderSide(
          color: scheme.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        borderSide: BorderSide(
          color: scheme.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      filled: true,
      fillColor: isDark
          ? AppTheme.darkDropdownFieldBackground
          : scheme.surfaceContainerHighest,
    );
  }

  Widget _buildEnableDropdown(
    BuildContext context,
    AppLocalizations l10n,
    ColorScheme scheme,
    bool isDark,
  ) {
    final enabled = _param('VTX_ENABLE').toInt().clamp(0, 1);
    return DropdownButtonFormField<int>(
      value: enabled,
      isExpanded: true,
      decoration: _dropdownDecoration(
        context,
        scheme,
        isDark,
        l10n.inavCfgVtx,
      ),
      dropdownColor: AppTheme.dropdownMenuBackground(context),
      style: TextStyle(color: scheme.onSurface, fontSize: AgcType.body),
      items: [
        DropdownMenuItem(value: 0, child: Text(l10n.disabled)),
        DropdownMenuItem(value: 1, child: Text(l10n.enabled)),
      ],
      onChanged: isConnected
          ? (value) async {
              if (value == null) return;
              await setParameterSync('VTX_ENABLE', value.toDouble());
              if (value >= 1) {
                await onApplySmartAudioPort(selectedPort);
              }
            }
          : null,
    );
  }

  Widget _buildPortDropdown(
    BuildContext context,
    AppLocalizations l10n,
    ColorScheme scheme,
    bool isDark,
  ) {
    final portOptions = List.generate(maxSerialPort.clamp(1, 8), (i) => i + 1);
    return DropdownButtonFormField<int>(
      value: selectedPort.clamp(1, maxSerialPort),
      isExpanded: true,
      decoration: _dropdownDecoration(
        context,
        scheme,
        isDark,
        l10n.analogVtxControlPort,
      ),
      dropdownColor: AppTheme.dropdownMenuBackground(context),
      style: TextStyle(color: scheme.onSurface, fontSize: AgcType.body),
      items: portOptions.map((port) {
        return DropdownMenuItem<int>(
          value: port,
          child: Text(l10n.portNumber(port)),
        );
      }).toList(),
      onChanged: isConnected
          ? (value) async {
              if (value == null) return;
              onPortChanged(value);
              await onApplySmartAudioPort(value);
            }
          : null,
    );
  }

  Widget _buildBandDropdown(
    BuildContext context,
    AppLocalizations l10n,
    ColorScheme scheme,
    bool isDark,
  ) {
    final band = _param('VTX_BAND').toInt().clamp(0, 4);
    return DropdownButtonFormField<int>(
      value: band,
      isExpanded: true,
      decoration: _dropdownDecoration(
        context,
        scheme,
        isDark,
        l10n.inavCfgVtxBand,
      ),
      dropdownColor: AppTheme.dropdownMenuBackground(context),
      style: TextStyle(color: scheme.onSurface, fontSize: AgcType.body),
      items: [
        for (var i = 0; i < ApVtxFreqTable.bandLetters58G.length; i++)
          DropdownMenuItem(
            value: i,
            child: Text(
              'Band ${ApVtxFreqTable.bandLetters58G[i]}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: isConnected
          ? (value) {
              if (value == null) return;
              setParameterSync('VTX_BAND', value.toDouble());
            }
          : null,
    );
  }

  Widget _buildChannelDropdown(
    BuildContext context,
    AppLocalizations l10n,
    ColorScheme scheme,
    bool isDark,
  ) {
    final band = _param('VTX_BAND').toInt().clamp(0, 4);
    final channel = _param('VTX_CHANNEL').toInt().clamp(0, 7);
    return DropdownButtonFormField<int>(
      value: channel,
      isExpanded: true,
      decoration: _dropdownDecoration(
        context,
        scheme,
        isDark,
        l10n.inavCfgVtxChannel,
      ),
      dropdownColor: AppTheme.dropdownMenuBackground(context),
      style: TextStyle(color: scheme.onSurface, fontSize: AgcType.body),
      items: [
        for (var c = 0; c < 8; c++)
          DropdownMenuItem(
            value: c,
            child: Text(
              ApVtxFreqTable.labelForBandChannel(band, c),
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: isConnected
          ? (value) {
              if (value == null) return;
              setParameterSync('VTX_CHANNEL', value.toDouble());
            }
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (!_supportsVtx) {
      return Text(
        l10n.analogVtxNotSupported,
        style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
      );
    }

    final vtxEnabled = _param('VTX_ENABLE') >= 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.analogVtxControlTitle,
          style: TextStyle(
            color: scheme.onSurface,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        FcSettingsInfoBanner(
          message: l10n.inavCfgVtxNote,
          accent: scheme.onSurfaceVariant,
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 560;
            final enableField = _buildEnableDropdown(context, l10n, scheme, isDark);

            if (!vtxEnabled) {
              return SizedBox(
                width: wide ? constraints.maxWidth * 0.28 : double.infinity,
                child: enableField,
              );
            }

            final portField = _buildPortDropdown(context, l10n, scheme, isDark);
            final bandField = _buildBandDropdown(context, l10n, scheme, isDark);
            final channelField =
                _buildChannelDropdown(context, l10n, scheme, isDark);

            if (wide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: enableField),
                  const SizedBox(width: 12),
                  Expanded(child: portField),
                  const SizedBox(width: 12),
                  Expanded(child: bandField),
                  const SizedBox(width: 12),
                  Expanded(child: channelField),
                ],
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                enableField,
                const SizedBox(height: 12),
                portField,
                const SizedBox(height: 12),
                bandField,
                const SizedBox(height: 12),
                channelField,
              ],
            );
          },
        ),
        if (vtxEnabled) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                '${l10n.analogVtxFrequency}: ',
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 13,
                ),
              ),
              Text(
                _frequencyLabel(l10n),
                style: TextStyle(
                  color: AgcStatus.info,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            l10n.inavCfgVtxPower,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: ApVtxFreqTable.commonPowerMw.map((mw) {
              final maxMw = _maxPowerMw();
              final paramValue =
                  ApVtxFreqTable.powerMwToVtxParam(mw, maxMw).toDouble();
              final currentMw =
                  ApVtxFreqTable.powerMwFromVtxParam(_param('VTX_POWER'), maxMw);
              final selected =
                  currentMw == mw || (currentMw - mw).abs() <= 25;
              return ChoiceChip(
                label: Text(ApVtxFreqTable.powerMwLabel(mw)),
                selected: selected,
                onSelected: isConnected
                    ? (_) => setParameterSync('VTX_POWER', paramValue)
                    : null,
              );
            }).toList(),
          ),
        ],
      ],
    );
  }
}
