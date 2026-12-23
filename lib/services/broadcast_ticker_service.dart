import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import '../models/broadcast_message.dart';

class BroadcastTickerService {
  static final BroadcastTickerService _instance =
      BroadcastTickerService._internal();
  factory BroadcastTickerService() => _instance;
  BroadcastTickerService._internal();

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
      headers: const {
        'Accept': 'application/json',
        'Cache-Control': 'no-cache',
      },
    ),
  );

  Future<List<BroadcastMessage>> fetchActiveMessages() async {
    try {
      final base = AppConfig.baseUrl.replaceAll(RegExp(r'/$'), '');
      final response = await _dio.get<Map<String, dynamic>>(
        '$base/broadcast/active',
      );
      final items = response.data?['items'];
      if (items is! List) return const [];
      return items
          .whereType<Map>()
          .map((e) => BroadcastMessage.fromJson(Map<String, dynamic>.from(e)))
          .where((m) => m.content.trim().isNotEmpty)
          .toList(growable: false);
    } catch (e) {
      debugPrint('BroadcastTickerService.fetchActiveMessages: $e');
      rethrow;
    }
  }
}
