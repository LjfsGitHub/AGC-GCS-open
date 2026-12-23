import 'package:flutter/material.dart';

import '../../../models/inav/inav_mission_elevation.dart';
import '../../../providers/inav/mission_provider.dart';
import 'inav_web_widgets.dart';
import '../../../theme/agc_tokens.dart';

String _t(BuildContext context, String zh, String en) {
  final isZh = Localizations.localeOf(context)
      .languageCode
      .toLowerCase()
      .startsWith('zh');
  return isZh ? zh : en;
}

/// 「高度剖面图」区块（官方 `tabs/mission_control.html:610-622`
/// 的 `#missionPlannerElevation`，JS 侧 `mission_control.js:4663-4860 plotElevation()`）。
///
/// 官方用 Chart.js 画两条折线（`type: 'line'`）：
/// - `WGS84 elevation`：地形高程，#ff7f0e 描边 + rgba(255,127,14,0.2) 填充，
///   点半径为 0（只画线，`pointRadius: 0`）；
/// - `Mission altitude`：#1497f1 描边，点半径 5、点色 #1f77b4。
///
/// 标题 `Mission[ n] Elevation Profile`，图例在顶部，
/// x 轴标题 `Distance (m)`、y 轴标题 `Elevation (m)`，
/// y 范围 `floor(min-10)..ceil(max+10)`（见 `InavElevationProfile.yMin/yMax`）。
///
/// 我方用 `CustomPainter` 复刻（不引入 chart 依赖）：配色、标题、
/// 两条线的含义与 y 轴范围都照官方；网格线官方由 Chart.js 默认给 4 条横向，
/// 这里同样画 4 条。
class InavMissionElevationSection extends StatefulWidget {
  final InavMissionProvider provider;

  const InavMissionElevationSection({super.key, required this.provider});

  @override
  State<InavMissionElevationSection> createState() =>
      _InavMissionElevationSectionState();
}

class _InavMissionElevationSectionState
    extends State<InavMissionElevationSection> {
  @override
  Widget build(BuildContext context) {
    final p = widget.provider;
    final profile = p.elevationProfile;

    // 刻意**不**做自动取数：官方在地图控件点开剖面时就去 opentopodata 拉一次，
    // 我方地形源是本地 SRTM3 DEM（`SrtmElevationService`），缺瓦片时会整块
    // 下载（1°×1° 的 .hgt.gz 约 25 MB）。页面一打开就下载几片瓦片不可接受，
    // 因此改成标题栏按钮显式触发，见 `docs/inav_deferred.md` D-25。
    final body = profile.isEmpty
        ? SizedBox(
            height: 120,
            child: Center(
              child: Text(
                _t(context, '暂无航点，剖面为空', 'No waypoints to plot'),
                style: const TextStyle(
                    color: InavWebColors.textSecondary, fontSize: AgcType.bodySmall),
              ),
            ),
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Legend(terrainShown: profile.terrain.isNotEmpty),
              const SizedBox(height: 4),
              LayoutBuilder(
                builder: (context, c) {
                  // 官方图表容器高 200px（`mission_planer.css` 的
                  // `#missionPlannerElevation .spacer`），窄屏压到 160。
                  final h = c.maxWidth < 520 ? 160.0 : 200.0;
                  return SizedBox(
                    height: h,
                    child: CustomPaint(
                      painter: _ElevationPainter(
                        profile: profile,
                        showTerrain: profile.terrain.isNotEmpty,
                      ),
                      size: Size.infinite,
                    ),
                  );
                },
              ),
              if (p.terrainState == InavTerrainState.loading)
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: LinearProgressIndicator(minHeight: 2),
                ),
              if (p.terrainState == InavTerrainState.idle)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    _t(
                        context,
                        '点标题栏的地形按钮可叠加地形高程（走本地 DEM 缓存，缺失时会下载）。',
                        'Tap the terrain button in the title bar to overlay ground elevation (local DEM; downloads if missing).'),
                    style: const TextStyle(
                        color: InavWebColors.textSecondary, fontSize: 11),
                  ),
                ),
              if (p.terrainState == InavTerrainState.unavailable)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    _t(
                        context,
                        '地形数据不可用（本地无 DEM 缓存且无法下载），只显示任务高度曲线。',
                        'Terrain data unavailable (no local DEM cache, download failed); showing mission altitude only.'),
                    style: const TextStyle(
                        color: InavWebColors.textSecondary, fontSize: 11),
                  ),
                ),
            ],
          );

    return InavWebSection(
      title: _t(context, '高度剖面图', 'Elevation Profile'),
      trailing: Tooltip(
        message: _t(context, '载入地形高程（本地 DEM，缺失时会下载）',
            'Load terrain elevation (local DEM, downloads if missing)'),
        child: InkWell(
          onTap: profile.isEmpty ||
                  p.terrainState == InavTerrainState.loading
              ? null
              : p.loadTerrainProfile,
          child: SizedBox(
            width: 22,
            height: 22,
            child: Icon(
              Icons.terrain_outlined,
              size: 15,
              color: profile.isEmpty
                  ? InavWebColors.textSecondary.withValues(alpha: 0.35)
                  : InavWebColors.accent,
            ),
          ),
        ),
      ),
      child: body,
    );
  }
}

/// 图例（官方 Chart.js `legend: {position: 'top'}`）。
class _Legend extends StatelessWidget {
  final bool terrainShown;

  const _Legend({required this.terrainShown});

  @override
  Widget build(BuildContext context) {
    Widget item(Color color, String text, {bool fill = false}) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 14,
              height: 3,
              color: color.withValues(alpha: fill ? 0.45 : 1),
            ),
            const SizedBox(width: 4),
            Text(text,
                style: const TextStyle(
                    color: InavWebColors.textPrimary, fontSize: 11)),
          ],
        );

    return Wrap(
      spacing: 12,
      runSpacing: 2,
      children: [
        // 官方地形线是 #ff7f0e + 0.2 填充。
        item(_ElevationPainter.terrainColor, 'WGS84 elevation',
            fill: !terrainShown),
        // 官方任务高度线是 #1497f1。
        item(_ElevationPainter.missionColor, 'Mission altitude'),
      ],
    );
  }
}

/// 折线绘制（对应官方 Chart.js 的两条 dataset）。
class _ElevationPainter extends CustomPainter {
  static const Color terrainColor = Color(0xFFFF7F0E);
  static const Color missionColor = Color(0xFF1497F1);
  static const Color missionDotColor = Color(0xFF1F77B4);

  final InavElevationProfile profile;
  final bool showTerrain;

  _ElevationPainter({required this.profile, required this.showTerrain});

  // 官方 Chart.js 默认布局：左侧留 y 轴刻度、底部留 x 轴标题。
  static const double _padLeft = 44;
  static const double _padRight = 10;
  static const double _padTop = 26; // 标题行
  static const double _padBottom = 26; // 刻度 + 轴标题

  @override
  void paint(Canvas canvas, Size size) {
    final chartW = size.width - _padLeft - _padRight;
    final chartH = size.height - _padTop - _padBottom;
    if (chartW <= 10 || chartH <= 10) return;

    final total = profile.totalDistanceM <= 0 ? 1.0 : profile.totalDistanceM;
    var yMin = profile.yMin;
    var yMax = profile.yMax;
    if (yMax - yMin < 1) yMax = yMin + 1;

    double dx(double meters) => _padLeft + (meters / total) * chartW;
    double dy(double meters) =>
        _padTop + chartH - ((meters - yMin) / (yMax - yMin)) * chartH;

    // 标题（官方 Chart.js `plugins.title.text`）。
    final title = TextPainter(
      text: TextSpan(
        text: profile.title,
        style: const TextStyle(
            color: InavWebColors.textPrimary,
            fontSize: AgcType.bodySmall,
            fontWeight: FontWeight.w600),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: size.width);
    title.paint(canvas, Offset((size.width - title.width) / 2, 2));

    // 坐标轴
    final axis = Paint()
      ..color = const Color(0xFFB4B4B4)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(_padLeft, _padTop),
        Offset(_padLeft, _padTop + chartH), axis);
    canvas.drawLine(Offset(_padLeft, _padTop + chartH),
        Offset(_padLeft + chartW, _padTop + chartH), axis);

    // 横向网格 4 条 + y 刻度（官方 Chart.js 默认 4 条网格线）
    final grid = Paint()
      ..color = const Color(0xFFE4E4E4)
      ..strokeWidth = 1;
    const gridCount = 4;
    for (var i = 0; i <= gridCount; i++) {
      final v = yMin + (yMax - yMin) * i / gridCount;
      final y = dy(v);
      canvas.drawLine(
          Offset(_padLeft, y), Offset(_padLeft + chartW, y), grid);
      _label(
        canvas,
        v.toStringAsFixed(0),
        Offset(_padLeft - 6, y),
        align: _LabelAlign.rightCenter,
      );
    }

    // x 刻度：0 与总航程（官方线性轴自动刻度，这里取两端 + 中值）
    for (final f in const <double>[0, 0.5, 1]) {
      final x = _padLeft + chartW * f;
      _label(
        canvas,
        (total * f).toStringAsFixed(0),
        Offset(x, _padTop + chartH + 4),
        align: _LabelAlign.topCenter,
      );
    }
    _label(
      canvas,
      'Distance (m)',
      Offset(_padLeft + chartW / 2, _padTop + chartH + 13),
      align: _LabelAlign.topCenter,
      color: InavWebColors.textSecondary,
    );
    // y 轴标题（竖排太挤，官方也是 12px 小字，这里放在左上角标注）
    _label(
      canvas,
      'Elevation (m)',
      Offset(2, _padTop - 12),
      align: _LabelAlign.topLeft,
      color: InavWebColors.textSecondary,
    );

    // 地形线（官方 dataset 1：填充 + 2px 描边、点半径 0）
    if (showTerrain) {
      final pts = <Offset>[];
      for (var i = 0; i < profile.terrain.length; i++) {
        final v = profile.terrain[i];
        if (v == null) continue;
        pts.add(Offset(dx(profile.terrainDistanceAt(i)), dy(v)));
      }
      if (pts.length >= 2) {
        final fill = Path()..moveTo(pts.first.dx, _padTop + chartH);
        for (final p in pts) {
          fill.lineTo(p.dx, p.dy);
        }
        fill
          ..lineTo(pts.last.dx, _padTop + chartH)
          ..close();
        canvas.drawPath(
            fill, Paint()..color = terrainColor.withValues(alpha: 0.20));
        final line = Path()..moveTo(pts.first.dx, pts.first.dy);
        for (final p in pts.skip(1)) {
          line.lineTo(p.dx, p.dy);
        }
        canvas.drawPath(
          line,
          Paint()
            ..color = terrainColor
            ..strokeWidth = 2
            ..style = PaintingStyle.stroke,
        );
      }
    }

    // 任务高度线（官方 dataset 2：2px 描边 + 半径 5 的点）
    if (profile.altitudes.isNotEmpty) {
      final line = Path()
        ..moveTo(dx(profile.distances.first), dy(profile.altitudes.first));
      for (var i = 1; i < profile.altitudes.length; i++) {
        line.lineTo(dx(profile.distances[i]), dy(profile.altitudes[i]));
      }
      canvas.drawPath(
        line,
        Paint()
          ..color = missionColor
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke,
      );
      final dot = Paint()..color = missionDotColor;
      for (var i = 0; i < profile.altitudes.length; i++) {
        canvas.drawCircle(
            Offset(dx(profile.distances[i]), dy(profile.altitudes[i])),
            2.5,
            dot);
      }
    }
  }

  void _label(
    Canvas canvas,
    String text,
    Offset anchor, {
    required _LabelAlign align,
    Color color = InavWebColors.textSecondary,
  }) {
    final tp = TextPainter(
      text: TextSpan(
          text: text, style: TextStyle(color: color, fontSize: 9)),
      textDirection: TextDirection.ltr,
    )..layout();
    Offset off;
    switch (align) {
      case _LabelAlign.rightCenter:
        off = Offset(anchor.dx - tp.width, anchor.dy - tp.height / 2);
      case _LabelAlign.topCenter:
        off = Offset(anchor.dx - tp.width / 2, anchor.dy);
      case _LabelAlign.topLeft:
        off = anchor;
    }
    tp.paint(canvas, off);
  }

  @override
  bool shouldRepaint(covariant _ElevationPainter old) =>
      old.profile != profile || old.showTerrain != showTerrain;
}

enum _LabelAlign { rightCenter, topCenter, topLeft }
