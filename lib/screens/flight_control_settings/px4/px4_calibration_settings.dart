import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/telemetry_provider.dart';
import '../../../protocol/mavlink_command_builder.dart';
import '../../../services/connection_service.dart';
import '../../../services/fc_settings_param_manifest.dart';
import '../../../theme/agc_tokens.dart';
import '../../../utils/app_text.dart';
import '../../../widgets/fc_settings/fc_settings_ui_kit.dart'
    show FcSettingsScrollBody;
import '../../../widgets/flight_control/fc_settings_ui.dart';
import 'px4_fc_param_helpers.dart';
import 'px4_section_colors.dart';
import 'px4_settings_scaffold.dart';

/// PX4 飞控校准页（独立分支，视觉对齐 AP）。
///
/// 与 AP 一样采用顶部 TabBar + 各传感器大卡片的布局：
/// 陀螺仪 / 加速度计 / 罗盘 / 水平 / 遥控。
/// 命令走 PX4 的 `MAV_CMD_PREFLIGHT_CALIBRATION`：
/// - 陀螺仪：param1 = 1
/// - 磁力计：param2 = 1
/// - 加速度计：param5 = 1
/// - 水平：param5 = 2
class Px4CalibrationSettings extends StatefulWidget {
  final Future<bool> Function(String, double) setParameterSync;
  final bool isPanelActive;

  const Px4CalibrationSettings({
    super.key,
    required this.setParameterSync,
    this.isPanelActive = true,
  });

  @override
  State<Px4CalibrationSettings> createState() => _Px4CalibrationSettingsState();
}

class _Px4CalibrationSettingsState extends State<Px4CalibrationSettings>
    with SingleTickerProviderStateMixin {
  TabController? _tabController;

  // 各传感器校准状态：idle / running / success / failed
  String _gyroStatus = 'idle';
  String _accelStatus = 'idle';
  String _magStatus = 'idle';
  String _levelStatus = 'idle';

  double _magProgress = 0.0;
  String? _lastAlertKey;

  VoidCallback? _alertListener;

  static const List<({String image, String label})> _accelFaces = [
    (image: 'assets/images/calibration/accel_down.png', label: '朝下'),
    (image: 'assets/images/calibration/accel_left.png', label: '左侧'),
    (image: 'assets/images/calibration/accel_right.png', label: '右侧'),
    (image: 'assets/images/calibration/accel_front.png', label: '机头'),
    (image: 'assets/images/calibration/accel_back.png', label: '机尾'),
    (image: 'assets/images/calibration/accel_up.png', label: '朝上'),
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _listenAlerts();
    });
  }

  void _listenAlerts() {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final alertService = provider.alertService;
    if (_alertListener != null) {
      alertService.removeListener(_alertListener!);
    }
    _alertListener = () {
      if (alertService.alertHistory.isEmpty) return;
      final latest = alertService.alertHistory.last;
      final key = '${latest.timestamp.millisecondsSinceEpoch}_${latest.text}';
      if (_lastAlertKey == key) return;
      _lastAlertKey = key;
      _handleAlert(latest.text, latest.source, latest.timestamp);
    };
    alertService.addListener(_alertListener!);
  }

  @override
  void dispose() {
    _tabController?.dispose();
    if (_alertListener != null) {
      try {
        Provider.of<TelemetryProvider>(context, listen: false)
            .alertService
            .removeListener(_alertListener!);
      } catch (_) {}
    }
    super.dispose();
  }

  void _handleAlert(String text, String source, DateTime timestamp) {
    final lower = text.toLowerCase();
    // 简单启发式：根据 AlertService 中的校准相关消息更新状态
    if (source == 'STATUSTEXT' || source == 'COMMAND_ACK') {
      if (lower.contains('gyro') ||
          lower.contains('陀螺') ||
          lower.contains('accel') && lower.contains('calibrat')) {
        if (lower.contains('success') ||
            lower.contains('complete') ||
            lower.contains('成功') ||
            lower.contains('完成')) {
          _setStatus('gyro', 'success');
        } else if (lower.contains('fail') ||
            lower.contains('失败') ||
            lower.contains('error')) {
          _setStatus('gyro', 'failed');
        }
      }
      if (lower.contains('accel') ||
          lower.contains('加速') ||
          lower.contains('acc') && lower.contains('calibrat')) {
        if (lower.contains('success') ||
            lower.contains('complete') ||
            lower.contains('成功') ||
            lower.contains('完成')) {
          _setStatus('accel', 'success');
        } else if (lower.contains('fail') ||
            lower.contains('失败') ||
            lower.contains('error')) {
          _setStatus('accel', 'failed');
        }
      }
      if (lower.contains('mag') ||
          lower.contains('compass') ||
          lower.contains('罗盘') ||
          lower.contains('磁力')) {
        if (lower.contains('success') ||
            lower.contains('complete') ||
            lower.contains('成功') ||
            lower.contains('完成')) {
          _setStatus('mag', 'success');
        } else if (lower.contains('fail') ||
            lower.contains('失败') ||
            lower.contains('error')) {
          _setStatus('mag', 'failed');
        }
      }
      if (lower.contains('level') ||
          lower.contains('水平') ||
          lower.contains('horizon')) {
        if (lower.contains('success') ||
            lower.contains('complete') ||
            lower.contains('成功') ||
            lower.contains('完成')) {
          _setStatus('level', 'success');
        } else if (lower.contains('fail') ||
            lower.contains('失败') ||
            lower.contains('error')) {
          _setStatus('level', 'failed');
        }
      }
    }

    // MAG_CAL_REPORT 进度
    if (source == 'MAG_CAL_REPORT') {
      // TelemetryProvider 已经把进度消息加到 alertService，
      // 这里通过正则尝试提取百分比。
      final match = RegExp(r'(\d+)%').firstMatch(text);
      if (match != null) {
        final pct = int.tryParse(match.group(1) ?? '0') ?? 0;
        _setMagProgress(pct.toDouble());
      }
    }
  }

  void _setStatus(String kind, String status) {
    if (!mounted) return;
    setState(() {
      switch (kind) {
        case 'gyro':
          _gyroStatus = status;
        case 'accel':
          _accelStatus = status;
        case 'mag':
          _magStatus = status;
        case 'level':
          _levelStatus = status;
      }
      if (status == 'success' || status == 'failed') {
        if (kind == 'mag') _magProgress = status == 'success' ? 100.0 : 0.0;
      }
    });
  }

  void _setMagProgress(double pct) {
    if (!mounted) return;
    setState(() {
      _magProgress = pct.clamp(0.0, 100.0);
      if (_magProgress > 0 && _magProgress < 100) _magStatus = 'running';
    });
  }

  void _setRunning(String kind) {
    _setStatus(kind, 'running');
    if (kind == 'mag') {
      _setMagProgress(0.0);
    }
  }

  Future<void> _sendCal({
    double param1 = 0,
    double param2 = 0,
    double param5 = 0,
    double param7 = 0,
    required String kind,
  }) async {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final conn = ConnectionService();
    if (!conn.isConnected) {
      _showSnack(AppText.ui('未连接飞控'));
      return;
    }
    final (targetSystem, targetComponent) =
        provider.resolveMavlinkAutopilotCommandTarget();
    final cmd = MavlinkCommandBuilder.buildCommandLong(
      targetSystem,
      targetComponent,
      MavlinkCommandBuilder.MAV_CMD_PREFLIGHT_CALIBRATION,
      param1,
      param2,
      0,
      0,
      param5,
      0,
      param7,
    );
    _setRunning(kind);
    try {
      await conn.sendData(cmd);
    } catch (e) {
      _setStatus(kind, 'failed');
      _showSnack(AppText.ui('发送校准指令失败: $e'));
    }
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 3)),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isPanelActive) return const SizedBox.shrink();

    return Px4SettingsScaffold(
      screenId: FcSettingsScreenId.calibration,
      renderWhenEmpty: true,
      build: (context, params, mavType) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildTabBar(context),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildGyroTab(context, params),
                  _buildAccelTab(context, params),
                  _buildMagTab(context, params),
                  _buildLevelTab(context, params),
                  _buildRcTab(context),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildTabBar(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      color: scheme.surfaceContainerHighest,
      child: TabBar(
        controller: _tabController,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        dividerColor: Colors.transparent,
        indicatorColor: AgcStatus.info,
        labelColor: scheme.onSurface,
        unselectedLabelColor: scheme.onSurfaceVariant,
        labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
        unselectedLabelStyle: const TextStyle(fontSize: 13),
        tabs: [
          _tab(Icons.screen_rotation, loc.gyroscope),
          _tab(Icons.threed_rotation, loc.accelerometer),
          _tab(Icons.explore, loc.compass),
          _tab(Icons.straighten, AppText.tr('水平', 'Level')),
          _tab(Icons.settings_remote, loc.receiver),
        ],
      ),
    );
  }

  Widget _tab(IconData icon, String label) {
    return Tab(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16),
          const SizedBox(width: 6),
          Text(label),
        ],
      ),
    );
  }

  // ── 陀螺仪 ──────────────────────────────────────────────────
  Widget _buildGyroTab(BuildContext context, Map<String, dynamic> params) {
    final calibrated = _isGyroCalibrated(params);
    return FcSettingsScrollBody(
      children: [
        const SizedBox(height: AgcSpacing.md),
        _CalCard(
          title: AppText.tr('陀螺仪校准', 'Gyroscope calibration'),
          icon: Icons.screen_rotation,
          accent: Px4SectionColors.sensor,
          status: _statusItem(_gyroStatus, calibrated),
          children: [
            _instruction(AppText.ui('将飞行器放在水平面上并保持完全静止，然后点击开始。')),
            const SizedBox(height: AgcSpacing.md),
            _ActionButton(
              label: AppText.tr('开始校准', 'Start calibration'),
              accent: Px4SectionColors.sensor,
              busy: _gyroStatus == 'running',
              onTap: () => _sendCal(param1: 1, kind: 'gyro'),
            ),
          ],
        ),
        const SizedBox(height: AgcSpacing.md),
        _buildSensorValueCard(
          context,
          title: AppText.tr('校准值', 'Calibration values'),
          icon: Icons.edit_note,
          names: const [
            'CAL_GYRO0_XOFF',
            'CAL_GYRO0_YOFF',
            'CAL_GYRO0_ZOFF',
          ],
          params: params,
        ),
      ],
    );
  }

  bool _isGyroCalibrated(Map<String, dynamic> params) {
    final id = px4ParamInt(params, 'CAL_GYRO0_ID');
    if (id == null || id == 0) return false;
    final x = params['CAL_GYRO0_XOFF']?.toDouble() ?? 0.0;
    final y = params['CAL_GYRO0_YOFF']?.toDouble() ?? 0.0;
    final z = params['CAL_GYRO0_ZOFF']?.toDouble() ?? 0.0;
    return (x * x + y * y + z * z) > 1e-12;
  }

  // ── 加速度计 ────────────────────────────────────────────────
  Widget _buildAccelTab(BuildContext context, Map<String, dynamic> params) {
    final loc = AppLocalizations.of(context)!;
    final calibrated = _isAccelCalibrated(params);
    return FcSettingsScrollBody(
      children: [
        const SizedBox(height: AgcSpacing.md),
        _CalCard(
          title: loc.accelerometerCalibration,
          icon: Icons.threed_rotation,
          accent: Px4SectionColors.flight,
          status: _statusItem(_accelStatus, calibrated),
          children: [
            _instruction(AppText.ui('按图示依次摆放六个面，每摆好一面点击一次「下一步」。当前 PX4 固件通常为一次性六面校准指令。')),
            const SizedBox(height: AgcSpacing.md),
            _build6FaceGrid(context),
            const SizedBox(height: AgcSpacing.md),
            _ActionButton(
              label: AppText.tr('开始六面校准', 'Start six-face calibration'),
              accent: Px4SectionColors.flight,
              busy: _accelStatus == 'running',
              onTap: () => _sendCal(param5: 1, kind: 'accel'),
            ),
          ],
        ),
        const SizedBox(height: AgcSpacing.md),
        _buildSensorValueCard(
          context,
          title: AppText.tr('校准值', 'Calibration values'),
          icon: Icons.edit_note,
          names: const [
            'CAL_ACC0_XOFF',
            'CAL_ACC0_YOFF',
            'CAL_ACC0_ZOFF',
            'CAL_ACC0_XSCALE',
            'CAL_ACC0_YSCALE',
            'CAL_ACC0_ZSCALE',
          ],
          params: params,
        ),
      ],
    );
  }

  bool _isAccelCalibrated(Map<String, dynamic> params) {
    final id = px4ParamInt(params, 'CAL_ACC0_ID');
    if (id == null || id == 0) return false;
    final prime = px4ParamInt(params, 'CAL_ACC_PRIME');
    final idx = (prime != null && prime >= 0 && prime <= 2) ? prime : 0;
    final x = params['CAL_ACC${idx}_XOFF']?.toDouble() ?? 0.0;
    final y = params['CAL_ACC${idx}_YOFF']?.toDouble() ?? 0.0;
    final z = params['CAL_ACC${idx}_ZOFF']?.toDouble() ?? 0.0;
    return (x * x + y * y + z * z) > 1e-12;
  }

  Widget _build6FaceGrid(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: 1.05,
      ),
      itemCount: _accelFaces.length,
      itemBuilder: (context, i) {
        final face = _accelFaces[i];
        return Container(
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(AgcRadius.sm),
            border: Border.all(
              color: Px4SectionColors.flight.withValues(alpha: 0.35),
              width: 1.5,
            ),
          ),
          padding: const EdgeInsets.all(4),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Expanded(
                child: Image.asset(
                  face.image,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => Icon(
                    Icons.flight,
                    size: 26,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              Text(
                face.label,
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: AgcType.caption - 1,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ── 罗盘 ────────────────────────────────────────────────────
  Widget _buildMagTab(BuildContext context, Map<String, dynamic> params) {
    final loc = AppLocalizations.of(context)!;
    final magId = px4ParamInt(params, 'CAL_MAG0_ID');
    final detected = magId != null && magId != 0;
    final calibrated = detected && _isMagCalibrated(params);

    return FcSettingsScrollBody(
      children: [
        const SizedBox(height: AgcSpacing.md),
        _CalCard(
          title: loc.compassCalibration,
          icon: Icons.explore,
          accent: Px4SectionColors.mode,
          status: _statusItem(_magStatus, calibrated),
          children: [
            _instruction(detected
                ? AppText.ui('沿各轴缓慢旋转飞行器 360°，直至进度完成。')
                : AppText.ui('未检测到磁力计，请检查接线后重新上电。')),
            const SizedBox(height: AgcSpacing.md),
            if (_magStatus == 'running' || _magProgress > 0)
              _buildProgressRow(context, _magProgress),
            if (_magStatus == 'running' || _magProgress > 0)
              const SizedBox(height: AgcSpacing.md),
            _ActionButton(
              label: AppText.tr('开始校准', 'Start calibration'),
              accent: Px4SectionColors.mode,
              busy: _magStatus == 'running',
              enabled: detected,
              onTap: () => _sendCal(param2: 1, kind: 'mag'),
            ),
          ],
        ),
        const SizedBox(height: AgcSpacing.md),
        _MagSensorCard(params: params),
        const SizedBox(height: AgcSpacing.md),
        _buildSensorValueCard(
          context,
          title: AppText.tr('校准值', 'Calibration values'),
          icon: Icons.edit_note,
          names: const [
            'CAL_MAG0_XOFF',
            'CAL_MAG0_YOFF',
            'CAL_MAG0_ZOFF',
          ],
          params: params,
        ),
      ],
    );
  }

  bool _isMagCalibrated(Map<String, dynamic> params) {
    final magId = px4ParamInt(params, 'CAL_MAG0_ID');
    if (magId == null || magId == 0) return false;
    final x = params['CAL_MAG0_XOFF']?.toDouble() ?? 0.0;
    final y = params['CAL_MAG0_YOFF']?.toDouble() ?? 0.0;
    final z = params['CAL_MAG0_ZOFF']?.toDouble() ?? 0.0;
    return (x * x + y * y + z * z) > 1e-12;
  }

  Widget _buildProgressRow(BuildContext context, double progress) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${AppText.tr('进度', 'Progress')}: ${progress.toStringAsFixed(0)}%',
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: AgcType.caption,
          ),
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(AgcRadius.xs),
          child: LinearProgressIndicator(
            value: progress / 100.0,
            minHeight: 8,
            backgroundColor: scheme.surfaceContainerHighest,
            color: Px4SectionColors.mode,
          ),
        ),
      ],
    );
  }

  // ── 水平 ────────────────────────────────────────────────────
  Widget _buildLevelTab(BuildContext context, Map<String, dynamic> params) {
    return FcSettingsScrollBody(
      children: [
        const SizedBox(height: AgcSpacing.md),
        _CalCard(
          title: AppText.tr('水平校准', 'Level horizon'),
          icon: Icons.straighten,
          accent: Px4SectionColors.alert,
          status: _statusItem(_levelStatus, false),
          children: [
            _instruction(AppText.ui('把飞行器放在水平面上，再点「设为水平」写入水平基准。')),
            const SizedBox(height: AgcSpacing.md),
            _ActionButton(
              label: AppText.tr('设为水平', 'Set level'),
              accent: Px4SectionColors.alert,
              busy: _levelStatus == 'running',
              onTap: () => _sendCal(param5: 2, kind: 'level'),
            ),
          ],
        ),
      ],
    );
  }

  // ── 遥控 ────────────────────────────────────────────────────
  Widget _buildRcTab(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    return Selector<TelemetryProvider, _RcSnapshot>(
      selector: (_, p) => _RcSnapshot(
        channelCount: p.telemetryData.rcChannelCount,
        channels: List<int>.from(p.telemetryData.rcChannels),
        hasValid: p.telemetryData.hasValidRcInput,
      ),
      builder: (context, snapshot, _) {
        return FcSettingsScrollBody(
          children: [
            const SizedBox(height: AgcSpacing.md),
            FcSettingsSectionCard(
              title: loc.rcSettings,
              icon: Icons.settings_remote,
              accentColor: Px4SectionColors.rc,
              children: [
                if (!snapshot.hasValid)
                  _instruction(AppText.ui('未检测到有效遥控输入，请检查接收机连接。')),
                if (snapshot.hasValid) ...[
                  _instruction(AppText.ui('拨动所有摇杆到最大行程，观察各通道是否覆盖完整范围。')),
                  const SizedBox(height: AgcSpacing.md),
                  for (int i = 0; i < snapshot.channelCount && i < 16; i++)
                    _RcChannelBar(
                      index: i + 1,
                      value: snapshot.channels[i].toDouble(),
                    ),
                ],
              ],
            ),
          ],
        );
      },
    );
  }

  // ── 公共辅助 ────────────────────────────────────────────────
  Widget _instruction(String text) {
    return FcSettingsInfoBanner(
      message: text,
      icon: Icons.info_outline,
    );
  }

  Widget _buildSensorValueCard(
    BuildContext context, {
    required String title,
    required IconData icon,
    required List<String> names,
    required Map<String, dynamic> params,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final visible = names.where((n) => px4HasParam(params, n)).toList();
    if (visible.isEmpty) return const SizedBox.shrink();

    return FcSettingsSectionCard(
      title: title,
      icon: icon,
      showTitle: true,
      children: [
        Table(
          columnWidths: const {
            0: FlexColumnWidth(1),
            1: FlexColumnWidth(1),
          },
          children: [
            for (final n in visible)
              TableRow(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      n,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: AgcType.caption,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      params[n]?.toString() ?? '—',
                      style: TextStyle(
                        color: scheme.onSurface,
                        fontSize: AgcType.body,
                        fontWeight: AgcType.medium,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }

  ({String label, Color color, IconData icon}) _statusItem(
      String status, bool calibrated) {
    switch (status) {
      case 'running':
        return (
          label: AppText.tr('校准中…', 'Calibrating…'),
          color: AgcStatus.info,
          icon: Icons.sync
        );
      case 'success':
        return (
          label: AppText.tr('校准成功', 'Success'),
          color: AgcStatus.success,
          icon: Icons.check_circle
        );
      case 'failed':
        return (
          label: AppText.tr('校准失败', 'Failed'),
          color: AgcStatus.danger,
          icon: Icons.error_outline
        );
      default:
        return (
          label: calibrated
              ? AppText.tr('已校准', 'Calibrated')
              : AppText.tr('未校准', 'Not calibrated'),
          color: calibrated ? AgcStatus.success : AgcStatus.warning,
          icon: calibrated ? Icons.check_circle : Icons.warning_amber_rounded
        );
    }
  }
}

// ── 子组件 ────────────────────────────────────────────────────

class _CalCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color accent;
  final ({String label, Color color, IconData icon}) status;
  final List<Widget> children;

  const _CalCard({
    required this.title,
    required this.icon,
    required this.accent,
    required this.status,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return FcSettingsSectionCard(
      title: title,
      icon: icon,
      accentColor: accent,
      margin: EdgeInsets.zero,
      titleTrailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: status.color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          border: Border.all(color: status.color.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(status.icon, size: 14, color: status.color),
            const SizedBox(width: 4),
            Text(
              status.label,
              style: TextStyle(
                color: status.color,
                fontSize: AgcType.bodySmall,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
      children: [
        ...children,
      ],
    );
  }
}

class _ActionButton extends StatelessWidget {
  final String label;
  final Color accent;
  final bool busy;
  final bool enabled;
  final VoidCallback onTap;

  const _ActionButton({
    required this.label,
    required this.accent,
    required this.onTap,
    this.busy = false,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 40,
      child: FilledButton.tonal(
        onPressed: (!enabled || busy) ? null : onTap,
        style: FilledButton.styleFrom(
          backgroundColor: accent.withValues(alpha: 0.14),
          foregroundColor: accent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AgcRadius.md),
          ),
        ),
        child: busy
            ? SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: accent),
              )
            : Text(label, style: const TextStyle(fontSize: 14)),
      ),
    );
  }
}

class _MagSensorCard extends StatelessWidget {
  final Map<String, dynamic> params;

  const _MagSensorCard({required this.params});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final magId = px4ParamInt(params, 'CAL_MAG0_ID');
    final detected = magId != null && magId != 0;
    final x = params['CAL_MAG0_XOFF']?.toDouble();
    final y = params['CAL_MAG0_YOFF']?.toDouble();
    final z = params['CAL_MAG0_ZOFF']?.toDouble();

    return FcSettingsSectionCard(
      title: AppText.tr('磁力计状态', 'Magnetometer status'),
      icon: Icons.explore,
      showTitle: true,
      children: [
        Row(
          children: [
            Icon(
              detected ? Icons.check_circle : Icons.remove_circle_outline,
              size: 18,
              color: detected ? AgcStatus.success : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                detected
                    ? AppText.tr('已检测到 (ID: $magId)', 'Detected (ID: $magId)')
                    : AppText.tr('未检测到', 'Not detected'),
                style: TextStyle(
                  color: detected ? scheme.onSurface : scheme.onSurfaceVariant,
                  fontSize: AgcType.body,
                ),
              ),
            ),
          ],
        ),
        if (detected) ...[
          const SizedBox(height: AgcSpacing.sm),
          _offsetRow('X', x, scheme),
          _offsetRow('Y', y, scheme),
          _offsetRow('Z', z, scheme),
        ],
      ],
    );
  }

  Widget _offsetRow(String axis, double? value, ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            child: Text(
              axis,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: AgcType.caption,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value?.toStringAsFixed(4) ?? '—',
              style: TextStyle(
                color: scheme.onSurface,
                fontSize: AgcType.body,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RcChannelBar extends StatelessWidget {
  final int index;
  final double value;

  const _RcChannelBar({required this.index, required this.value});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const minPwm = 800.0;
    const maxPwm = 2200.0;
    final clamped = value.clamp(minPwm, maxPwm);
    final ratio = (clamped - minPwm) / (maxPwm - minPwm);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            child: Text(
              'CH$index',
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: AgcType.caption,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          Expanded(
            child: SizedBox(
              height: 10,
              child: Stack(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    child: Center(
                      child: FractionallySizedBox(
                        widthFactor: ratio,
                        alignment: Alignment.centerLeft,
                        child: Container(
                          height: 10,
                          decoration: BoxDecoration(
                            color: Px4SectionColors.rc,
                            borderRadius: BorderRadius.circular(5),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 44,
            child: Text(
              value.toStringAsFixed(0),
              textAlign: TextAlign.right,
              style: TextStyle(
                color: scheme.onSurface,
                fontSize: AgcType.caption,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RcSnapshot {
  final int channelCount;
  final List<int> channels;
  final bool hasValid;

  _RcSnapshot({
    required this.channelCount,
    required this.channels,
    required this.hasValid,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _RcSnapshot &&
          channelCount == other.channelCount &&
          hasValid == other.hasValid &&
          _listEqual(channels, other.channels);

  @override
  int get hashCode => Object.hash(channelCount, hasValid, Object.hashAll(channels));

  static bool _listEqual(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
