/// Structured AM32 errors/logs for localization at the UI layer.
enum Am32Msg {
  serialWriteFailed,
  serialTimeout,
  notConnected,
  noDataStream,
  initFlashFailed,
  readEepromFailed,
  settingsLengthMismatch,
  writeFailed,
  fourWayAck,
  directInitWriteFailed,
  directInitNoResponse,
  directInitShortResponse,
  directSetAddressFailed,
  directReadFailed,
  directSetAddressWriteFailed,
  directSendBufferFailed,
  unknownMcu,
}

class Am32Failure implements Exception {
  const Am32Failure(this.code, [this.args = const {}]);

  final Am32Msg code;
  final Map<String, Object?> args;

  factory Am32Failure.initFlash(int escOneBased) =>
      Am32Failure(Am32Msg.initFlashFailed, {'esc': escOneBased});

  factory Am32Failure.writeFailed(int escOneBased) =>
      Am32Failure(Am32Msg.writeFailed, {'esc': escOneBased});

  factory Am32Failure.fourWayAck(int ack, int cmd) =>
      Am32Failure(Am32Msg.fourWayAck, {'ack': ack, 'cmd': cmd});

  factory Am32Failure.unknownMcu(int signature) =>
      Am32Failure(Am32Msg.unknownMcu, {'signature': signature});
}

/// Wraps an error for a specific ESC slot (1-based index).
class Am32EscSlotFailure implements Exception {
  const Am32EscSlotFailure(this.escOneBased, this.cause);

  final int escOneBased;
  final Object cause;
}

enum Am32PreflightMsg {
  notConnected,
  directNeedsUsb,
  directHint,
  usbPassthroughNeedsUsb,
  btNeedsBt,
  btUnstable,
  notArdupilot,
  suggestDshot,
  blhOtype,
  blhMask,
  blhAuto,
  safety,
}

class Am32PreflightIssue {
  final Am32PreflightMsg id;
  final Map<String, Object?> args;
  final bool blocking;

  const Am32PreflightIssue(
    this.id, {
    this.args = const {},
    this.blocking = false,
  });
}
