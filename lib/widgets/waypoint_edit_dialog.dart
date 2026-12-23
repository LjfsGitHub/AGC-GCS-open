import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:agc_flutter/l10n/app_localizations.dart';
import '../models/mission_item.dart';
import '../utils/mavlink_mission_command_catalog.dart';
import '../utils/mavlink_mission_param_ui.dart';
import '../utils/mission_i18n.dart';
import '../utils/mission_loiter_preview_geometry.dart';
import '../utils/vehicle_type_detector.dart';
import '../utils/mission_item_altitude_display.dart';
import '../utils/mission_altitude_policy.dart';
import '../models/mission_alt_mode.dart';
import '../utils/custom_alert.dart';
import '../config/app_theme.dart';
import '../providers/telemetry_provider.dart';
import 'frosted_glass.dart';
import '../utils/app_text.dart';
import '../theme/agc_tokens.dart';

/// 航点编辑对话框
class WaypointEditDialog extends StatefulWidget {
  final MissionItem? item;
  final LatLng? initialPosition;

  /// 从地图/相对规划新建航点时的默认高度（米）；未设置时沿用 50.0。
  final double? initialAltitude;

  /// 无独立几何的命令（DO_*、条件项等）写入 MISSION 时的示意 WGS84 位置（与 MP 常见做法一致，避免 x=y=0 误导地图/航线）。
  /// 新建项时应传入「上一带坐标航点」或家点；编辑已有项可省略。
  final LatLng? storageReferenceWgs84;

  /// 与 [storageReferenceWgs84] 配套的高度（米，相对或绝对与任务 frame 一致）。
  final double? storageReferenceAltitudeMeters;

  /// 新建航点时的默认命令（如右键插入前已选类型）；未设置时为 NAV_WAYPOINT(16)。
  final int? initialCommand;

  /// 新建航点时的 MAV_FRAME；未设置时为 3（相对 HOME）。
  final int? initialFrame;

  /// 任务全局高度模式；新建时决定 frame 与高度标签（对标 ORIN [waypointAltMode]）。
  final MissionAltMode? missionAltMode;

  /// 工具栏 [TXT_DefaultAlt]；未设置时用 [MissionAltitudePolicy.defaultWaypointAltitudeM]。
  final double? defaultWaypointAltitudeM;

  const WaypointEditDialog({
    super.key,
    this.item,
    this.initialPosition,
    this.initialAltitude,
    this.storageReferenceWgs84,
    this.storageReferenceAltitudeMeters,
    this.initialCommand,
    this.initialFrame,
    this.missionAltMode,
    this.defaultWaypointAltitudeM,
  });

  @override
  State<WaypointEditDialog> createState() => _WaypointEditDialogState();
}

class _WaypointEditDialogState extends State<WaypointEditDialog> {
  late TextEditingController _latitudeController;
  late TextEditingController _longitudeController;
  late TextEditingController _altitudeController;
  late TextEditingController _param1Controller;
  late TextEditingController _param2Controller;
  late TextEditingController _param3Controller;
  late TextEditingController _param4Controller;

  int _selectedCommand = 16; // 默认航点
  int _selectedFrame = 3; // MAV_FRAME_GLOBAL_RELATIVE_ALT

  /// 编辑已有航点时的规范化项；用于隐式盘旋半径与遥测刷新。
  MissionItem? _normalizedEditItem;

  /// 任务项未带米级半径时，允许用机载参数刷新 param3 输入框。
  bool _implicitP3Loiter = false;
  bool _telemetryImplicitParam3UserEdited = false;

  /// 盘旋方向。半径输入框在隐式米数时会被写成正数，方向单独记住，保存时再写回符号。
  bool _loiterClockwise = true;
  TelemetryProvider? _telemetryListenerRef;

  VehicleType _resolveVehicleType(TelemetryProvider? provider) {
    if (provider == null) return VehicleType.unknown;
    final telemetry = provider.telemetryData;
    return VehicleTypeDetector.detectVehicleType(
      provider.parameters,
      telemetry.mavType,
      firmwareVersion: telemetry.firmwareVersion,
      firmwareName: telemetry.firmwareName,
      autopilotType: telemetry.autopilotType,
    );
  }

  @override
  void initState() {
    super.initState();

    if (widget.item != null) {
      // 编辑已有项（盘旋类先对齐 MAVLink 槽位，再填表）
      final it = widget.item!.normalizeLegacyLoiterParams();
      _normalizedEditItem = it;
      _selectedCommand = it.command;
      _selectedFrame = it.frame;
      _latitudeController =
          TextEditingController(text: it.latitude.toStringAsFixed(6));
      _longitudeController =
          TextEditingController(text: it.longitude.toStringAsFixed(6));
      _altitudeController =
          TextEditingController(text: it.altitude.toStringAsFixed(1));
      _param1Controller =
          TextEditingController(text: it.param1.toStringAsFixed(1));
      _param2Controller =
          TextEditingController(text: it.param2.toStringAsFixed(1));
      _param3Controller =
          TextEditingController(text: it.param3.toStringAsFixed(1));
      _param4Controller =
          TextEditingController(text: it.param4.toStringAsFixed(1));
      if (MissionLoiterPreviewGeometry.isLoiterCommand(it.command)) {
        _loiterClockwise = MissionLoiterPreviewGeometry.loiterClockwise(it);
      }
      // 无显式米数、或 ArduPilot 定时盘旋仅回传 ±1（顺逆标志）时，用与地图一致的推算半径填表
      if (MissionLoiterPreviewGeometry.isLoiterCommand(it.command)) {
        _implicitP3Loiter =
            MissionLoiterPreviewGeometry.usesImplicitLoiterRadiusMeters(it);
        if (_implicitP3Loiter) {
          final r = MissionLoiterPreviewGeometry.radiusMeters(it);
          final signed = _loiterClockwise ? r : -r;
          _loiterRadiusController.text = signed.toStringAsFixed(1);
        }
      }
    } else if (widget.initialPosition != null) {
      // 从地图添加新项（对标 ORIN：默认高度始终为 DefaultAlt，不做 SRTM/继承上一航点）
      _selectedCommand = widget.initialCommand ?? 16;
      if (widget.missionAltMode != null) {
        _selectedFrame = widget.missionAltMode!.mavlinkFrame;
      } else {
        _selectedFrame = widget.initialFrame ?? 3;
      }
      _latitudeController = TextEditingController(
          text: widget.initialPosition!.latitude.toStringAsFixed(6));
      _longitudeController = TextEditingController(
          text: widget.initialPosition!.longitude.toStringAsFixed(6));
      final defaultAlt = widget.defaultWaypointAltitudeM ??
          MissionAltitudePolicy.defaultWaypointAltitudeM;
      final alt = widget.initialAltitude ??
          MissionAltitudePolicy.defaultNewWaypointAltitudeM(defaultAltM: defaultAlt);
      _altitudeController = TextEditingController(text: alt.toStringAsFixed(1));
      _param1Controller = TextEditingController(text: '0.0');
      _param2Controller = TextEditingController(text: '3.0'); // 默认接受半径3米（对于航点）
      _param3Controller = TextEditingController(text: '0.0');
      _param4Controller = TextEditingController(text: '0.0');
      _updateDefaultParams(); // 根据默认命令类型设置参数
      _onLoiterCommandOrParamsChanged();
    } else {
      // 手动添加新项：预填示意坐标，避免 DO 类命令保存成 0,0
      _selectedCommand = widget.initialCommand ?? 16;
      if (widget.missionAltMode != null) {
        _selectedFrame = widget.missionAltMode!.mavlinkFrame;
      } else {
        _selectedFrame = widget.initialFrame ?? 3;
      }
      final ref = widget.storageReferenceWgs84;
      final defaultAlt = widget.defaultWaypointAltitudeM ??
          MissionAltitudePolicy.defaultWaypointAltitudeM;
      final refAlt = widget.storageReferenceAltitudeMeters ??
          MissionAltitudePolicy.defaultNewWaypointAltitudeM(defaultAltM: defaultAlt);
      if (ref != null) {
        _latitudeController =
            TextEditingController(text: ref.latitude.toStringAsFixed(6));
        _longitudeController =
            TextEditingController(text: ref.longitude.toStringAsFixed(6));
        _altitudeController =
            TextEditingController(text: refAlt.toStringAsFixed(1));
      } else {
        _latitudeController = TextEditingController();
        _longitudeController = TextEditingController();
        _altitudeController = TextEditingController(
          text: MissionAltitudePolicy.defaultNewWaypointAltitudeM(
            defaultAltM: defaultAlt,
          ).toStringAsFixed(1),
        );
      }
      _param1Controller = TextEditingController(text: '0.0');
      _param2Controller = TextEditingController(text: '3.0'); // 默认接受半径3米（对于航点）
      _param3Controller = TextEditingController(text: '0.0');
      _param4Controller = TextEditingController(text: '0.0');
      _updateDefaultParams(); // 根据默认命令类型设置参数
      _onLoiterCommandOrParamsChanged();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    TelemetryProvider? tp;
    try {
      tp = Provider.of<TelemetryProvider>(context, listen: false);
    } catch (_) {
      return;
    }
    if (_telemetryListenerRef != tp) {
      _telemetryListenerRef?.removeListener(_onTelemetryForImplicitLoiter);
      _telemetryListenerRef = tp;
      tp.addListener(_onTelemetryForImplicitLoiter);
    }
    _refreshImplicitLoiterParam3Display();
  }

  void _onTelemetryForImplicitLoiter() {
    if (!mounted) return;
    _refreshImplicitLoiterParam3Display();
  }

  void _refreshImplicitLoiterParam3Display() {
    if (!_implicitP3Loiter || _telemetryImplicitParam3UserEdited) return;
    final it = _normalizedEditItem;
    if (it == null ||
        !MissionLoiterPreviewGeometry.isLoiterCommand(it.command)) {
      return;
    }
    TelemetryProvider? tp;
    try {
      tp = Provider.of<TelemetryProvider>(context, listen: false);
    } catch (_) {
      return;
    }
    final v = MissionLoiterPreviewGeometry
        .resolveVehicleDefaultLoiterRadiusMetersFromMap(
      tp.parameters,
    );
    final r = MissionLoiterPreviewGeometry.radiusMeters(
      it,
      vehicleDefaultLoiterM: v,
    );
    final signed = _loiterClockwise ? r : -r;
    final t = signed.toStringAsFixed(1);
    if (_loiterRadiusController.text == t) return;
    _loiterRadiusController.text = t;
  }

  /// LOITER_TO_ALT 半径在 param2；其余盘旋命令在 param3。
  TextEditingController get _loiterRadiusController =>
      _selectedCommand == 31 ? _param2Controller : _param3Controller;

  MissionItem? _missionItemSnapshotFromFields() {
    try {
      final seq = widget.item?.seq ?? 1;
      final lat = double.parse(
        _latitudeController.text.isEmpty ? '0' : _latitudeController.text,
      );
      final lon = double.parse(
        _longitudeController.text.isEmpty ? '0' : _longitudeController.text,
      );
      final alt = double.parse(
        _altitudeController.text.isEmpty ? '0' : _altitudeController.text,
      );
      final p1 = double.parse(
        _param1Controller.text.isEmpty ? '0' : _param1Controller.text,
      );
      final p2 = double.parse(
        _param2Controller.text.isEmpty ? '0' : _param2Controller.text,
      );
      final p3 = double.parse(
        _param3Controller.text.isEmpty ? '0' : _param3Controller.text,
      );
      final p4 = double.parse(
        _param4Controller.text.isEmpty ? '0' : _param4Controller.text,
      );
      return MissionItem(
        seq: seq,
        command: _selectedCommand,
        frame: _selectedFrame,
        param1: p1,
        param2: p2,
        param3: p3,
        param4: p4,
        x: (lat * 1e7).round(),
        y: (lon * 1e7).round(),
        z: alt,
      ).normalizeLegacyLoiterParams();
    } catch (_) {
      return _normalizedEditItem;
    }
  }

  void _onLoiterCommandOrParamsChanged() {
    if (!MissionLoiterPreviewGeometry.isLoiterCommand(_selectedCommand)) {
      _implicitP3Loiter = false;
      return;
    }
    final snap = _missionItemSnapshotFromFields();
    if (snap == null) return;
    _normalizedEditItem = snap;
    _implicitP3Loiter =
        MissionLoiterPreviewGeometry.usesImplicitLoiterRadiusMeters(snap);
    _telemetryImplicitParam3UserEdited = false;
    _refreshImplicitLoiterParam3Display();
  }

  void _onLoiterRadiusTextChanged(String value) {
    if (_implicitP3Loiter) {
      _telemetryImplicitParam3UserEdited = true;
    }
    final raw = double.tryParse(value.trim());
    if (raw == null || raw.abs() <= 1e-6) return;
    final clockwise = raw > 0;
    if (clockwise == _loiterClockwise) return;
    setState(() => _loiterClockwise = clockwise);
  }

  void _setLoiterClockwise(bool clockwise) {
    final ctrl = _loiterRadiusController;
    final raw = double.tryParse(ctrl.text.trim()) ?? 0;
    if (raw.abs() > 1.0 + 1e-6) {
      final mag = raw.abs();
      final text = (clockwise ? mag : -mag).toStringAsFixed(1);
      if (ctrl.text != text) ctrl.text = text;
    }
    setState(() {
      _loiterClockwise = clockwise;
      _telemetryImplicitParam3UserEdited = true;
    });
  }

  /// 半径绝对值保持不变，符号表示顺时针（正）或逆时针（负）。
  /// 未填米数时写成 ±1，地图仍用机载默认半径，方向跟这个符号走。
  double _applyLoiterDirection(double raw) {
    final mag = raw.abs();
    if (mag <= 1.0 + 1e-6) {
      if (mag < 0.05) return _loiterClockwise ? 1.0 : -1.0;
      return _loiterClockwise ? mag : -mag;
    }
    return _loiterClockwise ? mag : -mag;
  }

  @override
  void dispose() {
    _telemetryListenerRef?.removeListener(_onTelemetryForImplicitLoiter);
    _latitudeController.dispose();
    _longitudeController.dispose();
    _altitudeController.dispose();
    _param1Controller.dispose();
    _param2Controller.dispose();
    _param3Controller.dispose();
    _param4Controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final localeName = l10n.localeName;
    // 响应式尺寸：根据屏幕宽度自适应
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;
    final glass = FrostedGlassTheme.of(context);

    // 计算对话框宽度：手机最小300，最大400；平板和电脑最大450
    double dialogWidth;
    if (screenWidth < 600) {
      // 手机
      dialogWidth = screenWidth * 0.85; // 85%屏幕宽度
      if (dialogWidth < 300) dialogWidth = 300;
      if (dialogWidth > 400) dialogWidth = 400;
    } else if (screenWidth < 1024) {
      // 平板
      dialogWidth = screenWidth * 0.5;
      if (dialogWidth > 450) dialogWidth = 450;
      if (dialogWidth < 350) dialogWidth = 350;
    } else {
      // 电脑
      dialogWidth = 450;
    }

    // 计算对话框最大高度：不超过屏幕高度的80%
    final maxHeight = screenHeight * 0.8;

    return Dialog(
      backgroundColor: Colors.transparent,
      child: SizedBox(
        width: dialogWidth,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: maxHeight,
            minWidth: 300,
          ),
          child: FrostedGlassPanel(
            radius: AgcRadius.md,
            showBorder: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 标题栏
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: glass.buttonBackground,
                    border: Border(
                      bottom: BorderSide(
                          color: glass.panelBorder.withValues(alpha: 0.3)),
                    ),
                  ),
                  child: Row(
                    children: [
                      Text(
                        l10n.editWaypoint,
                        style: TextStyle(
                          color: glass.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: Icon(Icons.close, color: glass.iconColor),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),
                // 内容
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 命令类型
                        _buildSectionTitle(l10n.commandType),
                        _buildCommandDropdown(localeName),
                        const SizedBox(height: 16),
                        // 位置信息（仅导航命令需要坐标）
                        if (_needsCoordinates(_selectedCommand)) ...[
                          _buildSectionTitle(
                              missionL('位置', 'Position', localeName)),
                          Row(
                            children: [
                              Expanded(
                                child: _buildTextField(
                                  l10n.latitude,
                                  _latitudeController,
                                  Icons.location_on,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _buildTextField(
                                  l10n.longitude,
                                  _longitudeController,
                                  Icons.location_on,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          _buildTextField(
                            MissionItemAltitudeDisplay.labelFor(
                              l10n,
                              frame: _selectedFrame,
                            ),
                            _altitudeController,
                            Icons.height,
                          ),
                          const SizedBox(height: 16),
                        ],
                        // 参数（根据命令类型显示不同参数）
                        _buildSectionTitle(l10n.parameters),
                        _buildParameterFields(localeName),
                        if (!_needsCoordinates(_selectedCommand) &&
                            _selectedCommand != 20) ...[
                          const SizedBox(height: 12),
                          _buildNonNavCommandSequenceHint(l10n),
                        ],
                      ],
                    ),
                  ),
                ),
                // 按钮栏
                Container(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      _buildMenuStyleButton(
                        label: l10n.cancel,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      const SizedBox(width: 12),
                      _buildMenuStyleButton(
                        label: l10n.save,
                        onPressed: _saveWaypoint,
                        isPrimary: true,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    final glass = FrostedGlassTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: TextStyle(
          color: glass.textSecondary,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  /// DO/条件等：飞控按**任务序号**执行到本条时触发，通常**不会**为本条经纬度单独导航。
  Widget _buildNonNavCommandSequenceHint(AppLocalizations l10n) {
    final glass = FrostedGlassTheme.of(context);
    return Text(
      l10n.waypointEditNonNavHint,
      style: TextStyle(
        color: glass.textSecondary.withValues(alpha: 0.95),
        fontSize: AgcType.bodySmall,
        height: 1.35,
      ),
    );
  }

  Widget _buildCommandDropdown(String localeName) {
    final glass = FrostedGlassTheme.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // 下拉菜单尽量占屏幕高度，长列表便于检索命令（覆盖层独立于对话框高度）
    final selected = MavlinkMissionCommandCatalog.dropdownEntriesFor(
      _selectedCommand,
      vehicleType: _resolveVehicleType(
        Provider.of<TelemetryProvider>(context, listen: false),
      ),
    ).firstWhere(
      (e) => e.id == _selectedCommand,
      orElse: () => MavlinkMissionCommandEntry(
        id: _selectedCommand,
        mavName: 'RAW',
        labelZh: missionL('未列出命令', 'Unlisted command', localeName),
        labelEn: 'Unlisted command',
        needsCoordinateInputs:
            MavlinkMissionCommandCatalog.needsCoordinateInputs(
          _selectedCommand,
        ),
      ),
    );
    return Container(
      decoration: BoxDecoration(
        // 黑色UI下下拉框本体背景不要透明
        color:
            isDark ? AppTheme.darkDropdownFieldBackground : Colors.transparent,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        border: Border.all(
          color: glass.panelBorder,
          width: 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        onTap: () => _showCommandSearchDialog(localeName),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  selected.localizedDropdownLabel(localeName),
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: glass.textPrimary, fontSize: 16),
                ),
              ),
              Icon(Icons.arrow_drop_down, color: glass.iconColor),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showCommandSearchDialog(String localeName) async {
    final provider = Provider.of<TelemetryProvider>(context, listen: false);
    final entries = MavlinkMissionCommandCatalog.dropdownEntriesFor(
      _selectedCommand,
      vehicleType: _resolveVehicleType(provider),
    );
    final selected = await showDialog<MavlinkMissionCommandEntry>(
      context: context,
      builder: (dialogContext) {
        final searchController = TextEditingController();
        final glass = FrostedGlassTheme.of(dialogContext);
        final isDark = Theme.of(dialogContext).brightness == Brightness.dark;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final query = searchController.text.trim().toLowerCase();
            final filtered = query.isEmpty
                ? entries
                : entries.where((e) {
                    final label =
                        e.localizedDropdownLabel(localeName).toLowerCase();
                    return label.contains(query) ||
                        e
                            .localizedLabel(localeName)
                            .toLowerCase()
                            .contains(query) ||
                        e.mavName.toLowerCase().contains(query) ||
                        e.id.toString().contains(query);
                  }).toList();
            return Dialog(
              backgroundColor: Colors.transparent,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 520,
                  maxHeight: 620,
                ),
                child: FrostedGlassPanel(
                  radius: AgcRadius.md,
                  showBorder: true,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                missionL('选择命令类型', 'Select command type',
                                    localeName),
                                style: TextStyle(
                                  color: glass.textPrimary,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: Icon(Icons.close, color: glass.iconColor),
                              onPressed: () =>
                                  Navigator.of(dialogContext).pop(),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: TextField(
                          controller: searchController,
                          autofocus: true,
                          onChanged: (_) => setDialogState(() {}),
                          style: TextStyle(color: glass.textPrimary),
                          decoration: InputDecoration(
                            prefixIcon:
                                Icon(Icons.search, color: glass.iconColor),
                            hintText: missionL(
                              AppText.ui('搜索中文、英文命令或ID'),
                              'Search name, command or ID',
                              localeName,
                            ),
                            hintStyle: TextStyle(color: glass.textSecondary),
                            filled: true,
                            fillColor: isDark
                                ? AppTheme.darkDropdownFieldBackground
                                : Colors.transparent,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(AgcRadius.sm),
                              borderSide: BorderSide(
                                color: glass.panelBorder,
                                width: 1,
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(AgcRadius.sm),
                              borderSide: BorderSide(
                                color: glass.panelBorder,
                                width: 1,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(AgcRadius.sm),
                              borderSide: const BorderSide(
                                color: Colors.blue,
                                width: 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Flexible(
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: filtered.length,
                          itemBuilder: (context, index) {
                            final e = filtered[index];
                            final isSelected = e.id == _selectedCommand;
                            return ListTile(
                              dense: true,
                              selected: isSelected,
                              selectedTileColor:
                                  Colors.blue.withValues(alpha: 0.12),
                              title: Text(
                                e.localizedDropdownLabel(localeName),
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: glass.textPrimary,
                                  fontWeight: isSelected
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                ),
                              ),
                              subtitle: Text(
                                '#${e.id}',
                                style: TextStyle(color: glass.textSecondary),
                              ),
                              onTap: () => Navigator.of(dialogContext).pop(e),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
    if (selected == null || !mounted) return;
    setState(() {
      _selectedCommand = selected.id;
      _updateDefaultParams();
      _onLoiterCommandOrParamsChanged();
    });
  }

  static String _defaultParamText(double v) {
    if (v.isNaN || v.isInfinite) return '0.0';
    if (v == v.roundToDouble()) return v.toStringAsFixed(1);
    return v.toString();
  }

  /// 根据命令类型更新默认参数（与 [MavlinkMissionParamUi.defaultParamsFor] 一致）。
  void _updateDefaultParams() {
    if (widget.item != null) return;
    final vehicleType = _resolveVehicleType(
      Provider.of<TelemetryProvider>(context, listen: false),
    );
    final d = MavlinkMissionParamUi.defaultParamsFor(
      _selectedCommand,
      vehicleType: vehicleType,
    );
    _param1Controller.text = _defaultParamText(d[0]);
    _param2Controller.text = _defaultParamText(d[1]);
    _param3Controller.text = _defaultParamText(d[2]);
    _param4Controller.text = _defaultParamText(d[3]);
  }

  Widget _buildTextField(
    String label,
    TextEditingController controller,
    IconData icon, {
    ValueChanged<String>? onChanged,
  }) {
    final glass = FrostedGlassTheme.of(context);
    return TextField(
      controller: controller,
      onChanged: onChanged,
      style: TextStyle(color: glass.textPrimary),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: glass.textSecondary),
        prefixIcon: Icon(icon, color: glass.iconColor),
        filled: true,
        fillColor: Colors.transparent,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          borderSide: BorderSide(color: glass.panelBorder, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          borderSide: BorderSide(color: glass.panelBorder, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AgcRadius.sm),
          borderSide: const BorderSide(color: Colors.blue, width: 1),
        ),
      ),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
    );
  }

  /// 构建主菜单风格的按钮
  Widget _buildMenuStyleButton({
    required String label,
    required VoidCallback onPressed,
    bool isPrimary = false,
  }) {
    final glass = FrostedGlassTheme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(AgcRadius.sm),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          decoration: BoxDecoration(
            color: isPrimary
                ? Colors.blue.withValues(alpha: 0.8)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(AgcRadius.sm),
            border: Border.all(
              color: glass.panelBorder,
              width: 1,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: isPrimary ? Colors.white : glass.textPrimary,
              fontSize: 14,
              fontWeight: isPrimary ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ),
      ),
    );
  }

  /// 判断命令类型是否需要坐标（与 Mission Planner 及 [MavlinkMissionCommandCatalog] 一致）。
  bool _needsCoordinates(int command) =>
      MavlinkMissionCommandCatalog.needsCoordinateInputs(command);

  /// 解析写入 MISSION_ITEM 的经纬高。
  /// [commandRequiresCoordinateFields]==true 时强制非空且用于 NAV 类；false 时用于 DO/条件项的示意坐标。
  ({double lat, double lon, double alt}) _resolveMissionStorageGeo({
    required bool commandRequiresCoordinateFields,
    required AppLocalizations l10n,
  }) {
    double parseLoose(String t) => double.tryParse(t.trim()) ?? 0.0;

    final la = parseLoose(_latitudeController.text);
    final lo = parseLoose(_longitudeController.text);
    final al = parseLoose(_altitudeController.text);

    if (commandRequiresCoordinateFields) {
      final lt = _latitudeController.text.trim();
      final ln = _longitudeController.text.trim();
      if (lt.isEmpty || ln.isEmpty) {
        throw FormatException(l10n.enterValidLatLon);
      }
      // 导航类命令禁止 (0,0) 静默保存：把 RTL(0,0) 改成 LAND 时输入框残留
      // 0.000000 会通过「非空」校验，保存后坐标非法，地图直接过滤不显示
      // （工单#30）。改为回退到参考点/上一有效坐标。
      if (MavlinkMissionCommandCatalog.isNavFlyToCommand(_selectedCommand) &&
          la.abs() < 1e-7 &&
          lo.abs() < 1e-7) {
        final ref = widget.storageReferenceWgs84;
        if (ref != null) {
          return (
            lat: ref.latitude,
            lon: ref.longitude,
            alt: al,
          );
        }
        throw FormatException(l10n.enterValidLatLon);
      }
      return (lat: la, lon: lo, alt: al);
    }

    // 先地图取点再改成 DO 时，输入框里仍有有效坐标则沿用
    if (la.abs() > 1e-9 || lo.abs() > 1e-9) {
      return (lat: la, lon: lo, alt: al);
    }

    final ref = widget.storageReferenceWgs84;
    if (ref != null) {
      return (
        lat: ref.latitude,
        lon: ref.longitude,
        alt: widget.storageReferenceAltitudeMeters ?? 50.0,
      );
    }

    throw FormatException(l10n.waypointCoordFallbackError);
  }

  Widget _buildParameterFields(String localeName) {
    final vehicleType = _resolveVehicleType(
      Provider.of<TelemetryProvider>(context, listen: false),
    );
    final spec = MavlinkMissionParamUi.specFor(
      _selectedCommand,
      localeName,
      vehicleType: vehicleType,
    );
    return Column(
      children: [
        if (spec.show1) ...[
          _buildTextField(spec.label1, _param1Controller, Icons.tune),
          const SizedBox(height: 12),
        ],
        if (spec.show2) ...[
          _buildTextField(
            spec.label2,
            _param2Controller,
            Icons.tune,
            onChanged: _selectedCommand == 31
                ? _onLoiterRadiusTextChanged
                : null,
          ),
          const SizedBox(height: 12),
        ],
        if (spec.show3) ...[
          _buildTextField(
            spec.label3,
            _param3Controller,
            Icons.tune,
            onChanged: MissionLoiterPreviewGeometry.isLoiterCommand(
                      _selectedCommand,
                    ) &&
                    _selectedCommand != 31
                ? _onLoiterRadiusTextChanged
                : null,
          ),
          const SizedBox(height: 12),
        ],
        if (spec.show4) ...[
          _buildTextField(spec.label4, _param4Controller, Icons.tune),
          const SizedBox(height: 12),
        ],
        if (MissionLoiterPreviewGeometry.isLoiterCommand(_selectedCommand))
          _buildLoiterDirectionPicker(),
      ],
    );
  }

  Widget _buildLoiterDirectionPicker() {
    final l10n = AppLocalizations.of(context)!;
    final glass = FrostedGlassTheme.of(context);
    Widget choice(bool clockwise, String label) {
      final selected = _loiterClockwise == clockwise;
      return Expanded(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => _setLoiterClockwise(clockwise),
            borderRadius: BorderRadius.circular(AgcRadius.sm),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected
                    ? Colors.blue.withValues(alpha: 0.8)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(AgcRadius.sm),
                border: Border.all(color: glass.panelBorder, width: 1),
              ),
              child: Text(
                label,
                style: TextStyle(
                  color: selected ? Colors.white : glass.textPrimary,
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        choice(true, l10n.missionLoiterClockwise),
        const SizedBox(width: 8),
        choice(false, l10n.missionTemplateCounterClockwise),
      ],
    );
  }

  void _saveWaypoint() {
    final l10n = AppLocalizations.of(context)!;
    try {
      // 新建航点必须用 seq>0 的占位：否则 [Mission._updateSequences] 会把 seq==0 的项当作 HOME，
      // 既不参与航点重编号，也会在列表/地图中被 `seq != 0` 过滤掉，表现为「保存了但看不到」。
      final seq = widget.item?.seq ?? 1;
      final param1 = double.parse(
          _param1Controller.text.isEmpty ? '0.0' : _param1Controller.text);
      var param2 = double.parse(
          _param2Controller.text.isEmpty ? '0.0' : _param2Controller.text);
      var param3 = double.parse(
          _param3Controller.text.isEmpty ? '0.0' : _param3Controller.text);
      final param4 = double.parse(
          _param4Controller.text.isEmpty ? '0.0' : _param4Controller.text);
      if (_selectedCommand == 31) {
        param2 = _applyLoiterDirection(param2);
      } else if (MissionLoiterPreviewGeometry.isLoiterCommand(
          _selectedCommand)) {
        param3 = _applyLoiterDirection(param3);
      }

      MissionItem item;
      final needsCoords = _needsCoordinates(_selectedCommand);
      final navGeo = needsCoords
          ? _resolveMissionStorageGeo(
              commandRequiresCoordinateFields: true,
              l10n: l10n,
            )
          : null;

      // 根据命令类型使用相应的工厂方法创建MissionItem
      switch (_selectedCommand) {
        case 16: // WAYPOINT
          final g = navGeo!;
          item = MissionItem.waypoint(
            seq: seq,
            latitude: g.lat,
            longitude: g.lon,
            altitude: g.alt,
            param1: param1,
            param2: param2,
            param3: param3,
            param4: param4,
          );
          break;
        case 82: // SPLINE_WAYPOINT
          final g = navGeo!;
          item = MissionItem.splineWaypoint(
            seq: seq,
            latitude: g.lat,
            longitude: g.lon,
            altitude: g.alt,
            param1: param1,
            param2: param2,
            param4: param4,
          );
          break;
        case 22: // TAKEOFF
          final g = navGeo!;
          item = MissionItem.takeoff(
            seq: seq,
            latitude: g.lat,
            longitude: g.lon,
            altitude: g.alt,
            param1: param1,
            param4: param4,
          );
          break;
        case 21: // LAND
          final g = navGeo!;
          item = MissionItem.land(
            seq: seq,
            latitude: g.lat,
            longitude: g.lon,
            param1: param1,
            param2: param2,
            param4: param4,
          );
          break;
        case 20: // RETURN_TO_LAUNCH
          item = MissionItem.returnToLaunch(seq: seq);
          break;
        case 17: // LOITER_UNLIM
          final g = navGeo!;
          item = MissionItem.loiterUnlimited(
            seq: seq,
            latitude: g.lat,
            longitude: g.lon,
            altitude: g.alt,
            radiusM: param3,
            yawDeg: param4,
          );
          break;
        case 19: // LOITER_TIME
          final g = navGeo!;
          item = MissionItem.loiterTime(
            seq: seq,
            latitude: g.lat,
            longitude: g.lon,
            altitude: g.alt,
            duration: param1,
            headingRequired: param2,
            radiusM: param3,
            xtrack: param4,
          );
          break;
        case 18: // LOITER_TURNS
          final g = navGeo!;
          item = MissionItem.loiterTurns(
            seq: seq,
            latitude: g.lat,
            longitude: g.lon,
            altitude: g.alt,
            turns: param1,
            headingRequired: param2,
            radiusM: param3,
            xtrack: param4,
          );
          break;
        case 31: // LOITER_TO_ALT：高度只在 z，param1=对准，param2=半径
          final g = navGeo!;
          item = MissionItem.loiterToAlt(
            seq: seq,
            latitude: g.lat,
            longitude: g.lon,
            altitudeM: g.alt,
            headingRequired: param1,
            radiusM: param2,
            xtrack: param4,
          );
          break;
        case 178: // CHANGE_SPEED
          item = MissionItem.changeSpeed(
            seq: seq,
            speed: param2,
            speedType: param1.toInt(),
            throttle: param3,
            absolute: param4,
          );
          break;
        case 177: // JUMP
          item = MissionItem.jump(
            seq: seq,
            targetSeq: param1.toInt(),
            repeat: param2.toInt(),
          );
          break;
        case 183: // SET_SERVO
          item = MissionItem.setServo(
            seq: seq,
            servoNumber: param1.toInt(),
            pwmValue: param2,
          );
          break;
        case 203: // DIGICAM_CONTROL
          item = MissionItem.digicamControl(
            seq: seq,
            session: param1,
            zoom: param2,
            focus: param3,
            shot: param4,
          );
          break;
        case 2000: // IMAGE_START_CAPTURE
          item = MissionItem.imageStartCapture(
            seq: seq,
            interval: param2.toInt(),
            count: param3.toInt(),
          );
          break;
        case 2001: // IMAGE_STOP_CAPTURE
          item = MissionItem.imageStopCapture(seq: seq);
          break;
        case 2500: // VIDEO_START_CAPTURE
          item = MissionItem.videoStartCapture(
            seq: seq,
            streamId: param1,
            statusFrequency: param2,
          );
          break;
        case 2501: // VIDEO_STOP_CAPTURE
          item = MissionItem.videoStopCapture(
            seq: seq,
            streamId: param1,
          );
          break;
        default:
          final g = _resolveMissionStorageGeo(
            commandRequiresCoordinateFields: needsCoords,
            l10n: l10n,
          );
          item = MissionItem(
            seq: seq,
            command: _selectedCommand,
            param1: param1,
            param2: param2,
            param3: param3,
            param4: param4,
            frame: _selectedFrame,
            x: (g.lat * 1e7).round(),
            y: (g.lon * 1e7).round(),
            z: g.alt,
          );
      }

      // DO/条件/相机等：工厂内部曾写 0,0，这里统一盖上示意坐标（RTL 保持 0,0）
      if (!MavlinkMissionCommandCatalog.needsCoordinateInputs(item.command) &&
          item.command != 20) {
        final aux = _resolveMissionStorageGeo(
          commandRequiresCoordinateFields: false,
          l10n: l10n,
        );
        item = item.copyWith(
          x: (aux.lat * 1e7).round(),
          y: (aux.lon * 1e7).round(),
          z: aux.alt,
        );
      }

      final modeFrame =
          widget.missionAltMode?.mavlinkFrame ?? _selectedFrame;
      if (item.seq != 0 &&
          MavlinkMissionCommandCatalog.needsCoordinateInputs(item.command)) {
        item = item.copyWith(frame: modeFrame);
      }

      Navigator.of(context).pop(item);
    } catch (e) {
      CustomAlert.showError(
          context, AppLocalizations.of(context)!.waypointInputError('$e'));
    }
  }
}
