import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../protocol/msp/msp_frame.dart';
import '../../utils/app_text.dart';
import '../msp/msp_client.dart';
import '../msp/msp_codes.dart';

/// u-blox AssistNow（M8+ / UBX-MGA）下载 + 透传。
///
/// 官方 `js/ublox/UBLOX.js:14-22,192-227` 的 URL / 参数；
/// `js/ublox/UBLOX.js:62-141` 的 UBX 帧拆分；
/// `tabs/gps.js:641-668` 的按日期过滤 + 逐帧下发；
/// `js/msp/MSPHelper.js:3688-3690` 用 `MSP2_INAV_GPS_UBLOX_COMMAND`(0x2050)
/// 把完整 UBX 帧原样发给飞控。
class InavUbloxAssistNowService {
  final MspClient client;

  InavUbloxAssistNowService(this.client);

  static const onlineServer = 'online-live1.services.u-blox.com';
  static const offlineServer = 'offline-live1.services.u-blox.com';

  static Uri urlFor(bool online, String token) {
    if (online) {
      return Uri.parse('https://$onlineServer/GetOnlineData.ashx'
          '?token=$token;gnss=gps,gal,bds,glo,qzss'
          ';datatype=eph,alm,aux,pos;format=mga');
    }
    return Uri.parse('https://$offlineServer/GetOfflineData.ashx'
        '?token=$token;gnss=gps,gal,bds,glo;format=mga'
        ';period=5;resolution=1;alm=gps,gal,bds,glo;');
  }

  /// 把下载到的二进制按 UBX 帧边界切开（官方 splitUbloxData 的等价实现）。
  /// UBX 帧：0xB5 0x62 / class / id / lenLo / lenHi / payload / checksum×2。
  static List<Uint8List> splitUbxFrames(Uint8List bytes) {
    final frames = <Uint8List>[];
    for (var i = 0; i + 8 <= bytes.length; i++) {
      if (bytes[i] != 0xB5 || bytes[i + 1] != 0x62) continue;
      final len = bytes[i + 4] | (bytes[i + 5] << 8);
      final end = i + 8 + len;
      if (end > bytes.length) continue;
      frames.add(Uint8List.sublistView(bytes, i, end));
      i = end - 1;
    }
    return frames;
  }

  /// 官方 `isAssistnowDataRelevant`：UBX-MGA-ANO (0x13 0x20) 只下发
  /// 日期匹配的帧；其余帧全部下发。
  static bool isRelevant(Uint8List frame, DateTime nowUtc) {
    if (frame.length < 6 || frame[2] != 0x13 || frame[3] != 0x20) return true;
    if (frame.length < 13) return false;
    final year = nowUtc.year % 2000;
    return frame[10] == year &&
        frame[11] == nowUtc.month &&
        frame[12] == nowUtc.day + 1;
  }

  /// 下载并逐帧下发，返回实际下发的帧数。
  /// 单飞 MSP 队列：一帧一帧等 ACK（`gps.js:651-668` 的 MSPChainer 等价物）。
  Future<int> loadAndSend({
    required bool online,
    required String token,
    Duration timeout = const Duration(seconds: 20),
    void Function(int done, int total)? onProgress,
  }) async {
    final uri = urlFor(online, token.trim());
    final resp = await http.get(uri).timeout(timeout);
    if (resp.statusCode != 200) {
      throw StateError(AppText.tr('AssistNow 下载失败（HTTP ${resp.statusCode}）',
          'AssistNow download failed (HTTP ${resp.statusCode})'));
    }
    final frames = splitUbxFrames(resp.bodyBytes);
    if (frames.isEmpty) {
      throw StateError(AppText.tr('AssistNow 返回数据里没有 UBX 帧',
          'No UBX frames in AssistNow response'));
    }
    final now = DateTime.now().toUtc();
    var sent = 0;
    for (var i = 0; i < frames.length; i++) {
      if (isRelevant(frames[i], now)) {
        await client.request(
          code: MspCodes.msp2InavGpsUbxCommand,
          payload: frames[i],
          version: MspProtocolVersion.v2,
          timeout: const Duration(milliseconds: 800),
          retries: 1,
        );
        sent++;
      }
      onProgress?.call(i + 1, frames.length);
    }
    return sent;
  }
}
