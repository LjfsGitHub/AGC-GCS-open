import 'package:flutter/material.dart';
import '../services/storage_service.dart';
import '../l10n/app_localizations.dart';
import '../utils/custom_alert.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc.dart';
import '../utils/app_text.dart';

/// 飞行安全监测设置界面（AGC 扁平实色）。
class FlightSafetySettingsScreen extends StatefulWidget {
  const FlightSafetySettingsScreen({super.key});

  @override
  State<FlightSafetySettingsScreen> createState() =>
      _FlightSafetySettingsScreenState();
}

class _FlightSafetySettingsScreenState
    extends State<FlightSafetySettingsScreen> {
  final StorageService _storageService = StorageService();

  String _t({required String zh, required String en}) =>
      AppText.pick(context, zh: zh, en: en);

  bool _allowEmergencyControl = false;
  double _descentRateThreshold = 5.0; // m/s
  double _attitudeAngleThreshold = 45.0; // 度
  double _angularVelocityThreshold = 200.0; // deg/s
  bool _enableVoiceAlerts = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    if (_storageService.isInitialized) {
      setState(() {
        _allowEmergencyControl =
            _storageService.getBool('allow_emergency_control', false);
        _descentRateThreshold =
            _storageService.getDouble('safety_descent_rate_threshold', 5.0);
        _attitudeAngleThreshold =
            _storageService.getDouble('safety_attitude_angle_threshold', 45.0);
        _angularVelocityThreshold = _storageService.getDouble(
            'safety_angular_velocity_threshold', 200.0);
        _enableVoiceAlerts =
            _storageService.getBool('safety_enable_voice_alerts', true);
      });
    }
  }

  Future<void> _saveSettings() async {
    if (_storageService.isInitialized) {
      await _storageService.setBool(
          'allow_emergency_control', _allowEmergencyControl);
      await _storageService.setDouble(
          'safety_descent_rate_threshold', _descentRateThreshold);
      await _storageService.setDouble(
          'safety_attitude_angle_threshold', _attitudeAngleThreshold);
      await _storageService.setDouble(
          'safety_angular_velocity_threshold', _angularVelocityThreshold);
      await _storageService.setBool(
          'safety_enable_voice_alerts', _enableVoiceAlerts);

      if (mounted) {
        CustomAlert.showSuccess(context, _t(zh: '设置已保存', en: 'Settings saved'),
            duration: const Duration(seconds: 2));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return AgcPageScaffold(
      title: l10n.flightSafetyMonitoringSettings,
      accentColor: AgcPalette.flightControl,
      actions: [
        IconButton(
          icon: const Icon(Icons.save),
          onPressed: _saveSettings,
          tooltip: _t(zh: '保存设置', en: 'Save settings'),
        ),
      ],
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
            AgcSettingsSection(
              title: l10n.emergencyControlAuthorization,
              accentColor: AgcStatus.warning,
              children: [
                AgcSwitchTile(
                  title: _t(zh: '允许紧急控制', en: 'Allow emergency control'),
                  subtitle: _t(
                      zh: AppText.ui('启用后，系统可在检测到严重异常时自动执行返航、降落等操作'),
                      en:
                          'When enabled, the system can auto-execute RTL/landing on severe anomalies'),
                  icon: Icons.shield_outlined,
                  accentColor: AgcStatus.warning,
                  value: _allowEmergencyControl,
                  onChanged: (value) {
                    setState(() => _allowEmergencyControl = value);
                    if (value) _showEmergencyControlWarning();
                  },
                ),
              ],
            ),
            AgcSettingsSection(
              title: l10n.anomalyDetectionThreshold,
              accentColor: AgcPalette.flightControl,
              children: [
                AgcSliderTile(
                  title: l10n.altitudeDescentRateThreshold,
                  icon: Icons.trending_down,
                  accentColor: AgcPalette.flightControl,
                  value: _descentRateThreshold,
                  min: 2.0,
                  max: 20.0,
                  divisions: 18,
                  valueLabel: '${_descentRateThreshold.toStringAsFixed(1)} m/s',
                  onChanged: (v) => setState(() => _descentRateThreshold = v),
                ),
                AgcSliderTile(
                  title: l10n.attitudeAngleThreshold,
                  icon: Icons.rotate_90_degrees_ccw,
                  accentColor: AgcPalette.flightControl,
                  value: _attitudeAngleThreshold,
                  min: 30.0,
                  max: 90.0,
                  divisions: 12,
                  valueLabel: '${_attitudeAngleThreshold.toStringAsFixed(0)}°',
                  onChanged: (v) => setState(() => _attitudeAngleThreshold = v),
                ),
                AgcSliderTile(
                  title: l10n.angularVelocityThreshold,
                  icon: Icons.speed,
                  accentColor: AgcPalette.flightControl,
                  value: _angularVelocityThreshold,
                  min: 100.0,
                  max: 500.0,
                  divisions: 20,
                  valueLabel:
                      '${_angularVelocityThreshold.toStringAsFixed(0)} deg/s',
                  onChanged: (v) =>
                      setState(() => _angularVelocityThreshold = v),
                ),
              ],
            ),
            AgcSettingsSection(
              title: l10n.alarmSettings,
              accentColor: AgcPalette.connection,
              children: [
                AgcSwitchTile(
                  title: _t(zh: '启用语音告警', en: 'Enable voice alerts'),
                  subtitle: _t(
                      zh: AppText.ui('检测到严重异常时播放语音提示'),
                      en: 'Play voice prompts on severe anomalies'),
                  icon: Icons.campaign_outlined,
                  accentColor: AgcPalette.connection,
                  value: _enableVoiceAlerts,
                  onChanged: (value) =>
                      setState(() => _enableVoiceAlerts = value),
                ),
              ],
            ),
          ],
        ),
    );
  }

  void _showEmergencyControlWarning() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          _t(zh: '紧急控制警告', en: 'Emergency control warning'),
          style: const TextStyle(color: AgcStatus.warning),
        ),
        content: Text(
          _t(
              zh:
                  AppText.ui('启用紧急控制后，系统可以在检测到严重异常时自动执行返航、降落等操作。\n\n请确保您理解此功能的风险，并仅在安全环境下使用。\n\n系统不对紧急控制操作造成的任何后果负责。'),
              en:
                  'After emergency control is enabled, the system can automatically execute RTL, landing, and similar actions when severe anomalies are detected.\n\nPlease ensure you understand the risks and use this feature only in a safe environment.\n\nThe system is not responsible for any consequences caused by emergency control operations.'),
        ),
        actions: [
          TextButton(
            onPressed: () {
              setState(() => _allowEmergencyControl = false);
              Navigator.pop(context);
            },
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context)!.iUnderstandTheRisk),
          ),
        ],
      ),
    );
  }
}
