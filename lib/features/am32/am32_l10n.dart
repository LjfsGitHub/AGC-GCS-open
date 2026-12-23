import '../../l10n/app_localizations.dart';
import 'am32_failure.dart';
import 'service/am32_serial_link.dart';

/// Localized AM32 user-visible strings (errors, logs, preflight).
class Am32Strings {
  Am32Strings(this.l10n);

  final AppLocalizations l10n;

  String errorLine(Object error) =>
      '${l10n.am32LogErrorPrefix}${formatAm32Error(l10n, error)}';

  String logExpectedEscCount(int count) =>
      l10n.am32LogExpectedEscCount(count);

  String logMspPassthroughCount(int count) =>
      l10n.am32LogMspPassthroughEscCount(count);

  String logNoChanges(int escOneBased) => l10n.am32LogNoChanges(escOneBased);

  String logWroteSettings(int escOneBased) =>
      l10n.am32LogWroteSettings(escOneBased);

  String preflight(Am32PreflightIssue issue) {
    switch (issue.id) {
      case Am32PreflightMsg.notConnected:
        return l10n.am32PreflightNotConnected;
      case Am32PreflightMsg.directNeedsUsb:
        return l10n.am32PreflightDirectNeedsUsb;
      case Am32PreflightMsg.directHint:
        return l10n.am32PreflightDirectHint;
      case Am32PreflightMsg.usbPassthroughNeedsUsb:
        return l10n.am32PreflightUsbPassthroughNeedsUsb;
      case Am32PreflightMsg.btNeedsBt:
        return l10n.am32PreflightBtNeedsBluetooth;
      case Am32PreflightMsg.btUnstable:
        return l10n.am32PreflightBtUnstable;
      case Am32PreflightMsg.notArdupilot:
        return l10n.am32PreflightNotArdupilot;
      case Am32PreflightMsg.suggestDshot:
        return l10n.am32PreflightSuggestDshot;
      case Am32PreflightMsg.blhOtype:
        return l10n.am32PreflightBlhOtype;
      case Am32PreflightMsg.blhMask:
        final channels = issue.args['channels'] as String? ?? '';
        if (channels.isEmpty) return l10n.am32PreflightBlhAuto;
        return l10n.am32PreflightBlhMask(channels);
      case Am32PreflightMsg.blhAuto:
        return l10n.am32PreflightBlhAuto;
      case Am32PreflightMsg.safety:
        return l10n.am32PreflightSafety;
    }
  }

  String connectionModeLabel(Am32ConnectionMode mode) {
    switch (mode) {
      case Am32ConnectionMode.apPassthroughUsb:
        return l10n.am32ConnectionApPassthroughUsb;
      case Am32ConnectionMode.apPassthroughBluetooth:
        return l10n.am32ConnectionApPassthroughBluetooth;
      case Am32ConnectionMode.directUsb:
        return l10n.am32ConnectionDirectUsb;
    }
  }
}

String formatAm32Error(AppLocalizations l10n, Object error) {
  if (error is Am32EscSlotFailure) {
    final cause = error.cause;
    // InitFlash / Write 文案本身已含 ESC 编号，避免「ESC #1: ESC #1: …」
    if (cause is Am32Failure &&
        (cause.code == Am32Msg.initFlashFailed ||
            cause.code == Am32Msg.writeFailed)) {
      return formatAm32Error(l10n, cause);
    }
    return l10n.am32ErrEscSlot(
      error.escOneBased,
      formatAm32Error(l10n, cause),
    );
  }
  if (error is Am32Failure) {
    switch (error.code) {
      case Am32Msg.serialWriteFailed:
        return l10n.am32ErrSerialWriteFailed;
      case Am32Msg.serialTimeout:
        return l10n.am32ErrSerialTimeout;
      case Am32Msg.notConnected:
        return l10n.am32ErrNotConnected;
      case Am32Msg.noDataStream:
        return l10n.am32ErrNoDataStream;
      case Am32Msg.initFlashFailed:
        return l10n.am32ErrInitFlashFailed(
          error.args['esc']! as int,
        );
      case Am32Msg.readEepromFailed:
        return l10n.am32ErrReadEepromFailed;
      case Am32Msg.settingsLengthMismatch:
        return l10n.am32ErrSettingsLengthMismatch;
      case Am32Msg.writeFailed:
        return l10n.am32ErrWriteFailed(error.args['esc']! as int);
      case Am32Msg.fourWayAck:
        return l10n.am32ErrFourWayAck(
          error.args['ack']! as int,
          error.args['cmd']! as int,
        );
      case Am32Msg.directInitWriteFailed:
        return l10n.am32ErrDirectInitWriteFailed;
      case Am32Msg.directInitNoResponse:
        return l10n.am32ErrDirectInitNoResponse;
      case Am32Msg.directInitShortResponse:
        return l10n.am32ErrDirectInitShortResponse;
      case Am32Msg.directSetAddressFailed:
        return l10n.am32ErrDirectSetAddressFailed;
      case Am32Msg.directReadFailed:
        return l10n.am32ErrDirectReadFailed;
      case Am32Msg.directSetAddressWriteFailed:
        return l10n.am32ErrDirectSetAddressWriteFailed;
      case Am32Msg.directSendBufferFailed:
        return l10n.am32ErrDirectSendBufferFailed;
      case Am32Msg.unknownMcu:
        final sig = error.args['signature']! as int;
        return l10n.am32ErrUnknownMcu(
          '0x${sig.toRadixString(16).toUpperCase()}',
        );
    }
  }
  if (error is Am32SerialException) {
    return _legacySerialException(l10n, error.message);
  }
  if (error is StateError) {
    final badState =
        RegExp(r'^Bad state: (.+)$').firstMatch(error.message);
    if (badState != null) {
      return _legacyStateError(l10n, badState.group(1)!);
    }
    return _legacyStateError(l10n, error.message);
  }
  final str = error.toString();
  if (str.startsWith('Am32SerialException: ')) {
    return _legacySerialException(l10n, str.substring('Am32SerialException: '.length));
  }
  return error.toString();
}

String _legacySerialException(AppLocalizations l10n, String message) {
  switch (message) {
    case 'Serial write failed':
      return l10n.am32ErrSerialWriteFailed;
    case 'Timeout waiting for response':
      return l10n.am32ErrSerialTimeout;
    default:
      return message;
  }
}

String _legacyStateError(AppLocalizations l10n, String message) {
  if (message == 'Not connected') return l10n.am32ErrNotConnected;
  if (message == 'No data stream') return l10n.am32ErrNoDataStream;
  final initFlash = RegExp(r'^InitFlash failed for ESC (\d+)$').firstMatch(message);
  if (initFlash != null) {
    return l10n.am32ErrInitFlashFailed(int.parse(initFlash.group(1)!));
  }
  if (message == 'Read EEPROM failed') return l10n.am32ErrReadEepromFailed;
  if (message == 'settings length mismatch') {
    return l10n.am32ErrSettingsLengthMismatch;
  }
  final writeFailed = RegExp(r'^Write failed ESC #(\d+)$').firstMatch(message);
  if (writeFailed != null) {
    return l10n.am32ErrWriteFailed(int.parse(writeFailed.group(1)!));
  }
  return l10n.am32ErrGeneric(message);
}

bool am32LogLineIsError(String line, AppLocalizations l10n) {
  return line.startsWith(l10n.am32LogErrorPrefix) ||
      line.startsWith('ERR:') ||
      line.startsWith('错误：');
}
