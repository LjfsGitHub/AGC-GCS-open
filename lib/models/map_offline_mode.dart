/// 地图离线工作模式：决定瓦片优先从网络还是本地缓存加载。
///
/// - [auto]：智能模式（推荐）。有公网可达时网络优先（短超时）、失败回退缓存；
///   检测到无公网（如仅连图传/飞控热点）时直接读缓存，不再发起网络请求，避免逐张超时卡顿。
/// - [onlineFirst]：始终网络优先（短超时），失败再回退缓存。适合希望始终拿最新瓦片的场景。
/// - [offlineOnly]：仅离线。只读本地缓存（含降级兜底），永不发起网络请求，保证秒出图、不卡顿。
enum MapOfflineMode {
  auto,
  onlineFirst,
  offlineOnly,
}

extension MapOfflineModeStorage on MapOfflineMode {
  String get storageValue {
    switch (this) {
      case MapOfflineMode.auto:
        return 'auto';
      case MapOfflineMode.onlineFirst:
        return 'online_first';
      case MapOfflineMode.offlineOnly:
        return 'offline_only';
    }
  }

  static MapOfflineMode fromStorage(String? value) {
    switch (value) {
      case 'online_first':
        return MapOfflineMode.onlineFirst;
      case 'offline_only':
        return MapOfflineMode.offlineOnly;
      case 'auto':
      default:
        return MapOfflineMode.auto;
    }
  }
}
