import '../rtk_models.dart';
import 'rtk_correction_source.dart';
import 'rtk_source_factory_io.dart'
    if (dart.library.html) 'rtk_source_factory_web.dart' as impl;

class RtkSourceFactory {
  static RtkCorrectionSource create(RtkDataSourceType type) {
    return impl.createRtkSource(type);
  }

  static List<String> listSerialPorts() {
    return impl.listRtkSerialPorts();
  }

  /// 异步枚举串口（后台 isolate），避免阻塞 UI 线程。
  static Future<List<String>> listSerialPortsAsync() {
    return impl.listRtkSerialPortsAsync();
  }
}
