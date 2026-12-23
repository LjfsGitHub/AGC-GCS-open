import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import '../models/map_offline_mode.dart';
import '../services/network_status_service.dart';
import '../services/storage_service.dart';
import '../utils/quick_i18n.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 主地图右下角的离线状态徽标 + 一键在线/离线切换 + 已下载区域覆盖开关。
///
/// - 徽标实时反映“离线工作模式 + 公网可达性”：在线 / 离线(缓存) / 仅离线。
/// - 点击徽标在“仅离线”和“智能”之间一键切换，便于现场无网时强制走缓存。
/// - 第二个按钮切换“已下载区域覆盖”图层显隐。
class MapOfflineStatusControl extends StatefulWidget {
  const MapOfflineStatusControl({
    super.key,
    required this.coverageEnabled,
    required this.onToggleOfflineMode,
    required this.onToggleCoverage,
  });

  final bool coverageEnabled;

  /// 模式切换后回调（参数为切换后的模式），由外层负责刷新瓦片。
  final void Function(MapOfflineMode mode) onToggleOfflineMode;
  final VoidCallback onToggleCoverage;

  @override
  State<MapOfflineStatusControl> createState() =>
      _MapOfflineStatusControlState();
}

class _MapOfflineStatusControlState extends State<MapOfflineStatusControl> {
  final NetworkStatusService _net = NetworkStatusService();

  @override
  void initState() {
    super.initState();
    _net.init();
  }

  void _toggleMode() {
    final storage = StorageService();
    final current = storage.getMapOfflineMode();
    final next = current == MapOfflineMode.offlineOnly
        ? MapOfflineMode.auto
        : MapOfflineMode.offlineOnly;
    storage.setMapOfflineMode(next);
    widget.onToggleOfflineMode(next);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = FrostedGlassTheme.of(context);
    return AnimatedBuilder(
      animation: Listenable.merge([_net.online, _net.reachable]),
      builder: (context, _) {
        final mode = StorageService().getMapOfflineMode();
        final reachable = _net.effectiveOnline;

        late final IconData icon;
        late final String label;
        late final Color color;
        if (mode == MapOfflineMode.offlineOnly) {
          icon = Icons.cloud_off;
          label = tr(context, AppText.ui('仅离线'), 'Offline');
          color = const Color(0xFFFFB74D);
        } else if (reachable) {
          icon = Icons.cloud_done;
          label = tr(context, AppText.ui('在线'), 'Online');
          color = const Color(0xFF81C784);
        } else {
          icon = Icons.cloud_off;
          label = tr(context, AppText.ui('离线·缓存'), 'Offline·cache');
          color = const Color(0xFFFFB74D);
        }

        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _chip(
              theme: theme,
              onTap: _toggleMode,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 12, color: color),
                  const SizedBox(width: 4),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: AgcType.micro,
                      color: theme.textPrimary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            _chip(
              theme: theme,
              onTap: widget.onToggleCoverage,
              highlight: widget.coverageEnabled,
              child: Icon(
                Icons.grid_on,
                size: 12,
                color: widget.coverageEnabled
                    ? const Color(0xFF64B5F6)
                    : theme.textPrimary,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _chip({
    required FrostedGlassTheme theme,
    required Widget child,
    required VoidCallback onTap,
    bool highlight = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: highlight
              ? theme.panelBorder.withValues(alpha: 0.5)
              : theme.panelBackground,
          borderRadius: BorderRadius.circular(AgcRadius.xs),
          border: Border.all(
            color: theme.panelBorder.withValues(alpha: 0.3),
            width: 1,
          ),
        ),
        child: child,
      ),
    );
  }
}
