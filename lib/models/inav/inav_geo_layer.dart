import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:latlong2/latlong.dart';
import 'package:xml/xml.dart';

/// 任务规划页的「地图图层」（官方 `mission_control.html:91-110`）。
///
/// 官方实现（`mission_control.js:1629-1693`）用 OpenLayers 的 `VectorLayer`
/// 承载用户导入的外部轨迹/边界文件，`layer.set('is_custom_overlay', true)`
/// 打标，然后：
/// - `updateLayerListUI()`（1546）把每个自定义层渲染成
///   「勾选框 + 名称 + 删除按钮」一行；
/// - `saveLayerToDisk()`（1595）把图层写成 GeoJSON 字符串存进
///   `store['custom_overlay_list']`，字段是 `{name, layer_data, visible}`；
/// - 启动时（2722-2730）从该 key 读回来逐层重建。
///
/// 我们不用 OpenLayers，改成自建几何模型 + flutter_map 渲染，
/// 但**存储字段与官方保持一致**（name / visible / GeoJSON 文本），
/// 这样两边导出的 `custom_overlay_list` 可以互相识别。
enum InavGeoGeometry {
  /// 单点（KML Placemark/Point、GPX wpt、GeoJSON Point）。
  point,

  /// 折线（KML LineString、GPX trkseg、GeoJSON LineString）。
  line,

  /// 多边形外环（KML Polygon/outerBoundaryIs、GeoJSON Polygon）。
  polygon,
}

/// 一条几何。`points` 至少 1 个元素；多边形只保留外环（与官方
/// OpenLayers 默认样式一致：内部环只影响填充，视觉上可取外环近似）。
class InavGeoFeature {
  const InavGeoFeature({required this.geometry, required this.points});

  final InavGeoGeometry geometry;
  final List<LatLng> points;

  Map<String, dynamic> toGeoJson() {
    final coords = points
        .map((p) => <double>[
              double.parse(p.longitude.toStringAsFixed(7)),
              double.parse(p.latitude.toStringAsFixed(7)),
            ])
        .toList();
    switch (geometry) {
      case InavGeoGeometry.point:
        return {
          'type': 'Feature',
          'properties': <String, dynamic>{},
          'geometry': {'type': 'Point', 'coordinates': coords.first},
        };
      case InavGeoGeometry.line:
        return {
          'type': 'Feature',
          'properties': <String, dynamic>{},
          'geometry': {'type': 'LineString', 'coordinates': coords},
        };
      case InavGeoGeometry.polygon:
        return {
          'type': 'Feature',
          'properties': <String, dynamic>{},
          'geometry': {
            'type': 'Polygon',
            'coordinates': [coords],
          },
        };
    }
  }
}

/// 一个用户图层。`name` 就是文件名（官方 `loadGeoFile` 里
/// `filePath.split('/').pop()`，含扩展名）。
class InavGeoLayer {
  const InavGeoLayer({
    required this.name,
    required this.features,
    this.visible = true,
  });

  final String name;
  final List<InavGeoFeature> features;
  final bool visible;

  /// 图层覆盖的经纬范围，用于「居中到该图层」。
  LatLng? get center {
    if (features.isEmpty) return null;
    double minLat = 90, maxLat = -90, minLon = 180, maxLon = -180;
    for (final f in features) {
      for (final p in f.points) {
        if (p.latitude < minLat) minLat = p.latitude;
        if (p.latitude > maxLat) maxLat = p.latitude;
        if (p.longitude < minLon) minLon = p.longitude;
        if (p.longitude > maxLon) maxLon = p.longitude;
      }
    }
    if (minLat > maxLat) return null;
    return LatLng((minLat + maxLat) / 2, (minLon + maxLon) / 2);
  }

  InavGeoLayer copyWith({bool? visible}) => InavGeoLayer(
        name: name,
        features: features,
        visible: visible ?? this.visible,
      );

  /// 序列化成官方 `custom_overlay_list` 里的一项。
  Map<String, dynamic> toJson() => {
        'name': name,
        'visible': visible,
        'layer_data': jsonEncode({
          'type': 'FeatureCollection',
          'features': features.map((f) => f.toGeoJson()).toList(),
        }),
      };

  static InavGeoLayer? fromJson(Map<String, dynamic> json) {
    final name = json['name'];
    if (name is! String || name.isEmpty) return null;
    final data = json['layer_data'];
    final visible = json['visible'] is bool ? json['visible'] as bool : true;
    if (data is! String) return null;
    try {
      final features = InavGeoParser._parseGeoJson(jsonDecode(data));
      if (features.isEmpty) return null;
      return InavGeoLayer(name: name, features: features, visible: visible);
    } catch (_) {
      return null;
    }
  }
}

/// 解析失败的原因，用于提示文案区分「读不了」与「解析不了」
/// （官方 `layerLoadError` / `layerParseError`）。
class InavGeoParseException implements Exception {
  InavGeoParseException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// 官方支持的全部格式（`mission_control.js:4166-4171` 的文件对话框过滤器）。
const List<String> inavGeoExtensions = [
  'kml',
  'kmz',
  'geojson',
  'json',
  'gpx',
  'igc',
  'topojson',
];

class InavGeoParser {
  InavGeoParser._();

  static List<InavGeoFeature> parseFile(String fileName, Uint8List bytes) {
    final dot = fileName.lastIndexOf('.');
    final ext = dot < 0 ? '' : fileName.substring(dot + 1).toLowerCase();
    switch (ext) {
      case 'kmz':
        return _parseKmz(bytes);
      case 'kml':
        return _parseKml(utf8.decode(bytes, allowMalformed: true));
      case 'gpx':
        return _parseGpx(utf8.decode(bytes, allowMalformed: true));
      case 'geojson':
      case 'json':
        return _parseGeoJson(
            jsonDecode(utf8.decode(bytes, allowMalformed: true)));
      case 'igc':
        return _parseIgc(utf8.decode(bytes, allowMalformed: true));
      default:
        throw InavGeoParseException('unsupported format: $ext');
    }
  }

  // ---------------------------------------------------------------- KML / KMZ

  static List<InavGeoFeature> _parseKmz(Uint8List bytes) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (e) {
      throw InavGeoParseException('bad zip: $e');
    }
    for (final f in archive.files) {
      if (!f.isFile) continue;
      if (!f.name.toLowerCase().endsWith('.kml')) continue;
      final data = f.content;
      if (data is List<int>) {
        return _parseKml(utf8.decode(data, allowMalformed: true));
      }
    }
    throw InavGeoParseException('no .kml inside kmz');
  }

  static List<InavGeoFeature> _parseKml(String text) {
    final XmlDocument doc;
    try {
      doc = XmlDocument.parse(text);
    } catch (e) {
      throw InavGeoParseException('bad xml: $e');
    }
    final out = <InavGeoFeature>[];
    for (final el in doc.descendantElements) {
      // 命名空间前缀不固定（`<kml:coordinates>`），只看 local name。
      switch (el.name.local) {
        case 'Point':
          _addCoords(out, el, InavGeoGeometry.point);
        case 'LineString':
          _addCoords(out, el, InavGeoGeometry.line);
        case 'LinearRing':
          // Polygon 的边界；单个 ring 就够画轮廓了。
          _addCoords(out, el, InavGeoGeometry.polygon);
        default:
      }
    }
    if (out.isEmpty) throw InavGeoParseException('no geometry in kml');
    return out;
  }

  static void _addCoords(
      List<InavGeoFeature> out, XmlElement parent, InavGeoGeometry kind) {
    for (final c in parent.descendantElements) {
      if (c.name.local != 'coordinates') continue;
      final pts = _parseKmlCoords(c.innerText);
      if (pts.isEmpty) continue;
      out.add(InavGeoFeature(geometry: kind, points: pts));
    }
  }

  /// KML 坐标串：`lon,lat[,alt]` 用空白分隔。
  static List<LatLng> _parseKmlCoords(String raw) {
    final pts = <LatLng>[];
    for (final token in raw.trim().split(RegExp(r'\s+'))) {
      if (token.isEmpty) continue;
      final parts = token.split(',');
      if (parts.length < 2) continue;
      final lon = double.tryParse(parts[0]);
      final lat = double.tryParse(parts[1]);
      if (lon == null || lat == null) continue;
      if (lon.abs() > 180 || lat.abs() > 90) continue;
      pts.add(LatLng(lat, lon));
    }
    return pts;
  }

  // --------------------------------------------------------------------- GPX

  static List<InavGeoFeature> _parseGpx(String text) {
    final XmlDocument doc;
    try {
      doc = XmlDocument.parse(text);
    } catch (e) {
      throw InavGeoParseException('bad xml: $e');
    }
    final points = <LatLng>[];
    final lines = <InavGeoFeature>[];

    // wpt → 单点
    for (final el in doc.descendantElements) {
      if (el.name.local == 'wpt') {
        final p = _latLon(el);
        if (p != null) points.add(p);
      }
    }
    // rte → 一条折线；trkseg → 每段一条折线
    for (final el in doc.descendantElements) {
      if (el.name.local == 'rte') {
        final seg = <LatLng>[];
        for (final pt in el.descendantElements) {
          if (pt.name.local != 'rtept') continue;
          final p = _latLon(pt);
          if (p != null) seg.add(p);
        }
        if (seg.length >= 2) {
          lines.add(InavGeoFeature(geometry: InavGeoGeometry.line, points: seg));
        }
      } else if (el.name.local == 'trkseg') {
        final seg = <LatLng>[];
        for (final pt in el.descendantElements) {
          if (pt.name.local != 'trkpt') continue;
          final p = _latLon(pt);
          if (p != null) seg.add(p);
        }
        if (seg.length >= 2) {
          lines.add(InavGeoFeature(geometry: InavGeoGeometry.line, points: seg));
        }
      }
    }

    final out = <InavGeoFeature>[
      ...lines,
      if (points.isNotEmpty)
        InavGeoFeature(geometry: InavGeoGeometry.point, points: points),
    ];
    if (out.isEmpty) throw InavGeoParseException('no geometry in gpx');
    return out;
  }

  static LatLng? _latLon(XmlElement el) {
    final lat = double.tryParse(el.getAttribute('lat') ?? '');
    final lon = double.tryParse(el.getAttribute('lon') ?? '');
    if (lat == null || lon == null) return null;
    if (lat.abs() > 90 || lon.abs() > 180) return null;
    return LatLng(lat, lon);
  }

  // ----------------------------------------------------------------- GeoJSON

  static List<InavGeoFeature> _parseGeoJson(dynamic root) {
    final out = <InavGeoFeature>[];
    if (root is Map<String, dynamic>) {
      final type = root['type'];
      if (type == 'FeatureCollection') {
        final list = root['features'];
        if (list is List) {
          for (final f in list) {
            _collectGeoJson(f, out);
          }
        }
      } else {
        _collectGeoJson(root, out);
      }
    }
    if (out.isEmpty) throw InavGeoParseException('no geometry in geojson');
    return out;
  }

  static void _collectGeoJson(dynamic node, List<InavGeoFeature> out) {
    if (node is! Map) return;
    final type = node['type'];
    if (type == 'Feature') {
      _collectGeoJson(node['geometry'], out);
      return;
    }
    final coords = node['coordinates'];
    final geometries = node['geometries'];
    if (geometries is List) {
      // GeometryCollection
      for (final g in geometries) {
        _collectGeoJson(g, out);
      }
      return;
    }
    if (coords == null) return;

    switch (type) {
      case 'Point':
        final p = _toLatLng(coords);
        if (p != null) {
          out.add(InavGeoFeature(
              geometry: InavGeoGeometry.point, points: [p]));
        }
      case 'MultiPoint':
        final pts = _toLatLngList(coords);
        if (pts.isNotEmpty) {
          out.add(InavGeoFeature(
              geometry: InavGeoGeometry.point, points: pts));
        }
      case 'LineString':
        final pts = _toLatLngList(coords);
        if (pts.length >= 2) {
          out.add(InavGeoFeature(
              geometry: InavGeoGeometry.line, points: pts));
        }
      case 'MultiLineString':
        if (coords is List) {
          for (final seg in coords) {
            final pts = _toLatLngList(seg);
            if (pts.length >= 2) {
              out.add(InavGeoFeature(
                  geometry: InavGeoGeometry.line, points: pts));
            }
          }
        }
      case 'Polygon':
        if (coords is List) {
          for (final ring in coords) {
            final pts = _toLatLngList(ring);
            if (pts.length >= 3) {
              out.add(InavGeoFeature(
                  geometry: InavGeoGeometry.polygon, points: pts));
            }
          }
        }
      case 'MultiPolygon':
        if (coords is List) {
          for (final poly in coords) {
            if (poly is! List) continue;
            for (final ring in poly) {
              final pts = _toLatLngList(ring);
              if (pts.length >= 3) {
                out.add(InavGeoFeature(
                    geometry: InavGeoGeometry.polygon, points: pts));
              }
            }
          }
        }
      default:
    }
  }

  static LatLng? _toLatLng(dynamic coord) {
    if (coord is! List || coord.length < 2) return null;
    final lon = (coord[0] as num?)?.toDouble();
    final lat = (coord[1] as num?)?.toDouble();
    if (lat == null || lon == null) return null;
    if (lat.abs() > 90 || lon.abs() > 180) return null;
    return LatLng(lat, lon);
  }

  static List<LatLng> _toLatLngList(dynamic list) {
    final out = <LatLng>[];
    if (list is! List) return out;
    for (final c in list) {
      final p = _toLatLng(c);
      if (p != null) out.add(p);
    }
    return out;
  }

  // --------------------------------------------------------------------- IGC

  /// IGC 的 B 记录是定长格式（FAI Sporting Code Section 3）：
  /// `B HHMMSS DDMMmmmN DDDMMmmmE V PPPPP GGGGG`（1 + 6 + 7 + 1 + 8 + 1 + ...）。
  /// 官方用 OpenLayers 的 IGC 解析器，等价于把 B 记录串成一条航迹。
  static List<InavGeoFeature> _parseIgc(String text) {
    final pts = <LatLng>[];
    for (final raw in const LineSplitter().convert(text)) {
      final line = raw.trim();
      if (line.length < 35 || !line.startsWith('B')) continue;
      final lat = _igcDegrees(line.substring(7, 14), line.substring(14, 15));
      final lon = _igcDegrees(line.substring(15, 23), line.substring(23, 24));
      if (lat == null || lon == null) continue;
      pts.add(LatLng(lat, lon));
    }
    if (pts.length < 2) throw InavGeoParseException('no track in igc');
    return [InavGeoFeature(geometry: InavGeoGeometry.line, points: pts)];
  }

  static double? _igcDegrees(String digits, String hemi) {
    final v = double.tryParse(digits);
    if (v == null) return null;
    // DDMMmmm / DDDMMmmm：前 2（或 3）位是度，其余两位是分 + 三位是千分分。
    final degLen = digits.length - 5;
    final deg = double.parse(digits.substring(0, degLen));
    final min = double.parse(digits.substring(degLen, degLen + 2));
    final mil = double.parse(digits.substring(degLen + 2));
    var out = deg + min / 60 + mil / 60000;
    if (hemi == 'S' || hemi == 'W') out = -out;
    return out;
  }

  // -------------------------------------------------------------------- 磁盘

  /// 从本地文件读并解析。读不到抛 [InavGeoParseException]（对应官方
  /// `layerLoadError`）。
  static List<InavGeoFeature> parseLocalFile(File file) {
    final Uint8List bytes;
    try {
      bytes = file.readAsBytesSync();
    } catch (e) {
      throw InavGeoParseException('read failed: $e');
    }
    final name = file.path.split(Platform.pathSeparator).last;
    return parseFile(name, bytes);
  }
}
