import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:flutter_map/flutter_map.dart';
import '../models/mission_item.dart';

/// 航点标记组件
class WaypointMarker extends Marker {
  final MissionItem item;
  final int? displaySeq; // 显示序号（从1开始，用于与列表保持一致）
  final bool isSelected;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Function(LatLng)? onDragUpdate; // 拖动过程中实时更新
  final Function(LatLng)? onDragEnd;

  /// 为 true 时不拦截手势（主界面地图只读展示，避免挡住地图拖动）
  final bool readOnly;

  WaypointMarker({
    super.key,
    required this.item,
    this.displaySeq, // 可选：如果提供则使用，否则使用item.seq
    this.isSelected = false,
    this.onTap,
    this.onLongPress,
    this.onDragUpdate,
    this.onDragEnd,
    this.readOnly = false,
    LatLng? customPoint, // 可选：自定义坐标点（用于坐标转换后的显示）
  }) : super(
          point: customPoint ?? LatLng(item.latitude, item.longitude),
          width: item.seq == 0
              ? (isSelected ? 56.0 : 52.0)
              : (item.command == 20
                  ? (isSelected ? 58.0 : 54.0)
                  : (isSelected ? 58.0 : 52.0)),
          height: item.seq == 0
              ? (isSelected ? 56.0 : 52.0)
              : (item.command == 20
                  ? (isSelected ? 58.0 : 54.0)
                  : (isSelected ? 58.0 : 52.0)),
          alignment: Alignment.center,
          child: _WaypointMarkerWidget(
            item: item,
            displaySeq: displaySeq,
            isSelected: isSelected,
            readOnly: readOnly,
            onTap: onTap,
            onLongPress: onLongPress,
            onDragUpdate: onDragUpdate,
            onDragEnd: onDragEnd,
          ),
        );
}

class _WaypointMarkerWidget extends StatefulWidget {
  final MissionItem item;
  final int? displaySeq; // 显示序号（从1开始）
  final bool isSelected;
  final bool readOnly;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Function(LatLng)? onDragUpdate;
  final Function(LatLng)? onDragEnd;

  const _WaypointMarkerWidget({
    required this.item,
    this.displaySeq, // 可选：如果提供则使用，否则使用item.seq
    required this.isSelected,
    this.readOnly = false,
    this.onTap,
    this.onLongPress,
    this.onDragUpdate,
    this.onDragEnd,
  });

  @override
  State<_WaypointMarkerWidget> createState() => _WaypointMarkerWidgetState();
}

class _WaypointMarkerWidgetState extends State<_WaypointMarkerWidget> {
  bool _isDragging = false;

  /// 获取命令类型对应的图标
  IconData _getCommandIcon(int command, int seq) {
    // 第0个点通常是HOME点
    if (seq == 0) {
      return Icons.home;
    }

    switch (command) {
      case 208: // MAV_CMD_DO_PARACHUTE（MP：仍显示任务序号与航点式标记）
        return Icons.warning_amber_rounded;
      case 22: // MAV_CMD_NAV_TAKEOFF
      case 84: // MAV_CMD_NAV_VTOL_TAKEOFF
        return Icons.flight_takeoff;
      case 21: // MAV_CMD_NAV_LAND
      case 85: // MAV_CMD_NAV_VTOL_LAND
        return Icons.flight_land;
      case 20: // MAV_CMD_NAV_RETURN_TO_LAUNCH
        return Icons.home;
      case 17: // MAV_CMD_NAV_LOITER_UNLIM
      case 19: // MAV_CMD_NAV_LOITER_TIME
      case 18: // MAV_CMD_NAV_LOITER_TURNS
        return Icons.rotate_right;
      case 82: // MAV_CMD_NAV_SPLINE_WAYPOINT
        return Icons.timeline;
      case 178: // MAV_CMD_DO_CHANGE_SPEED
        return Icons.speed;
      case 177: // MAV_CMD_DO_JUMP
        return Icons.refresh;
      case 183: // MAV_CMD_DO_SET_SERVO
        return Icons.settings;
      case 203: // MAV_CMD_DO_DIGICAM_CONTROL
        return Icons.camera_alt;
      case 2000: // MAV_CMD_IMAGE_START_CAPTURE
        return Icons.camera;
      case 2001: // MAV_CMD_IMAGE_STOP_CAPTURE
        return Icons.camera_alt_outlined;
      case 2500: // MAV_CMD_VIDEO_START_CAPTURE
        return Icons.videocam;
      case 2501: // MAV_CMD_VIDEO_STOP_CAPTURE
        return Icons.videocam_off;
      case 16: // MAV_CMD_NAV_WAYPOINT
      default:
        return Icons.place;
    }
  }

  /// 获取命令类型对应的颜色
  Color _getCommandColor(int command, int seq) {
    // 第0个点通常是HOME点，使用橙色
    if (seq == 0) {
      return Colors.orange;
    }

    switch (command) {
      case 208:
        return Colors.green.shade700;
      case 22: // MAV_CMD_NAV_TAKEOFF
      case 84: // MAV_CMD_NAV_VTOL_TAKEOFF
        return Colors.green;
      case 21: // MAV_CMD_NAV_LAND
      case 85: // MAV_CMD_NAV_VTOL_LAND
        return Colors.red;
      case 20: // MAV_CMD_NAV_RETURN_TO_LAUNCH
        return Colors.blue;
      case 17: // MAV_CMD_NAV_LOITER_UNLIM
      case 19: // MAV_CMD_NAV_LOITER_TIME
      case 18: // MAV_CMD_NAV_LOITER_TURNS
        return Colors.orange;
      case 82: // MAV_CMD_NAV_SPLINE_WAYPOINT
        return Colors.purple;
      case 178: // MAV_CMD_DO_CHANGE_SPEED
        return Colors.yellow;
      case 177: // MAV_CMD_DO_JUMP
        return Colors.pink;
      case 183: // MAV_CMD_DO_SET_SERVO
        return Colors.grey;
      case 203: // MAV_CMD_DO_DIGICAM_CONTROL
      case 2000: // MAV_CMD_IMAGE_START_CAPTURE
      case 2001: // MAV_CMD_IMAGE_STOP_CAPTURE
        return Colors.teal;
      case 2500: // MAV_CMD_VIDEO_START_CAPTURE
      case 2501: // MAV_CMD_VIDEO_STOP_CAPTURE
        return Colors.indigo;
      case 16: // MAV_CMD_NAV_WAYPOINT
      default:
        return Colors.cyan;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isHome = widget.item.seq == 0;
    final icon = _getCommandIcon(widget.item.command, widget.item.seq);
    final color = _getCommandColor(widget.item.command, widget.item.seq);
    final borderColor =
        widget.isSelected || _isDragging ? Colors.yellow : Colors.white;
    final borderWidth = widget.isSelected || _isDragging ? 3.0 : 2.0;
    final iconSize = isHome
        ? (widget.isSelected || _isDragging ? 12.0 : 10.0)
        : (widget.isSelected || _isDragging ? 16.0 : 14.0);
    final homeTextSize = widget.isSelected || _isDragging ? 6.0 : 5.0;
    final seqTextSize = isHome
        ? (widget.isSelected || _isDragging ? 7.0 : 6.0)
        : (widget.isSelected || _isDragging ? 10.0 : 9.0);

    final markerBody = Container(
      width: isHome
          ? (widget.isSelected || _isDragging ? 36.0 : 32.0)
          : (widget.item.command == 20
              ? (widget.isSelected || _isDragging ? 40.0 : 36.0)
              : (widget.isSelected || _isDragging ? 38.0 : 34.0)),
      height: isHome
          ? (widget.isSelected || _isDragging ? 36.0 : 32.0)
          : (widget.item.command == 20
              ? (widget.isSelected || _isDragging ? 40.0 : 36.0)
              : (widget.isSelected || _isDragging ? 38.0 : 34.0)),
      decoration: BoxDecoration(
        color: color.withOpacity(0.8),
        shape: BoxShape.circle,
        border: Border.all(
          color: borderColor,
          width: borderWidth,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.3),
            blurRadius: 4,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(
            icon,
            color: Theme.of(context).colorScheme.onPrimary,
            size: iconSize,
          ),
          // 第0个点（HOME点）显示HOME文字，其他点显示序号
          if (widget.item.seq == 0)
            Positioned(
              bottom: 2,
              child: Text(
                'HOME',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onPrimary,
                  fontSize: homeTextSize,
                  fontWeight: FontWeight.bold,
                  shadows: const [
                    Shadow(
                      color: Colors.black,
                      blurRadius: 2,
                    ),
                  ],
                ),
              ),
            )
          else if (widget.item.command != 20)
            // 底部署号与右侧列表一致；RTL 仅显示返航图标避免溢出。
            Positioned(
              bottom: 2,
              child: Text(
                '${widget.displaySeq ?? widget.item.seq}', // 使用displaySeq（如果提供），否则使用item.seq
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onPrimary,
                  fontSize: seqTextSize,
                  fontWeight: FontWeight.bold,
                  shadows: const [
                    Shadow(
                      color: Colors.black,
                      blurRadius: 2,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );

    if (widget.readOnly) {
      return IgnorePointer(
        child: SizedBox.expand(
          child: Center(child: markerBody),
        ),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        // 单击选中；拖动仅由长按触发，位置更新由地图外层 Listener 处理。
        widget.onTap?.call();
      },
      onLongPress: () {
        setState(() {
          _isDragging = true;
        });
        widget.onLongPress?.call();
      },
      child: SizedBox.expand(
        child: Center(child: markerBody),
      ),
    );
  }
}
