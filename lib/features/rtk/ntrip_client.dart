import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class NtripException implements Exception {
  NtripException(this.message);
  final String message;
  @override
  String toString() => 'NtripException: $message';
}

/// Mission Planner [CommsNTRIP] 行为的精简实现：TCP/TLS、HTTP GET、Basic 认证、
/// 首行须含 200、拒绝 SOURCETABLE、二进制 body 流、周期 GGA。
class NtripCasterTransport {
  NtripCasterTransport._(this._socket, this._sink);

  final Socket _socket;
  final IOSink _sink;
  late final StreamSubscription<List<int>> _subscription;

  final List<int> _buf = [];
  bool _headersParsed = false;
  Completer<void>? _headerCompleter;

  final StreamController<List<int>> _body =
      StreamController<List<int>>.broadcast();

  Timer? _ggaTimer;

  double _ggaLat = 0;
  double _ggaLon = 0;
  double _ggaAlt = 0;

  Stream<List<int>> get body => _body.stream;

  static const _crlf2 = [0x0d, 0x0a, 0x0d, 0x0a];

  static String percentEncodeMissionPlannerStyle(String value) {
    final sb = StringBuffer();
    for (final c in value.runes) {
      final ch = String.fromCharCode(c);
      if ((c >= 48 && c <= 57) ||
          (c >= 65 && c <= 90) ||
          (c >= 97 && c <= 122) ||
          ch == '-' ||
          ch == '.' ||
          ch == '_' ||
          ch == '~' ||
          ch == '@' ||
          ch == '/' ||
          ch == ':') {
        sb.write(ch);
      } else {
        sb.write('%${c.toRadixString(16).padLeft(2, '0').toUpperCase()}');
      }
    }
    return sb.toString();
  }

  static Uri prepareUri(String rawUrl) {
    var url = rawUrl.trim();
    final atCount = '@'.allMatches(url).length;
    url = url.replaceAll('ntrip://', 'http://');
    url = percentEncodeMissionPlannerStyle(url);
    if (atCount > 1) {
      url = url.replaceFirst('%40', '@');
    }
    return Uri.parse(url);
  }

  static Future<NtripCasterTransport> connect({
    required Uri uri,
    required bool ntripV1,
    Duration timeout = const Duration(seconds: 25),
  }) async {
    final host = uri.host;
    // 与常见 NTRIP 一致：http 未写Port时默认 2101（非浏览器默认 80）
    final port = uri.hasPort ? uri.port : (uri.scheme == 'https' ? 443 : 2101);

    final plain = await Socket.connect(host, port, timeout: timeout);
    Socket socket = plain;
    if (uri.scheme == 'https') {
      socket = await SecureSocket.secure(plain, host: host);
    }

    final sink = socket;
    final transport = NtripCasterTransport._(socket, sink);
    transport._headerCompleter = Completer<void>();

    final userInfo = uri.userInfo;
    var authLine = '';
    if (userInfo.isNotEmpty) {
      final decoded = Uri.decodeComponent(userInfo);
      final token = base64Encode(utf8.encode(decoded));
      authLine = 'Authorization: Basic $token\r\n';
    }

    final pathAndQuery = uri.hasQuery ? '${uri.path}?${uri.query}' : uri.path;
    final request = ntripV1
        ? 'GET $pathAndQuery HTTP/1.0\r\n'
            'User-Agent: NTRIP AGC-Flutter/1.0\r\n'
            '$authLine'
            'Connection: close\r\n\r\n'
        : 'GET $pathAndQuery HTTP/1.1\r\n'
            'Host: $host:$port\r\n'
            'Ntrip-Version: Ntrip/2.0\r\n'
            'User-Agent: NTRIP AGC-Flutter/1.0\r\n'
            '$authLine'
            'Connection: close\r\n\r\n';

    sink.add(utf8.encode(request));
    await sink.flush();

    transport._subscription = socket.listen(
      transport._onSocketData,
      onError: (Object e, StackTrace st) {
        if (!(transport._headerCompleter?.isCompleted ?? true)) {
          transport._headerCompleter?.completeError(e, st);
        }
        if (!transport._body.isClosed) {
          transport._body.addError(e, st);
        }
      },
      onDone: () {
        if (!(transport._headerCompleter?.isCompleted ?? true)) {
          transport._headerCompleter?.completeError(
            NtripException('Connection closed before HTTP headers complete'),
          );
        }
        if (!transport._body.isClosed) {
          transport._body.close();
        }
      },
      cancelOnError: false,
    );

    await transport._headerCompleter!.future.timeout(timeout);

    return transport;
  }

  void _onSocketData(List<int> data) {
    if (!_headersParsed) {
      _buf.addAll(data);
      final idx = _indexOfSublist(_buf, _crlf2);
      if (idx < 0) return;

      final headerBytes = _buf.sublist(0, idx);
      _buf.removeRange(0, idx + 4);

      final headerText = utf8.decode(headerBytes, allowMalformed: true);
      final firstLine = headerText.split('\r\n').first.trim();
      if (!firstLine.contains('200')) {
        _headerCompleter
            ?.completeError(NtripException('Bad NTRIP response: $firstLine'));
        return;
      }
      if (firstLine.contains('SOURCETABLE')) {
        _headerCompleter?.completeError(
            NtripException('Got SOURCETABLE — check mount point URL'));
        return;
      }

      _headersParsed = true;
      if (!_headerCompleter!.isCompleted) {
        _headerCompleter!.complete();
      }
      if (_buf.isNotEmpty) {
        _body.add(Uint8List.fromList(List<int>.from(_buf)));
        _buf.clear();
      }
      return;
    }

    if (data.isNotEmpty) {
      _body.add(data is Uint8List ? data : Uint8List.fromList(data));
    }
  }

  static int _indexOfSublist(List<int> haystack, List<int> needle) {
    if (needle.isEmpty || haystack.length < needle.length) return -1;
    outer:
    for (var i = 0; i <= haystack.length - needle.length; i++) {
      for (var j = 0; j < needle.length; j++) {
        if (haystack[i + j] != needle[j]) continue outer;
      }
      return i;
    }
    return -1;
  }

  void updateGgaPosition(double latDeg, double lonDeg, double altM) {
    _ggaLat = latDeg;
    _ggaLon = lonDeg;
    _ggaAlt = altM;
  }

  void startPeriodicGga() {
    _ggaTimer?.cancel();
    _ggaTimer =
        Timer.periodic(const Duration(seconds: 30), (_) => sendGgaNow());
    sendGgaNow();
  }

  void stopPeriodicGga() {
    _ggaTimer?.cancel();
    _ggaTimer = null;
  }

  void sendGgaNow() {
    if (_ggaLat == 0 && _ggaLon == 0) return;
    final line = _buildGgaSentence(_ggaLat, _ggaLon, _ggaAlt);
    try {
      _sink.add(utf8.encode('$line\r\n'));
    } catch (_) {}
  }

  static String _buildGgaSentence(double lat, double lon, double altM) {
    final now = DateTime.now().toUtc();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final sec = now.second + now.millisecond / 1000.0;
    final ss = sec.toStringAsFixed(2).padLeft(5, '0');

    final latdms =
        lat.truncateToDouble() + (lat - lat.truncateToDouble()) * 0.6;
    final lngdms =
        lon.truncateToDouble() + (lon - lon.truncateToDouble()) * 0.6;
    final latStr = (latdms.abs() * 100).toStringAsFixed(2).padLeft(7, '0');
    final lonStr = (lngdms.abs() * 100).toStringAsFixed(2).padLeft(8, '0');

    final core =
        '\$GPGGA,$hh$mm$ss,$latStr,${lat < 0 ? 'S' : 'N'},$lonStr,${lon < 0 ? 'W' : 'E'},1,10,1.0,${altM.toStringAsFixed(2)},M,0.0,M,0.0,';
    return '$core*${_xorChecksum(core)}';
  }

  static String _xorChecksum(String sentence) {
    var checksum = 0;
    for (final c in sentence.codeUnits) {
      if (c == 0x24) continue;
      if (c == 0x2a) break;
      if (checksum == 0) {
        checksum = c;
      } else {
        checksum ^= c;
      }
    }
    return checksum.toRadixString(16).toUpperCase().padLeft(2, '0');
  }

  Future<void> close() async {
    stopPeriodicGga();
    await _subscription.cancel();
    try {
      await _socket.close();
    } catch (_) {}
    await _body.close();
  }
}
