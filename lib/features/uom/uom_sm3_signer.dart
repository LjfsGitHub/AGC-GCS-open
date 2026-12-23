import 'dart:convert';
import 'dart:typed_data';

class UomSm3Signer {
  static const int _blockSize = 64;

  Uint8List digest(Uint8List input) {
    final data = _pad(input);
    int a = 0x7380166F;
    int b = 0x4914B2B9;
    int c = 0x172442D7;
    int d = 0xDA8A0600;
    int e = 0xA96F30BC;
    int f = 0x163138AA;
    int g = 0xE38DEE4D;
    int h = 0xB0FB0E4E;

    for (int offset = 0; offset < data.length; offset += 64) {
      final w = List<int>.filled(68, 0);
      final w1 = List<int>.filled(64, 0);
      for (int i = 0; i < 16; i += 1) {
        final p = offset + i * 4;
        w[i] = ((data[p] & 0xFF) << 24) |
            ((data[p + 1] & 0xFF) << 16) |
            ((data[p + 2] & 0xFF) << 8) |
            (data[p + 3] & 0xFF);
      }
      for (int j = 16; j < 68; j += 1) {
        final x = w[j - 16] ^ w[j - 9] ^ _rotl(w[j - 3], 15);
        w[j] = (_p1(x) ^ _rotl(w[j - 13], 7) ^ w[j - 6]) & 0xFFFFFFFF;
      }
      for (int j = 0; j < 64; j += 1) {
        w1[j] = (w[j] ^ w[j + 4]) & 0xFFFFFFFF;
      }

      int aa = a;
      int bb = b;
      int cc = c;
      int dd = d;
      int ee = e;
      int ff = f;
      int gg = g;
      int hh = h;
      for (int j = 0; j < 64; j += 1) {
        final ss1 =
            _rotl((_rotl(aa, 12) + ee + _rotl(_t(j), j)) & 0xFFFFFFFF, 7);
        final ss2 = ss1 ^ _rotl(aa, 12);
        final tt1 = (_ff(aa, bb, cc, j) + dd + ss2 + w1[j]) & 0xFFFFFFFF;
        final tt2 = (_gg(ee, ff, gg, j) + hh + ss1 + w[j]) & 0xFFFFFFFF;
        dd = cc;
        cc = _rotl(bb, 9);
        bb = aa;
        aa = tt1;
        hh = gg;
        gg = _rotl(ff, 19);
        ff = ee;
        ee = _p0(tt2);
      }
      a = (a ^ aa) & 0xFFFFFFFF;
      b = (b ^ bb) & 0xFFFFFFFF;
      c = (c ^ cc) & 0xFFFFFFFF;
      d = (d ^ dd) & 0xFFFFFFFF;
      e = (e ^ ee) & 0xFFFFFFFF;
      f = (f ^ ff) & 0xFFFFFFFF;
      g = (g ^ gg) & 0xFFFFFFFF;
      h = (h ^ hh) & 0xFFFFFFFF;
    }

    final out = BytesBuilder(copy: false);
    for (final v in <int>[a, b, c, d, e, f, g, h]) {
      out.add(<int>[
        (v >> 24) & 0xFF,
        (v >> 16) & 0xFF,
        (v >> 8) & 0xFF,
        v & 0xFF,
      ]);
    }
    return out.toBytes();
  }

  String digestHex(Uint8List input) => _toHex(digest(input));

  /// 按文档语义：sign = HMAC-SM3(key=appKey, message=requestBodyHexStringNoSpace)
  String hmacHex({
    required String appKey,
    required String requestBodyHexStringNoSpace,
  }) {
    final key = utf8.encode(appKey);
    final message = utf8.encode(requestBodyHexStringNoSpace);
    return _toHex(_hmac(Uint8List.fromList(key), Uint8List.fromList(message)));
  }

  Uint8List _hmac(Uint8List key, Uint8List message) {
    Uint8List normalized = key;
    if (normalized.length > _blockSize) {
      normalized = digest(normalized);
    }
    if (normalized.length < _blockSize) {
      normalized = Uint8List.fromList(
        <int>[
          ...normalized,
          ...List<int>.filled(_blockSize - normalized.length, 0)
        ],
      );
    }

    final oKey = Uint8List(_blockSize);
    final iKey = Uint8List(_blockSize);
    for (int i = 0; i < _blockSize; i += 1) {
      oKey[i] = normalized[i] ^ 0x5C;
      iKey[i] = normalized[i] ^ 0x36;
    }

    final inner = BytesBuilder(copy: false)
      ..add(iKey)
      ..add(message);
    final innerDigest = digest(inner.toBytes());
    final outer = BytesBuilder(copy: false)
      ..add(oKey)
      ..add(innerDigest);
    return digest(outer.toBytes());
  }

  Uint8List _pad(Uint8List input) {
    final bitLen = input.length * 8;
    final padLen = ((56 - (input.length + 1) % 64) + 64) % 64;
    final out = BytesBuilder(copy: false)
      ..add(input)
      ..add(<int>[0x80])
      ..add(List<int>.filled(padLen, 0))
      ..add(_encodeLen64(bitLen));
    return out.toBytes();
  }

  Uint8List _encodeLen64(int bitLen) {
    final b = Uint8List(8);
    for (int i = 0; i < 8; i += 1) {
      b[7 - i] = (bitLen >> (8 * i)) & 0xFF;
    }
    return b;
  }

  int _rotl(int v, int n) {
    final s = n % 32;
    return ((v << s) | ((v & 0xFFFFFFFF) >> (32 - s))) & 0xFFFFFFFF;
  }

  int _t(int j) => j < 16 ? 0x79CC4519 : 0x7A879D8A;

  int _ff(int x, int y, int z, int j) =>
      j < 16 ? (x ^ y ^ z) : ((x & y) | (x & z) | (y & z));

  int _gg(int x, int y, int z, int j) =>
      j < 16 ? (x ^ y ^ z) : ((x & y) | ((~x) & z));

  int _p0(int x) => (x ^ _rotl(x, 9) ^ _rotl(x, 17)) & 0xFFFFFFFF;
  int _p1(int x) => (x ^ _rotl(x, 15) ^ _rotl(x, 23)) & 0xFFFFFFFF;

  String _toHex(Uint8List bytes) {
    final sb = StringBuffer();
    for (final b in bytes) {
      sb.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return sb.toString();
  }
}
