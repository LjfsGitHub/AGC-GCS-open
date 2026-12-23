/// AM32 EEPROM layout (from am32-configurator `src/eeprom.ts`).

class EepromFieldDef {
  final int offset;
  final int size;
  final int? minEepromVersion;
  final int? maxEepromVersion;

  const EepromFieldDef({
    required this.offset,
    required this.size,
    this.minEepromVersion,
    this.maxEepromVersion,
  });
}

class Am32EepromLayout {
  Am32EepromLayout._();

  static const layoutSize = 0xB8;

  static const fields = <String, EepromFieldDef>{
    'BOOT_BYTE': EepromFieldDef(offset: 0x00, size: 1),
    'LAYOUT_REVISION': EepromFieldDef(offset: 0x01, size: 1),
    'BOOT_LOADER_REVISION': EepromFieldDef(offset: 0x02, size: 1),
    'MAIN_REVISION': EepromFieldDef(offset: 0x03, size: 1),
    'SUB_REVISION': EepromFieldDef(offset: 0x04, size: 1),
    'MAX_RAMP': EepromFieldDef(offset: 0x05, size: 1, minEepromVersion: 3),
    'MINIMUM_DUTY_CYCLE':
        EepromFieldDef(offset: 0x06, size: 1, minEepromVersion: 3),
    'DISABLE_STICK_CALIBRATION':
        EepromFieldDef(offset: 0x07, size: 1, minEepromVersion: 3),
    'ABSOLUTE_VOLTAGE_CUTOFF':
        EepromFieldDef(offset: 0x08, size: 1, minEepromVersion: 3),
    'CURRENT_P': EepromFieldDef(offset: 0x09, size: 1, minEepromVersion: 3),
    'CURRENT_I': EepromFieldDef(offset: 0x0A, size: 1, minEepromVersion: 3),
    'CURRENT_D': EepromFieldDef(offset: 0x0B, size: 1, minEepromVersion: 3),
    'ACTIVE_BRAKE_POWER':
        EepromFieldDef(offset: 0x0C, size: 1, minEepromVersion: 3),
    'MOTOR_DIRECTION': EepromFieldDef(offset: 0x11, size: 1),
    'BIDIRECTIONAL_MODE': EepromFieldDef(offset: 0x12, size: 1),
    'SINUSOIDAL_STARTUP': EepromFieldDef(offset: 0x13, size: 1),
    'COMPLEMENTARY_PWM': EepromFieldDef(offset: 0x14, size: 1),
    'VARIABLE_PWM_FREQUENCY': EepromFieldDef(offset: 0x15, size: 1),
    'STUCK_ROTOR_PROTECTION': EepromFieldDef(offset: 0x16, size: 1),
    'TIMING_ADVANCE': EepromFieldDef(offset: 0x17, size: 1),
    'PWM_FREQUENCY': EepromFieldDef(offset: 0x18, size: 1),
    'STARTUP_POWER': EepromFieldDef(offset: 0x19, size: 1),
    'MOTOR_KV': EepromFieldDef(offset: 0x1A, size: 1),
    'MOTOR_POLES': EepromFieldDef(offset: 0x1B, size: 1),
    'BRAKE_ON_STOP': EepromFieldDef(offset: 0x1C, size: 1),
    'STALL_PROTECTION': EepromFieldDef(offset: 0x1D, size: 1),
    'BEEP_VOLUME': EepromFieldDef(offset: 0x1E, size: 1),
    'INTERVAL_TELEMETRY': EepromFieldDef(offset: 0x1F, size: 1),
    'SERVO_LOW_THRESHOLD': EepromFieldDef(offset: 0x20, size: 1),
    'SERVO_HIGH_THRESHOLD': EepromFieldDef(offset: 0x21, size: 1),
    'SERVO_NEUTRAL': EepromFieldDef(offset: 0x22, size: 1),
    'SERVO_DEAD_BAND': EepromFieldDef(offset: 0x23, size: 1),
    'LOW_VOLTAGE_CUTOFF': EepromFieldDef(offset: 0x24, size: 1),
    'LOW_VOLTAGE_THRESHOLD': EepromFieldDef(offset: 0x25, size: 1),
    'RC_CAR_REVERSING': EepromFieldDef(offset: 0x26, size: 1),
    'USE_HALL_SENSORS': EepromFieldDef(offset: 0x27, size: 1),
    'SINE_MODE_RANGE': EepromFieldDef(offset: 0x28, size: 1),
    'BRAKE_STRENGTH': EepromFieldDef(offset: 0x29, size: 1),
    'RUNNING_BRAKE_LEVEL': EepromFieldDef(offset: 0x2A, size: 1),
    'TEMPERATURE_LIMIT': EepromFieldDef(offset: 0x2B, size: 1),
    'CURRENT_LIMIT': EepromFieldDef(offset: 0x2C, size: 1),
    'SINE_MODE_POWER': EepromFieldDef(offset: 0x2D, size: 1),
    'ESC_PROTOCOL': EepromFieldDef(offset: 0x2E, size: 1),
    'AUTO_ADVANCE': EepromFieldDef(offset: 0x2F, size: 1),
    'STARTUP_MELODY': EepromFieldDef(offset: 0x30, size: 128),
    'CAN_SETTINGS': EepromFieldDef(offset: 0xB0, size: 16),
  };

  static bool fieldVisible(String key, int layoutRevision) {
    final def = fields[key];
    if (def == null) return false;
    if (def.minEepromVersion != null && layoutRevision < def.minEepromVersion!) {
      return false;
    }
    if (def.maxEepromVersion != null && layoutRevision > def.maxEepromVersion!) {
      return false;
    }
    return true;
  }
}
