import '../../protocol/msp/msp_frame.dart';
import '../../utils/msp_probe_validation.dart';
import 'msp_client.dart';

/// 主动 MSP 探测：校验 API_VERSION 响应，避免 MAVLink 噪声假成功。
Future<bool> probeMspApiVersion(MspClient client) async {
  MspResponse? resp;
  try {
    resp = await client
        .request(
          code: 1,
          version: MspProtocolVersion.v1,
          timeout: const Duration(milliseconds: 500),
          retries: 1,
          allowWhenNonMspProtocol: true,
        )
        .timeout(const Duration(seconds: 2));
  } catch (_) {
    try {
      resp = await client
          .request(
            code: 1,
            version: MspProtocolVersion.v2,
            timeout: const Duration(milliseconds: 600),
            retries: 1,
            allowWhenNonMspProtocol: true,
          )
          .timeout(const Duration(seconds: 2));
    } catch (_) {
      return false;
    }
  }
  return isPlausibleMspApiVersionPayload(resp.payload);
}
