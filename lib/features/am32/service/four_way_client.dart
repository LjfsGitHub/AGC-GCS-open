import 'dart:typed_data';

import '../am32_failure.dart';
import '../am32_l10n.dart';
import '../model/mcu_info.dart';
import '../protocol/four_way_codec.dart';
import '../service/am32_serial_link.dart';
import '../service/settings_codec.dart';

typedef Am32LogFn = void Function(String message);
typedef Am32LogErrorFn = void Function(Object error);

class FourWayClient {
  FourWayClient(this._link, {this.log, this.logError, this.strings});

  final Am32SerialLink _link;
  final Am32LogFn? log;
  final Am32LogErrorFn? logError;
  Am32Strings? strings;

  Duration _timeout = const Duration(milliseconds: 200);
  int _retries = 10;

  void configure({Duration? timeout, int? retries}) {
    if (timeout != null) _timeout = timeout;
    if (retries != null) _retries = retries;
  }

  Future<FourWayResponse?> sendWithPromise(
    FourWayCommand command, {
    List<int> params = const [0],
    int address = 0,
    int? retries,
    Duration? timeout,
  }) async {
    final maxTry = retries ?? _retries;
    final to = timeout ?? _timeout;
    for (var attempt = 0; attempt < maxTry; attempt++) {
      try {
        final packet = FourWayCodec.makePackage(command, params, address);
        final buf = await _link.transact(
          packet,
          timeout: to,
          hasCompleteResponse: (b) {
            try {
              return FourWayCodec.findResponse(b) != null;
            } catch (_) {
              return false;
            }
          },
        );
        final resp = FourWayCodec.findResponse(buf);
        if (resp == null) continue;
        if (command == FourWayCommand.interfaceExit) return resp;
        if (resp.isOk) return resp;
        logError?.call(Am32Failure.fourWayAck(resp.ack, command.code));
      } catch (e) {
        logError?.call(e);
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    return null;
  }

  Future<FourWayResponse?> readAddress(int address, int bytes) {
    final paramLen = bytes == 256 ? 0 : bytes;
    return sendWithPromise(
      FourWayCommand.deviceRead,
      params: [paramLen],
      address: address,
    );
  }

  Future<Am32EscInfo> getInfo(int target, {int initRetries = 2}) async {
    final flash = await sendWithPromise(
      FourWayCommand.deviceInitFlash,
      params: [target],
      retries: initRetries,
    );
    if (flash == null) {
      throw Am32Failure.initFlash(target + 1);
    }
    var info = am32EscInfoFromFourWayParams(flash.params);
    final mcu = Am32McuRegistry.getVariant(info.meta.signature);

    final fileNameRead = await readAddress(mcu.eepromOffset - 32, 32);
    if (fileNameRead != null) {
      final zero = fileNameRead.params.indexOf(0);
      final end = zero >= 0 ? zero : fileNameRead.params.length;
      final fileName =
          String.fromCharCodes(fileNameRead.params.sublist(0, end));
      if (RegExp(r'[A-Z0-9_]+').hasMatch(fileName)) {
        info.meta.fileName = fileName;
        final idx = fileName.lastIndexOf('_');
        if (idx >= 0) {
          info.meta.mcuType = fileName.substring(idx + 1);
        }
      }
    }

    if (info.meta.input != 0) {
      info.bootloader.input = info.meta.input;
      info.bootloader.valid = false;
    }

    info.layoutSize = Am32McuRegistry.layoutSize;
    final settingsRead =
        await readAddress(mcu.eepromOffset, info.layoutSize);
    if (settingsRead == null) {
      throw const Am32Failure(Am32Msg.readEepromFailed);
    }
    final layoutRev = settingsRead.params.length > 1
        ? settingsRead.params[1]
        : 0;
    info.settings = Am32SettingsCodec.bufferToSettings(
      settingsRead.params,
      layoutRev,
    );
    info.settingsBuffer = Uint8List.fromList(settingsRead.params);

    final pinParse =
        Am32McuRegistry.parseBootLoaderPin(info.bootloader.input);
    if (pinParse.$1) {
      info.bootloader.valid = true;
      info.bootloader.pin = pinParse.$2;
      info.bootloader.version =
          (info.settings['BOOT_LOADER_REVISION'] as int?) ?? 0;
    }

    info.displayName = info.meta.fileName ?? mcu.name;
    info.firmwareName = info.firmwareVersionLabel;
    return info;
  }

  Future<Uint8List?> writeSettings(int target, Am32EscInfo esc) async {
    final flash = await sendWithPromise(
      FourWayCommand.deviceInitFlash,
      params: [target],
    );
    if (flash == null) return null;

    final layoutRev = (esc.settings['LAYOUT_REVISION'] as int?) ?? 0;
    final newSettings = Am32SettingsCodec.objectToSettingsArray(
      esc.settings,
      layoutRev,
    );
    if (newSettings.length != esc.settingsBuffer.length) {
      throw const Am32Failure(Am32Msg.settingsLengthMismatch);
    }
    if (Am32SettingsCodec.settingsEqual(newSettings, esc.settingsBuffer)) {
      log?.call(
        strings?.logNoChanges(target + 1) ??
            'No changes for ESC #${target + 1}',
      );
      return newSettings;
    }

    final mcu = Am32McuRegistry.getVariant(esc.meta.signature);
    final writeResp = await sendWithPromise(
      FourWayCommand.deviceWrite,
      params: newSettings,
      address: mcu.eepromOffset,
      timeout: const Duration(milliseconds: 500),
    );
    if (writeResp == null || !writeResp.isOk) {
      throw Am32Failure.writeFailed(target + 1);
    }
    log?.call(
      strings?.logWroteSettings(target + 1) ??
          'Wrote settings to ESC #${target + 1}',
    );
    return newSettings;
  }

  Future<void> interfaceExit() async {
    await sendWithPromise(FourWayCommand.interfaceExit, retries: 3);
  }
}
