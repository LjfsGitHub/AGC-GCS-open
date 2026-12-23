import '../am32_failure.dart';
import '../am32_l10n.dart';
import '../model/mcu_info.dart';
import 'am32_msp_passthrough.dart';
import 'am32_serial_link.dart';
import 'direct_client.dart';
import 'four_way_client.dart';
import 'settings_codec.dart';

typedef Am32LogFn = void Function(String message);
typedef Am32LogErrorFn = void Function(Object error);

/// Orchestrates Read/Save for AM32 over passthrough or direct USB.
class Am32EscSession {
  Am32EscSession({
    required Am32ConnectionMode mode,
    Am32SerialLink? link,
    this.strings,
    this.log,
    this.logError,
  })  : mode = mode,
        _link = link ?? Am32SerialLink();

  final Am32ConnectionMode mode;
  final Am32SerialLink _link;
  Am32Strings? strings;
  final Am32LogFn? log;
  final Am32LogErrorFn? logError;

  final List<Am32EscSlot> slots = [];
  bool isFourWay = false;
  bool isDirect = false;
  bool isLoading = false;
  bool isSaving = false;
  int expectedCount = 0;

  FourWayClient? _fourWay;
  Am32DirectClient? _direct;
  Am32MspPassthroughClient? _msp;

  bool get isActive => _link.isOpen;

  void bindStrings(Am32Strings value) {
    strings = value;
    _fourWay?.strings = value;
    _msp?.strings = value;
  }

  Future<void> start() async {
    await _link.open();
    final timeout = mode.defaultTimeout;
    final retries = 10 * mode.retryMultiplier;
    _fourWay = FourWayClient(
      _link,
      log: log,
      logError: logError,
      strings: strings,
    )..configure(timeout: timeout, retries: retries);
    _msp = Am32MspPassthroughClient(
      _link,
      log: log,
      logError: logError,
      strings: strings,
    );
    _direct = Am32DirectClient(_link, log: log, logError: logError);
  }

  Future<void> stop() async {
    try {
      if (isFourWay && _fourWay != null) {
        await _fourWay!.interfaceExit();
      }
    } catch (_) {}
    isFourWay = false;
    isDirect = false;
    await _link.close();
  }

  Future<void> readAll() async {
    if (!_link.isOpen) await start();
    isLoading = true;
    slots.clear();

    if (mode == Am32ConnectionMode.directUsb) {
      isDirect = true;
      isFourWay = false;
      expectedCount = 1;
      final slot = Am32EscSlot(isLoading: true);
      slots.add(slot);
      try {
        slot.data = await _direct!.init();
      } catch (e) {
        slot.isError = true;
        logError?.call(e);
      }
      slot.isLoading = false;
      isLoading = false;
      return;
    }

    isDirect = false;
    if (!isFourWay) {
      var count = await _msp!.enterPassthrough(timeout: mode.defaultTimeout);
      await Future<void>.delayed(const Duration(seconds: 2));
      isFourWay = true;
      expectedCount = count ?? 0;
      if (expectedCount <= 0) {
        expectedCount = await _msp!.probeMotorCount() ?? 1;
      }
      log?.call(
        strings?.logExpectedEscCount(expectedCount) ??
            'Expected ESC count: $expectedCount',
      );
    }

    for (var i = 0; i < expectedCount; i++) {
      final slot = Am32EscSlot(isLoading: true);
      slots.add(slot);
      try {
        slot.data = await _fourWay!.getInfo(i);
        slot.data!.isSelected = true;
      } catch (e) {
        slot.isError = true;
        logError?.call(Am32EscSlotFailure(i + 1, e));
      }
      slot.isLoading = false;
    }
    isLoading = false;
  }

  Future<void> saveDirty() async {
    if (!_link.isOpen) return;
    isSaving = true;
    try {
      if (isDirect) {
        final esc = slots
            .map((s) => s.data)
            .whereType<Am32EscInfo>()
            .where((e) => e.settingsDirty)
            .firstOrNull;
        if (esc != null) {
          final mcu = Am32McuRegistry.getVariant(esc.meta.signature);
          final layoutRev = (esc.settings['LAYOUT_REVISION'] as int?) ?? 0;
          final arr = Am32SettingsCodec.objectToSettingsArray(
            esc.settings,
            layoutRev,
          );
          await _direct!.writeChunked(mcu.eepromOffset, arr);
          esc.settingsBuffer = arr;
          esc.settingsDirty = false;
        }
      } else if (isFourWay) {
        for (var i = 0; i < slots.length; i++) {
          final esc = slots[i].data;
          if (esc == null || slots[i].isError || !esc.settingsDirty) continue;
          final written = await _fourWay!.writeSettings(i, esc);
          if (written != null) {
            esc.settingsBuffer = written;
            esc.settingsDirty = false;
          }
        }
      }
    } finally {
      isSaving = false;
    }
  }

  void updateSetting(
    Am32EscInfo esc,
    String field,
    Object? value, {
    bool syncAll = false,
  }) {
    void apply(Am32EscInfo target) {
      target.settings[field] = value;
      target.settingsDirty = true;
    }

    if (syncAll) {
      for (final slot in slots) {
        if (slot.data != null && !slot.isError) apply(slot.data!);
      }
    } else {
      apply(esc);
    }
  }
}

extension _FirstOrNull<E> on Iterable<E> {
  E? get firstOrNull {
    final it = iterator;
    if (it.moveNext()) return it.current;
    return null;
  }
}
