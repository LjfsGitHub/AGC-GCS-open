import 'package:flutter/material.dart';
import '../models/mission_item.dart';
import '../services/storage_service.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../theme/agc_tokens.dart';
import '../widgets/agc/agc.dart';

/// 航点数据模型
class Waypoint {
  final int index;
  final double longitude;
  final double latitude;
  final double altitude;
  final String command;

  Waypoint({
    required this.index,
    required this.longitude,
    required this.latitude,
    required this.altitude,
    required this.command,
  });

  /// 从MissionItem创建Waypoint
  factory Waypoint.fromMissionItem(MissionItem item,
      {AppLocalizations? localizations}) {
    // 获取命令名称
    String commandName;
    switch (item.command) {
      case 16:
        commandName = localizations?.waypoint ?? 'Waypoint';
        break;
      case 22:
        commandName = localizations?.takeoff ?? 'Takeoff';
        break;
      case 21:
        commandName = localizations?.land ?? 'Land';
        break;
      case 20:
        commandName = localizations?.returnToLaunch ?? 'Return to Launch';
        break;
      case 178:
        commandName = localizations?.loiter ?? 'Loiter';
        break;
      case 177:
        commandName = localizations?.infiniteLoiter ?? 'Infinite Loiter';
        break;
      default:
        commandName = localizations != null
            ? '${localizations.command}${item.command}'
            : 'Command${item.command}';
    }

    return Waypoint(
      index: item.seq,
      longitude: item.longitude,
      latitude: item.latitude,
      altitude: item.altitude,
      command: commandName,
    );
  }
}

/// 航点列表界面
class WaypointListScreen extends StatefulWidget {
  final VoidCallback? onBack;
  final List<Waypoint>? initialWaypoints;

  const WaypointListScreen({
    super.key,
    this.onBack,
    this.initialWaypoints,
  });

  @override
  State<WaypointListScreen> createState() => _WaypointListScreenState();
}

class _WaypointListScreenState extends State<WaypointListScreen> {
  List<Waypoint> _waypoints = [];
  final StorageService _storageService = StorageService();
  int? _selectedWaypointIndex;

  @override
  void initState() {
    super.initState();
    _loadWaypoints();
  }

  /// 加载航点数据（优先从任务规划中加载）
  Future<void> _loadWaypoints() async {
    // 如果有初始数据则使用
    if (widget.initialWaypoints != null &&
        widget.initialWaypoints!.isNotEmpty) {
      setState(() {
        _waypoints = widget.initialWaypoints!;
      });
      return;
    }

    // 否则从任务规划中加载
    await _storageService.init();
    final mission = _storageService.loadCurrentMission();

    if (mission != null && mission.items.isNotEmpty) {
      // 从任务规划中加载航点
      if (!mounted) return;
      final localizations = AppLocalizations.of(context);
      setState(() {
        _waypoints = mission.items
            .map((item) =>
                Waypoint.fromMissionItem(item, localizations: localizations))
            .toList();
      });
    } else {
      // 如果没有任务数据，显示空列表提示
      setState(() {
        _waypoints = [];
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AgcPageScaffold(
      title: AppLocalizations.of(context)!.waypointList,
      embedded: false,  // 整页：true 会渲染成 300px 的实色浮层（浅色即一块纯白）
      onBack: widget.onBack,
      accentColor: AgcPalette.mission,
      body: _buildWaypointList(),
    );
  }

  Widget _buildWaypointList() {
    final scheme = Theme.of(context).colorScheme;
    final localizations = AppLocalizations.of(context)!;

    // 与任务规划一致：不显示HOME点（seq=0）
    final waypointItems = _waypoints.where((w) => w.index != 0).toList();

    if (waypointItems.isEmpty) {
      return AgcEmptyState(
        icon: Icons.route_outlined,
        title: localizations.noWaypoints,
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(AgcSpacing.sm),
      itemCount: waypointItems.length,
      itemBuilder: (context, index) {
        final waypoint = waypointItems[index];
        final isSelected = _selectedWaypointIndex == waypoint.index;

        return Container(
          margin: const EdgeInsets.only(bottom: AgcSpacing.sm),
          decoration: BoxDecoration(
            color: isSelected
                ? AgcPalette.mission.withValues(alpha: 0.12)
                : scheme.surface,
            borderRadius: BorderRadius.circular(AgcRadius.sm),
            border: Border.all(
              color: isSelected ? AgcPalette.mission : scheme.outlineVariant,
            ),
          ),
          child: ListTile(
            dense: true,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            leading: CircleAvatar(
              radius: 14,
              backgroundColor:
                  isSelected ? AgcPalette.connection : AgcPalette.mission,
              child: Text(
                '${index + 1}',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onPrimary,
                  fontSize: AgcType.bodySmall,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            title: Text(
              waypoint.command,
              style: TextStyle(color: scheme.onSurface, fontSize: AgcType.bodySmall),
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
            subtitle: Text(
              '${waypoint.latitude.toStringAsFixed(5)}, ${waypoint.longitude.toStringAsFixed(5)}\n'
              '${localizations.altitude}: ${waypoint.altitude.toStringAsFixed(1)}m',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: AgcType.micro),
            ),
            onTap: () {
              setState(() {
                _selectedWaypointIndex = isSelected ? null : waypoint.index;
              });
            },
          ),
        );
      },
    );
  }
}
