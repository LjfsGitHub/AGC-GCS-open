import 'dart:typed_data';
import 'dart:ui' as ui;

import 'map_tile_payload_limits.dart';

/// Creates a bounded codec without exposing the native descriptor lifecycle.
///
/// The convenience API owns the encoded buffer until the codec has taken its
/// reference. This avoids disposing an [ui.ImageDescriptor] while the engine's
/// IO worker can still be using it.
Future<ui.Codec> decodeMapTileCodec(
  Uint8List data, {
  int targetWidth = 256,
  int targetHeight = 256,
}) {
  if (!MapTilePayloadLimits.isValidByteLength(data.length)) {
    throw const FormatException('map tile payload exceeds safety limit');
  }

  final width = targetWidth.clamp(1, 512).toInt();
  final height = targetHeight.clamp(1, 512).toInt();
  return ui.instantiateImageCodec(
    data,
    targetWidth: width,
    targetHeight: height,
    allowUpscaling: false,
  );
}
