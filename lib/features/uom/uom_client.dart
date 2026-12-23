import 'package:dio/dio.dart';

import '../../config/app_config.dart';
import 'uom_config.dart';

class UomSendRequest {
  const UomSendRequest({
    required this.config,
    required this.orderId,
    required this.sign,
    required this.bodyBytes,
    required this.flightTimestampMs,
    required this.height,
  });

  final UomConfig config;
  final String orderId;
  final String sign;
  final List<int> bodyBytes;
  final int flightTimestampMs;
  final int height;
}

class UomSendResponse {
  const UomSendResponse({
    required this.ok,
    required this.code,
    required this.message,
  });

  final bool ok;
  final int code;
  final String message;
}

class UomClient {
  UomClient()
      : _dio = Dio(
          BaseOptions(
            connectTimeout: AppConfig.uomSendTimeout,
            receiveTimeout: AppConfig.uomSendTimeout,
            sendTimeout: AppConfig.uomSendTimeout,
            responseType: ResponseType.json,
          ),
        );

  final Dio _dio;

  Future<UomSendResponse> send(UomSendRequest req) async {
    try {
      final response = await _dio.post<dynamic>(
        AppConfig.uomRidEndpoint,
        data: req.bodyBytes,
        options: Options(
          headers: <String, dynamic>{
            'Content-Type': 'application/octet-stream',
            'appId': req.config.appId.trim(),
            'sign': req.sign,
            'source': req.config.source,
            'orderId': req.orderId,
            'uasModel': req.config.uasModel.trim(),
            'uscCode': req.config.uscCode.trim(),
            'platform': req.config.platform.trim(),
            'height': req.height,
            if (req.config.source == UomConfig.sourceModule)
              'comm': req.config.comm,
          },
        ),
      );

      final data = response.data;
      if (data is Map<String, dynamic>) {
        final code = int.tryParse('${data['code'] ?? 0}') ?? 0;
        final msg = '${data['msg'] ?? ''}';
        return UomSendResponse(
          ok: code == 200,
          code: code,
          message: msg,
        );
      }
      final statusCode = response.statusCode ?? 0;
      return UomSendResponse(
        ok: statusCode >= 200 && statusCode < 300,
        code: statusCode,
        message: 'HTTP:$statusCode',
      );
    } on DioException catch (e) {
      final statusCode = e.response?.statusCode ?? 0;
      return UomSendResponse(
        ok: false,
        code: statusCode,
        message: e.message ?? 'network_error',
      );
    } catch (e) {
      return UomSendResponse(ok: false, code: 0, message: '$e');
    }
  }
}
