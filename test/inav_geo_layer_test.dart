import 'dart:convert';
import 'dart:typed_data';

import 'package:agc_flutter/models/inav/inav_geo_layer.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _bytes(String s) => Uint8List.fromList(utf8.encode(s));

void main() {
  group('KML', () {
    const kml = '''<?xml version="1.0" encoding="UTF-8"?>
<kml xmlns="http://www.opengis.net/kml/2.2">
  <Document>
    <Placemark>
      <name>A</name>
      <Point><coordinates>116.4074,39.9042,0</coordinates></Point>
    </Placemark>
    <Placemark>
      <LineString>
        <coordinates>
          116.40,39.90,0 116.41,39.91,0 116.42,39.92,0
        </coordinates>
      </LineString>
    </Placemark>
    <Placemark>
      <Polygon>
        <outerBoundaryIs>
          <LinearRing>
            <coordinates>116.1,39.1 116.2,39.1 116.2,39.2 116.1,39.1</coordinates>
          </LinearRing>
        </outerBoundaryIs>
      </Polygon>
    </Placemark>
  </Document>
</kml>''';

    test('点/线/多边形都能解析', () {
      final features = InavGeoParser.parseFile('a.kml', _bytes(kml));
      expect(features.length, 3);
      expect(
          features.where((f) => f.geometry == InavGeoGeometry.point).length, 1);
      expect(
          features.where((f) => f.geometry == InavGeoGeometry.line).length, 1);
      expect(features.where((f) => f.geometry == InavGeoGeometry.polygon).length,
          1);

      final point =
          features.firstWhere((f) => f.geometry == InavGeoGeometry.point);
      expect(point.points.single.latitude, closeTo(39.9042, 1e-6));
      expect(point.points.single.longitude, closeTo(116.4074, 1e-6));

      final line = features.firstWhere((f) => f.geometry == InavGeoGeometry.line);
      expect(line.points.length, 3);
      expect(line.points[2].longitude, closeTo(116.42, 1e-6));
    });

    test('无几何时抛解析异常', () {
      expect(
        () => InavGeoParser.parseFile('empty.kml',
            _bytes('<kml><Document></Document></kml>')),
        throwsA(isA<InavGeoParseException>()),
      );
    });
  });

  group('GPX', () {
    const gpx = '''<?xml version="1.0"?>
<gpx version="1.1">
  <wpt lat="39.90" lon="116.40"></wpt>
  <trk><trkseg>
    <trkpt lat="39.90" lon="116.40"></trkpt>
    <trkpt lat="39.91" lon="116.41"></trkpt>
  </trkseg></trk>
</gpx>''';

    test('wpt 成点、trkseg 成线', () {
      final features = InavGeoParser.parseFile('a.gpx', _bytes(gpx));
      final line = features.firstWhere((f) => f.geometry == InavGeoGeometry.line);
      expect(line.points.length, 2);
      final point =
          features.firstWhere((f) => f.geometry == InavGeoGeometry.point);
      expect(point.points.single.latitude, closeTo(39.90, 1e-6));
    });
  });

  group('GeoJSON', () {
    test('FeatureCollection 混合几何', () {
      const json = '''{"type":"FeatureCollection","features":[
        {"type":"Feature","geometry":{"type":"Point","coordinates":[116.4,39.9]}},
        {"type":"Feature","geometry":{"type":"LineString","coordinates":[[116.4,39.9],[116.5,39.95]]}},
        {"type":"Feature","geometry":{"type":"Polygon","coordinates":[[[116.1,39.1],[116.2,39.1],[116.2,39.2],[116.1,39.1]]]}}
      ]}''';
      final features = InavGeoParser.parseFile('a.geojson', _bytes(json));
      expect(features.length, 3);
      final polygon =
          features.firstWhere((f) => f.geometry == InavGeoGeometry.polygon);
      expect(polygon.points.length, 4);
    });

    test('MultiLineString 拆成多条线', () {
      const json = '''{"type":"MultiLineString","coordinates":[
        [[116.4,39.9],[116.5,39.9]],
        [[116.4,40.0],[116.5,40.0]]
      ]}''';
      final features = InavGeoParser.parseFile('a.json', _bytes(json));
      expect(features.length, 2);
      expect(features.every((f) => f.geometry == InavGeoGeometry.line), isTrue);
    });
  });

  group('IGC', () {
    test('B 记录拼成航迹', () {
      const igc = 'AXXXRHFlight\n'
          'B0948265304955N01149226EA0083700878\n'
          'B0948365304960N01149230EA0083700880\n';
      final features = InavGeoParser.parseFile('a.igc', _bytes(igc));
      expect(features.single.geometry, InavGeoGeometry.line);
      final pts = features.single.points;
      expect(pts.length, 2);
      // 53°04.955' = 53 + 4/60 + 955/60000
      expect(pts.first.latitude, closeTo(53.0825833, 1e-5));
      // 011°49.226' = 11 + 49/60 + 226/60000
      expect(pts.first.longitude, closeTo(11.8204333, 1e-5));
    });
  });

  group('序列化往返', () {
    test('toJson → fromJson 保持几何与可见性', () {
      const kml = '<kml><Placemark><LineString><coordinates>'
          '116.40,39.90 116.41,39.91</coordinates></LineString></Placemark></kml>';
      final features = InavGeoParser.parseFile('轨迹 1.kml', _bytes(kml));
      final layer =
          InavGeoLayer(name: '轨迹 1.kml', features: features, visible: false);
      final restored = InavGeoLayer.fromJson(layer.toJson());
      expect(restored, isNotNull);
      expect(restored!.name, '轨迹 1.kml');
      expect(restored.visible, isFalse);
      expect(restored.features.single.geometry, InavGeoGeometry.line);
      expect(restored.features.single.points.length, 2);
    });

    test('center 取几何包围盒中心', () {
      const json = '''{"type":"LineString","coordinates":[
        [116.0,39.0],[116.4,39.4]]}''';
      final features = InavGeoParser.parseFile('a.geojson', _bytes(json));
      final layer = InavGeoLayer(name: 'a', features: features);
      expect(layer.center!.latitude, closeTo(39.2, 1e-6));
      expect(layer.center!.longitude, closeTo(116.2, 1e-6));
    });
  });

  test('不支持的扩展名抛解析异常', () {
    expect(
      () => InavGeoParser.parseFile('a.dxf', _bytes('x')),
      throwsA(isA<InavGeoParseException>()),
    );
  });
}
