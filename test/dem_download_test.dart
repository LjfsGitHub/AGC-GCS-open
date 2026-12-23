// 地形下载文件正确性测试（默认离线，不访问 download.example.com）
//
// 默认：用临时目录中的最小合法 GeoTIFF 走 DemDownloadService 的本地目录分支，
//       完整覆盖 requestRegion -> downloadDemRegion -> GeoTIFF 解析，无外网依赖。
//
// 外网集成（需真实服务器 + 完整 DEM 数据）:
//   DEM_INTEGRATION=1 flutter test test/dem_download_test.dart --name "集成"
//
// 校验指定的本地 DEM 文件（不下载）:
//   DEM_FILE_PATH="C:\path\to\中国陆地区域.tif" flutter test test/dem_download_test.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:agc_flutter/services/dem_download_service.dart';
import 'package:agc_flutter/services/geotiff_parser.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

/// 测试用：用系统临时目录替代 path_provider，使 downloadDemRegion 在单元测试中可写文件。
class _TestPathProvider extends PathProviderPlatform {
  _TestPathProvider([this._path]);
  final String? _path;

  @override
  Future<String?> getTemporaryPath() async {
    if (_path != null) return _path;
    final dir = await Directory.systemTemp.createTemp('dem_download_test');
    return dir.path;
  }
}

const _bounds = DemBounds(
  minLat: 30.0,
  maxLat: 31.0,
  minLon: 114.0,
  maxLon: 115.0,
);

final bool _networkIntegrationEnabled =
    Platform.environment['DEM_INTEGRATION'] == '1';

/// 构造 4x4、uint16、单 strip 的最小合法 GeoTIFF。
/// ModelPixelScale=0.25°/px、ModelTiePoint=(114,31)，因此解析出的边界正好是
/// lat[30,31] / lon[114,115]，与 [_bounds] 一致。
Uint8List _buildTinyGeoTiff() {
  const width = 4;
  const height = 4;
  const pixelBytes = width * height * 2;
  const ifdOffset = 8;
  const entryCount = 9;
  const scaleOffset = ifdOffset + 2 + entryCount * 12 + 4; // 122
  const tiePointOffset = scaleOffset + 3 * 8; // 146
  const pixelsOffset = tiePointOffset + 6 * 8; // 194

  final bytes = Uint8List(pixelsOffset + pixelBytes);
  final data = ByteData.sublistView(bytes);

  // TIFF header: little endian, magic 42, first IFD at 8.
  bytes[0] = 0x49; // 'I'
  bytes[1] = 0x49; // 'I'
  data.setUint16(2, 42, Endian.little);
  data.setUint32(4, ifdOffset, Endian.little);
  data.setUint16(ifdOffset, entryCount, Endian.little);

  // IFD entries，按 tag 升序：tag / type / count / value-or-offset。
  const entries = <List<int>>[
    [256, 4, 1, width], // ImageWidth
    [257, 4, 1, height], // ImageLength
    [258, 3, 1, 16], // BitsPerSample
    [273, 4, 1, pixelsOffset], // StripOffsets
    [278, 4, 1, height], // RowsPerStrip
    [279, 4, 1, pixelBytes], // StripByteCounts
    [339, 3, 1, 1], // SampleFormat = uint
    [33550, 12, 3, scaleOffset], // ModelPixelScale
    [33922, 12, 6, tiePointOffset], // ModelTiePoint
  ];
  var cursor = ifdOffset + 2;
  for (final e in entries) {
    data.setUint16(cursor, e[0], Endian.little);
    data.setUint16(cursor + 2, e[1], Endian.little);
    data.setUint32(cursor + 4, e[2], Endian.little);
    data.setUint32(cursor + 8, e[3], Endian.little);
    cursor += 12;
  }
  data.setUint32(cursor, 0, Endian.little); // 无下一个 IFD

  data.setFloat64(scaleOffset, 0.25, Endian.little);
  data.setFloat64(scaleOffset + 8, 0.25, Endian.little);
  data.setFloat64(scaleOffset + 16, 0.0, Endian.little);

  const tiePoint = <double>[0.0, 0.0, 0.0, 114.0, 31.0, 0.0];
  for (var i = 0; i < tiePoint.length; i++) {
    data.setFloat64(tiePointOffset + i * 8, tiePoint[i], Endian.little);
  }

  for (var i = 0; i < width * height; i++) {
    data.setUint16(pixelsOffset + i * 2, 100 + i * 5, Endian.little);
  }
  return bytes;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late PathProviderPlatform savedPathProvider;
  late String? savedLocalDemDir;
  late Directory fixtureDir;
  late File fixtureFile;
  late Directory appTempDir;
  final tempDirs = <Directory>[];

  Future<Directory> newTemp(String prefix) async {
    final dir = await Directory.systemTemp.createTemp(prefix);
    tempDirs.add(dir);
    return dir;
  }

  setUp(() async {
    savedPathProvider = PathProviderPlatform.instance;
    savedLocalDemDir = DemDownloadService.localDemDir;

    fixtureDir = await newTemp('dem_fixture');
    fixtureFile = File('${fixtureDir.path}${Platform.pathSeparator}fixture.tif');
    await fixtureFile.writeAsBytes(_buildTinyGeoTiff(), flush: true);

    // 注入本地 DEM 来源与可写临时目录，两个下载用例都无需联网。
    DemDownloadService.localDemDir = fixtureDir.path;
    appTempDir = await newTemp('dem_app');
    PathProviderPlatform.instance = _TestPathProvider(appTempDir.path);
  });

  tearDown(() async {
    DemDownloadService.localDemDir = savedLocalDemDir;
    PathProviderPlatform.instance = savedPathProvider;
    for (final dir in tempDirs) {
      try {
        await dir.delete(recursive: true);
      } catch (_) {
        // Windows 上文件句柄可能尚未释放，忽略清理失败。
      }
    }
    tempDirs.clear();
  });

  group('地形下载与文件校验（离线）', () {
    test('本地 DEM 目录优先：requestRegion 返回 file:// 且文件非空', () async {
      final response = await DemDownloadService().requestRegion(bounds: _bounds);
      expect(response.url, startsWith('file://'));
      final localFile = File(response.url.substring(7));
      expect(await localFile.exists(), isTrue);
      expect(await localFile.length(), greaterThan(0));
      expect(await localFile.length(), (await fixtureFile.length()));
    });

    test('downloadDemRegion 执行下载后校验文件是否正常下载成功', () async {
      final service = DemDownloadService();
      final progress = <double>[];
      final savePath = await service.downloadDemRegion(
        bounds: _bounds,
        onProgress: progress.add,
      );

      expect(savePath, isNotEmpty, reason: '下载应返回保存路径');
      final file = File(savePath);
      expect(await file.exists(), isTrue, reason: '下载后文件应存在');
      final size = await file.length();
      expect(size, greaterThan(0), reason: '下载文件不应为空');
      expect(size, await fixtureFile.length(), reason: '本地复制应逐字节一致');
      expect(progress, isNotEmpty);
      expect(progress.last, 1.0, reason: '本地复制完成应上报 100%');

      final parser = GeoTIFFParser(file);
      await parser.load();

      expect(parser.width, 4);
      expect(parser.height, 4);
      expect(parser.minLat, closeTo(30.0, 1e-9));
      expect(parser.maxLat, closeTo(31.0, 1e-9));
      expect(parser.minLon, closeTo(114.0, 1e-9));
      expect(parser.maxLon, closeTo(115.0, 1e-9));
      expect(parser.minLat, lessThan(parser.maxLat));
      expect(parser.minLon, lessThan(parser.maxLon));
      expect(parser.minLat, inInclusiveRange(-90.0, 90.0));
      expect(parser.maxLat, inInclusiveRange(-90.0, 90.0));
      expect(parser.minLon, inInclusiveRange(-180.0, 180.0));
      expect(parser.maxLon, inInclusiveRange(-180.0, 180.0));

      final centerLat = (parser.minLat + parser.maxLat) / 2;
      final centerLon = (parser.minLon + parser.maxLon) / 2;
      final elevation = parser.getElevation(centerLat, centerLon);
      expect(elevation.isFinite, isTrue);
      expect(elevation, greaterThan(0), reason: '合成 DEM 的高程应为有效正值');
      expect(elevation, lessThan(100000));
    });

    test('同一来源下载两次，文件应完全相同', () async {
      final dirApp = await newTemp('dem_app_2');
      final dirScript = await newTemp('dem_script');
      final service = DemDownloadService();

      PathProviderPlatform.instance = _TestPathProvider(dirApp.path);
      final pathApp = await service.downloadDemRegion(
        bounds: _bounds,
        onProgress: (_) {},
      );
      PathProviderPlatform.instance = _TestPathProvider(dirScript.path);
      final pathScript = await service.downloadDemRegion(
        bounds: _bounds,
        onProgress: (_) {},
      );

      final fileApp = File(pathApp);
      final fileScript = File(pathScript);
      expect(await fileApp.exists(), isTrue);
      expect(await fileScript.exists(), isTrue);

      final bytesApp = await fileApp.readAsBytes();
      final bytesScript = await fileScript.readAsBytes();
      expect(bytesApp.length, bytesScript.length, reason: '两次下载文件大小应一致');
      expect(bytesApp, bytesScript, reason: '两次下载文件内容应逐字节一致');
      expect(bytesApp.length, await fixtureFile.length());
    });

    test('校验本地 DEM 文件（可用 DEM_FILE_PATH 指定真实文件）', () async {
      final path = Platform.environment['DEM_FILE_PATH'];
      final file = path == null || path.isEmpty ? fixtureFile : File(path);
      expect(await file.exists(), isTrue, reason: '文件不存在: ${file.path}');
      expect(await file.length(), greaterThan(0));

      final parser = GeoTIFFParser(file);
      await parser.load();
      expect(parser.width, greaterThan(0));
      expect(parser.height, greaterThan(0));
      expect(parser.minLat, lessThan(parser.maxLat));
      expect(parser.minLon, lessThan(parser.maxLon));

      final centerLat = (parser.minLat + parser.maxLat) / 2;
      final centerLon = (parser.minLon + parser.maxLon) / 2;
      expect(parser.getElevation(centerLat, centerLon).isFinite, isTrue);
    });
  });

  group('外网集成（默认跳过）', () {
    test(
      '集成: listDemFiles 应返回至少一个 .tif 链接',
      () async {
        final list = await DemDownloadService().listDemFiles();
        expect(list, isNotEmpty);
        for (final url in list) {
          expect(url.toLowerCase(), contains('.tif'));
          expect(url.toLowerCase(), isNot(contains('.tif.ovr')));
          expect(url.toLowerCase(), isNot(contains('.tif.vat')));
        }
      },
      skip: _networkIntegrationEnabled
          ? false
          : '需外网与真实 DEM 目录：设置 DEM_INTEGRATION=1 后运行',
    );
  });
}
