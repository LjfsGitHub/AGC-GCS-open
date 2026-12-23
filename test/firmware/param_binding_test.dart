import 'package:flutter_test/flutter_test.dart';
import 'package:agc_flutter/firmware/param_binding.dart';
import 'package:agc_flutter/protocol/mavlink_command_builder.dart';

void main() {
  test('resolve AP batt_monitor', () {
    expect(
      ParamBinding.resolve('batt_monitor',
          autopilotType: MavlinkCommandBuilder.MAV_AUTOPILOT_ARDUPILOTMEGA),
      'BATT_MONITOR',
    );
  });

  test('resolve PX4 batt_monitor', () {
    expect(
      ParamBinding.resolve('batt_monitor',
          autopilotType: MavlinkCommandBuilder.MAV_AUTOPILOT_PX4),
      'BAT1_SOURCE',
    );
  });

  test('mavlink instance config not tied to physical port index', () {
    expect(
      ParamBinding.mavlinkConfigParam(0,
          autopilotType: MavlinkCommandBuilder.MAV_AUTOPILOT_PX4),
      'MAV_0_CONFIG',
    );
    expect(
      ParamBinding.mavlinkConfigParam(2,
          autopilotType: MavlinkCommandBuilder.MAV_AUTOPILOT_PX4),
      'MAV_2_CONFIG',
    );
  });

  test('power and pwm prefixes for PX4', () {
    expect(
      ParamBinding.powerPrefix(1,
          autopilotType: MavlinkCommandBuilder.MAV_AUTOPILOT_PX4),
      'BAT1',
    );
    expect(
      ParamBinding.pwmServoPrefix(true,
          autopilotType: MavlinkCommandBuilder.MAV_AUTOPILOT_PX4),
      'PWM_MAIN',
    );
  });

  test('serial baud param names', () {
    expect(
      ParamBinding.serialBaudParam(1,
          autopilotType: MavlinkCommandBuilder.MAV_AUTOPILOT_PX4),
      'SER_TEL1_BAUD',
    );
    expect(
      ParamBinding.serialBaudParam(2,
          autopilotType: MavlinkCommandBuilder.MAV_AUTOPILOT_ARDUPILOTMEGA),
      'SERIAL2_BAUD',
    );
  });
}
