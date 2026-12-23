import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../services/storage_service.dart';
import '../services/api_service.dart';
import '../services/ai_assistant/yuanqi_api_service.dart';
import '../utils/app_text.dart';

/// 登录状态与用户信息
class AuthProvider with ChangeNotifier {
  final StorageService _storage = StorageService();
  final ApiService _api = ApiService();

  bool _isLoggedIn = false;
  bool _hasSkippedLogin = false;
  Map<String, dynamic>? _userInfo;
  bool _loading = false;
  String? _error;

  bool get isLoggedIn => _isLoggedIn;
  bool get hasSkippedLogin => _hasSkippedLogin;
  Map<String, dynamic>? get userInfo => _userInfo;
  bool get loading => _loading;
  String? get error => _error;
  int get points =>
      _userInfo?['points'] is int ? _userInfo!['points'] as int : 0;

  /// 已兑换次数（来自 /user/me 的 redemption_count）
  int get redemptionCount => _userInfo?['redemption_count'] is int
      ? _userInfo!['redemption_count'] as int
      : 0;

  /// 当前登录用户 ID（远程协助顶栏展示等）。
  int? get userId {
    final raw = _userInfo?['id'];
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    return null;
  }

  /// 当前用户昵称（用于上传配置等）
  String? get nickname => _userInfo?['nickname']?.toString();

  /// 当前用户头像 URL（相对路径如 /uploads/avatars/xxx.jpg，前端需拼接 baseUrl 展示）
  String? get avatarUrl => _userInfo?['avatar_url']?.toString();

  /// 标记用户已选择「暂不登录」，门控据此放行进入主界面
  void markSkippedLogin() {
    _hasSkippedLogin = true;
    notifyListeners();
  }

  /// 仅从本地恢复 token / userInfo（无网络）。
  Future<void> restoreLocalSession() async {
    final token = _storage.getToken();
    if (token == null || token.isEmpty) {
      _isLoggedIn = false;
      _userInfo = _storage.getUserInfo();
      notifyListeners();
      return;
    }
    _userInfo = _storage.getUserInfo();
    _isLoggedIn = true;
    notifyListeners();
  }

  /// 在本地已有 token 时拉取 /user/me 校验；失败则登出。
  Future<void> refreshSessionFromServer() async {
    final token = _storage.getToken();
    if (token == null || token.isEmpty) {
      await restoreLocalSession();
      return;
    }
    if (!_isLoggedIn) {
      await restoreLocalSession();
    }
    try {
      await fetchUser();
    } catch (_) {
      await logout();
    }
  }

  /// 从本地恢复并拉取服务端（兼容旧调用）。
  Future<void> restoreSession() async {
    await restoreLocalSession();
    await refreshSessionFromServer();
  }

  /// 拉取当前用户信息并更新本地
  Future<void> fetchUser() async {
    final res = await _api.get('/user/me');
    final data = res.data as Map<String, dynamic>?;
    if (data != null) {
      _userInfo = data;
      await _storage.setUserInfo(data);
      _isLoggedIn = true;
      notifyListeners();
    }
  }

  /// 账号密码登录（username 为邮箱或完整国际手机号，如 8613800138000，由登录页国家码+输入框组合）
  /// 先让出一帧再请求，避免 loading 未绘制就阻塞导致界面假死
  Future<void> login(String username, String password) async {
    _loading = true;
    _error = null;
    notifyListeners();
    await Future.delayed(Duration.zero);
    try {
      final res = await _api.post('/auth/login', data: {
        'username': username.trim(),
        'password': password,
      });
      final data = res.data as Map<String, dynamic>?;
      if (data == null) throw Exception('登录响应异常');
      await _saveTokens(data);
      await fetchUser();
      YuanqiApiService.instance.reset();
    } on DioException catch (e) {
      _error = _messageFromDio(e);
      _isLoggedIn = false;
      notifyListeners();
      rethrow;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// 发送验证码（phone 为完整国际号，如 8613800138000）
  Future<void> sendSmsCode(String phone) async {
    final p = phone.replaceAll(RegExp(r'\D'), '');
    if (p.length < 10) throw Exception('手机号无效');
    await _api.post('/auth/sms/send', data: {'phone': p});
  }

  /// 找回密码：请求向邮箱发送验证码
  Future<void> requestPasswordReset(String email) async {
    _error = null;
    notifyListeners();
    try {
      await _api.post('/auth/forgot-password',
          data: {'email': email.trim().toLowerCase()});
    } on DioException catch (e) {
      _error = _messageFromDio(e);
      notifyListeners();
      rethrow;
    }
  }

  /// 注册：请求向邮箱发送验证码（scene=register）
  /// [registerPhone] 为完整国际数字手机号（如 8613800138000），若已填写valid位数则由服务端校验是否已被占用。
  Future<void> sendRegisterEmailCode(String email,
      {String? registerPhone}) async {
    _error = null;
    notifyListeners();
    final body = <String, dynamic>{
      'email': email.trim().toLowerCase(),
      'scene': 'register',
    };
    final raw = registerPhone?.replaceAll(RegExp(r'\D'), '');
    if (raw != null && raw.length >= 10) {
      body['phone'] = raw;
    }
    try {
      await _api.post('/auth/email/send', data: body);
    } on DioException catch (e) {
      _error = _messageFromDio(e);
      notifyListeners();
      rethrow;
    }
  }

  /// 找回密码：用邮箱+验证码重置密码
  Future<void> resetPassword(
      String email, String code, String newPassword) async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      await _api.post('/auth/reset-password', data: {
        'email': email.trim().toLowerCase(),
        'code': code.trim(),
        'newPassword': newPassword,
      });
    } on DioException catch (e) {
      _error = _messageFromDio(e);
      notifyListeners();
      rethrow;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// 注册（邮箱 + 验证码 + 完整国际手机号 + 昵称 + 密码）
  /// 先让出一帧再请求，避免 loading 未绘制就阻塞导致界面假死
  Future<void> register(String email, String code, String phone,
      String nickname, String password) async {
    _loading = true;
    _error = null;
    notifyListeners();
    await Future.delayed(Duration.zero);
    try {
      final p = phone.replaceAll(RegExp(r'\D'), '');
      final res = await _api.post('/auth/register', data: {
        'email': email.trim().toLowerCase(),
        'code': code.trim(),
        'phone': p,
        'nickname': nickname.trim(),
        'password': password,
      });
      final data = res.data as Map<String, dynamic>?;
      if (data == null) throw Exception('注册响应异常');
      await _saveTokens(data);
      await fetchUser();
      YuanqiApiService.instance.reset();
    } on DioException catch (e) {
      _error = _messageFromDio(e);
      _isLoggedIn = false;
      notifyListeners();
      rethrow;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// 手机验证码登录（phone 为完整国际号）
  Future<void> loginBySms(String phone, String code) async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final p = phone.replaceAll(RegExp(r'\D'), '');
      final res = await _api
          .post('/auth/login-by-sms', data: {'phone': p, 'code': code.trim()});
      final data = res.data as Map<String, dynamic>?;
      if (data == null) throw Exception('登录响应异常');
      await _saveTokens(data);
      await fetchUser();
      YuanqiApiService.instance.reset();
    } on DioException catch (e) {
      _error = _messageFromDio(e);
      _isLoggedIn = false;
      notifyListeners();
      rethrow;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> _saveTokens(Map<String, dynamic> data) async {
    final access = data['access_token'] as String?;
    final refresh = data['refresh_token'] as String?;
    final expiresIn =
        data['expires_in'] is int ? data['expires_in'] as int : 7200;
    if (access != null) {
      await _storage.setToken(access);
      await _storage.setTokenExpiry(
          DateTime.now().millisecondsSinceEpoch + expiresIn * 1000);
    }
    if (refresh != null) await _storage.setRefreshToken(refresh);
  }

  /// 刷新 token（ApiService 401 时也会调用）
  Future<bool> refreshToken() async {
    final ref = _storage.getRefreshToken();
    if (ref == null || ref.isEmpty) return false;
    try {
      final res =
          await _api.post('/auth/refresh', data: {'refresh_token': ref});
      final data = res.data as Map<String, dynamic>?;
      if (data != null) {
        await _saveTokens(data);
        return true;
      }
    } catch (_) {}
    return false;
  }

  /// 登出
  Future<void> logout() async {
    try {
      await _api.post('/auth/logout',
          options: Options(
              headers: {'Authorization': 'Bearer ${_storage.getToken()}'}));
    } catch (_) {}
    await _storage.clearAuth();
    _isLoggedIn = false;
    _userInfo = null;
    _error = null;
    YuanqiApiService.instance.reset();
    notifyListeners();
  }

  /// 删除账号：获取二次验证验证码（写入 _error 供界面展示）。
  Future<Map<String, dynamic>> sendAccountDeletionCode() async {
    _error = null;
    notifyListeners();
    try {
      return await _api.sendAccountDeletionCode();
    } on DioException catch (e) {
      _error = _messageFromDio(e);
      notifyListeners();
      rethrow;
    }
  }

  /// 删除账号：服务端删除成功后，按与 logout 一致的方式清空本地登录态。
  /// 注意：调用方需自行把页面 pop 回根路由并 markSkippedLogin()。
  Future<void> deleteAccount({String? password, String? code}) async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      await _api.deleteAccount(password: password, code: code);
    } on DioException catch (e) {
      _error = _messageFromDio(e);
      _loading = false;
      notifyListeners();
      rethrow;
    }
    await _storage.clearAuth();
    _isLoggedIn = false;
    _userInfo = null;
    _error = null;
    _loading = false;
    YuanqiApiService.instance.reset();
    notifyListeners();
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  /// 修改密码（需验证当前密码）
  Future<void> changePassword(
      String currentPassword, String newPassword) async {
    _error = null;
    notifyListeners();
    try {
      await _api.changePassword(currentPassword, newPassword);
      await fetchUser();
    } on DioException catch (e) {
      _error = _messageFromDio(e);
      notifyListeners();
      rethrow;
    }
  }

  /// 修改手机号（需验证当前密码）
  Future<void> changePhone(String password, String newPhone) async {
    _error = null;
    notifyListeners();
    try {
      await _api.changePhone(password, newPhone);
      await fetchUser();
    } on DioException catch (e) {
      _error = _messageFromDio(e);
      notifyListeners();
      rethrow;
    }
  }

  /// 上传头像成功后更新本地 userInfo 中的 avatar_url
  Future<void> updateAvatarUrl(String url) async {
    if (_userInfo != null) {
      _userInfo = Map<String, dynamic>.from(_userInfo!)..['avatar_url'] = url;
      await _storage.setUserInfo(_userInfo!);
      notifyListeners();
    }
  }

  static String _messageFromDio(DioException e) {
    final data = e.response?.data;
    if (data is Map && data['message'] != null)
      return data['message'].toString();
    return e.message ?? AppText.ui('网络错误');
  }
}
