import 'dart:typed_data';

import '../rtk_models.dart';

abstract class RtkCorrectionSource {
  Stream<Uint8List> get stream;
  bool get isRunning;

  Future<void> start(RtkSourceConfig config);
  Future<void> stop();

  Future<void> write(Uint8List data) async {
    throw UnsupportedError('Current RTK source does not support write');
  }

  void updateGgaPosition(double lat, double lon, double alt) {}
}
