import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:xml/xml.dart';

import '../../models/inav/inav_mission_models.dart';

/// INAV `.mission` 文件（mwp XML）读写。
///
/// 格式依据官方 `tabs/mission_control.js`：
/// - 写：`saveMissionFile()`（4418-4494）——xml2js Builder，`rootName: 'mission'`，
///   子节点 `version` / `mwp` / `missionitem` / `fwapproach`，
///   其中 `missionitem` 的 `alt` 单位是**米**（`getAlt()/100`，航点内部存 cm），
///   `lat`/`lon` 是十进制度，`parameter1..3`、`flag` 是十进制整数。
/// - 读：`loadMissionFile()`（4229-4417）——解析同名节点，`action` 用
///   `MWNP.WPTYPE.REV` 名称（`js/mwnp.js:5-14`）。
///
/// 与官方的一致性说明：
/// 1. 官方 `no` 从 1 开始写（`waypoint.getNumber() + 1`，内部索引 0 基），
///    我方模型 `InavWaypoint.number` 本身就是 1 基（`mission_service.dart:71`），
///    因此读写都直接用 `number`，不再 ±1。
/// 2. 官方会写 `home-x`/`home-y`（当前 HOME 坐标）。我方任务页没有 HOME 数据源，
///    未连接时也无从取得，故**只在已知时**写这两个属性；读入时忽略它们
///    （官方也只是把它们塞给 `HOME`，不影响航点）。缺属性时官方 loader 不会报错。
class InavMissionFileService {
  const InavMissionFileService();

  /// 官方 `MWNP.WPTYPE`（`js/mwnp.js:5-14`）。写文件时用名称，读文件时反查。
  static const Map<int, String> actionNames = <int, String>{
    1: 'WAYPOINT',
    2: 'POSHOLD_UNLIM',
    3: 'POSHOLD_TIME',
    4: 'RTH',
    5: 'SET_POI',
    6: 'JUMP',
    7: 'SET_HEAD',
    8: 'LAND',
  };

  /// 从磁盘选一个 `.mission` 文件并解析。用户取消返回 null。
  Future<InavMissionDocument?> pickAndRead() async {
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: 'Open Mission file',
      type: FileType.custom,
      allowedExtensions: const ['mission'],
    );
    final path = result?.files.single.path;
    if (path == null) return null;
    final text = await File(path).readAsString();
    return parse(text, sourceName: _baseName(path));
  }

  /// 把任务写成 `.mission` 文件，返回写入后的文件名（官方写完后回填 #missionFilename）。
  Future<String?> saveToDisk(InavMissionDocument doc) async {
    final result = await FilePicker.platform.saveFile(
      dialogTitle: 'Save Mission file',
      fileName: 'mission.mission',
      type: FileType.custom,
      allowedExtensions: const ['mission'],
    );
    if (result == null) return null;
    // 官方：路径不以 .mission 结尾就补齐（`mission_control.js:4113-4116`）。
    final path = result.toLowerCase().endsWith('.mission')
        ? result
        : '$result.mission';
    await File(path).writeAsString(build(doc));
    return _baseName(path);
  }

  /// 生成官方等价 XML 文本。
  String build(InavMissionDocument doc) {
    String f(double v) {
      // 官方 `Math.round(v * 1e7) / 1e7`，且 alt 除 100 后可能带小数。
      final s = v.toStringAsFixed(7);
      return s
          .replaceAll(RegExp(r'0+$'), '')
          .replaceAll(RegExp(r'\.$'), '');
    }

    String attr(String v) => v
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;');

    final b = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..writeln('<mission>')
      ..writeln('\t<version value="${doc.version}"/>');

    final mwp = StringBuffer('\t<mwp');
    if (doc.centerLat != null) {
      mwp.write(' cx="${f(doc.centerLon!)}" cy="${f(doc.centerLat!)}"');
    }
    if (doc.homeLat != null && doc.homeLon != null) {
      mwp.write(' home-x="${f(doc.homeLon!)}" home-y="${f(doc.homeLat!)}"');
    }
    if (doc.zoom != null) mwp.write(' zoom="${doc.zoom}"');
    mwp.writeln('/>');
    b.write(mwp);

    for (final wp in doc.waypoints) {
      final action = actionNames[wp.action] ?? actionNames[wp.action & 0xFF];
      b.writeln('\t<missionitem'
          ' no="${wp.number}"'
          ' action="${attr(action ?? '${wp.action}')}"'
          ' lat="${f(wp.latDeg)}"'
          ' lon="${f(wp.lonDeg)}"'
          ' alt="${f(wp.altCm / 100.0)}"'
          ' parameter1="${wp.action == 6 ? wp.p1 + 1 : wp.p1}"'
          ' parameter2="${wp.p2}"'
          ' parameter3="${wp.p3}"'
          ' flag="${wp.endMission}"/>');
    }
    b.writeln('</mission>');
    return b.toString();
  }

  /// 解析官方 `.mission` 文本。
  InavMissionDocument? parse(String text, {String? sourceName}) {
    late final XmlDocument xml;
    try {
      xml = XmlDocument.parse(text);
    } on XmlException {
      return null;
    }
    final root = xml.rootElement;
    String? version;
    double? cx, cy, homeX, homeY;
    int? zoom;
    final waypoints = <InavWaypoint>[];

    for (final node in root.childElements) {
      switch (node.localName.toLowerCase()) {
        case 'version':
          version = node.getAttribute('value');
        case 'mwp':
        case 'meta':
          cx ??= double.tryParse(node.getAttribute('cx') ?? '');
          cy ??= double.tryParse(node.getAttribute('cy') ?? '');
          homeX ??= double.tryParse(node.getAttribute('home-x') ?? '');
          homeY ??= double.tryParse(node.getAttribute('home-y') ?? '');
          zoom ??= int.tryParse(node.getAttribute('zoom') ?? '');
        case 'missionitem':
          final no = int.tryParse(node.getAttribute('no') ?? '');
          if (no == null) continue;
          waypoints.add(InavWaypoint(
            number: no,
            action: _actionFromName(node.getAttribute('action')),
            latE7: _toE7(node.getAttribute('lat')),
            lonE7: _toE7(node.getAttribute('lon')),
            altCm: ((double.tryParse(node.getAttribute('alt') ?? '') ?? 0) *
                    100)
                .round(),
            p1: _int(node.getAttribute('parameter1')),
            p2: _int(node.getAttribute('parameter2')),
            p3: _int(node.getAttribute('parameter3')),
            endMission: _int(node.getAttribute('flag')),
          ));
      }
    }

    return InavMissionDocument(
      version: version ?? '2.3-pre8',
      waypoints: waypoints,
      centerLat: cy,
      centerLon: cx,
      homeLat: homeY,
      homeLon: homeX,
      zoom: zoom,
      sourceName: sourceName,
    );
  }

  static int _actionFromName(String? raw) {
    if (raw == null) return 1;
    final name = raw.toUpperCase().trim();
    for (final e in actionNames.entries) {
      if (e.value == name) return e.key;
    }
    // 官方 loader 的别名兼容（`mission_control.js:4294-4310`）：POSHOLD_* 等价 PH_*。
    if (name.contains('POSHOLD') && name.contains('UNLIM')) return 2;
    if (name.contains('POSHOLD') || name == 'PH_TIME') return 3;
    return int.tryParse(name) ?? 1;
  }

  static int _toE7(String? raw) {
    final v = double.tryParse(raw ?? '');
    if (v == null) return 0;
    return (v * 10000000).round();
  }

  static int _int(String? raw) => int.tryParse(raw ?? '') ?? 0;

  static String _baseName(String path) =>
      path.split(RegExp(r'[\\/]')).last;
}

/// 一个 `.mission` 文件的内容（官方 `saveMissionFile()` 的 `data` 对象等价物）。
class InavMissionDocument {
  final String version;
  final List<InavWaypoint> waypoints;
  final double? centerLat;
  final double? centerLon;
  final double? homeLat;
  final double? homeLon;
  final int? zoom;
  final String? sourceName;

  const InavMissionDocument({
    this.version = '2.3-pre8',
    required this.waypoints,
    this.centerLat,
    this.centerLon,
    this.homeLat,
    this.homeLon,
    this.zoom,
    this.sourceName,
  });
}
