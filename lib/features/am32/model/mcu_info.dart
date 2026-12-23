import 'dart:typed_data';

import '../am32_failure.dart';
import 'eeprom_layout.dart';

class Am32McuVariant {
  final String name;
  final int signature;
  final int pageSize;
  final int flashSize;
  final int flashOffset;
  final int firmwareStart;
  final int eepromOffset;

  const Am32McuVariant({
    required this.name,
    required this.signature,
    required this.pageSize,
    required this.flashSize,
    required this.flashOffset,
    required this.firmwareStart,
    required this.eepromOffset,
  });
}

class Am32McuRegistry {
  static const layoutSize = Am32EepromLayout.layoutSize;

  static const _variants = <int, Am32McuVariant>{
    0x1F06: Am32McuVariant(
      name: 'STM32F051',
      signature: 0x1F06,
      pageSize: 1024,
      flashSize: 65536,
      flashOffset: 0x08000000,
      firmwareStart: 0x1000,
      eepromOffset: 0x7C00,
    ),
    0x3506: Am32McuVariant(
      name: 'ARM64K',
      signature: 0x3506,
      pageSize: 1024,
      flashSize: 65536,
      flashOffset: 0x08000000,
      firmwareStart: 0x1000,
      eepromOffset: 0xF800,
    ),
    0x1506: Am32McuVariant(
      name: 'NXP ESC_8KB_PAGE',
      signature: 0x1506,
      pageSize: 1024,
      flashSize: 65536,
      flashOffset: 0x08000000,
      firmwareStart: 0x4000,
      eepromOffset: 0xE000,
    ),
  };

  static Am32McuVariant getVariant(int signature) {
    final v = _variants[signature];
    if (v == null) {
      throw Am32Failure.unknownMcu(signature);
    }
    return v;
  }

  static (bool valid, String pinLabel) parseBootLoaderPin(int pin) {
    const ports = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
    const pins = [
      '0',
      '1',
      '2',
      '3',
      '4',
      '5',
      '6',
      '7',
      '8',
      '9',
      '10',
      '11',
      '12',
      '13',
      '14',
      '15'
    ];
    final port = pin >> 4;
    final pinNumber = pin & 0xF;
    if (port >= 0 &&
        port < ports.length &&
        pinNumber >= 0 &&
        pinNumber < pins.length) {
      return (true, 'P${ports[port]}${pins[pinNumber]}');
    }
    return (false, '');
  }
}

class Am32McuException implements Exception {
  final String message;
  Am32McuException(this.message);
  @override
  String toString() => message;
}

class Am32EscMeta {
  int signature;
  int input;
  int interfaceMode;
  bool available;
  String? fileName;
  String? mcuType;

  Am32EscMeta({
    required this.signature,
    this.input = 0,
    this.interfaceMode = 0,
    this.available = true,
    this.fileName,
    this.mcuType,
  });
}

class Am32BootloaderInfo {
  int input;
  bool valid;
  String pin;
  int version;

  Am32BootloaderInfo({
    this.input = 0,
    this.valid = false,
    this.pin = '',
    this.version = 0,
  });
}

/// One ESC slot after a successful read.
class Am32EscInfo {
  Am32EscMeta meta;
  String displayName;
  String firmwareName;
  bool supported;
  Am32BootloaderInfo bootloader;
  int layoutSize;
  bool settingsDirty;
  Map<String, Object?> settings;
  Uint8List settingsBuffer;
  bool isSelected;

  Am32EscInfo({
    required this.meta,
    this.displayName = 'UNKNOWN',
    this.firmwareName = 'UNKNOWN',
    this.supported = true,
    Am32BootloaderInfo? bootloader,
    this.layoutSize = 0,
    this.settingsDirty = false,
    Map<String, Object?>? settings,
    Uint8List? settingsBuffer,
    this.isSelected = true,
  })  : bootloader = bootloader ?? Am32BootloaderInfo(),
        settings = settings ?? {},
        settingsBuffer = settingsBuffer ?? Uint8List(0);

  String get firmwareVersionLabel {
    final main = settings['MAIN_REVISION'];
    final sub = settings['SUB_REVISION'];
    if (main is int && sub is int) {
      return '$main.$sub';
    }
    return '?';
  }
}

class Am32EscSlot {
  bool isLoading;
  bool isError;
  Am32EscInfo? data;

  Am32EscSlot({
    this.isLoading = false,
    this.isError = false,
    this.data,
  });
}

Am32EscInfo am32EscInfoFromFourWayParams(Uint8List params) {
  return Am32EscInfo(
    meta: Am32EscMeta(
      signature: (params[1] << 8) | params[0],
      input: params.length > 2 ? params[2] : 0,
      interfaceMode: params.length > 3 ? params[3] : 0,
    ),
  );
}
