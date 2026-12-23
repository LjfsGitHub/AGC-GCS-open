import '../model/eeprom_layout.dart';

class Am32SettingFieldDef {
  final String key;
  final String label;
  final Am32SettingWidgetKind kind;
  final int min;
  final int max;
  final int? minEepromVersion;

  const Am32SettingFieldDef({
    required this.key,
    required this.label,
    this.kind = Am32SettingWidgetKind.slider,
    this.min = 0,
    this.max = 255,
    this.minEepromVersion,
  });
}

enum Am32SettingWidgetKind { slider, toggle, rtttl }

abstract final class Am32SettingsCatalog {
  static const baseFields = [
    Am32SettingFieldDef(
      key: 'MOTOR_DIRECTION',
      label: 'Motor direction',
      max: 1,
    ),
    Am32SettingFieldDef(
      key: 'BIDIRECTIONAL_MODE',
      label: 'Bidirectional mode',
      kind: Am32SettingWidgetKind.toggle,
    ),
    Am32SettingFieldDef(
      key: 'SINUSOIDAL_STARTUP',
      label: 'Sinusoidal startup',
      kind: Am32SettingWidgetKind.toggle,
    ),
    Am32SettingFieldDef(
      key: 'TIMING_ADVANCE',
      label: 'Timing advance',
      min: 0,
      max: 32,
    ),
    Am32SettingFieldDef(
      key: 'PWM_FREQUENCY',
      label: 'PWM frequency',
      min: 0,
      max: 48,
    ),
    Am32SettingFieldDef(
      key: 'STARTUP_POWER',
      label: 'Startup power',
      min: 0,
      max: 100,
    ),
    Am32SettingFieldDef(
      key: 'MOTOR_POLES',
      label: 'Motor poles',
      min: 2,
      max: 64,
    ),
    Am32SettingFieldDef(
      key: 'BEEP_VOLUME',
      label: 'Beep volume',
      min: 0,
      max: 11,
    ),
    Am32SettingFieldDef(
      key: 'ESC_PROTOCOL',
      label: 'ESC protocol',
      min: 0,
      max: 4,
    ),
    Am32SettingFieldDef(
      key: 'TEMPERATURE_LIMIT',
      label: 'Temperature limit',
      min: 0,
      max: 255,
    ),
    Am32SettingFieldDef(
      key: 'CURRENT_LIMIT',
      label: 'Current limit',
      min: 0,
      max: 255,
    ),
    Am32SettingFieldDef(
      key: 'STALL_PROTECTION',
      label: 'Stall protection',
      kind: Am32SettingWidgetKind.toggle,
    ),
    Am32SettingFieldDef(
      key: 'STUCK_ROTOR_PROTECTION',
      label: 'Stuck rotor protection',
      kind: Am32SettingWidgetKind.toggle,
    ),
  ];

  static const tuneFields = [
    Am32SettingFieldDef(
      key: 'STARTUP_MELODY',
      label: 'Startup melody (RTTTL)',
      kind: Am32SettingWidgetKind.rtttl,
    ),
  ];

  static List<Am32SettingFieldDef> visibleFields(
    List<Am32SettingFieldDef> defs,
    int layoutRevision,
  ) {
    return defs.where((d) {
      if (d.minEepromVersion != null &&
          layoutRevision < d.minEepromVersion!) {
        return false;
      }
      return Am32EepromLayout.fieldVisible(d.key, layoutRevision);
    }).toList();
  }
}
