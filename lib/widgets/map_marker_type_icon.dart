import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../models/map_marker_type.dart';

/// 地图标记图标：优先使用 ArduPilot 机架 SVG，比 Material Icons 更清晰。
class MapMarkerTypeIcon extends StatelessWidget {
  final MapMarkerType type;
  final double size;

  /// 若指定则单色着色（设置页选中态）；默认保留 SVG 原色。
  final Color? color;

  /// 模块 GPS 定位时在右上角显示「4G」角标。
  final bool show4gBadge;

  const MapMarkerTypeIcon({
    super.key,
    required this.type,
    this.size = 24,
    this.color,
    this.show4gBadge = false,
  });

  @override
  Widget build(BuildContext context) {
    final asset = type.svgAsset;
    Widget child;
    if (asset == null) {
      child = Icon(type.iconData, size: size, color: color);
    } else {
      final svg = SvgPicture.asset(
        asset,
        width: size,
        height: size,
        fit: BoxFit.contain,
      );
      child = color == null
          ? svg
          : ColorFiltered(
              colorFilter: ColorFilter.mode(color!, BlendMode.srcIn),
              child: svg,
            );
    }
    if (!show4gBadge) return child;
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        child,
        Positioned(
          right: -2,
          top: -2,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
            decoration: BoxDecoration(
              color: const Color(0xFF1565C0),
              borderRadius: BorderRadius.circular(3),
              border: Border.all(color: Colors.white, width: 0.6),
            ),
            child: const Text(
              '4G',
              style: TextStyle(
                color: Colors.white,
                fontSize: 8,
                fontWeight: FontWeight.w700,
                height: 1,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
