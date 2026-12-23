import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/firmware/firmware_plugin_registry.dart';
import 'package:agc_flutter/protocol/mavlink_command_builder.dart';
import 'package:agc_flutter/services/parameter_metadata_service.dart';
import 'package:agc_flutter/services/parameter_xml_parser.dart';

/// 桌面端（全量）元数据完整性：pdef 的 <vehicles> 与 <libraries> 都要进缓存，
/// 常见枚举/位掩码参数不能退化成纯数值参数。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('桌面全量加载：关键参数都带选项', () async {
    ParameterXmlParser.debugForceMobileProfile = false;
    FirmwarePluginRegistry.updateFromHeartbeat(
      autopilot: MavlinkCommandBuilder.MAV_AUTOPILOT_ARDUPILOTMEGA,
      mavType: 2,
    );

    final sw = Stopwatch()..start();
    await ParameterXmlParser.instance.loadMetadata();
    sw.stop();
    // ignore: avoid_print
    print('全量加载耗时 ${sw.elapsedMilliseconds}ms');

    final copter =
        ParameterXmlParser.instance.getVehicleTypeMetadata('ArduCopter2');
    expect(copter, isNotNull);
    expect(copter!.length, greaterThan(3000));
    expect(copter['SERVO_BLH_MASK']?.bitmaskOptions, isNotNull);
    expect(copter['RC1_OPTION']?.enumValues, isNotNull);
    expect(copter['SERVO1_FUNCTION']?.enumValues, isNotNull);
    expect(copter['OSD_OPTIONS']?.bitmaskOptions, isNotNull);

    await ParameterMetadataService.instance.ensureMetadataLoaded();
    final mask = ParameterMetadataService.instance
        .getParameterMetadata('SERVO_BLH_MASK', mavType: 2, locale: const Locale('zh'));
    expect(mask?.bitmaskOptions?.length, greaterThanOrEqualTo(8));
  }, timeout: const Timeout(Duration(minutes: 8)));
}
