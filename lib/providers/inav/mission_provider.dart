import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/inav/inav_geo_layer.dart';
import '../../models/inav/inav_mission_defaults.dart';
import '../../models/inav/inav_mission_elevation.dart';
import '../../models/inav/inav_mission_models.dart';
import '../../models/inav/inav_mission_multi.dart';
import '../../protocol/msp/msp_frame.dart';
import '../../providers/msp_provider.dart';
import '../../screens/inav/widgets/inav_log_bar.dart';
import '../../services/msp/msp_codes.dart';
import '../../services/inav/inav_mission_file.dart';
import '../../services/inav/mission_service.dart';
import '../../services/srtm_elevation_service.dart';

class InavMissionProvider with ChangeNotifier {
  final MspProvider _msp;
  late final InavMissionService _service = InavMissionService(_msp.client);
  final InavMissionFileService _fileService = const InavMissionFileService();

  bool _isLoading = false;
  String? _error;
  bool _dirty = false;

  InavMissionInfo? _info;
  List<InavWaypoint> _waypoints = const [];

  /// 当前任务来源文件名（官方 `#missionFilename`，只在读/写 `.mission` 文件后回填，
  /// 见 `tabs/mission_control.js:4601-4604 updateFilename()`）。
  String? _filename;

  /// 「默认设置」面板的值（官方 `settings`，`mission_control.js:158`）。
  /// 官方存 localStorage（键 `missionPlannerSettings`），我方存 SharedPreferences。
  InavMissionDefaults _defaults = const InavMissionDefaults();
  bool _defaultsLoaded = false;

  /// 计划起飞点（官方 `HOME = new Waypoint(0,0,0,0)`，`mission_control.js:597`）。
  ///
  /// 官方这个点**不写飞控**：只用于①高程剖面的高度基准、②`.mission` 文件的
  /// `home-x` / `home-y` 属性（`mission_control.js:4427-4428`）、
  /// ③航点「离地高度」显示（`:3175-3181`）。
  int _homeLatE7 = 0;
  int _homeLonE7 = 0;
  double? _homeAltM;

  /// 地形高程采样状态（官方 `plotElevation()` 里一次 `fetch` 的等价物）。
  InavTerrainState _terrainState = InavTerrainState.idle;

  /// 最近一次建剖面用的地理折线（地形采样要沿这条线等距插值）。
  List<_LatLon> _profilePath = const <_LatLon>[];
  InavElevationProfile _profile = InavElevationProfile.empty;

  /// 多任务仓库：**除当前显示那一段以外**的任务段（官方 `multimission` 集合，
  /// `mission_control.js:1305-1318`）。
  List<List<InavWaypoint>> _mmStash = const <List<InavWaypoint>>[];

  /// 当前显示的段号：0 = 全部（ALL），1..n = 单段。
  int _activeMission = 0;

  InavMissionProvider({required MspProvider mspProvider}) : _msp = mspProvider;

  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get isDirty => _dirty;

  InavMissionInfo? get info => _info;
  List<InavWaypoint> get waypoints => _waypoints;
  String? get filename => _filename;

  // ---------------------------------------------------------------------------
  // 默认设置（官方 `missionPlannerSettings` 面板，`mission_control.js:627-661`）
  // ---------------------------------------------------------------------------

  static const String _kDefaultsPrefsKey = 'inav_mission_settings';

  InavMissionDefaults get defaults => _defaults;
  bool get defaultsLoaded => _defaultsLoaded;

  /// 读本地默认设置。测试环境没有 SharedPreferences 插件时静默降级
  /// （与 `InavLocalOptions.load()` 同一策略）。
  Future<void> loadDefaults() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kDefaultsPrefsKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          _defaults = InavMissionDefaults.fromJson(decoded);
        }
      }
    } catch (_) {
      // 插件不可用：保持官方默认值。
    }
    _defaultsLoaded = true;
    notifyListeners();
  }

  /// 保存默认设置（官方 `saveSettings()`：`store.set('missionPlannerSettings', settings)`）。
  Future<void> saveDefaults(InavMissionDefaults next) async {
    _defaults = next;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kDefaultsPrefsKey, jsonEncode(next.toJson()));
    } catch (_) {
      // 落盘失败不影响本次会话内的取值。
    }
  }

  /// 只改内存（取消编辑时用：官方点 Cancel 只关面板，不写 store）。
  void setDefaultsDraft(InavMissionDefaults next) {
    _defaults = next;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // 计划起飞点（官方 `missionPlannerHome` 面板）
  // ---------------------------------------------------------------------------

  double get homeLatDeg => _homeLatE7 / 10000000.0;
  double get homeLonDeg => _homeLonE7 / 10000000.0;
  bool get homeIsSet => _homeLatE7 != 0 || _homeLonE7 != 0;

  /// 起飞点海拔（米）。官方 `HOME.getAlt()` 在没取到高程时是字符串 `'N/A'`
  /// （`mission_control.js:1226-1233`），我方用 null 表示。
  double? get homeAltM => _homeAltM;

  /// 设置起飞点坐标（官方 `HOME.setLat/setLon`）。高程置空后重新采样。
  Future<void> setHomePosition({double? latDeg, double? lonDeg}) async {
    if (latDeg != null) _homeLatE7 = (latDeg * 10000000).round();
    if (lonDeg != null) _homeLonE7 = (lonDeg * 10000000).round();
    _homeAltM = null;
    notifyListeners();
    await refreshHomeElevation();
  }

  /// 从 `.mission` 文件恢复起飞点（官方 `mission_control.js:4284-4287`）。
  void applyHomeFromDocument(InavMissionDocument doc) {
    if (doc.homeLat != null) _homeLatE7 = (doc.homeLat! * 10000000).round();
    if (doc.homeLon != null) _homeLonE7 = (doc.homeLon! * 10000000).round();
    _homeAltM = null;
    notifyListeners();
    if (homeIsSet) unawaited(refreshHomeElevation());
  }

  /// 取起飞点海拔。官方用 `HOME.getElevation()`（opentopodata 单点查询，
  /// `js/waypoint.js:146-156`）；我方改走本地 SRTM3 DEM（同名接口语义，
  /// 见 `docs/inav_deferred.md` D-23），失败保持 null（界面显示 N/A）。
  Future<void> refreshHomeElevation() async {
    if (!homeIsSet) {
      _homeAltM = null;
      notifyListeners();
      return;
    }
    try {
      final alt = await SrtmElevationService().getAltitudeMsl(
        homeLatDeg,
        homeLonDeg,
      );
      _homeAltM = alt;
    } catch (_) {
      _homeAltM = null;
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // 多任务（官方「Multi Missions」，`mission_control.js:1305-1520`）
  // ---------------------------------------------------------------------------

  /// 当前显示流里切出来的任务段（ALL 视图下就是全部段）。
  List<List<InavWaypoint>> get missions {
    if (_activeMission != 0) {
      return <List<InavWaypoint>>[
        if (_waypoints.isNotEmpty) _waypoints,
      ];
    }
    return inavSplitMissions(_waypoints);
  }

  /// 任务总数。0 表示一条航点都没有。
  int get missionCount {
    if (_activeMission != 0) return _mmStash.length + 1;
    return inavSplitMissions(_waypoints).length;
  }

  bool get isMultiMission => missionCount > 1;

  /// 当前显示的是「某一段」还是「全部」（官方 `singleMissionActive()`，`:1364-1366`）。
  ///
  /// 官方：`!multimissionCount || Number($('#multimissionOptionList').val())`，
  /// 即**只有**「存在多任务且选了 ALL」时返回 false —— 单任务时恒为 true。
  bool get singleMissionActive =>
      !(missionCount > 1 && _activeMission == 0);

  /// 航点编辑是否可用。官方在 ALL 视图下 `disableMarkerEdit = true`
  /// （`mission_control.js:1345-1352`）：多任务全览时只读。
  bool get missionEditEnabled => singleMissionActive;

  int get activeMissionIndex => _activeMission;

  /// 官方 `#multimissionInfo` 文案：`'N missions (wps/max WPs)'`。
  ///
  /// 全览时官方显示 `mission.get().length`，单段时显示
  /// `multimission.get().length + mission.get().length`（`:1332-1349`）。
  String multimissionInfoText() {
    final max = _info?.maxWaypoints ?? 0;
    return '$missionCount missions ($multimissionTotalWps/$max WPs)';
  }

  /// 所有任务段的航点总数（官方 `totalmultimissionWPs`）。超过上限时官方把
  /// `#multimissionInfo` 染红（`:1349-1350`），界面据此判断。
  int get multimissionTotalWps => _mergedSegments().fold<int>(
      0, (sum, mission) => sum + mission.length);

  /// 关闭多任务（回到单任务视图），官方 `deleteMultimission()` 的收尾。
  ///
  /// 注意：这里**不丢**仓库里的段，而是先合并再展平（合并后仍带段末标记，
  /// 所以「单任务」只是视图概念，标记仍在；真要拆掉多任务用
  /// `removeAllWaypoints()` 或逐段删除）。
  void clearMultimission() {
    _waypoints = inavFlattenMissions(_mergedSegments());
    _mmStash = const <List<InavWaypoint>>[];
    _activeMission = 0;
    _dirty = true;
    notifyListeners();
  }

  /// 切换显示：`0` = 全部，`1..n` = 第 n 段。
  ///
  /// 官方两条路径（`mission_control.js:1368-1448`）：
  /// - 回 ALL：把当前段并回 MM 仓库再整体展平（`updateAllMultimission()`）；
  /// - 选某段：从 ALL 里截出该段放到地图上，其余进仓库（`editMultimission()`）。
  void selectMission(int index) {
    if (index == _activeMission) return;
    // 先把「当前段 + 仓库」合并成完整任务列表，避免在两种视图之间丢段。
    final segs = _mergedSegments();
    if (index < 0 || index > segs.length) return;
    if (index == 0) {
      _waypoints = inavFlattenMissions(segs);
      _mmStash = const <List<InavWaypoint>>[];
      _activeMission = 0;
    } else {
      final rest = <List<InavWaypoint>>[];
      for (var i = 0; i < segs.length; i++) {
        if (i != index - 1 && segs[i].isNotEmpty) rest.add(segs[i]);
      }
      _waypoints = inavRenumberMission(segs[index - 1]);
      _mmStash = rest;
      _activeMission = index;
    }
    _selectedNumber = null;
    _dirty = true;
    notifyListeners();
    _rebuildProfile();
  }

  /// 「Update All」（官方 `updateAllMultimission()`）：把当前段并回并回到 ALL 视图。
  void updateAllMissions() => selectMission(0);

  /// 「Add New Mission」（官方 `addMultimission()`，`:1480-1492`）：
  /// 先把当前段并回，再追加一个空段并切过去。
  void addMission() {
    final segs = _mergedSegments()..add(<InavWaypoint>[]);
    final rest = <List<InavWaypoint>>[];
    for (var i = 0; i < segs.length - 1; i++) {
      if (segs[i].isNotEmpty) rest.add(segs[i]);
    }
    _mmStash = rest;
    _activeMission = segs.length;
    _waypoints = const <InavWaypoint>[];
    _selectedNumber = null;
    _dirty = true;
    notifyListeners();
  }

  /// 当前视图 + 仓库合成完整的分段列表（空段丢弃）。
  List<List<InavWaypoint>> _mergedSegments() {
    if (_activeMission == 0) {
      return inavSplitMissions(_waypoints).where((m) => m.isNotEmpty).toList();
    }
    // 单段视图：`_mmStash` 里是「除第 _activeMission 段以外的其余非空段」，
    // 按原顺序排列，因此重建时按段号依次取用即可。
    final stash = _mmStash.where((m) => m.isNotEmpty).toList();
    final total = stash.length + 1;
    final out = <List<InavWaypoint>>[];
    var next = 0;
    for (var i = 1; i <= total; i++) {
      if (i == _activeMission) {
        out.add(_waypoints);
      } else {
        out.add(stash[next++]);
      }
    }
    return out;
  }

  /// 保存/导出时用的**完整**航点流（多任务时把各段合并并打段末标记）。
  List<InavWaypoint> get allWaypoints => inavFlattenMissions(_mergedSegments());

  /// 添加航点时按官方把默认设置带进去（`mission_control.js:2917` / `:2969`：
  /// `new Waypoint(..., Number(settings.alt), Number(settings.speed))`）。
  int get defaultAltCm => _defaults.altCm.round();
  int get defaultSpeedCmS => _defaults.speedCmS.round();


  /// 仅测试用：直接铺一份任务状态。
  ///
  /// 页面 `initState` 会先 `load()` 一次，无串口环境下这一步必然失败并把
  /// `_info` 留在 null；测试要先 `pump()` 让失败落定，再注入，
  /// 否则迟到的失败结果会把注入值覆盖掉（同 `blackbox_provider.debugSeed`）。
  @visibleForTesting
  void debugSeed({
    InavMissionInfo? info,
    List<InavWaypoint>? waypoints,
    String? filename,
    List<InavGeozone>? geozones,
    InavMissionDefaults? defaults,
    double? homeLat,
    double? homeLon,
    double? homeAltM,
  }) {
    if (info != null) _info = info;
    if (waypoints != null) _waypoints = List.unmodifiable(waypoints);
    if (filename != null) _filename = filename;
    if (defaults != null) {
      _defaults = defaults;
      _defaultsLoaded = true;
    }
    if (homeLat != null) _homeLatE7 = (homeLat * 10000000).round();
    if (homeLon != null) _homeLonE7 = (homeLon * 10000000).round();
    if (homeAltM != null) _homeAltM = homeAltM;
    if (geozones != null) {
      _geozones = List.unmodifiable(geozones);
      _geozoneLoaded = true;
    }
    // 测试环境不联网取地形（无 DEM 缓存时那次下载会拖慢/卡住用例）。
    allowTerrainFetch = false;
    _error = null;
    notifyListeners();
  }

  Future<void> load({bool fromEeprom = false}) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      _msp.client.start();
      _info = await _service.getInfo();
      _waypoints = await _service.loadWaypoints(loadFromEeprom: fromEeprom);
      _selectedNumber = null; // 整份任务被替换，旧的选中编号已失效
      // 从飞控读回的是完整航点流（可能带多段标记），直接按 ALL 视图展开。
      _mmStash = const <List<InavWaypoint>>[];
      _activeMission = 0;
      _dirty = false;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void addWaypoint() {
    final next = (_waypoints.isEmpty
        ? 1
        : (_waypoints.map((w) => w.number).reduce((a, b) => a > b ? a : b) +
            1));
    final list = List<InavWaypoint>.from(_waypoints)
      ..add(InavWaypoint(
          number: next,
          action: 1,
          latE7: 0,
          lonE7: 0,
          altCm: defaultAltCm,
          p1: defaultSpeedCmS,
          p2: 0,
          p3: 0,
          endMission: 0));
    _waypoints = list;
    _dirty = true;
    notifyListeners();
  }

  void addWaypointAt(double latDeg, double lonDeg) {
    final latE7 = (latDeg * 10000000).round();
    final lonE7 = (lonDeg * 10000000).round();
    final next = (_waypoints.isEmpty
        ? 1
        : (_waypoints.map((w) => w.number).reduce((a, b) => a > b ? a : b) +
            1));
    final list = List<InavWaypoint>.from(_waypoints)
      ..add(InavWaypoint(
          number: next,
          action: 1,
          latE7: latE7,
          lonE7: lonE7,
          altCm: defaultAltCm,
          p1: defaultSpeedCmS,
          p2: 0,
          p3: 0,
          endMission: 0));
    _waypoints = list;
    _dirty = true;
    notifyListeners();
    _rebuildProfile();
  }

  void updateWaypointPosition(int index, double latDeg, double lonDeg) {
    if (index < 0 || index >= _waypoints.length) return;
    final wp = _waypoints[index];
    updateWaypoint(
        index,
        wp.copyWith(
            latE7: (latDeg * 10000000).round(),
            lonE7: (lonDeg * 10000000).round()));
  }

  void updateWaypoint(int index, InavWaypoint wp) {
    if (index < 0 || index >= _waypoints.length) return;
    final list = List<InavWaypoint>.from(_waypoints);
    list[index] = wp;
    _waypoints = list;
    _dirty = true;
    notifyListeners();
  }

  void removeWaypoint(int index) {
    if (index < 0 || index >= _waypoints.length) return;
    final removed = _waypoints[index].number;
    final list = List<InavWaypoint>.from(_waypoints)..removeAt(index);
    _waypoints = list;
    if (_selectedNumber == removed) _selectedNumber = null;
    _dirty = true;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // 航点编辑（官方左栏第 9 块 `#MPeditPoint`，`mission_control.html:420-604`）
  // ---------------------------------------------------------------------------
  //
  // 官方用 `selectedMarker` 这个对象引用做「当前编辑点」，选中即把值回填进
  // 表单（`mission_control.js:2865-2900`），改动立刻写回 marker 并
  // `mission.update()`，但**不下发 MSP**——要等工具栏「Write to FC」才落固件。
  // 我方同构：选中态保存**编号**（列表/地图都按编号定位，删点后编号不受
  // 索引位移影响），改动只打到 `_waypoints` 并把 `_dirty` 置位。

  int? _selectedNumber;
  int? get selectedNumber => _selectedNumber;

  InavWaypoint? get selectedWaypoint {
    final n = _selectedNumber;
    if (n == null) return null;
    for (final w in _waypoints) {
      if (w.number == n) return w;
    }
    return null;
  }

  /// 选中点在列表里的下标（未选中返回 -1）。
  int get selectedIndex {
    final n = _selectedNumber;
    if (n == null) return -1;
    for (var i = 0; i < _waypoints.length; i++) {
      if (_waypoints[i].number == n) return i;
    }
    return -1;
  }

  void selectWaypoint(int? number) {
    if (_selectedNumber == number) return;
    _selectedNumber = number;
    notifyListeners();
  }

  void _replaceSelected(InavWaypoint next) {
    final i = selectedIndex;
    if (i < 0) return;
    final list = List<InavWaypoint>.from(_waypoints);
    list[i] = next;
    _waypoints = list;
    _dirty = true;
    notifyListeners();
  }

  /// 官方 `#pointType` change（`mission_control.js:3064-3096`）。
  ///
  /// 两条行为必须复刻：
  /// 1. 「只能有一个 LAND」——已存在别的落点则打断并回滚下拉
  ///    （`MissionPlannerOnlyOneLandWp`）；
  /// 2. 切到 SET_POI / POSHOLD_TIME / LAND 时把 P1、P2 清零（3078-3081），
  ///    因为这三类点的 P1/P2 没有对应语义，留着旧值固件会当参数用。
  ///
  /// 返回 false 表示被第 1 条拦下（页面负责弹提示）。
  bool setSelectedAction(int action) {
    final wp = selectedWaypoint;
    if (wp == null) return false;
    if (action == InavWpType.land && landWaypointNumber != null &&
        landWaypointNumber != wp.number) {
      return false;
    }
    final resetParams = action == InavWpType.setPoi ||
        action == InavWpType.posHoldTime ||
        action == InavWpType.land;
    _replaceSelected(wp.copyWith(
      action: action,
      p1: resetParams ? 0 : wp.p1,
      p2: resetParams ? 0 : wp.p2,
    ));
    return true;
  }

  /// 全局唯一的落点编号（官方「只能有一个 LAND」，`mission_control.js:3066-3076`）。
  int? get landWaypointNumber {
    for (final w in _waypoints) {
      if (w.action == InavWpType.land) return w.number;
    }
    return null;
  }

  /// 官方 `#pointLat` / `#pointLon` change：`Math.round(val * 10000000)`。
  void setSelectedLatLon({double? latDeg, double? lonDeg}) {
    final wp = selectedWaypoint;
    if (wp == null) return;
    _replaceSelected(wp.copyWith(
      latE7: latDeg == null ? wp.latE7 : (latDeg * 10000000).round(),
      lonE7: lonDeg == null ? wp.lonE7 : (lonDeg * 10000000).round(),
    ));
  }

  /// 官方 `#pointAlt` change（`mission_control.js:3126-3136`）。
  ///
  /// 官方会先过 `checkAltElevSanity()`：海拔基准为绝对高度且输入低于地形高程时
  /// 抬到「默认高度 + 地形高程」，并给出离地高度。地形高程来自
  /// `api.opentopodata.org`（`waypointCollection.js:433-470`），我方不做外部
  /// 高程请求（境内不可达且离线场站无网），因此直接按用户输入落库，与官方
  /// 「拿不到高程时」的分支一致。
  void setSelectedAltCm(int altCm) {
    final wp = selectedWaypoint;
    if (wp == null) return;
    _replaceSelected(wp.copyWith(altCm: altCm));
  }

  void setSelectedP1(int v) {
    final wp = selectedWaypoint;
    if (wp == null) return;
    _replaceSelected(wp.copyWith(p1: v));
  }

  void setSelectedP2(int v) {
    final wp = selectedWaypoint;
    if (wp == null) return;
    _replaceSelected(wp.copyWith(p2: v));
  }

  /// 官方 P3 位勾选（海拔基准 / 用户动作 1~4，`mission_control.js:3155-3300`）。
  void setSelectedP3Bit(int bit, bool on) {
    final wp = selectedWaypoint;
    if (wp == null) return;
    _replaceSelected(wp.withP3Bit(bit, on));
  }

  /// 删除选中点。官方 `#removePoint`（`mission_control.js:4049-4075`）：
  /// 被任何 JUMP 的 P1 当成回跳目标时**拒绝删除**并提示
  /// （`MissionPlannerJumpTargetRemoval`），否则直接删。
  ///
  /// 返回 `'jumpTarget'` 表示被拦下，`null` 表示已删除。
  String? removeSelectedWaypoint() {
    final wp = selectedWaypoint;
    if (wp == null) return null;
    final isJumpTarget = _waypoints.any(
        (w) => w.action == InavWpType.jump && w.number != wp.number && w.p1 == wp.number);
    if (isJumpTarget) return 'jumpTarget';
    final list = List<InavWaypoint>.from(_waypoints)
      ..removeWhere((w) => w.number == wp.number);
    _waypoints = list;
    _selectedNumber = null;
    _dirty = true;
    notifyListeners();
    return null;
  }

  // ---------------------------------------------------------------------------
  // 航点选项表（附加点 JUMP / SET_HEAD / RTH）
  // ---------------------------------------------------------------------------
  //
  // 官方 `waypointOptionsTable`（`mission_control.html:493-517`）只列**当前选中
  // 点后面紧跟的**附加点，一行一个：删除按钮 / 序号 / 类型 / P1 / P2
  // （`mission_control.js:2117-2233`）。附加关系不在 MSP 载荷里，是
  // `mission.update()` 按顺序推出来的：编号连续、动作属于
  // {JUMP, SET_HEAD, RTH} 且紧跟在一个普通点之后的点，归到那个普通点名下，
  // `attachedNumber` 是在该父点下的 0 基序号（`js/waypointCollection.js:170-200`）。
  // 我方据此**派生**（不存字段），插入/删除后不会出现两份状态不同步。

  /// 官方 `mission_control.js:93` 的 `waypointOptions = ['JUMP','SET_HEAD','RTH']`。
  static const List<int> optionActions = [
    InavWpType.jump,
    InavWpType.setHead,
    InavWpType.rth,
  ];

  bool isAttachedAction(int action) => optionActions.contains(action);

  /// 非附加点（官方 `getNonAttachedList()`，`js/waypointCollection.js:204-212`）。
  /// 它们的顺序即 JUMP 目标的「航点号」（官方 `layerNumber` + 1）。
  List<InavWaypoint> get nonAttachedWaypoints => [
        for (final w in _waypoints)
          if (!isAttachedAction(w.action)) w,
      ];

  /// 官方 `convertWaypointToJumpNumber()`（`js/waypointCollection.js:325-333`）：
  /// 航点编号 → 非附加点里的 0 基序号；找不到时官方返回 0。
  int jumpIndexFor(int number) {
    final list = nonAttachedWaypoints;
    for (var i = 0; i < list.length; i++) {
      if (list[i].number == number) return i;
    }
    return 0;
  }

  /// 官方 `convertJumpNumberToWaypoint()`（`js/waypointCollection.js:315-323`）：
  /// 0 基序号 → 航点编号；越界时官方返回 0。
  int jumpTargetNumber(int index) {
    final list = nonAttachedWaypoints;
    if (index < 0 || index >= list.length) return 0;
    return list[index].number;
  }

  /// 选中点后面的附加点（官方 `getAttachedFromWaypoint(selectedMarker)`）。
  /// 选中的本身就是附加点时返回空：官方 `selectedMarker` 只会是非附加点
  /// （附加点在地图上没有 marker，选不中）。
  List<InavWpOption> get selectedOptions {
    final wp = selectedWaypoint;
    final idx = selectedIndex;
    if (wp == null || idx < 0 || isAttachedAction(wp.action)) {
      return const [];
    }
    final out = <InavWpOption>[];
    var optionIndex = 0;
    for (var i = idx + 1; i < _waypoints.length; i++) {
      final w = _waypoints[i];
      if (!isAttachedAction(w.action)) break;
      out.add(InavWpOption(waypoint: w, index: optionIndex++));
    }
    return out;
  }

  /// 选项表里 P1 的**显示值**（官方 `mission_control.js:2179`）：
  /// JUMP 存的是绝对航点编号，但界面显示的是「第几个非附加点」（1 基）。
  int optionP1Display(InavWaypoint w) =>
      w.action == InavWpType.jump ? jumpIndexFor(w.p1) + 1 : w.p1;

  /// 官方 `addAttachedFromWaypoint()`（`js/waypointCollection.js:239-248`）：
  /// 在父点（含其已有附加点）之后插入一个新的 JUMP；
  /// 其后所有点编号 +1，指向「≥ 新编号」的 JUMP 目标也 +1
  /// （`insertWaypoint`，同文件 131-141）。返回新点编号。
  int? addOptionPoint() {
    final wp = selectedWaypoint;
    if (wp == null || isAttachedAction(wp.action)) return null;
    final newNumber = wp.number + selectedOptions.length + 1;
    final created = InavWaypoint(
      number: newNumber,
      action: InavWpType.jump,
      // 官方 `new Waypoint(number, JUMP, 0, 0)`：经纬高全 0，等用户在地图上放。
      latE7: 0,
      lonE7: 0,
      altCm: 0,
      p1: 0,
      p2: 0,
      p3: 0,
      endMission: 0,
    );
    final list = <InavWaypoint>[];
    var inserted = false;
    for (final w in _waypoints) {
      if (!inserted && w.number >= newNumber) {
        list.add(created);
        inserted = true;
      }
      list.add(w.copyWith(
        number: w.number >= newNumber ? w.number + 1 : w.number,
        p1: (w.action == InavWpType.jump && w.p1 >= newNumber)
            ? w.p1 + 1
            : w.p1,
      ));
    }
    if (!inserted) list.add(created);
    _waypoints = list;
    _dirty = true;
    notifyListeners();
    return newNumber;
  }

  /// 官方 `dropAttachedFromWaypoint()` → `dropWaypoint()`
  /// （`js/waypointCollection.js:250-257` / `113-129`）：删掉该附加点，
  /// 其后编号 -1、指向其后位置的 JUMP 目标 -1。
  void removeOptionPoint(int number) {
    final i = _waypoints.indexWhere((w) => w.number == number);
    if (i < 0 || !isAttachedAction(_waypoints[i].action)) return;
    final list = <InavWaypoint>[
      for (final w in _waypoints)
        if (w.number != number)
          w.copyWith(
            number: w.number > number ? w.number - 1 : w.number,
            p1: (w.action == InavWpType.jump && w.p1 > number)
                ? w.p1 - 1
                : w.p1,
          ),
    ];
    _waypoints = list;
    _dirty = true;
    notifyListeners();
  }

  /// 官方选项行的类型下拉 change（`mission_control.js:2151-2175`）：
  /// 改完动作后 P1 直接被覆盖——JUMP 置 1，其余置 0
  /// （官方对多旋翼还会把 RTH 的 P1 置 1，但那要 `FC.isMultirotor()` 机型信息，
  /// 本页不拉机型，按官方「离线 / 固定翼」分支落 0）。
  void setOptionAction(int number, int action) {
    final i = _waypoints.indexWhere((w) => w.number == number);
    if (i < 0) return;
    updateWaypoint(
        i,
        _waypoints[i].copyWith(
          action: action,
          p1: action == InavWpType.jump ? 1 : 0,
        ));
  }

  /// 官方选项行 P1 的校验（`mission_control.js:2179-2209`），
  /// 越界时**改写**成安全值并返回错误 key（页面弹提示，对应官方 5 条 dialog.alert）。
  /// 入参是界面上显示的值（JUMP 为 1 基「第几个非附加点」）。
  String? setOptionP1(int number, int value) {
    final i = _waypoints.indexWhere((w) => w.number == number);
    if (i < 0) return null;
    final w = _waypoints[i];
    var v = value;
    String? err;
    if (w.action == InavWpType.setHead) {
      // 官方：>=360 或 (<0 且 != -1) → 强制 -1。
      if (v >= 360 || (v < 0 && v != -1)) {
        v = -1;
        err = 'head';
      }
      updateWaypoint(i, w.copyWith(p1: v));
    } else if (w.action == InavWpType.rth) {
      // 官方：只允许 0/1（0 = RTH 后不降落）→ 否则强制 0。
      if (v != 0 && v != 1) {
        v = 0;
        err = 'rth';
      }
      updateWaypoint(i, w.copyWith(p1: v));
    } else if (w.action == InavWpType.jump) {
      final count = nonAttachedWaypoints.length;
      if (v > count || v < 1) {
        v = 1;
        err = 'jump';
      } else {
        // 官方第二条：不能跳到 POI（`MissionPlannerJump3SettingsCheck`）。
        final target = jumpTargetNumber(v - 1);
        final pois = _waypoints
            .where((x) => x.action == InavWpType.setPoi)
            .map((x) => x.number);
        if (pois.contains(target)) {
          v = 1;
          err = 'jumpPoi';
        }
      }
      updateWaypoint(i, w.copyWith(p1: jumpTargetNumber(v - 1)));
    }
    return err;
  }

  /// 官方选项行 P2 的校验（`mission_control.js:2213-2223`）：
  /// 只有 JUMP 校验，重复次数 >10 或 (<0 且 != -1) → 强制 0。
  String? setOptionP2(int number, int value) {
    final i = _waypoints.indexWhere((w) => w.number == number);
    if (i < 0) return null;
    final w = _waypoints[i];
    var v = value;
    String? err;
    if (w.action == InavWpType.jump &&
        (v > 10 || (v < 0 && v != -1))) {
      v = 0;
      err = 'jump2';
    }
    updateWaypoint(i, w.copyWith(p2: v));
    return err;
  }

  /// 落点对应的 FW Approach 槽位。
  ///
  /// 官方 `FC.FW_APPROACH.get()[FC.SAFEHOMES.getMaxSafehomeCount() + multiMissionIdx]`
  /// （`mission_control.js:2818`）；我方不支持多任务，`multiMissionIdx` 恒为 0，
  /// 所以槽位固定是 `MAX_SAFE_HOMES = 8`。
  int get selectedFwApproachSlot => InavMissionLimits.maxSafehomes;

  /// 选中点（LAND）关联的进场剖面；未读到或槽位不存在返回 null。
  InavFwApproach? get selectedFwApproach {
    final i = selectedFwApproachSlot;
    if (i < 0 || i >= _fwApproaches.length) return null;
    return _fwApproaches[i];
  }

  /// 「Remove all」（官方 `mission_control.js:3897-3909`）：清空全部航点，
  /// 同时清掉安全点之外的 FW Approach（官方 `FC.FW_APPROACH.clean(i)`），
  /// 因为进场剖面只对落点有效，航点没了留着就是脏数据。
  ///
  /// 多任务下的语义按官方 `removeAllMultiMissionCheck()`（`:1494-1506`）：
  /// - 正显示某一段 → 只删这一段（其余段保留），并切到剩余的第一段/全部；
  /// - ALL 视图 → 连多任务仓库一起清空。
  void removeAllWaypoints() {
    if (_activeMission != 0 && missionCount > 1) {
      final segs = _mergedSegments()..removeAt(_activeMission - 1);
      if (segs.isEmpty) {
        _waypoints = const <InavWaypoint>[];
        _mmStash = const <List<InavWaypoint>>[];
        _activeMission = 0;
      } else if (segs.length == 1) {
        _waypoints = inavRenumberMission(segs.first);
        _mmStash = const <List<InavWaypoint>>[];
        _activeMission = 0;
      } else {
        _waypoints = inavRenumberMission(segs.first);
        _mmStash = segs.skip(1).toList();
        _activeMission = 1;
      }
      _selectedNumber = null;
      _dirty = true;
      notifyListeners();
      return;
    }
    if (_waypoints.isEmpty && _mmStash.isEmpty) return;
    _waypoints = const <InavWaypoint>[];
    _mmStash = const <List<InavWaypoint>>[];
    _activeMission = 0;
    _selectedNumber = null;
    _dirty = true;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // 动作菜单（官方「Action Menu」）——`.mission` 文件读写
  // ---------------------------------------------------------------------------

  /// 读 `.mission` 文件。返回 false 表示用户取消或解析失败（`error` 有值）。
  /// 官方读文件前会先确认是否清空当前航点（`mission_control.js:4093-4104`）。
  Future<bool> loadMissionFileFromDisk() async {
    _error = null;
    try {
      final doc = await _fileService.pickAndRead();
      if (doc == null) return false;
      _waypoints = doc.waypoints;
      _selectedNumber = null;
      _filename = doc.sourceName;
      _mmStash = const <List<InavWaypoint>>[];
      _activeMission = 0;
      _dirty = true;
      // 官方把文件里的 `home-x` / `home-y` 塞回 HOME（`mission_control.js:4284-4287`）。
      applyHomeFromDocument(doc);
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  /// 写 `.mission` 文件，返回写入的文件名（用户取消返回 null）。
  Future<String?> saveMissionFileToDisk({
    double? centerLat,
    double? centerLon,
    int? zoom,
  }) async {
    _error = null;
    try {
      final name = await _fileService.saveToDisk(InavMissionDocument(
        waypoints: allWaypoints,
        centerLat: centerLat,
        centerLon: centerLon,
        // 官方 `saveMissionFile()` 写 `home-x` / `home-y`（`mission_control.js:4427-4428`）。
        homeLat: homeIsSet ? homeLatDeg : null,
        homeLon: homeIsSet ? homeLonDeg : null,
        zoom: zoom,
      ));
      if (name != null) {
        _filename = name;
        notifyListeners();
      }
      return name;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // 总览信息（官方「Total information」，`mission_control.js:4592-4612`）
  // ---------------------------------------------------------------------------

  /// `availablePoints` 文本。官方 `updateTotalInfo()`：
  /// `availableWPs = getMaxWaypoints() - mission.get().length`，
  /// 显示 `available/max`；未连飞控时停在 HTML 初始值 `0/0`。
  String get availablePointsText {
    final info = _info;
    if (info == null) return '0/0';
    return '${info.maxWaypoints - _waypoints.length}/${info.maxWaypoints}';
  }

  /// 「Mission valid」。官方 `getValidMission()` 来自 `MSP_MISSION_INFO`，
  /// 非 0 即通过；未连飞控时官方 DOM 为空（不清空上一次的值），我方返回 null。
  bool? get missionValid =>
      _info == null ? null : _info!.validMission != 0;

  /// 「Distance (m)」。
  ///
  /// 官方 `waypointCollection.js:412-437 getDistance(true)` + 调用点
  /// `mission_control.js:1846-1857`：累计每段大圆长度，取最后一段，1 位小数；
  /// 测量点少于 2 个（官方 `lengthLine` 为空）时显示 `infinite`；
  /// JUMP 的 `parameter2 == -1`（无限循环）时官方返回 `[-1]`，即显示 `-1.0`。
  /// 未连飞控（官方 `disableMarkerEdit`）时显示 `N/A`。
  ///
  /// 与官方的差异：官方把 EPSG:3857（墨卡托）坐标喂给 `ol/sphere.getLength`，
  /// 中纬度会被放大约 `1/cos(lat)` 倍；我方按 WGS84 大圆距离（R=6371008.8，
  /// 与 `ol/sphere` 同半径）计算，结果更接近真实航程。
  String get missionDistanceText {
    if (_info == null) return 'N/A';
    final m = _measure();
    if (m.infiniteLoop) return '-1.0';
    if (m.points.length < 2) return 'infinite';
    var total = 0.0;
    for (var i = 1; i < m.points.length; i++) {
      total += _greatCircleMeters(m.points[i - 1], m.points[i]);
    }
    return total.toStringAsFixed(1);
  }

  /// 官方 `getPoint2Measure()`（`waypointCollection.js:355-410`）的移植：
  /// 只有 WAYPOINT(1) / POSHOLD_TIME(3) / LAND(8) 参与测距，
  /// JUMP(6) 按 `parameter1` 回跳、`parameter2` 次重复，-1 视为无限循环。
  ///
  /// 差异：官方对 RTH/POI/SET_HEAD 没有 `else` 分支（`nStart` 不自增，会死循环），
  /// 我方直接跳过这些点并前进一格。
  ({List<_LatLon> points, bool infiniteLoop}) _measure() {
    final d = _measureDetailed();
    return (
      points: <_LatLon>[for (final p in d.points) _LatLon(p.lat, p.lon)],
      infiniteLoop: d.infiniteLoop,
    );
  }

  /// 同一次扫描，额外带上高度与「绝对高度」位，供高程剖面复用
  /// （官方 `getPoint2Measure()` 同时返回 `altPoint2measure` 与 `refPoint2measure`）。
  ({List<_ProfilePoint> points, bool infiniteLoop}) _measureDetailed() {
    final byNumber = <int, InavWaypoint>{
      for (final w in _waypoints) w.number: w,
    };
    if (byNumber.isEmpty) {
      return (points: const <_ProfilePoint>[], infiniteLoop: false);
    }
    final last = byNumber.keys.reduce(math.max);
    final points = <_ProfilePoint>[];
    final jumps = <int, _JumpState>{};
    var infiniteLoop = false;
    var nStart = 1; // 我方编号 1 基（官方 0 基）
    var guard = 0;

    while (nStart <= last) {
      if (++guard > 5000) break; // 防御：畸形 JUMP 链
      final wp = byNumber[nStart];
      if (wp == null) {
        nStart++;
        continue;
      }
      if (wp.action == 1 || wp.action == 3 || wp.action == 8) {
        points.add(_ProfilePoint(
          lat: wp.latDeg,
          lon: wp.lonDeg,
          altCm: wp.altCm,
          // 官方 `useAbsoluteAlt = (p3 & (1 << 0))`（`waypointCollection.js:111`）。
          isAmsl: wp.p3Has(InavWpP3.altType),
        ));
        nStart++;
      } else if (wp.action == 6) {
        final state = jumps.putIfAbsent(
            nStart, () => _JumpState(target: wp.p1, loops: wp.p2));
        if (state.loops == -1) {
          state.loops = 1;
          infiniteLoop = true;
        }
        if (state.done >= state.loops || state.loops == 0) {
          state.done = 0;
          nStart++;
        } else {
          state.done++;
          nStart = state.target;
        }
      } else {
        nStart++;
      }
    }
    return (points: points, infiniteLoop: infiniteLoop);
  }

  // ---------------------------------------------------------------------------
  // 高程剖面（官方 `missionPlannerElevation` + `plotElevation()`）
  // ---------------------------------------------------------------------------

  InavElevationProfile get elevationProfile {
    if (_profileDirty) {
      _rebuildProfile();
      _profileDirty = false;
    }
    return _profile;
  }

  InavTerrainState get terrainState => _terrainState;

  /// 任何一次 `notifyListeners()` 都视为航点/起飞点可能变化：把剖面标脏，
  /// 下次读 [elevationProfile] 时再重算（一次线性扫描，比在每个改动点手写
  /// `_rebuildProfile()` 可靠得多）。
  @override
  void notifyListeners() {
    _profileDirty = true;
    super.notifyListeners();
  }

  bool _profileDirty = true;

  /// 重建剖面（航点/起飞点/任务段变化后调用）。不发网络请求，只算距离与高度。
  void _rebuildProfile() {
    final m = _measureDetailed();
    if (m.points.isEmpty) {
      _profile = InavElevationProfile.empty;
      _profilePath = const <_LatLon>[];
      _terrainState = InavTerrainState.idle;
      return;
    }
    final distances = <double>[0];
    for (var i = 1; i < m.points.length; i++) {
      distances.add(distances.last +
          _greatCircleMeters(
            _LatLon(m.points[i - 1].lat, m.points[i - 1].lon),
            _LatLon(m.points[i].lat, m.points[i].lon),
          ));
    }
    // 官方 `y_missionElevation = alt/100 + HOME.getAlt()*(1-ref)`：
    // 相对高度加上起飞点海拔，绝对高度直接用；起飞点海拔未知时按 0 处理
    // （官方此时整条线是 NaN，图上什么也画不出来）。
    final homeAlt = _homeAltM ?? 0;
    final altitudes = <double>[
      for (final p in m.points) p.altCm / 100.0 + (p.isAmsl ? 0 : homeAlt),
    ];
    // 剖面形状没变（比如只是改了选中航点）时保留已取到的地形，
    // 否则每次点选都会把地形线清空再重取一遍。
    final sameShape = _profile.distances.length == distances.length &&
        _profile.altitudes.length == altitudes.length &&
        _sameValues(_profile.distances, distances) &&
        _sameValues(_profile.altitudes, altitudes);
    _profile = InavElevationProfile(
      distances: distances,
      altitudes: altitudes,
      terrain: sameShape ? _profile.terrain : const <double?>[],
      missionNumber: missionCount > 1 ? _activeMission : 0,
    );
    _profilePath = <_LatLon>[
      for (final p in m.points) _LatLon(p.lat, p.lon),
    ];
    if (!sameShape) _terrainState = InavTerrainState.idle;
  }

  static bool _sameValues(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// 地形采样点数。官方 `waypointCollection.js:436-455`：
  /// 每 60 m 一个采样点，上限 99；测点 ≤ 2 个时取 1；最后强制 ≥ 1。
  int get terrainSampleCount {
    // 走 getter：剖面是懒重建的，直接读 `_profile` 可能还是上一轮的旧值/空值。
    final p = elevationProfile;
    if (p.isEmpty) return 1;
    final total = p.totalDistanceM;
    if (p.distances.length <= 2) return 1;
    final byDistance = (total / 60).truncate();
    if (byDistance <= 99) return math.max(1, byDistance);
    return 99;
  }

  /// 是否允许去取地形高程（本地 SRTM 缓存 + 按需下载）。
  ///
  /// 页面测试里没有 DEM 缓存也不该联网，`debugSeed` 会把它关掉；
  /// 真机上保持 true（命中缓存时零网络）。
  bool allowTerrainFetch = true;

  /// 取地形高程（官方 `mission.getElevation()` 里那次 opentopodata 请求）。
  ///
  /// 我方走本地 SRTM3 DEM（`SrtmElevationService`），命中缓存时零网络；
  /// 取不到的点留 null，界面只画任务高度线并给一句提示。
  Future<void> loadTerrainProfile() async {
    if (elevationProfile.isEmpty || _profilePath.isEmpty) return;
    if (!allowTerrainFetch) {
      _terrainState = InavTerrainState.unavailable;
      notifyListeners();
      return;
    }
    final token = ++_terrainToken;
    _terrainState = InavTerrainState.loading;
    notifyListeners();

    final samples = terrainSampleCount + 1; // 官方请求 samples+1 个点
    final service = SrtmElevationService();
    final values = <double?>[];
    for (var i = 0; i < samples; i++) {
      if (token != _terrainToken) return; // 期间任务被改过，丢弃这次结果
      final frac = samples == 1 ? 0.0 : i / (samples - 1);
      final point = _pointAtFraction(frac);
      if (point == null) {
        values.add(null);
        continue;
      }
      try {
        values.add(await service.getAltitudeMsl(point.lat, point.lon));
      } catch (_) {
        values.add(null);
      }
    }
    if (token != _terrainToken) return;
    final got = values.where((v) => v != null).length;
    _profile = _profile.withTerrain(values);
    _terrainState = got * 2 >= values.length
        ? InavTerrainState.ready
        : InavTerrainState.unavailable;
    notifyListeners();
  }

  int _terrainToken = 0;

  /// 沿折线按**累计距离比例**取点（官方把整条 polyline 交给接口插值）。
  _LatLon? _pointAtFraction(double fraction) {
    final path = _profilePath;
    if (path.isEmpty) return null;
    if (path.length == 1) return path.first;
    final total = _profile.totalDistanceM;
    if (total <= 0) return path.first;
    final target = total * fraction;
    var acc = 0.0;
    for (var i = 1; i < path.length; i++) {
      final seg = _greatCircleMeters(path[i - 1], path[i]);
      if (acc + seg >= target && seg > 0) {
        final t = ((target - acc) / seg).clamp(0.0, 1.0);
        return _LatLon(
          path[i - 1].lat + (path[i].lat - path[i - 1].lat) * t,
          path[i - 1].lon + (path[i].lon - path[i - 1].lon) * t,
        );
      }
      acc += seg;
    }
    return path.last;
  }

  /// 大圆距离，半径取 `ol/sphere` 的 6371008.8（`ol/sphere.js` DEFAULT_RADIUS）。
  static double _greatCircleMeters(_LatLon a, _LatLon b) {
    const r = 6371008.8;
    final dLat = _rad(b.lat - a.lat);
    final dLon = _rad(b.lon - a.lon);
    final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_rad(a.lat)) *
            math.cos(_rad(b.lat)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return 2 * r * math.asin(math.min(1.0, math.sqrt(h)));
  }

  static double _rad(double deg) => deg * math.pi / 180.0;

  // ---------------------------------------------------------------------------
  // 总览信息里的围栏告警（官方 `mission_control.js:1120-1158 geozoneWarning()`）
  // ---------------------------------------------------------------------------

  /// 是否需要显示「任务与围栏同时存在」提示：官方条件是
  /// `markers.length >= 1 && geozoneMarkers.length >= 1`（且围栏功能开启）。
  bool get showGeozoneMissionWarning =>
      _waypoints.isNotEmpty && _geozones.isNotEmpty;

  /// 非法围栏清单。官方三种原因：非逆时针、自交、最大高度 ≤ 最小高度
  /// （`mission_control.js:1136-1148`，判定见 `js/geozone.js:188-249`）。
  /// 返回的 key 由页面翻译，避免 provider 里塞 UI 文案。
  List<({int zoneNumber, List<String> reasons})> get geozoneIssues {
    final out = <({int zoneNumber, List<String> reasons})>[];
    for (final zone in _geozones) {
      final reasons = <String>[];
      if (!_isCounterClockwise(zone)) reasons.add('notCounterClockwise');
      if (_isComplex(zone)) reasons.add('complex');
      // 官方直接比 `getMaxAltitude() <= getMinAltitude()`；但 INAV 里
      // maxAlt = 0 表示「无上限」（页面提示 `geozoneInfiniteAlt`），
      // 按官方直译会把「无上限」围栏一律判成非法，故这里排除 0。
      if (zone.maxAltitude != 0 && zone.maxAltitude <= zone.minAltitude) {
        reasons.add('minMaxAltitude');
      }
      if (reasons.isNotEmpty) {
        out.add((zoneNumber: zone.index + 1, reasons: reasons));
      }
    }
    return out;
  }

  static bool _isCounterClockwise(InavGeozone zone) {
    if (zone.isCircular) return true;
    if (zone.vertices.length < 3) return true;
    var area = 0.0;
    final v = zone.vertices;
    for (var i = 0; i < v.length; i++) {
      final a = v[i];
      final b = v[(i + 1) % v.length];
      area += a.latE7.toDouble() * b.lonE7 - a.lonE7.toDouble() * b.latE7;
    }
    return area < 0;
  }

  static bool _isComplex(InavGeozone zone) {
    if (zone.isCircular) return false;
    final v = zone.vertices;
    if (v.length < 4) return false;
    for (var i = 0; i < v.length; i++) {
      final a = v[i];
      final b = v[(i + 1) % v.length];
      for (var j = i + 2; j < v.length; j++) {
        // 首尾相邻的两条边不算自交（官方同样从 i+2 起跳过相邻边）。
        if (i == 0 && j == v.length - 1) continue;
        final c = v[j];
        final d = v[(j + 1) % v.length];
        if (_segmentsIntersect(a, b, c, d)) return true;
      }
    }
    return false;
  }

  /// 官方 `geozone.js:212-234 doLinesIntersect()`（克拉默法则判叉积）。
  static bool _segmentsIntersect(
      InavGeozoneVertex a, InavGeozoneVertex b, InavGeozoneVertex c, InavGeozoneVertex d) {
    final s1 = (b.latE7 - a.latE7).toDouble();
    final t1 = -(d.latE7 - c.latE7).toDouble();
    final r1 = (c.latE7 - a.latE7).toDouble();
    final s2 = (b.lonE7 - a.lonE7).toDouble();
    final t2 = -(d.lonE7 - c.lonE7).toDouble();
    final r2 = (c.lonE7 - a.lonE7).toDouble();
    final determ = s1 * t2 - t1 * s2;
    if (determ == 0) return false;
    final s0 = (r1 * t2 - t1 * r2) / determ;
    final t0 = (s1 * r2 - r1 * s2) / determ;
    if (s0 == 0 && t0 == 0) return false;
    return !(s0 <= 0 || s0 >= 1 || t0 <= 0 || t0 >= 1);
  }

  Future<void> save({bool toEeprom = false}) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      // 多任务时必须把各段合并、按段打 0xA5 后再写；否则「Save to FC」会把
      // 仓库里没显示的那几段全丢掉。
      await _service.saveWaypoints(allWaypoints,
          saveToEeprom: toEeprom, preserveEndFlags: missionCount > 1);
      _info = await _service.getInfo();
      _dirty = false;
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // Safehome
  // ---------------------------------------------------------------------------

  List<InavSafehome> _safehomes = const [];
  bool _safehomeLoaded = false;
  bool _safehomeBusy = false;
  String? _safehomeError;

  List<InavSafehome> get safehomes => _safehomes;
  bool get safehomeLoaded => _safehomeLoaded;
  bool get safehomeBusy => _safehomeBusy;
  String? get safehomeError => _safehomeError;
  bool get hasSafehomeChanges => _safehomeDirty;
  bool _safehomeDirty = false;

  /// 只在展开 Safehome 区块时调用（8 次往返，不放进首屏加载）。
  /// 读当前 GPS 坐标，供「用当前位置」按钮。
  Future<({int latE7, int lonE7})?> currentPosition() =>
      _service.readCurrentPosition();

  Future<void> loadSafehomes() async {
    if (_safehomeBusy) return;
    _safehomeBusy = true;
    _safehomeError = null;
    notifyListeners();
    try {
      _msp.client.start();
      _safehomes = await _service.readSafehomes();
      _safehomeLoaded = true;
      _safehomeDirty = false;
    } catch (e) {
      _safehomeError = e.toString();
    } finally {
      _safehomeBusy = false;
      notifyListeners();
    }
  }

  void updateSafehome(int index, InavSafehome sh) {
    if (index < 0 || index >= _safehomes.length) return;
    final list = List<InavSafehome>.from(_safehomes);
    list[index] = sh;
    _safehomes = list;
    _safehomeDirty = true;
    notifyListeners();
  }

  /// 「用当前位置」：读到 GPS 坐标后填进指定槽位并自动启用。
  Future<bool> useCurrentPositionForSafehome(int index) async {
    final pos = await _service.readCurrentPosition();
    if (pos == null) return false;
    final cur = (index >= 0 && index < _safehomes.length)
        ? _safehomes[index]
        : InavSafehome(index: index, enabled: false, latE7: 0, lonE7: 0);
    updateSafehome(
        index,
        cur.copyWith(
            enabled: true, latE7: pos.latE7, lonE7: pos.lonE7));
    return true;
  }

  Future<void> saveSafehomes({bool toEeprom = false}) async {
    if (_safehomeBusy) return;
    _safehomeBusy = true;
    _safehomeError = null;
    notifyListeners();
    try {
      await _service.writeSafehomes(_safehomes);
      if (toEeprom) await _service.commitToEeprom();
      InavLog.instance.log(
          toEeprom ? 'Safehome 已保存并写入 EEPROM' : 'Safehome 已写入飞控');
      _safehomeDirty = false;
      _info = await _service.getInfo();
    } catch (e) {
      _safehomeError = e.toString();
    } finally {
      _safehomeBusy = false;
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // Geozone
  // ---------------------------------------------------------------------------

  List<InavGeozone> _geozones = const [];
  bool _geozoneLoaded = false;
  bool _geozoneBusy = false;
  String? _geozoneError;
  bool _geozoneDirty = false;

  List<InavGeozone> get geozones => _geozones;
  bool get geozoneLoaded => _geozoneLoaded;
  bool get geozoneBusy => _geozoneBusy;
  String? get geozoneError => _geozoneError;
  bool get hasGeozoneChanges => _geozoneDirty;

  Future<void> loadGeozones() async {
    if (_geozoneBusy) return;
    _geozoneBusy = true;
    _geozoneError = null;
    notifyListeners();
    try {
      _msp.client.start();
      _geozones = await _service.readGeozones();
      _geozoneLoaded = true;
      _geozoneDirty = false;
    } catch (e) {
      _geozoneError = e.toString();
    } finally {
      _geozoneBusy = false;
      notifyListeners();
    }
  }

  void updateGeozone(int index, InavGeozone zone) {
    if (index < 0 || index >= _geozones.length) return;
    final list = List<InavGeozone>.from(_geozones);
    list[index] = zone;
    _geozones = list;
    _geozoneDirty = true;
    notifyListeners();
  }

  /// 新增一个空圆围栏。
  ///
  /// 官方 `mission_control.js:1183`：
  /// `new Geozone(INCLUSIVE, CIRCULAR, 0, 10000, false, 20000, NONE, [地图中心])`
  /// —— 类型包容、半径 **20000 cm**（200 m）、最大高度 **10000 cm**（100 m）、
  /// 圆心取当前地图中心。
  ///
  /// 我方原先是 `radius: 5000` + `maxAltitude: 0` + 坐标 (0,0)：新围栏会落在
  /// 几内亚湾（0°N 0°E），半径只有 50 m。
  void addGeozone({int? centerLatE7, int? centerLonE7}) {
    if (_geozones.length >= InavMissionLimits.maxGeozones) return;
    final used = _geozones.fold<int>(0, (a, z) => a + z.vertexCount);
    if (used + 1 > InavMissionLimits.maxGeozoneVertices) return;
    _geozones = List<InavGeozone>.from(_geozones)
      ..add(InavGeozone(
        index: _geozones.length,
        type: InavGeozoneType.inclusive,
        shape: InavGeozoneShape.circular,
        minAltitude: 0,
        maxAltitude: 10000,
        seaLevelRef: 0,
        fenceAction: InavGeozoneFenceAction.none,
        vertices: [
          InavGeozoneVertex(
            number: 0,
            latE7: centerLatE7 ?? 0,
            lonE7: centerLonE7 ?? 0,
          ),
        ],
        radius: 20000,
      ));
    _geozoneDirty = true;
    notifyListeners();
  }

  void removeGeozone(int index) {
    if (index < 0 || index >= _geozones.length) return;
    final list = List<InavGeozone>.from(_geozones)..removeAt(index);
    _geozones = [
      for (var i = 0; i < list.length; i++) list[i].copyWith(index: i),
    ];
    _geozoneDirty = true;
    notifyListeners();
  }

  /// 重启飞控并自动重连。
  ///
  /// 官方围栏/FW 进近保存链末端是 `reboot()`（`mission_control.js:3745`）——
  /// 围栏在 `geoZoneInit()` 里初始化，只写 EEPROM 不重启不会生效。
  Future<void> rebootFc() async {
    try {
      await _msp.client.request(
        code: MspCodes.mspSetReboot,
        version: MspProtocolVersion.v2,
        timeout: const Duration(milliseconds: 800),
        retries: 1,
      );
    } catch (_) {
      // 重启瞬间断链是正常的，继续走重连。
    }
    await _msp.reconnectAfterReboot();
  }

  Future<void> saveGeozones({bool toEeprom = false}) async {
    if (_geozoneBusy) return;
    _geozoneBusy = true;
    _geozoneError = null;
    notifyListeners();
    try {
      await _service.writeGeozones(_geozones);
      if (toEeprom) await _service.commitToEeprom();
      InavLog.instance.log(
          toEeprom ? '围栏已保存并写入 EEPROM' : '围栏已写入飞控');
      _geozoneDirty = false;
    } catch (e) {
      _geozoneError = e.toString();
    } finally {
      _geozoneBusy = false;
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // FW Approach（固定翼自动进场）
  // ---------------------------------------------------------------------------

  List<InavFwApproach> _fwApproaches = const [];
  bool _fwApproachLoaded = false;
  bool _fwApproachBusy = false;
  bool _fwApproachDirty = false;
  String? _fwApproachError;

  List<InavFwApproach> get fwApproaches => _fwApproaches;
  bool get fwApproachLoaded => _fwApproachLoaded;
  bool get fwApproachBusy => _fwApproachBusy;
  bool get hasFwApproachChanges => _fwApproachDirty;
  String? get fwApproachError => _fwApproachError;

  Future<void> loadFwApproaches() async {
    if (_fwApproachBusy) return;
    _fwApproachBusy = true;
    _fwApproachError = null;
    notifyListeners();
    try {
      _msp.client.start();
      _fwApproaches = await _service.readFwApproaches();
      _fwApproachLoaded = true;
      _fwApproachDirty = false;
    } catch (e) {
      _fwApproachError = e.toString();
    } finally {
      _fwApproachBusy = false;
      notifyListeners();
    }
  }

  void updateFwApproach(int index, InavFwApproach a) {
    if (index < 0 || index >= _fwApproaches.length) return;
    final list = List<InavFwApproach>.from(_fwApproaches);
    list[index] = a;
    _fwApproaches = list;
    _fwApproachDirty = true;
    notifyListeners();
  }

  Future<void> saveFwApproaches({bool toEeprom = false}) async {
    if (_fwApproachBusy) return;
    _fwApproachBusy = true;
    _fwApproachError = null;
    notifyListeners();
    try {
      await _service.writeFwApproaches(_fwApproaches);
      if (toEeprom) await _service.commitToEeprom();
      _fwApproachDirty = false;
    } catch (e) {
      _fwApproachError = e.toString();
    } finally {
      _fwApproachBusy = false;
      notifyListeners();
    }
  }

  // ------------------------------------------------------------- 地图图层
  //
  // 官方 `mission_control.js:1546-1710` + `2722-2730`：
  // 用户导入的 KML/KMZ/GeoJSON/GPX/IGC 存进 `store['custom_overlay_list']`，
  // 每项 `{name, layer_data(GeoJSON), visible}`；启动时逐项重建 VectorLayer。
  // 我们存成 `<AppSupport>/inav_mission_layers.json`，字段保持一致。

  List<InavGeoLayer> _geoLayers = const [];
  List<InavGeoLayer> get geoLayers => _geoLayers;

  File? _layersFileCache;

  Future<File?> _layersFile() async {
    if (kIsWeb) return null;
    if (_layersFileCache != null) return _layersFileCache;
    try {
      final dir = await getApplicationSupportDirectory();
      _layersFileCache =
          File('${dir.path}${Platform.pathSeparator}inav_mission_layers.json');
      return _layersFileCache;
    } catch (_) {
      // 测试环境没有 path_provider，静默降级为纯内存。
      return null;
    }
  }

  /// 启动时读回上次导入的图层（官方 `mission_control.js:2722`）。
  Future<void> loadGeoLayersFromDisk() async {
    final file = await _layersFile();
    if (file == null || !file.existsSync()) return;
    try {
      final raw = jsonDecode(file.readAsStringSync());
      if (raw is! List) return;
      final layers = <InavGeoLayer>[];
      for (final item in raw) {
        if (item is! Map<String, dynamic>) continue;
        final layer = InavGeoLayer.fromJson(item);
        if (layer != null) layers.add(layer);
      }
      if (layers.isEmpty) return;
      _geoLayers = layers;
      notifyListeners();
    } catch (_) {
      // 文件损坏就当没有，不阻塞页面。
    }
  }

  Future<void> _persistGeoLayers() async {
    final file = await _layersFile();
    if (file == null) return;
    try {
      final payload =
          jsonEncode(_geoLayers.map((l) => l.toJson()).toList(growable: false));
      file.writeAsStringSync(payload);
    } catch (_) {
      // 写盘失败不影响本次会话内的图层显示。
    }
  }

  /// 导入一个外部地理文件。成功返回 null，失败返回给用户看的错误文案。
  ///
  /// 同名图层覆盖（官方 `saveLayerToDisk()` 先 filter 同名再 push）。
  Future<String?> importGeoLayer(File file) async {
    final name = file.path.split(Platform.pathSeparator).last;
    try {
      final features = InavGeoParser.parseLocalFile(file);
      final layer = InavGeoLayer(name: name, features: features);
      _geoLayers = [
        ..._geoLayers.where((l) => l.name != name),
        layer,
      ];
      notifyListeners();
      await _persistGeoLayers();
      return null;
    } on InavGeoParseException catch (e) {
      // 官方区分 layerLoadError（读不了）与 layerParseError（解析不了）。
      return e.message.startsWith('read failed') ? 'loadError' : 'parseError';
    } catch (_) {
      return 'parseError';
    }
  }

  void toggleGeoLayer(String name) {
    var changed = false;
    _geoLayers = _geoLayers.map((l) {
      if (l.name != name) return l;
      changed = true;
      return l.copyWith(visible: !l.visible);
    }).toList(growable: false);
    if (!changed) return;
    notifyListeners();
    unawaited(_persistGeoLayers());
  }

  void removeGeoLayer(String name) {
    final next = _geoLayers.where((l) => l.name != name).toList(growable: false);
    if (next.length == _geoLayers.length) return;
    _geoLayers = next;
    notifyListeners();
    unawaited(_persistGeoLayers());
  }
}

/// 计算距离用的中间点（十进制度）。
class _LatLon {
  final double lat;
  final double lon;
  const _LatLon(this.lat, this.lon);
}

/// 高程剖面用的测点：坐标 + 高度 + 「绝对高度」位
/// （官方 `getPoint2Measure()` 同时返回的 `altPoint2measure` / `refPoint2measure`）。
class _ProfilePoint {
  final double lat;
  final double lon;
  final int altCm;
  final bool isAmsl;

  const _ProfilePoint({
    required this.lat,
    required this.lon,
    required this.altCm,
    required this.isAmsl,
  });
}

/// JUMP 航点的循环计状态（官方 `getPoint2Measure()` 里的 `jumpDict` 项）。
class _JumpState {
  /// 回跳目标编号（官方 `parameter1`，0 基编号 + 1）。
  final int target;

  /// 重复次数；-1 表示无限循环（官方遇到后改成 1 并置 nLoop = -1）。
  int loops;

  /// 已重复次数。
  int done = 0;

  _JumpState({required this.target, required this.loops});
}
