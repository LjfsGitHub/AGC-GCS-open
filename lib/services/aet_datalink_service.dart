import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'connection_service.dart';

/// 解析自 `!STATUS` 等的飞蛋数传（AET-DL）维护状态。
class AetDatalinkStatus {
  const AetDatalinkStatus({
    this.firmwareVersion,
    this.loraMode,
    this.modeSwitch,
    this.modeOverride,
    this.mode,
    this.networkIdHex,
    this.nodeAddr,
    this.masterMaskHex,
    this.encryption,
    this.radioReady,
    this.frequencyMhz,
    this.spreadingFactorHex,
    this.paired,
    this.p2pPrimary,
    this.p2pTxAllowed,
    this.slotActive,
    this.slotRole,
    this.txFrames,
    this.rxFrames,
    this.wifiApUp,
    this.wifiSsid,
    this.wifiIp,
    this.wifiStaCount,
    this.usbConnected,
    this.usbTxOk,
    this.usbTxDrop,
    this.peersSummary,
    this.rawStatusLine,
    this.lastUpdated,
  });

  final String? firmwareVersion;
  final String? loraMode;
  final int? modeSwitch;
  final int? modeOverride;
  final int? mode;
  final String? networkIdHex;
  final int? nodeAddr;
  final String? masterMaskHex;
  final bool? encryption;
  final bool? radioReady;
  final double? frequencyMhz;
  final String? spreadingFactorHex;
  final bool? paired;
  final bool? p2pPrimary;
  final bool? p2pTxAllowed;
  final bool? slotActive;
  final int? slotRole;
  final int? txFrames;
  final int? rxFrames;
  final bool? wifiApUp;
  final String? wifiSsid;
  final String? wifiIp;
  final int? wifiStaCount;
  final bool? usbConnected;
  final int? usbTxOk;
  final int? usbTxDrop;
  final String? peersSummary;
  final String? rawStatusLine;
  final DateTime? lastUpdated;

  AetDatalinkStatus copyWith({
    String? firmwareVersion,
    String? loraMode,
    String? peersSummary,
    String? rawStatusLine,
    DateTime? lastUpdated,
    bool? wifiApUp,
    String? wifiSsid,
    String? wifiIp,
    int? wifiStaCount,
  }) {
    return AetDatalinkStatus(
      firmwareVersion: firmwareVersion ?? this.firmwareVersion,
      loraMode: loraMode ?? this.loraMode,
      modeSwitch: modeSwitch,
      modeOverride: modeOverride,
      mode: mode,
      networkIdHex: networkIdHex,
      nodeAddr: nodeAddr,
      masterMaskHex: masterMaskHex,
      encryption: encryption,
      radioReady: radioReady,
      frequencyMhz: frequencyMhz,
      spreadingFactorHex: spreadingFactorHex,
      paired: paired,
      p2pPrimary: p2pPrimary,
      p2pTxAllowed: p2pTxAllowed,
      slotActive: slotActive,
      slotRole: slotRole,
      txFrames: txFrames,
      rxFrames: rxFrames,
      wifiApUp: wifiApUp ?? this.wifiApUp,
      wifiSsid: wifiSsid ?? this.wifiSsid,
      wifiIp: wifiIp ?? this.wifiIp,
      wifiStaCount: wifiStaCount ?? this.wifiStaCount,
      usbConnected: usbConnected,
      usbTxOk: usbTxOk,
      usbTxDrop: usbTxDrop,
      peersSummary: peersSummary ?? this.peersSummary,
      rawStatusLine: rawStatusLine ?? this.rawStatusLine,
      lastUpdated: lastUpdated ?? this.lastUpdated,
    );
  }
}

/// 旁路监听 [ConnectionService.dataStream]，发送 `!` 维护命令。
class AetDatalinkService extends ChangeNotifier {
  AetDatalinkService(this._connection);

  final ConnectionService _connection;

  static const Duration _commandTimeout = Duration(seconds: 2);
  static const Duration _pollInterval = Duration(seconds: 2);

  final List<int> _rxBuffer = [];
  StreamSubscription<List<int>>? _sub;
  Timer? _pollTimer;
  bool _active = false;
  bool _pollPaused = false;

  AetDatalinkStatus? _status;
  String? _lastActionMessage;
  String? _lastError;
  bool _busy = false;
  bool _userCommandInFlight = false;
  int _pollFailStreak = 0;
  DateTime? _lastStatusRequestAt;

  static const List<String> _maintPrefixes = [
    'STATUS ',
    'VERSION ',
    'LORA ',
    'PEERS ',
    'CLR ok',
    'PAIR started',
    'WORK ignored',
    'WORK ',
    'MUTE ok',
    'UNMUTE ok',
    'CMD unknown',
  ];

  AetDatalinkStatus? get status => _status;
  String? get lastActionMessage => _lastActionMessage;
  String? get lastError => _lastError;
  bool get busy => _userCommandInFlight;
  bool get isConnected => _connection.isConnected;
  String? get connectionLabel => _connection.currentUsbDeviceName;

  void setActive(bool active) {
    if (_active == active) return;
    _active = active;
    if (active) {
      _attachStream();
      _startPoll();
      unawaited(refreshStatus());
    } else {
      _stopPoll();
      _detachStream();
    }
  }

  void setPollPaused(bool paused) {
    _pollPaused = paused;
  }

  void _attachStream() {
    _sub?.cancel();
    _sub = null;
    final stream = _connection.dataStream;
    if (stream == null) return;
    _sub = stream.listen(_onData, onError: (_) {});
  }

  void _ensureStreamSubscribed() {
    if (!_active) return;
    if (_sub == null) _attachStream();
  }

  void _detachStream() {
    _sub?.cancel();
    _sub = null;
    _rxBuffer.clear();
  }

  void _startPoll() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(_pollInterval, (_) {
      if (!_active || _pollPaused || _busy) return;
      if (!_connection.isConnected) return;
      unawaited(sendCommand('!STATUS', expectReplyPrefix: 'STATUS'));
    });
  }

  void _stopPoll() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  void _onData(List<int> chunk) {
    if (!_active || chunk.isEmpty) return;
    _rxBuffer.addAll(chunk);
    const maxBuf = 16384;
    if (_rxBuffer.length > maxBuf) {
      _rxBuffer.removeRange(0, _rxBuffer.length - maxBuf);
    }
    _extractEmbeddedMaintLines();
    _drainNewlineLines();
  }

  void _drainNewlineLines() {
    while (true) {
      final nl = _rxBuffer.indexOf(0x0a);
      if (nl < 0) break;
      var lineBytes = List<int>.from(_rxBuffer.sublist(0, nl));
      _rxBuffer.removeRange(0, nl + 1);
      if (lineBytes.isNotEmpty && lineBytes.last == 0x0d) {
        lineBytes.removeLast();
      }
      if (lineBytes.isEmpty) continue;
      _tryHandleMaintBytes(lineBytes);
    }
  }

  void _extractEmbeddedMaintLines() {
    for (final prefix in _maintPrefixes) {
      final needle = prefix.codeUnits;
      var searchFrom = 0;
      while (searchFrom < _rxBuffer.length) {
        final idx = _indexOfSublist(_rxBuffer, needle, searchFrom);
        if (idx < 0) break;
        final nl = _rxBuffer.indexOf(0x0a, idx);
        if (nl < 0) break;
        _tryHandleMaintBytes(_rxBuffer.sublist(idx, nl));
        searchFrom = nl + 1;
      }
    }
  }

  int _indexOfSublist(List<int> haystack, List<int> needle, int start) {
    if (needle.isEmpty || start < 0 || start >= haystack.length) return -1;
    final limit = haystack.length - needle.length;
    for (var i = start; i <= limit; i++) {
      var match = true;
      for (var j = 0; j < needle.length; j++) {
        if (haystack[i + j] != needle[j]) {
          match = false;
          break;
        }
      }
      if (match) return i;
    }
    return -1;
  }

  void _tryHandleMaintBytes(List<int> lineBytes) {
    if (lineBytes.isEmpty) return;
    if (!_looksLikeMaintLine(lineBytes)) return;
    final line = utf8.decode(lineBytes, allowMalformed: true).trim();
    if (line.isEmpty) return;
    _handleMaintLine(line);
  }

  bool _looksLikeMaintLine(List<int> bytes) {
    if (bytes.isEmpty) return false;
    if (bytes.first == 0x21) return false; // '!'
    if (bytes.first == 0xfe || bytes.first == 0xfd) return false;
    for (final b in bytes) {
      if (b < 0x09 || (b > 0x0d && b < 0x20) || b > 0x7e) {
        return false;
      }
    }
    final s = ascii.decode(bytes, allowInvalid: true);
    return s.startsWith('STATUS ') ||
        s.startsWith('VERSION ') ||
        s.startsWith('LORA ') ||
        s.startsWith('PEERS ') ||
        s.startsWith('wifi=') ||
        s.startsWith('WIFI ') ||
        s.startsWith('CLR ') ||
        s.startsWith('PAIR ') ||
        s.startsWith('WORK ') ||
        s.startsWith('MUTE ') ||
        s.startsWith('UNMUTE ') ||
        s.startsWith('CMD ') ||
        s.startsWith('UART') ||
        s.startsWith('LORA fail') ||
        s.startsWith('LORA ok');
  }

  void _handleMaintLine(String line) {
    if (line.startsWith('STATUS ')) {
      _status = _parseStatusLine(line);
      _lastError = null;
      notifyListeners();
      return;
    }
    if (line.startsWith('VERSION ')) {
      final ver = line.substring(8).trim();
      _status = (_status ?? const AetDatalinkStatus()).copyWith(
        firmwareVersion: ver,
        lastUpdated: DateTime.now(),
      );
      notifyListeners();
      return;
    }
    if (line.startsWith('LORA ')) {
      final mode = line.substring(5).trim();
      if (mode.startsWith('ok ')) {
        _lastActionMessage = line;
        _status = (_status ?? const AetDatalinkStatus()).copyWith(
          loraMode: mode.replaceFirst('ok ', '').split(' ').first,
          lastUpdated: DateTime.now(),
        );
      } else if (mode.startsWith('fail')) {
        _lastError = line;
        _lastActionMessage = line;
      } else {
        _status = (_status ?? const AetDatalinkStatus()).copyWith(
          loraMode: mode,
          lastUpdated: DateTime.now(),
        );
      }
      notifyListeners();
      return;
    }
    if (line.startsWith('PEERS ')) {
      _status = (_status ?? const AetDatalinkStatus()).copyWith(
        peersSummary: line,
        lastUpdated: DateTime.now(),
      );
      _lastActionMessage = line;
      notifyListeners();
      return;
    }
    if (line.startsWith('wifi=')) {
      final map = _parseKeyValueTokens(line.split(' '));
      _status = (_status ?? const AetDatalinkStatus()).copyWith(
        wifiApUp: map['wifi'] == '1',
        wifiSsid: map['ssid'],
        wifiIp: map['ip'],
        wifiStaCount: int.tryParse(map['sta'] ?? ''),
        lastUpdated: DateTime.now(),
      );
      notifyListeners();
      return;
    }
    _lastActionMessage = line;
    notifyListeners();
  }

  AetDatalinkStatus _parseStatusLine(String line) {
    final tokens = line.split(RegExp(r'\s+'));
    final map = _parseKeyValueTokens(tokens.skip(1));
    return AetDatalinkStatus(
      firmwareVersion: map['ver'],
      loraMode: map['lora'],
      modeSwitch: int.tryParse(map['sw'] ?? ''),
      modeOverride: int.tryParse(map['ov'] ?? ''),
      mode: int.tryParse(map['mode'] ?? ''),
      networkIdHex: map['nid'],
      nodeAddr: int.tryParse(map['addr'] ?? ''),
      masterMaskHex: map['mask'],
      encryption: map['enc'] == '1',
      radioReady: map['radio'] == '1',
      frequencyMhz: double.tryParse(map['freq'] ?? ''),
      spreadingFactorHex: map['sf'],
      paired: map['pair'] == '1',
      p2pPrimary: map['pri'] == '1',
      p2pTxAllowed: map['turn'] == '1',
      slotActive: map['slot'] == '1',
      slotRole: int.tryParse(map['role'] ?? ''),
      txFrames: int.tryParse(map['txf'] ?? ''),
      rxFrames: int.tryParse(map['rxf'] ?? ''),
      wifiApUp: map['wifi'] == '1',
      wifiSsid: map['ssid'],
      wifiIp: map['ip'],
      wifiStaCount: int.tryParse(map['sta'] ?? ''),
      usbConnected: map['usb'] == '1',
      usbTxOk: int.tryParse(map['ok'] ?? ''),
      usbTxDrop: int.tryParse(map['drop'] ?? ''),
      rawStatusLine: line,
      lastUpdated: DateTime.now(),
    );
  }

  Map<String, String> _parseKeyValueTokens(Iterable<String> tokens) {
    final map = <String, String>{};
    for (final t in tokens) {
      final eq = t.indexOf('=');
      if (eq <= 0) continue;
      map[t.substring(0, eq)] = t.substring(eq + 1);
    }
    return map;
  }

  Future<bool> refreshStatus() => sendCommand(
        '!STATUS',
        expectReplyPrefix: 'STATUS',
      );

  Future<bool> pair() =>
      sendCommand('!PAIR', expectReplyPrefix: 'PAIR', userInitiated: true);

  Future<bool> clearNet() =>
      sendCommand('!CLR', expectReplyPrefix: 'CLR', userInitiated: true);

  Future<bool> work() => sendCommand('!WORK', userInitiated: true);

  Future<bool> setLora(String mode) => sendCommand(
        '!LORA ${mode.toUpperCase()}',
        expectReplyPrefix: 'LORA',
        userInitiated: true,
      );

  Future<bool> mute() =>
      sendCommand('!MUTE', expectReplyPrefix: 'MUTE', userInitiated: true);

  Future<bool> unmute() => sendCommand('!UNMUTE',
      expectReplyPrefix: 'UNMUTE', userInitiated: true);

  Future<bool> ping() => sendCommand('!PING', userInitiated: true);

  Future<bool> peers() => sendCommand('!PEERS',
      expectReplyPrefix: 'PEERS', userInitiated: true);

  Future<bool> sendCommand(
    String cmd, {
    String? expectReplyPrefix,
    bool userInitiated = false,
  }) async {
    if (!_connection.isConnected) {
      _lastError = 'not_connected';
      notifyListeners();
      return false;
    }
    _ensureStreamSubscribed();
    var line = cmd.trim();
    if (!line.startsWith('!')) line = '!$line';

    final requestAt = DateTime.now();
    if (expectReplyPrefix == 'STATUS') {
      _lastStatusRequestAt = requestAt;
    }

    if (userInitiated) {
      _userCommandInFlight = true;
    }
    _busy = true;
    _pollPaused = true;
    if (userInitiated) notifyListeners();

    final sent = await _connection.sendData(utf8.encode('$line\n'));
    if (!sent) {
      _finishCommand(
        userInitiated: userInitiated,
        success: false,
        sendFailed: true,
      );
      return false;
    }

    if (expectReplyPrefix == null) {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      _finishCommand(userInitiated: userInitiated, success: true);
      return true;
    }

    final deadline = requestAt.add(_commandTimeout);
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (expectReplyPrefix == 'STATUS' &&
          _status?.lastUpdated != null &&
          _lastStatusRequestAt != null &&
          !_status!.lastUpdated!.isBefore(_lastStatusRequestAt!)) {
        _finishCommand(userInitiated: userInitiated, success: true);
        return true;
      }
      if (_lastActionMessage != null &&
          _lastActionMessage!.startsWith(expectReplyPrefix)) {
        _finishCommand(userInitiated: userInitiated, success: true);
        return true;
      }
      if (_status?.peersSummary != null &&
          expectReplyPrefix == 'PEERS' &&
          _status!.peersSummary!.startsWith('PEERS') &&
          _status!.lastUpdated != null &&
          !_status!.lastUpdated!.isBefore(requestAt)) {
        _finishCommand(userInitiated: userInitiated, success: true);
        return true;
      }
      if (expectReplyPrefix == 'LORA' &&
          (_lastActionMessage?.startsWith('LORA') == true ||
              (_status?.loraMode != null &&
                  _status!.lastUpdated != null &&
                  !_status!.lastUpdated!.isBefore(requestAt)))) {
        _finishCommand(userInitiated: userInitiated, success: true);
        return true;
      }
    }

    _finishCommand(
      userInitiated: userInitiated,
      success: false,
      pollFailure: !userInitiated,
    );
    return false;
  }

  void _finishCommand({
    required bool userInitiated,
    required bool success,
    bool pollFailure = false,
    bool sendFailed = false,
  }) {
    _busy = false;
    _pollPaused = false;
    if (userInitiated) {
      _userCommandInFlight = false;
    }
    if (success) {
      _pollFailStreak = 0;
      _lastError = null;
    } else if (sendFailed) {
      _lastError = 'send_failed';
    } else if (userInitiated) {
      _lastError = 'timeout';
    } else if (pollFailure) {
      _pollFailStreak++;
      if (_pollFailStreak >= 3) {
        _lastError = 'timeout';
      }
    }
    notifyListeners();
  }

  @override
  void dispose() {
    setActive(false);
    super.dispose();
  }

  /// 单测/台架探针：注入维护行（不经过串口）。
  @visibleForTesting
  void debugIngestMaintLine(String line) => _handleMaintLine(line);

  /// 单测：注入原始字节（含 MAVLink 与嵌入式 STATUS）。
  @visibleForTesting
  void debugIngestBytes(List<int> chunk) => _onData(chunk);
}
