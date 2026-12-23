import 'dart:async';
import 'dart:typed_data';

/// Shared limits for every map tile ingress path.
class MapTilePayloadLimits {
  const MapTilePayloadLimits._();

  static const int maxTileResponseBytes = 2 * 1024 * 1024;
  static const int maxTileDimension = 2048;

  static bool isValidByteLength(int length, {int maxBytes = maxTileResponseBytes}) {
    return length > 0 && length <= maxBytes;
  }

  /// Collects a response incrementally so an oversized body is never retained.
  static Future<Uint8List?> collectStream(
    Stream<List<int>> stream, {
    int maxBytes = maxTileResponseBytes,
  }) async {
    if (maxBytes <= 0) return null;

    final builder = BytesBuilder(copy: false);
    var length = 0;
    await for (final chunk in stream) {
      length += chunk.length;
      if (length > maxBytes) {
        return null;
      }
      builder.add(chunk);
    }

    final data = builder.takeBytes();
    return isValidByteLength(data.length, maxBytes: maxBytes) ? data : null;
  }
}
