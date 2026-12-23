import 'package:flutter/material.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import '../config/app_theme.dart';
import '../providers/auth_provider.dart';
import 'frosted_glass.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 主菜单面板
class MainMenuPanel extends StatelessWidget {
  final VoidCallback? onBack;
  final VoidCallback? onConnectionSettings;
  final VoidCallback? onRemoteAssist;
  final VoidCallback? onDtu4gSettings;
  final VoidCallback? onSystemSettings;
  final VoidCallback? onFlightControl;
  final VoidCallback? onFlightData;
  final VoidCallback? onMoreData;
  final VoidCallback? onAnalyzeTools;
  final VoidCallback? onFlightControllerManual;
  final VoidCallback? onMissionPlanning;
  final VoidCallback? onRemoteId;
  final VoidCallback? onRidNearbyScan;
  final VoidCallback? onUomRegistration;
  final VoidCallback? onParameterConfig;
  final VoidCallback? onVideoSettings;
  final VoidCallback? onFirmwareUpdate;
  final VoidCallback? onRtkNtripInject;
  final String? connectionStatus;

  const MainMenuPanel({
    super.key,
    this.onBack,
    this.onConnectionSettings,
    this.onRemoteAssist,
    this.onDtu4gSettings,
    this.onSystemSettings,
    this.onFlightControl,
    this.onFlightData,
    this.onMoreData,
    this.onAnalyzeTools,
    this.onFlightControllerManual,
    this.onMissionPlanning,
    this.onRemoteId,
    this.onRidNearbyScan,
    this.onUomRegistration,
    this.onParameterConfig,
    this.onVideoSettings,
    this.onFirmwareUpdate,
    this.onRtkNtripInject,
    this.connectionStatus,
  });

  @override
  Widget build(BuildContext context) {
    final glass = FrostedGlassTheme.of(context);
    final localizations = AppLocalizations.of(context);
    if (localizations == null) {
      // 如果本地化未初始化，返回一个简单的错误提示
      return Center(
        child: Text(
          AppText.ui('本地化未初始化'),
          style: TextStyle(color: glass.textPrimary),
        ),
      );
    }

    return FrostedGlassPanel(
      radius: AgcRadius.md,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 标题栏
            Row(
              children: [
                if (onBack != null)
                  IconButton(
                    onPressed: onBack,
                    icon: Icon(
                      Icons.arrow_back,
                      color: glass.iconColor,
                    ),
                    tooltip: localizations.back,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 28,
                      minHeight: 28,
                    ),
                  ),
                if (onBack != null) const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    localizations.mainMenu,
                    style: TextStyle(
                      color: glass.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            if (onBack != null)
              const SizedBox(height: 8)
            else
              const SizedBox(height: 16),

            // 连接设置（主菜单入口，位于系统设置上方）
            _buildMenuItem(
              context: context,
              icon: Icons.link,
              title: localizations.connectionSettings,
              subtitle: connectionStatus ?? localizations.notConnected,
              onTap: onConnectionSettings,
            ),
            const SizedBox(height: 8),

            // 飞控设置（主菜单第二项）
            _buildMenuItem(
              context: context,
              icon: Icons.flight,
              title: localizations.flightControlSettings,
              subtitle: null,
              onTap: onFlightControl,
            ),
            if (onRemoteAssist != null) ...[
              const SizedBox(height: 8),
              Consumer<AuthProvider>(
                builder: (context, auth, _) {
                  if (!auth.isLoggedIn) return const SizedBox.shrink();
                  return _buildMenuItem(
                    context: context,
                    icon: Icons.screen_share_outlined,
                    title: localizations.dtuRemoteAssistTitle,
                    subtitle: null,
                    onTap: onRemoteAssist,
                  );
                },
              ),
            ],
            if (onDtu4gSettings != null) ...[
              const SizedBox(height: 8),
              Consumer<AuthProvider>(
                builder: (context, auth, _) {
                  return _buildMenuItem(
                    context: context,
                    icon: Icons.cell_tower,
                    title: localizations.dtu4gSettingsTitle,
                    subtitle: null,
                    onTap: onDtu4gSettings,
                  );
                },
              ),
            ],
            const SizedBox(height: 8),

            // 系统设置
            _buildMenuItem(
              context: context,
              icon: Icons.settings,
              title: localizations.systemSettings,
              subtitle: null,
              onTap: onSystemSettings,
            ),
            const SizedBox(height: 8),

            // 任务规划
            _buildMenuItem(
              context: context,
              icon: Icons.map,
              title: localizations.missionPlanning,
              subtitle: null, // 取消显示小字
              onTap: onMissionPlanning,
            ),
            const SizedBox(height: 8),

            // 远程 ID（OpenDroneID / GCS 广播）
            _buildMenuItem(
              context: context,
              icon: Icons.broadcast_on_personal,
              title: localizations.remoteId,
              subtitle: null,
              onTap: onRemoteId,
            ),
            const SizedBox(height: 8),

            // 附近航空器 Remote ID（BLE + Wi‑Fi 接收）
            _buildMenuItem(
              context: context,
              icon: Icons.radar,
              title: localizations.ridScannerTitle,
              subtitle: null,
              onTap: onRidNearbyScan,
            ),
            const SizedBox(height: 8),

            _buildMenuItem(
              context: context,
              icon: Icons.fact_check_outlined,
              title: localizations.uomRegistrationTitle,
              subtitle: null,
              onTap: onUomRegistration,
            ),
            const SizedBox(height: 8),

            // 飞行数据
            _buildMenuItem(
              context: context,
              icon: Icons.analytics,
              title: localizations.flightData,
              subtitle: null, // 取消显示小字
              onTap: onFlightData,
            ),
            const SizedBox(height: 8),

            // 更多数据
            _buildMenuItem(
              context: context,
              icon: Icons.assignment,
              title: localizations.moreData,
              subtitle: null, // 取消显示小字
              onTap: onMoreData,
            ),
            const SizedBox(height: 8),

            // 分析工具（MAVLink 检测 / 振动）
            _buildMenuItem(
              context: context,
              icon: Icons.biotech,
              title: localizations.analyzeToolsTitle,
              subtitle: null,
              onTap: onAnalyzeTools,
            ),
            const SizedBox(height: 8),

            // 飞控说明书
            _buildMenuItem(
              context: context,
              icon: Icons.menu_book,
              title: localizations.flightControllerManual,
              subtitle: null,
              onTap: onFlightControllerManual,
            ),
            const SizedBox(height: 8),

            // 视频设置
            _buildMenuItem(
              context: context,
              icon: Icons.videocam,
              title: localizations.videoSettings,
              subtitle: null, // 取消显示小字
              onTap: onVideoSettings,
            ),
            const SizedBox(height: 8),

            // 升级固件
            _buildMenuItem(
              context: context,
              icon: Icons.system_update,
              title: localizations.upgradeFirmware,
              subtitle: null, // 取消显示小字
              onTap: onFirmwareUpdate,
            ),
            if (onRtkNtripInject != null) ...[
              const SizedBox(height: 8),
              _buildMenuItem(
                context: context,
                icon: Icons.satellite_alt,
                title: localizations.rtkNtripMenu,
                subtitle: null,
                onTap: onRtkNtripInject,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMenuItem({
    required BuildContext context,
    required IconData icon,
    required String title,
    String? subtitle, // 改为可选参数
    VoidCallback? onTap,
  }) {
    final glass = FrostedGlassTheme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          if (onTap != null) {
            onTap();
          }
        },
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(AgcRadius.sm),
            border: Border.all(
              color: glass.panelBorder,
              width: 1,
            ),
          ),
          child: Row(
            children: [
              // 图标放在浅灰色方块背景中
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: glass.iconBackground,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(icon, size: 24, color: glass.iconColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min, // 根据内容调整高度
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: glass.textPrimary,
                        fontSize: 16,
                      ),
                    ),
                    // 只有当subtitle不为null时才显示
                    if (subtitle != null)
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: glass.textSecondary,
                          fontSize: AgcType.bodySmall,
                        ),
                      ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                color: glass.textSecondary,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
