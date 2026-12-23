import 'package:flutter/material.dart';

import '../../../providers/cached_tile_provider.dart';
import '../../../utils/app_text.dart';
import '../../../theme/agc_tokens.dart';

/// 底图瓦片连续失败时压在地图左下角的小提示。
///
/// 之前地图「一片灰」时用户完全不知道原因（没网 / 被防盗链 418 / 图源 URL
/// 改了），只能来问「为什么不显示」。这里把最近一次的失败原因画出来，
/// 并给一个「重试」按钮（清零计数 + 让上层重建地图）。
///
/// 三端：宽度随内容、`ConstrainedBox` 限宽，字号 10，不会撑破窄屏地图。
class InavMapTileErrorBanner extends StatelessWidget {
  /// 连续失败次数达到该阈值才显示（单张失败不打扰）。
  final int threshold;

  final VoidCallback onRetry;

  const InavMapTileErrorBanner({
    super.key,
    required this.onRetry,
    this.threshold = 3,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<MapTileHealth>(
      valueListenable: CachedTileProvider.health,
      builder: (context, health, _) {
        if (health.failCount < threshold) return const SizedBox.shrink();
        final reason = health.reason;
        return ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 260),
          child: Material(
            color: const Color(0xE6B33A3A),
            borderRadius: BorderRadius.circular(AgcRadius.xs),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 5, 4, 5),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.layers_clear,
                      size: 13, color: Colors.white),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      reason == null
                          ? AppText.tr('底图加载失败', 'Basemap failed to load')
                          : AppText.tr('底图加载失败（$reason）',
                              'Basemap failed: $reason'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: AgcType.micro, color: Colors.white, height: 1.2),
                    ),
                  ),
                  const SizedBox(width: 4),
                  InkWell(
                    onTap: () {
                      // 清零计数让提示消失，再由上层重建地图触发重新请求。
                      CachedTileProvider.health.value =
                          const MapTileHealth(0, null);
                      onRetry();
                    },
                    borderRadius: BorderRadius.circular(3),
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.refresh,
                              size: 12, color: Colors.white),
                          const SizedBox(width: 2),
                          Text(
                            AppText.tr('重试', 'Retry'),
                            style: const TextStyle(
                                fontSize: AgcType.micro, color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
