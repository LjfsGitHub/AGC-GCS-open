import '../providers/msp_provider.dart';

/// Shared helpers to match INAV Configurator save flows.
///
/// Many INAV tabs follow one of these patterns:
/// - Write settings -> commit to EEPROM -> reboot -> auto reconnect
/// - Write settings -> commit to EEPROM (no reboot)
/// - Reboot (after some command) -> auto reconnect
class InavSaveFlow {
  static Future<void> commitAndRebootThenReconnect({
    required MspProvider msp,
    required Future<void> Function() commitToEeprom,
    required Future<void> Function() reboot,
  }) async {
    await commitToEeprom();
    await reboot();
    await msp.reconnectAfterReboot();
  }

  static Future<void> rebootThenReconnect({
    required MspProvider msp,
    required Future<void> Function() reboot,
  }) async {
    await reboot();
    await msp.reconnectAfterReboot();
  }
}
