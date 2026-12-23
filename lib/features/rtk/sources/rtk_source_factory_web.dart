import 'dart:typed_data';

import '../rtk_models.dart';
import 'rtk_correction_source.dart';

RtkCorrectionSource createRtkSource(RtkDataSourceType type) {
  return _UnsupportedSource(type.name);
}

List<String> listRtkSerialPorts() => const <String>[];

Future<List<String>> listRtkSerialPortsAsync() async => const <String>[];

class _UnsupportedSource extends RtkCorrectionSource {
  _UnsupportedSource(this.name);

  final String name;

  @override
  bool get isRunning => false;

  @override
  Stream<Uint8List> get stream => const Stream<Uint8List>.empty();

  @override
  Future<void> start(RtkSourceConfig config) async {
    throw UnsupportedError('RTK source $name is not supported on web');
  }

  @override
  Future<void> stop() async {}
}
