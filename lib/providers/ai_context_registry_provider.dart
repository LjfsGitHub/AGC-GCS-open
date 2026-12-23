import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import '../models/screen_context.dart';

/// AI 页面上下文注册器（全局单例状态由 Provider 托管）
///
/// 目的：
/// - AI 悬浮对话窗口内的“参数验证”等动作，需要知道“用户当前正在看的页面”
/// - 不在各页面放按钮：页面只需在显示/销毁时注册/注销一个 builder 回调
/// - AI 侧在点击时按需调用 builder，拿到最新的参数（包含未写入飞控但已输入的值）
typedef ScreenContextBuilder = ScreenContext? Function();

class AiContextRegistryProvider extends ChangeNotifier {
  Object? _ownerToken;
  ScreenContextBuilder? _builder;

  /// 注册当前页面上下文 builder。
  ///
  /// - [ownerToken]：通常传 `this`，用于在 dispose 时安全注销
  /// - [builder]：返回当前页面的 ScreenContext；若当前页面不支持/无上下文，可返回 null
  void register({
    required Object ownerToken,
    required ScreenContextBuilder builder,
  }) {
    _ownerToken = ownerToken;
    _builder = builder;
    notifyListeners();
  }

  /// 注销当前页面上下文（仅当 ownerToken 匹配时才会清空，避免误删其他页面注册）。
  void unregister(Object ownerToken) {
    if (_ownerToken != ownerToken) return;
    _ownerToken = null;
    _builder = null;
    // dispose 阶段 widget 树已锁定，不能同步 notifyListeners。
    SchedulerBinding.instance.addPostFrameCallback((_) {
      notifyListeners();
    });
  }

  /// 是否存在已注册的上下文 builder
  bool get hasRegisteredContext => _builder != null;

  /// 构建当前页面上下文（按需调用）。
  ScreenContext? buildCurrentContext() {
    final builder = _builder;
    if (builder == null) return null;
    try {
      return builder();
    } catch (e, stack) {
      debugPrint('❌ [AiContextRegistry] buildCurrentContext 失败: $e');
      debugPrint('❌ [AiContextRegistry] 堆栈: $stack');
      return null;
    }
  }
}
