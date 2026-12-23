import 'package:flutter/foundation.dart';

import 'auth_provider.dart';
import '../services/storage_service.dart';

/// AI 功能相关开关的全局状态（可监听）
///
/// 目的：
/// - `ai_feature_enabled` 变化时，UI（如悬浮按钮/窗口）能立即刷新
/// - AI 设置页面与全局 UI 保持一致
/// - 与 [AuthProvider] 绑定后，[isAiUnlocked] 要求已登录才视为可用（由 [main] 中 ProxyProvider 注入）
class AIFeatureProvider extends ChangeNotifier {
  final StorageService _storageService = StorageService();

  AuthProvider? _auth;

  /// 由 [ChangeNotifierProxyProvider] 注入；登出时会通知本类刷新 [isAiUnlocked]。
  void bindAuth(AuthProvider auth) {
    final AuthProvider? previous = _auth;
    if (_auth == null) {
      _auth = auth;
      _auth!.addListener(_onAuthChanged);
    } else if (!identical(_auth, auth)) {
      _auth!.removeListener(_onAuthChanged);
      _auth = auth;
      _auth!.addListener(_onAuthChanged);
    }
    // 启动时会话可能在 bind 前已恢复：必须主动刷新，否则悬浮钮会一直不显示。
    if (!identical(previous, _auth) || (_auth?.isLoggedIn ?? false)) {
      notifyListeners();
    }
  }

  void _onAuthChanged() {
    notifyListeners();
  }

  /// 已登录且用户打开「启用 AI 功能」时，界面与网络请求可使用 AI。
  bool get isAiUnlocked => (_auth?.isLoggedIn ?? false) && _aiFeatureEnabled;

  bool _loaded = false;
  bool _aiFeatureEnabled = true;
  bool _aiParameterValidationEnabled = false;
  bool _aiQAEnabled = true;
  bool _aiReplySpeechEnabled = false;

  bool get loaded => _loaded;
  bool get aiFeatureEnabled => _aiFeatureEnabled;
  bool get aiParameterValidationEnabled => _aiParameterValidationEnabled;
  bool get aiQAEnabled => _aiQAEnabled;
  bool get aiReplySpeechEnabled => _aiReplySpeechEnabled;

  AIFeatureProvider() {
    // 异步加载，不阻塞 Provider 创建
    _loadFromStorage();
  }

  Future<void> _loadFromStorage() async {
    try {
      await _storageService.init();
      // 未写过该键时默认开启：登录后即可看到 AI 悬浮钮（用户显式关闭则保持关闭）。
      _aiFeatureEnabled = _storageService.containsKey('ai_feature_enabled')
          ? _storageService.getBool('ai_feature_enabled', true)
          : true;
      _aiParameterValidationEnabled =
          _storageService.getBool('ai_parameter_validation_enabled', false);
      _aiQAEnabled = _storageService.getBool('ai_qa_enabled', true);
      _aiReplySpeechEnabled =
          _storageService.getBool('ai_reply_speech_enabled', false);
    } catch (e) {
      // 读取失败时使用默认值，不影响Apply启动
      _aiFeatureEnabled = true;
      _aiParameterValidationEnabled = false;
      _aiQAEnabled = true;
      _aiReplySpeechEnabled = false;
    } finally {
      _loaded = true;
      notifyListeners();
    }
  }

  Future<void> refresh() async {
    await _loadFromStorage();
  }

  Future<void> setAIFeatureEnabled(bool value) async {
    if (value && !(_auth?.isLoggedIn ?? false)) {
      notifyListeners();
      return;
    }
    _aiFeatureEnabled = value;
    notifyListeners();

    try {
      await _storageService.setBool('ai_feature_enabled', value);
      if (!value) {
        // 关闭 AI 功能时同步关闭子功能（与 UI 逻辑一致）
        _aiParameterValidationEnabled = false;
        _aiQAEnabled = false;
        _aiReplySpeechEnabled = false;
        notifyListeners();
        await _storageService.setBool('ai_parameter_validation_enabled', false);
        await _storageService.setBool('ai_qa_enabled', false);
        await _storageService.setBool('ai_reply_speech_enabled', false);
      }
    } catch (e) {
      // 写入failed: 尽量回滚到存储中的值
      await refresh();
    }
  }

  Future<void> setAIParameterValidationEnabled(bool value) async {
    if (value && !isAiUnlocked) return;
    if (!_aiFeatureEnabled) return;
    _aiParameterValidationEnabled = value;
    notifyListeners();

    try {
      await _storageService.setBool('ai_parameter_validation_enabled', value);
    } catch (e) {
      await refresh();
    }
  }

  Future<void> setAIQAEnabled(bool value) async {
    if (value && !isAiUnlocked) return;
    if (!_aiFeatureEnabled) return;
    _aiQAEnabled = value;
    notifyListeners();

    try {
      await _storageService.setBool('ai_qa_enabled', value);
    } catch (e) {
      await refresh();
    }
  }

  Future<void> setAIReplySpeechEnabled(bool value) async {
    if (value && !isAiUnlocked) return;
    if (!_aiFeatureEnabled) return;
    _aiReplySpeechEnabled = value;
    notifyListeners();

    try {
      await _storageService.setBool('ai_reply_speech_enabled', value);
    } catch (e) {
      await refresh();
    }
  }

  @override
  void dispose() {
    _auth?.removeListener(_onAuthChanged);
    super.dispose();
  }
}
