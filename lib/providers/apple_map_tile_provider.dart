import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';

import '../utils/map_tile_image_codec.dart';

/// 用系统 MapKit 把 Apple 地图画成瓦片，铺进现有的 flutter_map。
class AppleMapKitTileProvider extends TileProvider {
  AppleMapKitTileProvider({required this.satellite});

  final bool satellite;

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    return AppleMapKitTileImage(
      z: coordinates.z,
      x: coordinates.x,
      y: coordinates.y,
      satellite: satellite,
    );
  }
}

class AppleMapKitTileImage extends ImageProvider<AppleMapKitTileImage> {
  AppleMapKitTileImage({
    required this.z,
    required this.x,
    required this.y,
    required this.satellite,
  });

  static const _channel = MethodChannel('com.agc.groundcontrol/apple_map_tiles');
  static final LinkedHashMap<String, Uint8List> _memory =
      LinkedHashMap<String, Uint8List>();
  static const int _memoryLimit = 240;

  final int z;
  final int x;
  final int y;
  final bool satellite;

  String get _key => '$z/$x/$y/${satellite ? 'sat' : 'std'}';

  @override
  Future<AppleMapKitTileImage> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture<AppleMapKitTileImage>(this);
  }

  @override
  ImageStreamCompleter loadImage(
    AppleMapKitTileImage key,
    ImageDecoderCallback decode,
  ) {
    return OneFrameImageStreamCompleter(_loadFrame(key));
  }

  Future<ImageInfo> _loadFrame(AppleMapKitTileImage key) async {
    final bytes = await _bytesFor(key);
    final codec = await decodeMapTileCodec(bytes);
    try {
      final frame = await codec.getNextFrame();
      final image = frame.image.clone();
      frame.image.dispose();
      return ImageInfo(image: image, scale: 1);
    } finally {
      codec.dispose();
    }
  }

  static Future<Uint8List> _bytesFor(AppleMapKitTileImage key) async {
    final cached = _memory.remove(key._key);
    if (cached != null) {
      _memory[key._key] = cached;
      return cached;
    }
    final raw = await _channel.invokeMethod<Uint8List>('snapshotTile', {
      'z': key.z,
      'x': key.x,
      'y': key.y,
      'satellite': key.satellite,
    });
    if (raw == null || raw.isEmpty) {
      throw StateError('Apple 地图瓦片为空 ${key._key}');
    }
    _memory[key._key] = raw;
    while (_memory.length > _memoryLimit) {
      _memory.remove(_memory.keys.first);
    }
    return raw;
  }

  @override
  bool operator ==(Object other) {
    return other is AppleMapKitTileImage &&
        other.z == z &&
        other.x == x &&
        other.y == y &&
        other.satellite == satellite;
  }

  @override
  int get hashCode => Object.hash(z, x, y, satellite);
}
