import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/foundation.dart';

/// GeoTIFF 解析器
/// 轻量级实现，只读取需要的高程数据，避免依赖冲突。
///
/// 坐标系约定：假定 [ModelTiePoint] + [ModelPixelScale] 为地理坐标（WGS84），
/// 即 scale 单位为度/像素。若 tif 为投影坐标（单位米），解析出的边界会超出
/// [-90,90]/[-180,180]，此时会回退为默认中国边界；如需支持投影坐标，需在
/// 解析或采样时增加投影反算（如 Proj 或等效）。
class GeoTIFFParser {
  final File _file;
  Uint8List? _data;
  int _width = 0;
  int _height = 0;
  double _minLat = 0.0;
  double _maxLat = 0.0;
  double _minLon = 0.0;
  double _maxLon = 0.0;
  int _bitsPerSample = 16;
  bool _isSigned = false;

  /// SampleFormat(339): 1=uint, 2=int, 3=float
  int _sampleFormat = 1;
  double _scale = 1.0;
  double _offset = 0.0;
  double _noDataValue = -9999.0;

  /// 与 TerrainProcessor._normalizeElevationGrid 一致的 NoData 候选值，用于统一过滤
  static const List<double> noDataCandidates = [
    32768.0,
    65535.0,
    65534.0,
    -9999.0,
    32767.0,
    2147483647.0,
  ];
  List<double>? _modelPixelScale;
  List<double>? _modelTiePoint;
  List<double>? _modelTransformation;

  /// Strip 存储：StripOffsets(273), RowsPerStrip(278), StripByteCounts(279)
  List<int>? _stripOffsets;
  int _rowsPerStrip = 0;
  List<int>? _stripByteCounts;

  /// Tile 存储：TileWidth(322), TileLength(323), TileOffsets(324)
  int _tileWidth = 0;
  int _tileLength = 0;
  List<int>? _tileOffsets;
  bool _littleEndian = true;

  GeoTIFFParser(this._file);

  /// 从文件读取GeoTIFF
  Future<void> load() async {
    try {
      debugPrint('📖 [GeoTIFFParser] 开始读取文件: ${_file.path}');
      _data = await _file.readAsBytes();
      debugPrint(
          '   📊 文件大小: ${(_data!.length / 1024 / 1024).toStringAsFixed(2)} MB');

      await _parseTIFF();
      await _parseGeoTIFF();

      debugPrint('✅ [GeoTIFFParser] 解析完成');
      debugPrint('   尺寸: ${_width}x$_height');
      debugPrint('   边界: lat[$_minLat, $_maxLat], lon[$_minLon, $_maxLon]');
    } catch (e, stackTrace) {
      debugPrint('❌ [GeoTIFFParser] 解析失败: $e');
      debugPrint('堆栈跟踪: $stackTrace');
      rethrow;
    }
  }

  /// 解析TIFF结构
  Future<void> _parseTIFF() async {
    if (_data == null || _data!.length < 8) {
      throw Exception('文件太小，不是有效的TIFF文件');
    }

    final reader = _ByteReader(_data!);

    // 读取字节序（0x4949 = Intel, 0x4D4D = Motorola）
    final byteOrder = reader.readUint16();
    _littleEndian = byteOrder == 0x4949;
    reader.setByteOrder(_littleEndian);

    debugPrint('   🔤 字节序: ${_littleEndian ? "小端" : "大端"}');

    // 读取TIFF标识（42）
    final tiffId = reader.readUint16();
    if (tiffId != 42) {
      throw Exception('不是有效的TIFF文件 (TIFF ID: $tiffId)');
    }

    debugPrint('   ✅ TIFF标识验证通过');

    // 读取第一个IFD偏移
    int ifdOffset = reader.readUint32();
    debugPrint('   📍 第一个IFD偏移: $ifdOffset');

    if (ifdOffset == 0 || ifdOffset >= _data!.length) {
      throw Exception('IFD偏移无效: $ifdOffset (文件大小: ${_data!.length})');
    }

    // 解析IFD（Image File Directory）
    int ifdIndex = 0;
    while (ifdOffset != 0 && ifdOffset < _data!.length && ifdIndex < 10) {
      reader.seek(ifdOffset);

      if (reader.position + 2 > _data!.length) {
        debugPrint('   ⚠️ IFD位置超出文件范围');
        break;
      }

      final entryCount = reader.readUint16();
      debugPrint('   📋 IFD #$ifdIndex: $entryCount 个条目');

      if (entryCount == 0 || entryCount > 1000) {
        debugPrint('   ⚠️ 条目数量异常: $entryCount');
        break;
      }

      for (int i = 0; i < entryCount; i++) {
        if (reader.position + 12 > _data!.length) {
          debugPrint('   ⚠️ 条目位置超出文件范围');
          break;
        }

        final tag = reader.readUint16();
        final type = reader.readUint16();
        final count = reader.readUint32();

        // 读取值或偏移（4字节）
        int valueOrOffset = reader.readUint32();

        // 处理重要的标签
        try {
          switch (tag) {
            case 256: // ImageWidth
              _width =
                  _readTagValue(reader, type, count, valueOrOffset, ifdOffset);
              debugPrint(
                  '   📏 ImageWidth: $_width (type: $type, count: $count)');
              break;
            case 257: // ImageLength
              _height =
                  _readTagValue(reader, type, count, valueOrOffset, ifdOffset);
              debugPrint(
                  '   📏 ImageLength: $_height (type: $type, count: $count)');
              break;
            case 258: // BitsPerSample
              if (count == 1 && type == 3) {
                // SHORT类型，值在valueOrOffset中
                _bitsPerSample = valueOrOffset;
              } else {
                // 值存储在偏移位置
                final oldPos = reader.position;
                if (valueOrOffset < _data!.length) {
                  reader.seek(valueOrOffset);
                  _bitsPerSample = reader.readUint16();
                  reader.seek(oldPos);
                }
              }
              debugPrint('   🔢 BitsPerSample: $_bitsPerSample');
              break;
            case 339: // SampleFormat (1=uint, 2=int, 3=float)
              _sampleFormat =
                  _readTagValue(reader, type, count, valueOrOffset, ifdOffset);
              if (_sampleFormat == 2) _isSigned = true;
              if (_sampleFormat == 3) debugPrint('   📐 SampleFormat: Float');
              break;
            case 42113: // GDAL_NODATA
              _noDataValue = _readNoDataTag(reader, type, count, valueOrOffset);
              debugPrint('   📐 GDAL_NODATA: $_noDataValue');
              break;
            case 273: // StripOffsets
              _stripOffsets =
                  _readOffsetOrCountArray(reader, type, count, valueOrOffset);
              if (_stripOffsets != null)
                debugPrint('   📍 StripOffsets: ${_stripOffsets!.length} 个');
              break;
            case 278: // RowsPerStrip
              _rowsPerStrip =
                  _readTagValue(reader, type, count, valueOrOffset, ifdOffset);
              if (_rowsPerStrip <= 0 && _height > 0) _rowsPerStrip = _height;
              debugPrint('   📏 RowsPerStrip: $_rowsPerStrip');
              break;
            case 279: // StripByteCounts
              _stripByteCounts =
                  _readOffsetOrCountArray(reader, type, count, valueOrOffset);
              break;
            case 322: // TileWidth
              _tileWidth =
                  _readTagValue(reader, type, count, valueOrOffset, ifdOffset);
              if (_tileWidth > 0) debugPrint('   📐 TileWidth: $_tileWidth');
              break;
            case 323: // TileLength
              _tileLength =
                  _readTagValue(reader, type, count, valueOrOffset, ifdOffset);
              if (_tileLength > 0) debugPrint('   📐 TileLength: $_tileLength');
              break;
            case 324: // TileOffsets
              _tileOffsets =
                  _readOffsetOrCountArray(reader, type, count, valueOrOffset);
              if (_tileOffsets != null)
                debugPrint('   📍 TileOffsets: ${_tileOffsets!.length} 个');
              break;
            case 33550: // ModelPixelScaleTag (ScaleX, ScaleY, ScaleZ)
              if (type == 12 &&
                  count == 3 &&
                  valueOrOffset < _data!.length &&
                  valueOrOffset + 24 <= _data!.length) {
                final nextPos = reader.position;
                reader.seek(valueOrOffset);
                _modelPixelScale = [
                  reader.readFloat64(),
                  reader.readFloat64(),
                  reader.readFloat64(),
                ];
                reader.seek(nextPos);
                debugPrint('   📐 ModelPixelScale: $_modelPixelScale');
              }
              break;
            case 33922: // ModelTiePointTag (I, J, K, X, Y, Z)
              if (type == 12 &&
                  count >= 6 &&
                  valueOrOffset < _data!.length &&
                  valueOrOffset + 48 <= _data!.length) {
                final nextPos = reader.position;
                reader.seek(valueOrOffset);
                _modelTiePoint = [
                  reader.readFloat64(),
                  reader.readFloat64(),
                  reader.readFloat64(),
                  reader.readFloat64(),
                  reader.readFloat64(),
                  reader.readFloat64(),
                ];
                reader.seek(nextPos);
                debugPrint('   📐 ModelTiePoint: $_modelTiePoint');
              }
              break;
            case 34735: // GeoKeyDirectoryTag
              break;
          }
        } catch (e) {
          debugPrint('   ⚠️ 读取标签 $tag 失败: $e');
          // 继续处理下一个标签
        }
      }

      // 读取下一个IFD偏移
      if (reader.position + 4 <= _data!.length) {
        ifdOffset = reader.readUint32();
        ifdIndex++;
      } else {
        ifdOffset = 0;
      }
    }

    if (_width == 0 || _height == 0) {
      debugPrint('   ❌ 无法读取图像尺寸 (width: $_width, height: $_height)');
      debugPrint('   💡 尝试使用文件大小估算...');

      // 如果无法读取，尝试根据文件大小估算（假设16位整数）
      if (_data!.length > 1000000) {
        // 大于1MB
        final estimatedPixels = _data!.length ~/ 2; // 16位 = 2字节
        final estimatedSize = math.sqrt(estimatedPixels).round();
        _width = estimatedSize;
        _height = estimatedSize;
        debugPrint('   📊 估算尺寸: ${_width}x$_height');
      } else {
        throw Exception('无法读取图像尺寸 (width: $_width, height: $_height)');
      }
    }
  }

  /// 解析GeoTIFF标签，根据 ModelTiePoint + ModelPixelScale 计算地理边界
  Future<void> _parseGeoTIFF() async {
    if (_modelPixelScale == null ||
        _modelPixelScale!.length < 2 ||
        _modelTiePoint == null ||
        _modelTiePoint!.length < 6 ||
        _width <= 0 ||
        _height <= 0) {
      _applyDefaultBounds();
      return;
    }
    final scaleX = _modelPixelScale![0];
    final scaleY = _modelPixelScale![1];
    final tieX = _modelTiePoint![3];
    final tieY = _modelTiePoint![4];
    _minLon = tieX;
    _maxLon = tieX + _width * scaleX;
    _maxLat = tieY;
    _minLat = tieY - _height * scaleY;
    if (_minLat >= -90 && _maxLat <= 90 && _minLon >= -180 && _maxLon <= 180) {
      debugPrint(
          '   ✅ 从 ModelTiePoint+ModelPixelScale 解析边界: lat[$_minLat, $_maxLat], lon[$_minLon, $_maxLon]');
    } else {
      debugPrint('   ⚠️ 解析出的边界似为投影坐标，使用默认地理边界');
      _applyDefaultBounds();
    }
  }

  void _applyDefaultBounds() {
    _minLat = 18.0;
    _maxLat = 54.0;
    _minLon = 73.0;
    _maxLon = 135.0;
    debugPrint('   ⚠️ GeoTIFF 使用默认边界（中国范围）');
  }

  /// 读取标签值
  int _readTagValue(_ByteReader reader, int type, int count, int valueOrOffset,
      int ifdOffset) {
    final oldPos = reader.position;
    int value = 0;

    // 计算值占用的字节数
    int bytesPerValue = 0;
    switch (type) {
      case 1: // BYTE
        bytesPerValue = 1;
        break;
      case 3: // SHORT
        bytesPerValue = 2;
        break;
      case 4: // LONG
        bytesPerValue = 4;
        break;
      default:
        bytesPerValue = 4; // 默认
    }

    final totalBytes = count * bytesPerValue;

    try {
      if (totalBytes <= 4) {
        // 值直接存储在valueOrOffset中（对于SHORT和LONG类型）
        if (type == 3) {
          // SHORT
          value = valueOrOffset & 0xFFFF;
        } else if (type == 4) {
          // LONG
          value = valueOrOffset;
        } else if (type == 1) {
          // BYTE
          value = valueOrOffset & 0xFF;
        } else {
          value = valueOrOffset;
        }
      } else {
        // 值存储在偏移位置
        if (valueOrOffset < _data!.length &&
            valueOrOffset + totalBytes <= _data!.length) {
          reader.seek(valueOrOffset);
          switch (type) {
            case 1: // BYTE
              value = reader.readUint8();
              break;
            case 3: // SHORT
              value = reader.readUint16();
              break;
            case 4: // LONG
              value = reader.readUint32();
              break;
            default:
              value = 0;
          }
        } else {
          debugPrint('   ⚠️ 偏移超出范围: $valueOrOffset (文件大小: ${_data!.length})');
        }
      }
    } catch (e) {
      debugPrint('   ⚠️ 读取标签值失败: $e');
      value = 0;
    } finally {
      reader.seek(oldPos);
    }

    return value;
  }

  /// 读取 GDAL_NODATA(42113)：支持 ASCII 字符串或 DOUBLE
  double _readNoDataTag(
      _ByteReader reader, int type, int count, int valueOrOffset) {
    try {
      if (type == 2 && valueOrOffset < _data!.length) {
        // ASCII：最多读 64 字节找数字
        final end = math.min(valueOrOffset + 64, _data!.length);
        final bytes = _data!.sublist(valueOrOffset, end);
        final s = String.fromCharCodes(bytes).split('\x00').first.trim();
        final v = double.tryParse(s);
        if (v != null) return v;
      }
      if (type == 12 && count >= 1 && valueOrOffset + 8 <= _data!.length) {
        reader.seek(valueOrOffset);
        return reader.readFloat64();
      }
    } catch (_) {}
    return _noDataValue;
  }

  /// 读取 StripOffsets/TileOffsets/StripByteCounts 等数组（SHORT 或 LONG）
  List<int>? _readOffsetOrCountArray(
      _ByteReader reader, int type, int count, int valueOrOffset) {
    if (count <= 0) return null;
    final list = <int>[];
    final bytesPerValue = (type == 3) ? 2 : 4;
    final totalBytes = count * bytesPerValue;
    try {
      if (totalBytes <= 4) {
        if (type == 3) {
          list.add(valueOrOffset & 0xFFFF);
          if (count > 1) list.add((valueOrOffset >> 16) & 0xFFFF);
        } else {
          list.add(valueOrOffset);
        }
      } else {
        if (valueOrOffset < 0 || valueOrOffset + totalBytes > _data!.length)
          return null;
        reader.seek(valueOrOffset);
        for (int i = 0; i < count; i++) {
          if (type == 3) {
            list.add(reader.readUint16());
          } else {
            list.add(reader.readUint32());
          }
        }
      }
      return list.isEmpty ? null : list;
    } catch (_) {
      return null;
    }
  }

  /// 获取指定位置的高程值
  /// 注意：这是一个简化实现，实际GeoTIFF文件可能需要更复杂的解析
  double getElevation(double lat, double lon) {
    if (_data == null || _width == 0 || _height == 0) {
      return 0.0;
    }

    // 将地理坐标转换为像素坐标
    // 兼容两种 GeoTIFF：行 0 在北（tieY=maxLat）或行 0 在南，用 lat 线性插值到 [0, height-1]
    final lonRatio = (lon - _minLon) / (_maxLon - _minLon);
    final latRatio = (_maxLat - _minLat).abs() > 1e-10
        ? (lat - _minLat) / (_maxLat - _minLat)
        : 0.0;
    final pixelYFromSouth =
        (latRatio * (_height - 1)).clamp(0.0, (_height - 1).toDouble());
    final pixelY = pixelYFromSouth.round().clamp(0, _height - 1);

    final pixelX = (lonRatio * (_width - 1)).round().clamp(0, _width - 1);

    // 使用双线性插值获取更准确的高程值
    final x = lonRatio * (_width - 1);
    final y = pixelYFromSouth;

    final x1 = x.floor().clamp(0, _width - 1);
    final x2 = (x1 + 1).clamp(0, _width - 1);
    final y1 = y.floor().clamp(0, _height - 1);
    final y2 = (y1 + 1).clamp(0, _height - 1);

    final fx = x - x1;
    final fy = y - y1;

    // 读取四个角点的高程值
    final z11 = _readPixelValue(x1, y1);
    final z12 = _readPixelValue(x2, y1);
    final z21 = _readPixelValue(x1, y2);
    final z22 = _readPixelValue(x2, y2);

    // 双线性插值
    final z1 = z11 * (1 - fx) + z12 * fx;
    final z2 = z21 * (1 - fx) + z22 * fx;
    final result = z1 * (1 - fy) + z2 * fy;

    return result;
  }

  /// 根据 Strip 或 Tile 标签计算像素 (x,y) 的字节偏移；无标签时返回 null
  int? _getPixelByteOffset(int x, int y) {
    int bytesPerPixel = _bitsPerSample ~/ 8;
    if (bytesPerPixel == 0) bytesPerPixel = 2;
    // Tile 优先（若存在 TileOffsets）
    if (_tileOffsets != null &&
        _tileOffsets!.isNotEmpty &&
        _tileWidth > 0 &&
        _tileLength > 0) {
      final tileCols = (_width + _tileWidth - 1) ~/ _tileWidth;
      final col = x ~/ _tileWidth;
      final row = y ~/ _tileLength;
      final tileIndex = row * tileCols + col;
      if (tileIndex >= _tileOffsets!.length) return null;
      final base = _tileOffsets![tileIndex];
      final localX = x % _tileWidth;
      final localY = y % _tileLength;
      final inTileOffset = (localY * _tileWidth + localX) * bytesPerPixel;
      return base + inTileOffset;
    }
    // Strip
    if (_stripOffsets != null &&
        _stripOffsets!.isNotEmpty &&
        _rowsPerStrip > 0) {
      final stripIndex = y ~/ _rowsPerStrip;
      if (stripIndex >= _stripOffsets!.length) return null;
      final stripStart = _stripOffsets![stripIndex];
      final rowInStrip = y % _rowsPerStrip;
      final offsetInStrip = (rowInStrip * _width + x) * bytesPerPixel;
      return stripStart + offsetInStrip;
    }
    return null;
  }

  /// 读取指定像素位置的值（支持 Strip/Tile 与 16/32 位及 Float32）
  double _readPixelValue(int x, int y) {
    if (_data == null || x < 0 || x >= _width || y < 0 || y >= _height) {
      return 0.0;
    }
    try {
      int bytesPerPixel = _bitsPerSample ~/ 8;
      if (bytesPerPixel == 0) bytesPerPixel = 2;
      int? byteOffset = _getPixelByteOffset(x, y);
      if (byteOffset == null) {
        // 回退：无 Strip/Tile 时按“数据在文件末尾”的连续块估算
        final dataSize = _width * _height * bytesPerPixel;
        final dataOffset = _data!.length - dataSize;
        if (dataOffset < 0 || dataOffset >= _data!.length) return 0.0;
        byteOffset = dataOffset + (y * _width + x) * bytesPerPixel;
      }
      if (byteOffset < 0 || byteOffset + bytesPerPixel > _data!.length)
        return 0.0;
      final reader = _ByteReader(_data!);
      reader.seek(byteOffset);
      reader.setByteOrder(_littleEndian);
      double result;
      if (_sampleFormat == 3) {
        // Float32
        result = reader.readFloat32();
      } else {
        int elevation = 0;
        if (_bitsPerSample == 16) {
          elevation = _isSigned ? reader.readInt16() : reader.readUint16();
        } else if (_bitsPerSample == 32) {
          elevation = _isSigned ? reader.readInt32() : reader.readUint32();
        } else if (_bitsPerSample == 8) {
          elevation = reader.readUint8();
        } else {
          elevation = reader.readUint16();
        }
        result = (elevation * _scale) + _offset;
      }
      if ((result - _noDataValue).abs() < 0.001) return 0.0;
      if (noDataCandidates.any((nd) => (result - nd).abs() < 0.5)) return 0.0;
      return result;
    } catch (_) {
      return 0.0;
    }
  }

  /// 获取边界
  double get minLat => _minLat;
  double get maxLat => _maxLat;
  double get minLon => _minLon;
  double get maxLon => _maxLon;
  int get width => _width;
  int get height => _height;
}

/// 字节读取器
class _ByteReader {
  final Uint8List _data;
  int _position = 0;
  bool _littleEndian = true;

  _ByteReader(this._data);

  void setByteOrder(bool littleEndian) {
    _littleEndian = littleEndian;
  }

  void seek(int position) {
    _position = position;
  }

  int get position => _position;

  int readUint8() {
    if (_position >= _data.length) return 0;
    return _data[_position++];
  }

  int readUint16() {
    if (_position + 2 > _data.length) return 0;
    final b1 = _data[_position++];
    final b2 = _data[_position++];
    if (_littleEndian) {
      return (b2 << 8) | b1;
    } else {
      return (b1 << 8) | b2;
    }
  }

  int readInt16() {
    final value = readUint16();
    if (value > 32767) {
      return value - 65536;
    }
    return value;
  }

  int readUint32() {
    if (_position + 4 > _data.length) return 0;
    final b1 = _data[_position++];
    final b2 = _data[_position++];
    final b3 = _data[_position++];
    final b4 = _data[_position++];
    if (_littleEndian) {
      return (b4 << 24) | (b3 << 16) | (b2 << 8) | b1;
    } else {
      return (b1 << 24) | (b2 << 16) | (b3 << 8) | b4;
    }
  }

  int readInt32() {
    final value = readUint32();
    if (value > 2147483647) {
      return value - 4294967296;
    }
    return value;
  }

  double readFloat64() {
    if (_position + 8 > _data.length) return 0.0;
    final byteData = ByteData.sublistView(
      _data,
      _position,
      _position + 8,
    );
    _position += 8;
    return byteData.getFloat64(0, Endian.little);
  }

  double readFloat32() {
    if (_position + 4 > _data.length) return 0.0;
    final byteData = ByteData.sublistView(
      _data,
      _position,
      _position + 4,
    );
    _position += 4;
    return byteData.getFloat32(0, _littleEndian ? Endian.little : Endian.big);
  }
}
