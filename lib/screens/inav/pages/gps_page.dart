import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../../config/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/inav/inav_adsb_models.dart';
import '../../../models/inav/inav_serial_port_helper.dart';
import '../../../models/inav/inav_setup_models.dart';
import '../../../providers/inav/gps_provider.dart';
import '../../../providers/inav_capabilities_provider.dart';
import '../../../providers/msp_provider.dart';
import '../../../services/inav/ublox_assistnow_service.dart';
import '../../../services/inav/inav_local_options.dart';
import '../../../services/storage_service.dart';
import '../../../screens/map_settings_screen.dart' show MapSourceType;
import '../../../utils/map_tile_layers.dart';
import '../widgets/inav_adsb_block.dart';
import '../widgets/inav_gps_info_block.dart';
import '../widgets/inav_setting_field.dart';
import '../widgets/inav_map_tile_error.dart';
import '../widgets/inav_web_widgets.dart';
import '../../../utils/app_text.dart';
import '../../../theme/agc_tokens.dart';

class InavGpsPage extends StatefulWidget {
  final VoidCallback? onNavigateToPorts;

  const InavGpsPage({super.key, this.onNavigateToPorts});

  @override
  State<InavGpsPage> createState() => _InavGpsPageState();
}

class _InavGpsPageState extends State<InavGpsPage> {
  /// 在 initState 里缓存 provider：dispose 阶段 element 已失效，不能再
  /// `context.read()` 找祖先（会抛 "Looking up a deactivated widget's
  /// ancestor is unsafe"，进而漏掉 stopPolling 的 200ms 周期定时器）。
  late final InavGpsProvider _provider;

  @override
  void initState() {
    super.initState();
    _provider = context.read<InavGpsProvider>();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _provider.load();
      if (!mounted) return; // 页面已切走就别再起轮询（否则定时器永久泄漏）
      _provider.startPolling();
    });
  }

  @override
  void dispose() {
    _provider.stopPolling();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 官方 AssistNow 按钮读的是配置器本地偏好 `assistnowApiKey`（存在
    // localStorage），我方对应 `InavLocalOptions.assistNowToken`。选项页当前
    // 隐藏，故在此按需创建并加载，保证 GPS 页能独立读取 token。
    return ChangeNotifierProvider<InavLocalOptions>(
      create: (_) => InavLocalOptions()..load(),
      child: _buildPage(context),
    );
  }

  Widget _buildPage(BuildContext context) {
    // 保留对能力变化的订阅（固件/串口能力刷新时重建本页）。
    context.watch<InavCapabilitiesProvider>().stateOf('gps');

    return Consumer<InavGpsProvider>(
      builder: (context, p, _) {
        final l10n = AppLocalizations.of(context)!;
        final actions = <Widget>[
          if (widget.onNavigateToPorts != null)
            InavWebOutlinedButton(
              label: l10n.inavGpsNavigateToPorts,
              icon: Icons.usb,
              onPressed: widget.onNavigateToPorts,
            ),
          if (widget.onNavigateToPorts != null) const SizedBox(width: 8),
          InavWebOutlinedButton(
            label: l10n.inavRefresh,
            icon: Icons.refresh,
            onPressed: p.isLoading ? null : () => p.load(),
          ),
        ];
        return InavWebPage(
          title: l10n.inavTabGps,
          intro: widget.onNavigateToPorts != null
              ? l10n.inavGpsStatusHintWithPorts
              : l10n.inavGpsStatusHint,
          actions: actions,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (p.error != null) ...[
                  InavWebWarning(text: p.error!),
                  const SizedBox(height: 8),
                ],
                if (p.isLoading && p.gps == null)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 32),
                    child: Center(
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: InavWebColors.accent),
                    ),
                  )
                else ...[
                  InavWebSection(
                    title: l10n.inavGpsStatus,
                    child: InavGpsInfoBlock(gps: p.gps, compGps: p.compGps),
                  ),
                  if (p.stats != null) ...[
                    const SizedBox(height: 8),
                    InavWebSection(
                      title: l10n.inavGpsStats,
                      child: InavGpsStatsBlock(stats: p.stats!),
                    ),
                  ],
                  // 官方 `tabs/gps.js:616-626`：ADSB 块只在固件 >= 8.0.0 且
                  // 有串口配了 TELEMETRY_MAVLINK 时显示，否则整块不渲染。
                  if (p.adsbSupported) ...[
                    const SizedBox(height: 8),
                    InavWebSection(
                      title: 'ADSB',
                      child: InavAdsbBlock(status: p.adsb),
                    ),
                  ],
                  const SizedBox(height: 8),
                  // 官方 `gps.html:17-24`：GPS 页本身就能改串口端口与波特率，
                  // 保存时 `serialPortHelper.set(port, 'GPS', baud)`（`gps.js:633`）。
                  InavWebSection(
                    title: AppText.tr('串口（GPS）', 'Serial port (GPS)'),
                    child: _GpsSerialPortBlock(provider: p),
                  ),
                  const SizedBox(height: 8),
                  InavWebSection(
                    title: AppText.tr('u-blox 配置', 'u-blox configuration'),
                    child: _UbxConfigSection(provider: p),
                  ),
                  const SizedBox(height: 10),
                  InavWebSection(
                    title: l10n.inavMap,
                    child: _GpsMapBlock(
                      gps: p.gps,
                      adsb: p.adsb,
                      adsbEnabled: p.adsbSupported,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 官方 GPS 页顶部的「端口 + 波特率」两个下拉（`gps.html:17-24`）。
///
/// 保存语义照官方 `serialPortHelper.set`（`js/serialPortHelper.js:348-367`）：
/// 先清掉**所有**端口的 GPS 功能位，再把目标端口的功能整组替换成 `['GPS']`
/// 并写 `sensors_baudrate` —— 也就是说这会覆盖该端口原有的其它功能，
/// 这里额外给一行提示，避免用户被静默清掉配置。
class _GpsSerialPortBlock extends StatelessWidget {
  final InavGpsProvider provider;
  const _GpsSerialPortBlock({required this.provider});

  @override
  Widget build(BuildContext context) {
    final ports = provider.serialPorts;
    if (ports == null || ports.isEmpty) {
      return Text(
        AppText.tr('串口配置不可用（未读到 MSP_SERIAL_CONFIG）',
            'Serial config unavailable (MSP_SERIAL_CONFIG not read)'),
        style: const TextStyle(
            fontSize: AgcType.bodySmall, color: InavWebColors.textSecondary),
      );
    }
    // 官方端口下拉同样不列 USB VCP。
    final candidates =
        ports.where((p) => p.identifier != 20).toList(growable: false);
    final selectedPort = candidates.any((p) => p.identifier == provider.gpsPortId)
        ? provider.gpsPortId
        : (candidates.isEmpty ? null : candidates.first.identifier);
    final bauds = provider.gpsBaudOptions;
    final selectedBaud =
        bauds.contains(provider.gpsBaud) ? provider.gpsBaud : bauds.last;

    InputDecoration decoration(String label) =>
        InavWebInputDecorations.outlined(labelText: label);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            SizedBox(
              width: 180,
              child: DropdownButtonFormField<int>(
                value: selectedPort,
                isExpanded: true,
                decoration: decoration(AppText.tr('端口', 'Port')),
                items: [
                  for (final p in candidates)
                    DropdownMenuItem(
                      value: p.identifier,
                      child: Text(inavSerialPortName(p.identifier),
                          style: const TextStyle(fontSize: AgcType.bodySmall)),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) provider.setGpsPort(v);
                },
              ),
            ),
            SizedBox(
              width: 160,
              child: DropdownButtonFormField<int>(
                value: selectedBaud,
                isExpanded: true,
                decoration: decoration(AppText.tr('波特率', 'Baudrate')),
                items: [
                  for (final b in bauds)
                    DropdownMenuItem(
                      value: b,
                      child: Text(b == 0 ? 'AUTO' : '$b',
                          style: const TextStyle(fontSize: AgcType.bodySmall)),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) provider.setGpsBaud(v);
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          AppText.tr(
              '保存后会清掉其它端口上的 GPS 功能，并把该端口的功能替换为仅 GPS。',
              'Saving clears GPS on other ports and replaces this port\'s functions with GPS only.'),
          style: const TextStyle(
              fontSize: 11, color: InavWebColors.textSecondary),
        ),
        if (provider.portDirty) ...[
          const SizedBox(height: 4),
          Text(
            AppText.tr('端口设置已修改，点「保存 GPS 配置」生效。',
                'Port changed — press "Save GPS config" to apply.'),
            style: const TextStyle(
                fontSize: 11, color: InavWebColors.warningText),
          ),
        ],
      ],
    );
  }
}

class _GpsMapBlock extends StatefulWidget {
  final InavRawGps? gps;

  /// ADSB 目标（官方 `tabs/gps.js:544-600` 画在同一张地图上）。
  final InavAdsbStatus? adsb;

  /// 官方只在「固件 >= 8.0.0 且存在 `TELEMETRY_MAVLINK` 串口」时才注册
  /// `adsb_pull` 并调用 `update_adsb_ui`（`gps.js:616-626`）；条件不成立时
  /// 官方那张 `vehicleVectorSource` 根本不会被建出来，目标层也就不存在。
  final bool adsbEnabled;

  const _GpsMapBlock({this.gps, this.adsb, this.adsbEnabled = false});

  @override
  State<_GpsMapBlock> createState() => _GpsMapBlockState();
}

class _GpsMapBlockState extends State<_GpsMapBlock> {
  late MapController _mapController;
  /// 未定位时的默认视野。
  ///
  /// 原来写死 (0,0)：那是几内亚湾正中的大西洋，卫星图/矢量图都是纯色，
  /// 用户看到的「地图一片灰」有一半是这个原因（另一半是瓦片没加载）。
  /// 改成中国全域中心 + zoom 4，至少能立刻看到陆地与路网。
  static const _defaultCenter = LatLng(35.0, 105.0);

  /// 瓦片 provider 必须跨 rebuild 复用。
  ///
  /// GPS 页被 provider 的轮询（ADSB 200ms）驱动，每秒重建 5 次；而这个地图块
  /// 如果每次都调 `buildStandardMapTileLayers()` 且不传 cache，就会**每次新建**
  /// 两个 `CachedTileProvider`（各自持有 Dio + 磁盘/内存缓存）。
  /// 实测：进入 GPS 页 1 分钟内常驻内存从 470MB 涨到 1GB，CPU 持续 30%+，
  /// 表现为「界面卡死」。
  final Map<String, TileProvider> _tileProviders = {};

  /// 底图图层只在「地图设置」变了才重建（同样是为了减少每帧的对象分配）。
  List<TileLayer>? _cachedLayers;
  MapSourceType? _cachedSource;
  int? _cachedLayerType;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
  }

  LatLng get _center {
    final g = widget.gps;
    if (g != null && g.fixType > 0) return LatLng(g.latDeg, g.lonDeg);
    return _defaultCenter;
  }

  List<TileLayer> _tileLayers() {
    final source = loadMapSourceFromStorage(StorageService().getMapSourceIndex());
    final layerType = loadMapLayerTypeFromStorage(StorageService().getMapLayerType());
    final cached = _cachedLayers;
    if (cached != null &&
        source == _cachedSource &&
        layerType == _cachedLayerType) {
      return cached;
    }
    _cachedSource = source;
    _cachedLayerType = layerType;
    return _cachedLayers = buildStandardMapTileLayers(
      mapSource: source,
      mapLayerType: layerType,
      layerKeyPrefix: 'inav_gps',
      tileProviderCache: _tileProviders,
    );
  }

  /// 是否已经因为「首次定位」自动居中过。
  ///
  /// 官方 `gps.js:502-541` 只在**第一次拿到 3D fix** 时 `setCenter` + `setZoom(14)`，
  /// 之后不再跟随；想回去点「居中」按钮（`gps.js:406-411`）。
  /// 之前这里每次坐标变化都 move —— 用户一拖地图就被下一帧拽回飞机位置，
  /// 根本没法看周边。
  bool _centeredOnFirstFix = false;

  /// 点「重试」时自增，用来给 FlutterMap 换 key 强制重建（重新发起瓦片请求）。
  int _mapEpoch = 0;

  @override
  void didUpdateWidget(covariant _GpsMapBlock oldWidget) {
    super.didUpdateWidget(oldWidget);
    final g = widget.gps;
    final hasFix = g != null && g.fixType > 0;
    if (!hasFix) {
      // 丢星后允许下次重新居中。
      _centeredOnFirstFix = false;
      return;
    }
    if (_centeredOnFirstFix) return;
    _centeredOnFirstFix = true;
    _mapController.move(LatLng(g.latDeg, g.lonDeg), 14);
  }

  /// 单架 ADSB 目标的地图标记。
  ///
  /// 官方 `tabs/gps.js:567-589`：机型图标（`resources/adsb/adsb_<n>.png`，已随包）
  /// 按 `headingDegrees` 旋转（地图北向上）、`scale: 0.8`、`anchor: [0.5, 0.5]`；
  /// 下面挂一个 `#444444` 底、白色字的呼号标签（`offsetY: +40`、`padding: 2`）。
  /// 悬停浮层内容见 [InavAdsbVehicle.tooltipRows]（`gps.js:436-444`）。
  Marker _adsbMarker(InavAdsbVehicle v) {
    return Marker(
      point: LatLng(v.latDeg, v.lonDeg),
      width: 110,
      height: 92,
      child: Tooltip(
        richMessage: TextSpan(
          children: [
            for (var i = 0; i < v.tooltipRows.length; i++) ...[
              if (i > 0) const TextSpan(text: '\n'),
              TextSpan(text: '${_adsbLabel(v.tooltipRows[i].label)}: '),
              TextSpan(
                text: v.tooltipRows[i].value,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Transform.rotate(
              angle: v.headingDeg * math.pi / 180.0,
              child: Transform.scale(
                scale: 0.8,
                child: Image.asset(
                  v.emitterIconAsset,
                  // 资源缺失时不能让整层崩成红框，退回朝向箭头。
                  errorBuilder: (_, __, ___) => const Icon(
                    Icons.navigation,
                    size: 18,
                    color: Color(0xFF2A6FDB),
                  ),
                ),
              ),
            ),
            Container(
              color: const Color(0xFF444444),
              // 呼号最长 8 字符，但兜底的 ICAO 串更长；给标签一个上限，
              // 免得很长的呼号把 Marker 的 110px 盒子撑出 RenderFlex 溢出。
              constraints: const BoxConstraints(maxWidth: 104),
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
              child: Text(
                v.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 9, height: 1.2, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 浮层标签本地化。官方六项是写死的英文（`gps.js:437-443`，未走 i18n），
  /// 与本项目「界面文案走 l10n」的口径统一（同 receiver 的 `Disabled` 处置）。
  String _adsbLabel(String official) => switch (official) {
        'callsign' => AppText.tr('呼号', 'Callsign'),
        'lat' => AppText.tr('纬度', 'Lat'),
        'lon' => AppText.tr('经度', 'Lon'),
        'ASL' => AppText.tr('海拔', 'ASL'),
        'heading' => AppText.tr('航向', 'Heading'),
        'type' => AppText.tr('类型', 'Type'),
        _ => official,
      };

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasFix = widget.gps != null && widget.gps!.fixType > 0;
    // 官方 `gps.js:565` 的三重判定：坐标非 0、ttl > 0（固件每秒递减，见
    // `inav/src/main/io/adsb.c:369-371`）、且整块已启用。
    final adsbVehicles = widget.adsbEnabled
        ? (widget.adsb?.trackableVehicles ?? const <InavAdsbVehicle>[])
        : const <InavAdsbVehicle>[];
    return ClipRRect(
      borderRadius: BorderRadius.circular(AgcRadius.sm),
      child: SizedBox(
        height: InavLayout.of(context).chartHeight(220, min: 160),
        child: Stack(
          children: [
            Positioned.fill(
              key: ValueKey('gps-map-$_mapEpoch'),
              child: _buildMap(hasFix, adsbVehicles),
            ),
            // 底图连续失败时把原因画出来（不然用户只能对着灰块猜）。
            Positioned(
              left: 8,
              bottom: 8,
              child: InavMapTileErrorBanner(
                onRetry: () {
                  // 重建 FlutterMap 触发重新请求：换 key 即可。
                  setState(() => _mapEpoch++);
                },
              ),
            ),
            // 官方 `gps.html:203` 的 `#center_button`：把地图拉回飞机位置。
            Positioned(
              right: 8,
              bottom: 8,
              child: Tooltip(
                message: AppText.tr('居中到飞机', 'Center on aircraft'),
                child: Material(
                  color: Colors.white,
                  shape: const CircleBorder(),
                  elevation: 2,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: hasFix
                        ? () {
                            final g = widget.gps!;
                            _mapController.move(
                                LatLng(g.latDeg, g.lonDeg), 15);
                          }
                        : null,
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Icon(
                        Icons.my_location,
                        size: 18,
                        color: hasFix
                            ? InavWebColors.accent
                            : InavWebColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMap(bool hasFix, List<InavAdsbVehicle> adsbVehicles) {
    return FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: _center,
            initialZoom: hasFix ? 15 : 4,
            interactionOptions:
                const InteractionOptions(flags: InteractiveFlag.all),
          ),
          children: [
            // 与主地图 / 任务页一致：走用户在「地图设置」里选的源，
            // 不再直连国内经常返回 400 的 tile.openstreetmap.org。
            // 图层与 provider 都做了跨帧复用（见 _tileLayers 注释）。
            ..._tileLayers(),
            if (hasFix)
              MarkerLayer(
                markers: [
                  Marker(
                    point: _center,
                    width: 36,
                    height: 36,
                    child: const Icon(
                      Icons.location_on,
                      color: InavWebColors.accent,
                      size: 36,
                    ),
                  ),
                ],
              ),
            // ADSB 目标层：官方是独立 vector layer，画在同一地图上，
            // 只有「坐标非 0 且 ttl > 0」的目标才进图层（gps.js:565）。
            if (adsbVehicles.isNotEmpty)
              MarkerLayer(
                markers: [
                  for (final v in adsbVehicles) _adsbMarker(v),
                ],
              ),
          ],
        );
  }
}

/// 官方 `tabs/gps.html:214-219` 工具条里的 AssistNow Online / Offline 两按钮。
/// 点击后的判空 / 下发逻辑由调用方处理（`gps.js:683-697`）。
class InavAssistNowBar extends StatelessWidget {
  final String token;
  final void Function(bool online, String token) onPressed;

  const InavAssistNowBar({
    super.key,
    required this.token,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    // Wrap 保证 390 窄屏下两按钮自动换行而不溢出。
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        InavWebOutlinedButton(
          label: AppText.tr('加载 AssistNow Online', 'Load AssistNow Online'),
          icon: Icons.cloud_download,
          onPressed: () => onPressed(true, token),
        ),
        InavWebOutlinedButton(
          label: AppText.tr('加载 AssistNow Offline', 'Load AssistNow Offline'),
          icon: Icons.download,
          onPressed: () => onPressed(false, token),
        ),
      ],
    );
  }
}

/// 官方 `tabs/gps.html:58-62` 的硬件识别横幅：绿色 `✓ <型号> detected`
/// 加蓝色 `[Use optimal settings]` 链接（`gps.js:337-357`）。
class InavGpsAutoDetectBanner extends StatelessWidget {
  final String presetName;
  final VoidCallback onApply;

  const InavGpsAutoDetectBanner({
    super.key,
    required this.presetName,
    required this.onApply,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        // 官方 `gps.html:58` 的绿色 #28a745 + 浅底。
        color: const Color(0xFFE8F5E9),
        border: Border.all(color: const Color(0xFF28A745)),
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            '✓ $presetName ${AppText.tr('已识别', 'detected')}',
            style: const TextStyle(
                color: Color(0xFF1B7A2E), fontSize: AgcType.bodySmall),
          ),
          InkWell(
            onTap: onApply,
            child: Text(
              AppText.tr('[使用最优设置]', '[Use optimal settings]'),
              style: const TextStyle(
                  color: Color(0xFF007BFF), fontSize: AgcType.bodySmall),
            ),
          ),
        ],
      ),
    );
  }
}

/// u-blox 配置区（官方 `tabs/gps.html` 的 GPS 配置块 + 预设块）。
///
/// 三段内容：
/// 1. **预设**：官方 `GPS_PRESETS` 五个型号 + manual，应用后只改本地值，仍需保存；
/// 2. **MSP_MISC 字段**：协议（UBLOX/MSP/FAKE）与 SBAS 提供者；
/// 3. **Setting API 六项**：更新率、Galileo/北斗/GLONASS 开关、时区两项。
class _UbxConfigSection extends StatefulWidget {
  final InavGpsProvider provider;

  const _UbxConfigSection({required this.provider});

  @override
  State<_UbxConfigSection> createState() => _UbxConfigSectionState();
}

/// 这些下拉放在 [InavWebFieldRow] 里，行本身已经有标签，装饰器就不要再画
/// 浮动 label（否则会挤掉输入框高度，密度也对不上官方）。
const InputDecoration _flatInputDecoration = InputDecoration(
  isDense: true,
  contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 8),
  border: OutlineInputBorder(),
);

class _UbxConfigSectionState extends State<_UbxConfigSection> {
  String _presetId = 'manual';

  static const Map<String, List<String>> _settingLabels = <String, List<String>>{
    'gps_ublox_nav_hz': ['u-blox 更新率 (Hz)', 'u-blox update rate (Hz)'],
    'gps_ublox_use_galileo': ['启用 Galileo', 'Use Galileo'],
    'gps_ublox_use_beidou': ['启用北斗', 'Use BeiDou'],
    'gps_ublox_use_glonass': ['启用 GLONASS', 'Use GLONASS'],
    'tz_offset': ['时区偏移（分钟）', 'Timezone offset (min)'],
    'tz_automatic_dst': ['自动夏令时', 'Automatic DST'],
  };

  /// 预设下拉变更。官方 `gps.js:299-313` 的 `auto` 会先按 hwVersion 猜型号，
  /// 识别成功就套用对应预设并把下拉切到该型号；失败回落 manual（不伪造成功）。
  void _onPresetChanged(String? v) {
    if (v == null) return;
    final p = widget.provider;
    if (v == 'auto') {
      final id = p.detectedGpsPresetId;
      if (id == null) {
        setState(() => _presetId = 'manual');
        return;
      }
      setState(() => _presetId = id);
      p.applyPreset(id);
      return;
    }
    setState(() => _presetId = v);
    p.applyPreset(v);
  }

  Future<void> _onAssistNow(
      BuildContext context, bool online, String token) async {
    if (token.trim().isEmpty) {
      showInavAssistNowDialog(context, online: online, token: token);
      return;
    }
    // 连着飞控时走真正的下载 + UBX-MGA 透传（官方 gps.js:683-697 的等价物）；
    // 离线或测试环境没有 MspProvider 时退回原来的「复制链接 + 说明限制」。
    MspProvider? msp;
    try {
      msp = context.read<MspProvider>();
    } catch (_) {}
    if (msp == null || !msp.isConnected) {
      showInavAssistNowDialog(context, online: online, token: token);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(AppText.tr('正在下载 AssistNow 数据并下发给飞控…',
          'Downloading AssistNow data and sending to the FC…')),
      duration: const Duration(seconds: 3),
    ));
    try {
      final sent = await InavUbloxAssistNowService(msp.client)
          .loadAndSend(online: online, token: token);
      if (!context.mounted) return;
      showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: Text(AppText.tr('AssistNow 完成', 'AssistNow complete')),
          content: Text(AppText.tr('已向飞控下发 $sent 条 UBX 星历帧。',
              'Sent $sent UBX ephemeris frames to the flight controller.')),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(AppText.tr('知道了', 'OK')),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: Text(AppText.tr('AssistNow 失败', 'AssistNow failed')),
          content: Text('$e'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(AppText.tr('知道了', 'OK')),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.provider;
    final misc = p.misc;
    // 官方 AssistNow 按钮读 `globalSettings.assistnowApiKey`（本地偏好）。
    final options = context.watch<InavLocalOptions>();
    final preset = inavGpsPresets
        .where((e) => e.id == _presetId)
        .firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (p.configError != null) ...[
          InavWebWarning(text: p.configError!),
          const SizedBox(height: 6),
        ],
        // ---- 预设 ----
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                value: _presetId,
                isExpanded: true,
                dropdownColor: AppTheme.dropdownMenuBackground(context),
                decoration: InavWebInputDecorations.outlined(
                  labelText: AppText.tr('预设模式', 'Preset'),
                ),
                items: [
                  // 官方 `gps.html:44` 第一项是自动识别（值 auto）。
                  DropdownMenuItem<String>(
                    value: 'auto',
                    child: Text(
                      AppText.tr('自动识别 GPS 型号', 'Auto-detect GPS Type'),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  for (final e in inavGpsPresets)
                    DropdownMenuItem<String>(
                      value: e.id,
                      child: Text(e.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: _onPresetChanged,
              ),
            ),
            const SizedBox(width: 8),
            InavWebOutlinedButton(
              label: AppText.tr('应用预设', 'Apply preset'),
              icon: Icons.auto_fix_high,
              onPressed: _presetId == 'manual'
                  ? null
                  : () => _onPresetChanged(_presetId),
            ),
          ],
        ),
        // 官方 `gps.html:58-62` 检测到型号后显示绿色横幅 + 一键最优设置。
        if (p.detectedGpsPresetName != null) ...[
          const SizedBox(height: 6),
          InavGpsAutoDetectBanner(
            presetName: p.detectedGpsPresetName!,
            onApply: () {
              final id = p.detectedGpsPresetId;
              if (id == null) return;
              setState(() => _presetId = id);
              p.applyPreset(id);
            },
          ),
        ],
        if (preset != null && preset.description.isNotEmpty) ...[
          const SizedBox(height: 4),
          for (final line in preset.description)
            Text(line,
                style: const TextStyle(
                    fontSize: 11, color: InavWebColors.textSecondary)),
        ],
        const SizedBox(height: 8),
        // ---- MISC 字段 ----
        InavWebFieldRow(
          label: AppText.tr('GPS 协议', 'GPS protocol'),
          field: DropdownButtonFormField<int>(
            value: (misc?.gpsType ?? 0)
                .clamp(0, inavGpsProtocolNames.length - 1),
            isExpanded: true,
            dropdownColor: AppTheme.dropdownMenuBackground(context),
            decoration: _flatInputDecoration,
            items: [
              for (var i = 0; i < inavGpsProtocolNames.length; i++)
                DropdownMenuItem<int>(value: i, child: Text(inavGpsProtocolNames[i])),
            ],
            onChanged: misc == null ? null : (v) {
              if (v != null) p.setProtocol(v);
            },
          ),
        ),
        InavWebFieldRow(
          label: AppText.tr('SBAS 提供者', 'SBAS provider'),
          field: DropdownButtonFormField<int>(
            value: (misc?.gpsUbxSbas ?? 0).clamp(0, inavGpsSbasNames.length - 1),
            isExpanded: true,
            dropdownColor: AppTheme.dropdownMenuBackground(context),
            decoration: _flatInputDecoration,
            items: [
              for (var i = 0; i < inavGpsSbasNames.length; i++)
                DropdownMenuItem<int>(value: i, child: Text(inavGpsSbasNames[i])),
            ],
            onChanged: misc == null ? null : (v) {
              if (v != null) p.setSbas(v);
            },
          ),
        ),
        // ---- Setting API 六项 ----
        for (final name in inavGpsSettingNames)
          if (p.setting(name) != null)
            InavSettingField(
              key: ValueKey('gps-setting-$name-${p.setting(name)!.value}'),
              label: AppText.tr(
                _settingLabels[name]![0],
                _settingLabels[name]![1],
              ),
              info: p.setting(name)!.info,
              value: p.setting(name)!.value,
              onChanged: (v) => p.setSettingValue(name, v),
            ),
        const SizedBox(height: 4),
        Row(
          children: [
            InavWebPrimaryButton(
              label: AppText.tr('保存 GPS 配置', 'Save GPS config'),
              icon: Icons.save,
              onPressed: (p.configDirty && !p.isSavingConfig)
                  ? () => p.saveConfig()
                  : null,
            ),
            if (p.isSavingConfig) ...[
              const SizedBox(width: 8),
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: InavWebColors.accent),
              ),
            ],
            const SizedBox(width: 8),
            Text(
              p.configDirty
                  ? AppText.tr('有未保存改动', 'Unsaved changes')
                  : AppText.tr('已同步', 'Synchronized'),
              style: TextStyle(
                  fontSize: 11,
                  color: p.configDirty
                      ? InavWebColors.warningText
                      : InavWebColors.textSecondary),
            ),
          ],
        ),
        // 官方 `gps.html:210-219`：Save 下方还有 AssistNow Online/Offline
        // 两个按钮（`gps.js:683-697`），无 token 时明确报错。
        const SizedBox(height: 10),
        InavAssistNowBar(
          token: options.assistNowToken,
          onPressed: (online, token) => _onAssistNow(context, online, token),
        ),
      ],
    );
  }
}

/// 官方 `gps.js:683-697` + `UBLOX.js:192-227` 的 AssistNow 按钮行为。
///
/// Token 空时弹明确错误；有 token 时给出官方下载链接并说明本端限制，
/// 绝不假装已下发 UBX 数据。提取为顶层函数便于单测。
void showInavAssistNowDialog(
  BuildContext context, {
  required bool online,
  required String token,
}) {
  if (token.trim().isEmpty) {
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(AppText.tr(
            'AssistNow Token 未设置', 'Assistnow Token not set!')),
        content: Text(AppText.tr(
          'Assistnow Token not set! 请先在「应用选项 → GPS 选项」中设置 AssistNow Token 后再试。',
          'Assistnow Token not set! Please set the AssistNow Token in "Application Options → GPS Options" first.',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(AppText.tr('知道了', 'OK')),
          ),
        ],
      ),
    );
    return;
  }

  final url = online
      ? InavAssistNowUrls.online(token)
      : InavAssistNowUrls.offline(token);
  // 复制失败（测试环境无插件）不影响说明展示。
  try {
    unawaited(Clipboard.setData(ClipboardData(text: url)));
  } catch (_) {}
  showDialog<void>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text(online
          ? AppText.tr('AssistNow Online 官方链接', 'AssistNow Online official URL')
          : AppText.tr('AssistNow Offline 官方链接', 'AssistNow Offline official URL')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(AppText.tr(
              '尚未配置 AssistNow API Token，因此没有自动下载并注入。请先在「选项」里填入 Token（对应官方 localStorage 的 assistnowApiKey）；配好后点按钮会直接下载 UBX-MGA 数据并经 MSP2_INAV_GPS_UBLOX_COMMAND 下发给飞控。下面这条官方链接已复制到剪贴板，也可以在官方 INAV Configurator 里手动完成。',
              'No AssistNow API token configured, so nothing was downloaded or injected. Set the token in Options (the official localStorage key is assistnowApiKey); once set, the button downloads UBX-MGA data and sends it to the FC via MSP2_INAV_GPS_UBLOX_COMMAND. The official URL below has been copied to the clipboard as a fallback.',
            )),
            const SizedBox(height: 8),
            SelectableText(url),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppText.tr('关闭', 'Close')),
        ),
      ],
    ),
  );
}
