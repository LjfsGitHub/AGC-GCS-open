import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:agc_flutter/utils/map_tile_image_codec.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('decodes tiles through the bounded native codec path', () async {
    final bytes = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
    );

    final codec = await decodeMapTileCodec(Uint8List.fromList(bytes));
    final frame = await codec.getNextFrame();

    expect(frame.image.width, 1);
    expect(frame.image.height, 1);
    frame.image.dispose();
    codec.dispose();
  });
}
