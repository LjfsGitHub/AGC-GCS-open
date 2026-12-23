import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:pretty_dio_logger/pretty_dio_logger.dart';
import '../config/app_config.dart';
import '../models/forum_models.dart';
import '../services/storage_service.dart';
import '../utils/app_text.dart';

class ApiService {
  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;
  ApiService._internal();

  late Dio _dio;

  void init() {
    try {
      _dio = Dio(
        BaseOptions(
          baseUrl: AppConfig.baseUrl,
          connectTimeout: AppConfig.connectTimeout,
          receiveTimeout: AppConfig.receiveTimeout,
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
        ),
      );

      // 添加日志拦截器（仅在调试模式且非 release 构建）
      // 使用 kDebugMode 检查，避免在 release 模式下启用
      if (kDebugMode) {
        try {
          _dio.interceptors.add(PrettyDioLogger(
            requestHeader: true,
            requestBody: true,
            responseBody: true,
            responseHeader: false,
            error: true,
            compact: true,
          ));
        } catch (e) {
          // 如果 PrettyDioLogger 初始化失败，继续但不添加日志拦截器
          debugPrint('PrettyDioLogger 初始化失败，跳过日志拦截器: $e');
        }
      }

      // 认证拦截器：请求头加 Bearer；401 时尝试刷新 token 并重试（验证码、登录、注册、找回密码等不加 Bearer 且不参与刷新）
      _dio.interceptors.add(InterceptorsWrapper(
        onRequest: (options, handler) {
          // FormData 上传须由 Dio 自动设置 multipart boundary；全局 application/json 会导致冲突或连接被重置
          if (options.data is FormData) {
            options.headers.remove(Headers.contentTypeHeader);
            options.contentType = null;
          }
          final path = options.path ?? '';
          final isAuthRelated = path.contains('auth/refresh') ||
              path.contains('auth/login') ||
              path.contains('auth/register') ||
              path.contains('auth/email/send') ||
              path.contains('auth/sms/send') ||
              path.contains('auth/login-by-sms') ||
              path.contains('auth/forgot-password') ||
              path.contains('auth/reset-password');
          if (!isAuthRelated) {
            final token = StorageService().getToken();
            if ((token ?? '').isNotEmpty) {
              options.headers['Authorization'] = 'Bearer $token';
            }
          }
          handler.next(options);
        },
        onError: (error, handler) async {
          if (error.response?.statusCode != 401) {
            handler.next(error);
            return;
          }
          final opts = error.requestOptions;
          final path = opts.path ?? '';
          if (path.contains('auth/refresh') || path.contains('auth/login')) {
            handler.next(error);
            return;
          }
          final ref = StorageService().getRefreshToken();
          if (ref == null || ref.isEmpty) {
            handler.next(error);
            return;
          }
          try {
            final refreshRes = await _dio.post<Map<String, dynamic>>(
              '/auth/refresh',
              data: {'refresh_token': ref},
              options: Options(headers: {'Content-Type': 'application/json'}),
            );
            final data = refreshRes.data;
            if (data != null && data['access_token'] != null) {
              await StorageService().setToken(data['access_token'] as String);
              if (data['refresh_token'] != null) {
                await StorageService()
                    .setRefreshToken(data['refresh_token'] as String);
              }
              final expiresIn =
                  data['expires_in'] is int ? data['expires_in'] as int : 7200;
              await StorageService().setTokenExpiry(
                  DateTime.now().millisecondsSinceEpoch + expiresIn * 1000);
              opts.headers['Authorization'] = 'Bearer ${data['access_token']}';
              final res = await _dio.fetch(opts);
              handler.resolve(res);
              return;
            }
          } catch (_) {}
          handler.next(error);
        },
      ));
    } catch (e) {
      // 如果初始化失败，创建一个基本的 Dio 实例
      debugPrint('ApiService 初始化失败: $e');
      _dio = Dio(
        BaseOptions(
          baseUrl: AppConfig.baseUrl,
          connectTimeout: AppConfig.connectTimeout,
          receiveTimeout: AppConfig.receiveTimeout,
        ),
      );
    }
  }

  // GET 请求
  Future<Response> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    try {
      return await _dio.get(
        path,
        queryParameters: queryParameters,
        options: options,
      );
    } catch (e) {
      rethrow;
    }
  }

  // POST 请求
  Future<Response> post(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    try {
      return await _dio.post(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
      );
    } catch (e) {
      rethrow;
    }
  }

  // PUT 请求
  Future<Response> put(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    try {
      return await _dio.put(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
      );
    } catch (e) {
      rethrow;
    }
  }

  // DELETE 请求
  Future<Response> delete(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    try {
      return await _dio.delete(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
      );
    } catch (e) {
      rethrow;
    }
  }

  /// 上传用户头像（POST /user/avatar），需已登录。返回响应中的 avatar_url。
  Future<Map<String, dynamic>> uploadAvatar(File file) async {
    final baseName = file.path.split(RegExp(r'[/\\]')).last.toLowerCase();
    final hasPng = baseName.endsWith('.png');
    final hasJpeg = baseName.endsWith('.jpg') || baseName.endsWith('.jpeg');
    final filename = (hasPng || hasJpeg) ? baseName : '$baseName.jpg';
    final formData = FormData.fromMap({
      'avatar': await MultipartFile.fromFile(
        file.path,
        filename: filename,
        contentType: DioMediaType.parse(hasPng ? 'image/png' : 'image/jpeg'),
      ),
    });
    final res = await _dio.post<Map<String, dynamic>>(
      '/user/avatar',
      data: formData,
      options: Options(
        sendTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 10),
      ),
    );
    final data = res.data;
    if (data == null) throw Exception('上传头像响应异常');
    return data;
  }

  /// 修改密码（POST /user/change-password），需已登录。
  Future<void> changePassword(
      String currentPassword, String newPassword) async {
    await _dio.post(
      '/user/change-password',
      data: {'currentPassword': currentPassword, 'newPassword': newPassword},
    );
  }

  /// 修改手机号（POST /user/change-phone），需已登录。
  Future<void> changePhone(String password, String newPhone) async {
    final p = newPhone.replaceAll(RegExp(r'\D'), '');
    await _dio.post(
      '/user/change-phone',
      data: {'password': password, 'newPhone': p},
    );
  }

  /// 删除账号：发送二次验证验证码（POST /user/account/delete/send-code）。
  /// 返回 { channel: 'email' | 'sms', target: 掩码后的邮箱/手机号 }。
  Future<Map<String, dynamic>> sendAccountDeletionCode() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/user/account/delete/send-code',
    );
    return res.data ?? <String, dynamic>{};
  }

  /// 删除账号：服务端真正删除（POST /user/account/delete）。
  /// [password] 或 [code] 任一通过服务端校验即可，兼容短信登录自动建的无密码账号。
  Future<Map<String, dynamic>> deleteAccount({
    String? password,
    String? code,
  }) async {
    final body = <String, dynamic>{};
    if (password != null && password.isNotEmpty) body['password'] = password;
    if (code != null && code.isNotEmpty) body['code'] = code.trim();
    final res = await _dio.post<Map<String, dynamic>>(
      '/user/account/delete',
      data: body,
    );
    return res.data ?? <String, dynamic>{};
  }

  /// 记录配置被下载一次：上传者积分+1，JSON 的 downloadCount+1（POST /config/record-download）。
  Future<void> recordConfigDownload(String fullPath, String baseName) async {
    await _dio.post(
      '/config/record-download',
      data: {'fullPath': fullPath, 'baseName': baseName},
      options: Options(
        headers: {'X-AGC-App-Key': AppConfig.paramConfigAppKey},
        contentType: 'application/json',
      ),
    );
  }

  /// 当前用户上传的配置列表（GET /user/my-configs），需已登录。
  /// 后端按登录用户 id 与昵称自动匹配 JSON 中的 uploader_id / uploader，旧数据（仅昵称）也会返回。
  Future<List<Map<String, dynamic>>> getMyUploadedConfigs() async {
    final res = await _dio.get<dynamic>('/user/my-configs');
    final data = res.data;
    if (data is List) {
      return List<Map<String, dynamic>>.from(
        data.map((e) => e is Map
            ? Map<String, dynamic>.from(e as Map)
            : <String, dynamic>{}),
      );
    }
    return [];
  }

  /// 编辑我上传的配置（PATCH /user/my-configs/item），支持修改描述/参数文本/图片。
  Future<Map<String, dynamic>> updateMyUploadedConfig({
    required String dirPath,
    required String baseName,
    String? description,
    String? paramContent,
    String? imageBase64,
    String? imageExt,
  }) async {
    final payload = <String, dynamic>{
      'dirPath': dirPath,
      'baseName': baseName,
    };
    if (description != null) payload['description'] = description;
    if (paramContent != null) payload['paramContent'] = paramContent;
    if (imageBase64 != null && imageBase64.isNotEmpty)
      payload['imageBase64'] = imageBase64;
    if (imageExt != null && imageExt.isNotEmpty) payload['imageExt'] = imageExt;
    final res = await _dio.patch<Map<String, dynamic>>('/user/my-configs/item',
        data: payload);
    return res.data ?? <String, dynamic>{'ok': false};
  }

  /// 删除我上传的配置（DELETE /user/my-configs/item），整条删除 json/param/图片。
  Future<void> deleteMyUploadedConfig({
    required String dirPath,
    required String baseName,
  }) async {
    await _dio.delete(
      '/user/my-configs/item',
      data: {'dirPath': dirPath, 'baseName': baseName},
    );
  }

  /// 积分兑换：按商品类型兑换，返回兑换码（POST /user/redeem）。需已登录。
  /// [rewardType] 为 coupon_50 | AET-405 | AET-H743 | AET-U7
  Future<Map<String, dynamic>> redeemPoints(String rewardType) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/user/redeem',
      data: {'rewardType': rewardType},
    );
    final data = res.data;
    if (data == null) throw Exception('兑换响应异常');
    return data;
  }

  /// 预检查：当前用户对该配置今日是否还可下载（同一人同一配置每天最多 3 次，次日清零）。需已登录或带 App-Key。
  Future<Map<String, dynamic>> canDownloadConfig(
      String fullPath, String baseName) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/config/can-download',
      queryParameters: {'fullPath': fullPath, 'baseName': baseName},
      options: Options(
        headers: {'X-AGC-App-Key': AppConfig.paramConfigAppKey},
      ),
    );
    final data = res.data;
    if (data == null) return {'allowed': false, 'message': AppText.ui('请求异常')};
    return data;
  }

  /// 当前用户兑换记录（GET /user/redemptions），按时间倒序。需已登录。
  Future<List<Map<String, dynamic>>> getRedemptionHistory() async {
    final res = await _dio.get<dynamic>('/user/redemptions');
    final data = res.data;
    if (data is List) {
      return List<Map<String, dynamic>>.from(
        data.map((e) => e is Map
            ? Map<String, dynamic>.from(e as Map)
            : <String, dynamic>{}),
      );
    }
    return [];
  }

  /// 下载配置目录下的原始文件（如图片），用于「我上传的配置」卡片展示。需已登录或带 App-Key。
  /// [encodedRelativePath] 为相对路径各段 encode 后用 / 拼接，如 AET%2FConfig%2F%E5%9B%BA%E5%AE%9A%E7%BF%BC%2Fxxx.jpg
  Future<List<int>?> getConfigRawBytes(String encodedRelativePath) async {
    try {
      final res = await _dio.get<List<int>>(
        '/config/raw/$encodedRelativePath',
        options: Options(responseType: ResponseType.bytes),
      );
      return res.data;
    } catch (_) {
      return null;
    }
  }

  // ---------- 售后 ----------

  /// 提交售后。必须登录；未登录禁止发请求（PC 端曾因此产生无法归属的工单）。
  /// product_photos 至少两张（产品实物图、订单截图）；联系人、电话、收货地址、问题描述必填。
  Future<Map<String, dynamic>> submitAfterSales({
    required String orderNo,
    required String productType,
    required String returnTrackingNo,
    required List<File> productPhotos,
    required String contactName,
    required String contactPhone,
    required String shippingAddress,
    required String damageDescription,
    String? userShippedAt,
  }) async {
    final token = StorageService().getToken();
    if (token == null || token.isEmpty) {
      throw Exception('请先登录后再提交售后');
    }
    final files = await Future.wait(
      productPhotos.asMap().entries.map((entry) async {
        final i = entry.key;
        final f = entry.value;
        // 以文件头判断真实类型：image_picker 压缩后会保留原文件名/扩展名
        // （例如 scaled_IMG_0001.HEIC 里其实可能是 JPEG），只按扩展名推断会让
        // 服务端 multer 的 fileFilter 误判并拒收。
        final type = await _detectImageContentType(f);
        return MultipartFile.fromFile(
          f.path,
          filename: 'after_sales_${i + 1}.${type.ext}',
          contentType: type.mime,
        );
      }),
    );
    final formData = FormData.fromMap({
      'order_no': orderNo.trim(),
      'product_type': productType.trim(),
      'return_tracking_no': returnTrackingNo.trim(),
      'product_photos': files,
      'contact_name': contactName.trim(),
      'contact_phone': contactPhone.trim(),
      'shipping_address': shippingAddress.trim(),
      'damage_description': damageDescription.trim(),
      if (userShippedAt != null && userShippedAt.trim().isNotEmpty)
        'user_shipped_at': userShippedAt.trim(),
    });
    final base = AppConfig.afterSalesBaseUrl.replaceAll(RegExp(r'/$'), '');
    final res = await _dio.post<Map<String, dynamic>>(
      '$base/after-sales',
      data: formData,
      options: Options(
        sendTimeout: const Duration(seconds: 60),
        receiveTimeout: const Duration(seconds: 15),
      ),
    );
    final data = res.data;
    if (data == null) throw Exception('提交售后响应异常');
    return data;
  }

  /// 读取文件头判断真实图片格式，返回上传用的扩展名与 MIME。
  ///
  /// image_picker 的压缩产物会沿用原文件名（scaled_xxx.HEIC 里可能是 JPEG 字节），
  /// 只按扩展名推断会让服务端 multer 的 fileFilter 误判并拒收。
  static Future<({String ext, DioMediaType mime})> _detectImageContentType(
    File file,
  ) async {
    var head = const <int>[];
    try {
      final raf = await file.open();
      try {
        head = await raf.read(12);
      } finally {
        await raf.close();
      }
    } catch (_) {
      head = const <int>[];
    }
    if (head.length >= 8 &&
        head[0] == 0x89 &&
        head[1] == 0x50 &&
        head[2] == 0x4E &&
        head[3] == 0x47) {
      return (ext: 'png', mime: DioMediaType('image', 'png'));
    }
    if (head.length >= 12 &&
        head[4] == 0x66 && // f
        head[5] == 0x74 && // t
        head[6] == 0x79 && // y
        head[7] == 0x70) {
      // ftyp: HEIC/HEIF 系列
      return (ext: 'heic', mime: DioMediaType('image', 'heic'));
    }
    return (ext: 'jpg', mime: DioMediaType('image', 'jpeg'));
  }

  /// 按订单号查询售后单（返回单条详情）
  Future<Map<String, dynamic>> getAfterSalesByOrderNo(String orderNo) async {
    final base = AppConfig.afterSalesBaseUrl.replaceAll(RegExp(r'/$'), '');
    final res = await _dio.get<Map<String, dynamic>>(
      '$base/after-sales',
      queryParameters: {'orderNo': orderNo.trim()},
    );
    final data = res.data;
    if (data == null) throw Exception('查询响应异常');
    return data;
  }

  /// 按 id 查询售后单
  Future<Map<String, dynamic>> getAfterSalesById(int id) async {
    final base = AppConfig.afterSalesBaseUrl.replaceAll(RegExp(r'/$'), '');
    final res = await _dio.get<Map<String, dynamic>>('$base/after-sales/$id');
    final data = res.data;
    if (data == null) throw Exception('查询响应异常');
    return data;
  }

  /// 客户端确认完成（将工单状态更新为确认完结）
  Future<void> confirmAfterSalesComplete(int id) async {
    final base = AppConfig.afterSalesBaseUrl.replaceAll(RegExp(r'/$'), '');
    await _dio
        .post<Map<String, dynamic>>('$base/after-sales/$id/confirm-complete');
  }

  /// 当前用户提交的售后列表（需登录才有数据）
  Future<Map<String, dynamic>> getMyAfterSales() async {
    final base = AppConfig.afterSalesBaseUrl.replaceAll(RegExp(r'/$'), '');
    final res = await _dio.get<Map<String, dynamic>>('$base/after-sales/my');
    final data = res.data;
    if (data == null) throw Exception('查询响应异常');
    return data;
  }

  /// 售后图片 URL：支持签名路径 `/after-sales/uploads/file?...` 或旧相对路径
  static String afterSalesPhotoUrl(String relativePathOrSigned) {
    final base = AppConfig.afterSalesBaseUrl.replaceAll(RegExp(r'/$'), '');
    final s = relativePathOrSigned.trim();
    if (s.startsWith('/after-sales/')) {
      return '$base$s';
    }
    if (s.startsWith('after-sales/')) {
      return '$base/$s';
    }
    final rel = s.replaceAll(RegExp(r'^/+'), '');
    return '$base/after-sales/uploads/$rel';
  }

  // ---------- 问题反馈 ----------

  /// 提交问题反馈（需登录）
  Future<Map<String, dynamic>> submitFeedback({
    required String category,
    required String content,
    List<File> images = const [],
    String? appVersion,
    String? platform,
  }) async {
    final files = await Future.wait(
      images.asMap().entries.map((entry) {
        final i = entry.key;
        final f = entry.value;
        final baseName = f.path.split(RegExp(r'[/\\]')).last.toLowerCase();
        final hasPng = baseName.endsWith('.png');
        final ext = hasPng ? 'png' : 'jpg';
        final safeName = baseName.contains('.') ? baseName : 'photo_$i.$ext';
        return MultipartFile.fromFile(f.path, filename: safeName);
      }),
    );
    final formData = FormData.fromMap({
      'category': category.trim(),
      'content': content.trim(),
      if (appVersion != null && appVersion.isNotEmpty)
        'app_version': appVersion,
      if (platform != null && platform.isNotEmpty) 'platform': platform,
      if (files.isNotEmpty) 'images': files,
    });
    final base = AppConfig.afterSalesBaseUrl.replaceAll(RegExp(r'/$'), '');
    final res = await _dio.post<Map<String, dynamic>>(
      '$base/feedback',
      data: formData,
      options: Options(
        sendTimeout: const Duration(seconds: 60),
        receiveTimeout: const Duration(seconds: 15),
      ),
    );
    final data = res.data;
    if (data == null) throw Exception('提交反馈响应异常');
    return data;
  }

  /// 当前用户反馈列表（需登录）
  Future<Map<String, dynamic>> getMyFeedback({
    int limit = 20,
    int offset = 0,
  }) async {
    final base = AppConfig.afterSalesBaseUrl.replaceAll(RegExp(r'/$'), '');
    final res = await _dio.get<Map<String, dynamic>>(
      '$base/feedback/my',
      queryParameters: {'limit': limit, 'offset': offset},
    );
    final data = res.data;
    if (data == null) throw Exception('查询响应异常');
    return data;
  }

  /// 反馈详情（需登录）
  Future<Map<String, dynamic>> getFeedbackById(int id) async {
    final base = AppConfig.afterSalesBaseUrl.replaceAll(RegExp(r'/$'), '');
    final res = await _dio.get<Map<String, dynamic>>('$base/feedback/$id');
    final data = res.data;
    if (data == null) throw Exception('查询响应异常');
    return data;
  }

  /// 用户追加说明（需登录）
  Future<void> addFeedbackMessage(
    int id, {
    required String content,
    List<File> images = const [],
  }) async {
    final files = await Future.wait(
      images.asMap().entries.map((entry) {
        final i = entry.key;
        final f = entry.value;
        final baseName = f.path.split(RegExp(r'[/\\]')).last.toLowerCase();
        final hasPng = baseName.endsWith('.png');
        final ext = hasPng ? 'png' : 'jpg';
        final safeName = baseName.contains('.') ? baseName : 'photo_$i.$ext';
        return MultipartFile.fromFile(f.path, filename: safeName);
      }),
    );
    final formData = FormData.fromMap({
      'content': content.trim(),
      if (files.isNotEmpty) 'images': files,
    });
    final base = AppConfig.afterSalesBaseUrl.replaceAll(RegExp(r'/$'), '');
    await _dio.post<Map<String, dynamic>>(
      '$base/feedback/$id/messages',
      data: formData,
      options: Options(
        sendTimeout: const Duration(seconds: 60),
        receiveTimeout: const Duration(seconds: 15),
      ),
    );
  }

  /// 反馈图片完整 URL
  static String feedbackPhotoUrl(String relativePath) {
    return afterSalesPhotoUrl(relativePath);
  }

  // ---------- 论坛 ----------

  static String forumImageUrl(String relativePath) {
    final base = AppConfig.baseUrl.replaceAll(RegExp(r'/$'), '');
    final path =
        relativePath.startsWith('/') ? relativePath : '/uploads/$relativePath';
    return '$base$path';
  }

  static String forumAvatarUrl(String? relativePath) {
    if (relativePath == null || relativePath.isEmpty) return '';
    if (relativePath.startsWith('http')) return relativePath;
    final base = AppConfig.baseUrl.replaceAll(RegExp(r'/$'), '');
    final path = relativePath.startsWith('/') ? relativePath : '/$relativePath';
    return '$base$path';
  }

  Future<List<ForumCategory>> getForumCategories() async {
    final res = await _dio.get<Map<String, dynamic>>('/forum/categories');
    final data = res.data;
    final items = data?['items'] as List<dynamic>? ?? [];
    return items
        .map((e) => ForumCategory.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<ForumPagedPosts> getForumPosts({
    int? categoryId,
    int page = 1,
    int limit = 20,
  }) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/forum/posts',
      queryParameters: {
        if (categoryId != null) 'category_id': categoryId,
        'page': page,
        'limit': limit,
      },
    );
    return ForumPagedPosts.fromJson(res.data ?? {});
  }

  Future<ForumPostDetail> getForumPost(int id) async {
    final res = await _dio.get<Map<String, dynamic>>('/forum/posts/$id');
    return ForumPostDetail.fromJson(res.data ?? {});
  }

  Future<ForumNotificationSummary> getForumNotificationSummary() async {
    final res =
        await _dio.get<Map<String, dynamic>>('/forum/notifications/summary');
    return ForumNotificationSummary.fromJson(res.data ?? {});
  }

  Future<ForumNotificationSummary> markForumNotificationsRead({
    String? targetType,
    int? postId,
    int? targetId,
    String? configKey,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/forum/notifications/read',
      data: {
        if (targetType != null) 'target_type': targetType,
        if (postId != null) 'post_id': postId,
        if (targetId != null) 'target_id': targetId,
        if (configKey != null) 'config_key': configKey,
      },
    );
    return ForumNotificationSummary.fromJson(res.data ?? {});
  }

  Future<ForumPagedPosts> searchForumPosts({
    required String query,
    int page = 1,
    int limit = 20,
  }) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/forum/search',
      queryParameters: {'q': query.trim(), 'page': page, 'limit': limit},
    );
    return ForumPagedPosts.fromJson(res.data ?? {});
  }

  Future<ForumPostSummary> createForumPost({
    required int categoryId,
    required String title,
    required String body,
    List<File> images = const [],
  }) async {
    if (images.isEmpty) {
      final res = await _dio.post<Map<String, dynamic>>(
        '/forum/posts',
        data: {
          'category_id': categoryId,
          'title': title.trim(),
          'body': body.trim(),
        },
        options: Options(
          sendTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(seconds: 15),
          contentType: Headers.jsonContentType,
        ),
      );
      final post = res.data?['post'];
      if (post is! Map) throw Exception('发帖响应异常');
      return ForumPostSummary.fromJson(Map<String, dynamic>.from(post));
    }

    final formData = FormData();
    formData.fields.add(MapEntry('category_id', categoryId.toString()));
    formData.fields.add(MapEntry('title', title.trim()));
    formData.fields.add(MapEntry('body', body.trim()));

    for (var i = 0; i < images.length; i++) {
      final f = images[i];
      final baseName = f.path.split(RegExp(r'[/\\]')).last.toLowerCase();
      final hasPng = baseName.endsWith('.png');
      final ext = hasPng ? 'png' : 'jpg';
      final safeName = baseName.contains('.') ? baseName : 'img_$i.$ext';
      formData.files.add(
        MapEntry(
          'images',
          await MultipartFile.fromFile(
            f.path,
            filename: safeName,
            contentType: DioMediaType.parse(
              hasPng ? 'image/png' : 'image/jpeg',
            ),
          ),
        ),
      );
    }

    final res = await _dio.post<Map<String, dynamic>>(
      '/forum/posts',
      data: formData,
      options: Options(
        sendTimeout: const Duration(seconds: 120),
        receiveTimeout: const Duration(seconds: 30),
      ),
    );
    final post = res.data?['post'];
    if (post is! Map) throw Exception('发帖响应异常');
    return ForumPostSummary.fromJson(Map<String, dynamic>.from(post));
  }

  Future<ForumComment> createForumComment({
    required int postId,
    required String body,
    int? parentId,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/forum/posts/$postId/comments',
      data: {
        'body': body.trim(),
        if (parentId != null) 'parent_id': parentId,
      },
    );
    final comment = res.data?['comment'];
    if (comment is! Map) throw Exception('回复响应异常');
    return ForumComment.fromJson(Map<String, dynamic>.from(comment));
  }

  Future<({bool liked, int likeCount})> toggleForumLike({
    required String targetType,
    required int targetId,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/forum/like',
      data: {'target_type': targetType, 'target_id': targetId},
    );
    final data = res.data ?? {};
    return (
      liked: data['liked'] == true,
      likeCount: data['like_count'] is int
          ? data['like_count'] as int
          : (data['like_count'] as num?)?.toInt() ?? 0,
    );
  }

  Future<void> reportForumContent({
    required String targetType,
    required int targetId,
    String? reason,
    Map<String, dynamic>? extra,
  }) async {
    await _dio.post(
      '/forum/report',
      data: {
        'target_type': targetType,
        'target_id': targetId,
        if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
        ...?extra,
      },
    );
  }

  Future<ForumPagedPosts> getMyForumPosts({
    int page = 1,
    int limit = 20,
  }) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/forum/my-posts',
      queryParameters: {'page': page, 'limit': limit},
    );
    return ForumPagedPosts.fromJson(res.data ?? {});
  }

  Future<ForumPostSummary> updateForumPost({
    required int id,
    String? title,
    String? body,
  }) async {
    final res = await _dio.patch<Map<String, dynamic>>(
      '/forum/posts/$id',
      data: {
        if (title != null) 'title': title.trim(),
        if (body != null) 'body': body.trim(),
      },
    );
    final post = res.data?['post'];
    if (post is! Map) throw Exception('更新帖子响应异常');
    return ForumPostSummary.fromJson(Map<String, dynamic>.from(post));
  }

  Future<void> deleteForumPost(int id) async {
    await _dio.delete<dynamic>('/forum/posts/$id');
  }

  Future<void> deleteForumComment(int id) async {
    await _dio.delete<dynamic>('/forum/comments/$id');
  }

  Future<Map<String, ForumConfigThread>> getForumConfigThreadStats(
    List<String> configKeys,
  ) async {
    if (configKeys.isEmpty) return {};
    // 必须走 POST body：上百个中文 config_key 拼进 query 会让 URL 超过 10KB，
    // 被 nginx 的 8k 请求行上限挡成 414，整批点赞状态静默丢失（重启后爱心全灭）。
    final res = await _dio.post<Map<String, dynamic>>(
      '/forum/config-threads/stats',
      data: {'keys': configKeys},
    );
    final items = res.data?['items'];
    if (items is! Map) return {};
    return items.map(
      (key, value) => MapEntry(
        key.toString(),
        ForumConfigThread.fromJson(
          Map<String, dynamic>.from(value as Map)
            ..['config_key'] = key.toString(),
        ),
      ),
    );
  }

  Future<ForumConfigDetail> getForumConfigDetail({
    required String fullPath,
    required String baseName,
  }) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/forum/config-threads/detail',
        queryParameters: {
          'full_path': fullPath,
          'base_name': baseName,
        },
      );
      return ForumConfigDetail.fromJson(
        Map<String, dynamic>.from(res.data ?? {}),
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        // 讨论串是「按需创建」的（只在有人评论/点赞后才有行），没互动过就 404。
        // key 必须与 ParamConfigInfo.configKey 完全一致（baseName 不含 .json），
        // 否则 provider 里 `thread.configKey == config.configKey` 比对不上，
        // 详情页点完赞爱心不会变红。
        final configKey =
            '${fullPath.replaceAll(RegExp(r'/+$'), '')}/${baseName.replaceAll(RegExp(r'\.json$'), '')}';
        return ForumConfigDetail(
          thread: ForumConfigThread(
            id: null,
            configKey: configKey,
            likeCount: 0,
            commentCount: 0,
            likedByMe: false,
          ),
          comments: const [],
        );
      }
      rethrow;
    }
  }

  Future<({ForumComment comment, ForumConfigThread thread})>
      createForumConfigComment({
    required String fullPath,
    required String baseName,
    required String body,
    int? parentId,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/forum/config-threads/comments',
      data: {
        'full_path': fullPath,
        'base_name': baseName,
        'body': body.trim(),
        if (parentId != null) 'parent_id': parentId,
      },
    );
    final data = res.data ?? {};
    final comment = data['comment'];
    final thread = data['thread'];
    if (comment is! Map || thread is! Map) {
      throw Exception('回复响应异常');
    }
    return (
      comment: ForumComment.fromJson(Map<String, dynamic>.from(comment)),
      thread: ForumConfigThread.fromJson(Map<String, dynamic>.from(thread)),
    );
  }

  Future<({bool liked, int likeCount, int? threadId})> toggleForumConfigLike(
    int? threadId, {
    required String configKey,
    required String fullPath,
    required String baseName,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/forum/like',
      data: {
        'target_type': 'config',
        // 没互动过的配置还没有 discussion thread 行；此时不传 target_id，
        // 让后端按 config_key 兜底建串，否则会 400/404、界面「点了没反应」。
        if (threadId != null) 'target_id': threadId,
        'config_key': configKey,
        'full_path': fullPath,
        'base_name': baseName,
      },
    );
    final data = res.data ?? {};
    final rawId = data['thread_id'];
    return (
      liked: data['liked'] == true,
      likeCount: data['like_count'] is int
          ? data['like_count'] as int
          : (data['like_count'] as num?)?.toInt() ?? 0,
      threadId: rawId is int ? rawId : (rawId is num ? rawId.toInt() : null),
    );
  }
}
