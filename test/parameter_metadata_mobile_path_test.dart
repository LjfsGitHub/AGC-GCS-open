import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/firmware/firmware_plugin_registry.dart';
import 'package:agc_flutter/protocol/mavlink_command_builder.dart';
import 'package:agc_flutter/services/parameter_metadata_service.dart';
import 'package:agc_flutter/services/parameter_xml_parser.dart';

/// 回归：手机端只解析当前机型那一份 pdef（不跑 4 MB backup、不做跨机型
/// 归一化），必须仍然能拿到枚举/位掩码；否则带选项的参数会退化成普通
/// 数字输入框（SERVO_BLH_MASK 显示成 0 的输入框就是这个现象）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('手机端单机型解析路径仍然产出位掩码', () async {
    // 用注入口模拟 Android 分支（Platform.isAndroid 是编译期常量）
    ParameterXmlParser.debugForceMobileProfile = true;
    FirmwarePluginRegistry.updateFromHeartbeat(
      autopilot: MavlinkCommandBuilder.MAV_AUTOPILOT_ARDUPILOTMEGA,
      mavType: 2, // 四旋翼
    );

    await ParameterXmlParser.instance.loadMetadata();

    final mask = ParameterXmlParser.instance
        .getParameterMetadataByVehicleType('SERVO_BLH_MASK', 'ArduCopter2');
    expect(mask, isNotNull, reason: '手机端应加载 ArduCopter2 元数据');
    expect(mask!.bitmaskOptions, isNotNull, reason: 'SERVO_BLH_MASK 应有位掩码');
    expect(mask.bitmaskOptions!.length, greaterThanOrEqualTo(8));

    // 只加载当前机型：手机端不应把 ArduPlane/ArduRover 也装进缓存
    expect(
      ParameterXmlParser.instance.getSupportedVehicleTypes(),
      ['ArduCopter2'],
      reason: '手机端只应加载当前机型一份 pdef',
    );

    // 共享库参数（SERVO_BLH_MASK 在 <libraries> 下）必须被合并进来
    final copterParams = ParameterXmlParser.instance
        .getVehicleTypeMetadata('ArduCopter2')!;
    expect(copterParams.length, greaterThan(3000),
        reason: 'pdef 的 <libraries> 分组也要解析，ArduCopter 应聚合数千个参数');
    expect(copterParams.containsKey('SERVO_BLH_MASK'), isTrue);

    // 服务层同样要能取到位掩码（界面走这条路径）
    await ParameterMetadataService.instance.ensureMetadataLoaded();
    expect(ParameterMetadataService.instance.isMetadataLoaded, isTrue);
    final viaService =
        ParameterMetadataService.instance.getParameterMetadata('SERVO_BLH_MASK',
            mavType: 2, autopilotType: 5, locale: const Locale('zh'));
    expect(viaService?.bitmaskOptions, isNotNull);
    expect(viaService!.bitmaskOptions!.length, greaterThanOrEqualTo(8));
  }, timeout: const Timeout(Duration(minutes: 5)));
}
