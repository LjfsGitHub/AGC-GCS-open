import 'package:flutter/material.dart';

/// 统计根 [Navigator] 上「会盖在主页之上」的模态类路由（对话框、BottomSheet 等），
/// 供 [MaterialApp.builder] 顶层 Stack 内的全屏 overlay 在显示时 [IgnorePointer]，避免挡住 barrier/按钮。
///
/// 仅将 [PageRoute]（如 [MaterialPageRoute]）视为非阻挡；其余 [ModalRoute] 一律视为阻挡。
class NavigatorModalBarrierObserver extends NavigatorObserver {
  NavigatorModalBarrierObserver() : modalDepth = ValueNotifier<int>(0);

  final ValueNotifier<int> modalDepth;

  int _depth = 0;

  static bool _blocksPointer(Route<dynamic> route) {
    if (route is PageRoute) return false;
    return route is ModalRoute;
  }

  void _setDepth(int next) {
    final v = next < 0 ? 0 : next;
    if (v == _depth) return;
    _depth = v;
    modalDepth.value = _depth;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_blocksPointer(route)) _setDepth(_depth + 1);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_blocksPointer(route)) _setDepth(_depth - 1);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_blocksPointer(route)) _setDepth(_depth - 1);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute != null && _blocksPointer(oldRoute)) _setDepth(_depth - 1);
    if (newRoute != null && _blocksPointer(newRoute)) _setDepth(_depth + 1);
  }
}
