import 'package:flutter/foundation.dart';

/// 当前**可见**的 INAV 页面 id。
///
/// 为什么需要它：切页保活（`IndexedStack`）之后，所有访问过的页面都留在
/// widget 树里，它们的 provider 也就活着。如果这些 provider 还在按自己的
/// 定时器拉 MSP，就会出现「人在地图页，配置页每 250ms 还在读模拟量」——
/// 纯 MSP 链路是单队列「有问才答」，多页同时轮询会把队列塞满，反而让正在
/// 看的页面卡住。
///
/// 所以每个会轮询的 provider 都拿到这个句柄 + 自己的 pageId，定时器照常走，
/// 但**不可见时直接跳过这一次请求**（比反复启停定时器简单，也不会漏掉
/// 重新可见后的第一拍）。
class InavPageActivity extends ValueNotifier<String?> {
  InavPageActivity([super.initial = 'setup']);

  /// 该页面当前是否可见。
  bool isActive(String pageId) => value == pageId;
}
