import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:dio/dio.dart';

/// 将 API / 网络异常转为用户可读文案，不暴露 IP、端口、errno 等技术细节。
String localizeUserApiError(
  AppLocalizations l10n,
  Object error, {
  String? fallback,
}) {
  final fb = fallback ?? l10n.networkError;

  if (error is DioException) {
    final apiMsg = _messageFromResponse(error.response?.data);
    if (apiMsg != null) return apiMsg;

    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return l10n.networkError;
      case DioExceptionType.connectionError:
      case DioExceptionType.unknown:
        return fb;
      case DioExceptionType.badResponse:
        return fb;
      default:
        return fb;
    }
  }

  // 非 Dio 异常（本地处理崩溃、文件/压缩失败等）不是「网络错误」：
  // 统一按「操作失败」提示，避免误导用户去查网络。
  // 消息本身若像技术细节（含堆栈/errno）则不透出。
  final raw = error.toString();
  if (_looksTechnical(raw)) return l10n.operationFailed;
  final trimmed = raw.split('\n').first.trim();
  if (trimmed.isEmpty || trimmed.length > 80) return l10n.operationFailed;
  return trimmed;
}

String? _messageFromResponse(dynamic data) {
  if (data is! Map) return null;
  final raw = data['message']?.toString().trim();
  if (raw == null || raw.isEmpty || _looksTechnical(raw)) return null;
  return raw;
}

bool _looksTechnical(String text) {
  final s = text.toLowerCase();
  return s.contains('socketexception') ||
      s.contains('dioexception') ||
      s.contains('os error') ||
      s.contains('errno') ||
      RegExp(r'\b\d{1,3}(?:\.\d{1,3}){3}\b').hasMatch(text) ||
      s.contains('connection reset') ||
      s.contains('write failed') ||
      s.contains('connection refused') ||
      s.contains('failed host lookup');
}
