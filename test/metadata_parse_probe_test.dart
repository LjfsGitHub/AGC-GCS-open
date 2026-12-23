import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/services/parameter_xml_parser.dart';

/// 临时探针：验证 pdef 解析后 SERVO_BLH_MASK 的位掩码是否真的进缓存。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('pdef 解析后 SERVO_BLH_MASK 带位掩码', () async {
    final parser = ParameterXmlParser.instance;
    await parser.loadMetadata();

    // ignore: avoid_print
    print('isMpFormat=${parser.isMpFormat} usable=${parser.hasUsableCache}');

    final meta = parser.getParameterMetadataByVehicleType(
        'SERVO_BLH_MASK', 'ArduCopter2');
    // ignore: avoid_print
    print('byVehicleType -> ${meta == null ? 'null' : 'bitmask=${meta.bitmaskOptions?.length} desc=${meta.description}'}');

    final generic = parser.getParameterMetadata('SERVO_BLH_MASK');
    // ignore: avoid_print
    print('generic -> ${generic == null ? 'null' : 'bitmask=${generic.bitmaskOptions?.length}'}');

    expect(meta, isNotNull);
    expect(meta!.bitmaskOptions, isNotNull);
    expect(meta.bitmaskOptions!.length, greaterThan(0));
  }, timeout: const Timeout(Duration(minutes: 5)));
}
