import 'package:flutter_test/flutter_test.dart';

import 'package:agc_flutter/models/compass_cal_report.dart';
import 'package:agc_flutter/models/telemetry_data.dart';
import 'package:agc_flutter/protocol/mavlink_command_builder.dart';
import 'package:agc_flutter/services/overview_health_evaluator.dart';
import 'package:agc_flutter/utils/compass_calibration_utils.dart';

OverviewHealthLabels _labels() => const OverviewHealthLabels(
      gyro: 'Gyro',
      accelerometer: 'Accel',
      compass: 'Compass',
      barometer: 'Baro',
      airspeed: 'Airspeed',
      gps: 'GPS',
      rc: 'RC',
      battery: 'Battery',
      motor: 'Motor',
      prearm: 'PreArm',
      logging: 'Logging',
      ahrs: 'AHRS',
      geofence: 'Geofence',
      obstacle: 'Obstacle',
      notDetected: 'not detected',
      notEnabled: 'not enabled',
      notReady: 'not ready',
      unhealthy: 'unhealthy',
      notCalibrated: 'not calibrated',
      ready: 'ready',
      gpsNotLocked: 'no lock',
      gpsLocked: 'locked',
      satellites: 'sats',
      rcNotConnected: 'RC not connected',
      batteryLow: 'battery low',
      loggingNotReady: 'logging not ready',
      notConfigured: 'not configured',
      referenceOnly: 'reference only',
      calibrateCompass: 'calibrate compass',
      calibrateAccel: 'calibrate accel',
      waitGps: 'wait GPS',
      checkRc: 'check RC',
      checkPower: 'check power',
    );

void main() {
  group('compass slot parameter naming', () {
    test('uses ArduPilot 4.x slot suffix rules', () {
      expect(compassSlotDevIdParam(0), 'COMPASS_DEV_ID');
      expect(compassSlotDevIdParam(1), 'COMPASS_DEV_ID2');
      expect(compassSlotDevIdParam(2), 'COMPASS_DEV_ID3');

      expect(compassSlotUseParam(0), 'COMPASS_USE');
      expect(compassSlotUseParam(1), 'COMPASS_USE2');
      expect(compassSlotUseParam(2), 'COMPASS_USE3');

      expect(compassSlotExternalParam(0), 'COMPASS_EXTERNAL');
      expect(compassSlotExternalParam(1), 'COMPASS_EXTERN2');
      expect(compassSlotExternalParam(2), 'COMPASS_EXTERN3');

      expect(compassSlotSuffix(0), '');
      expect(compassSlotSuffix(1), '2');
      expect(compassSlotSuffix(2), '3');
    });

    test('slot 2 only device is detected, enabled, external and calibrated', () {
      final params = <String, dynamic>{
        'COMPASS_DEV_ID2': 0x0D0D01,
        'COMPASS_USE2': 1,
        'COMPASS_EXTERN2': 1,
        'COMPASS_OFS2_X': 12.5,
        'COMPASS_OFS2_Y': -4.5,
        'COMPASS_OFS2_Z': 6.7,
      };

      expect(compassSlotDevId(params, 0), 0);
      expect(compassSlotDevId(params, 1), 0x0D0D01);
      expect(compassSlotEnabled(params, 1), isTrue);
      expect(compassSlotExternal(params, 1), isTrue);
      expect(isCompassSlotCalibrated(params, 0), isFalse);
      expect(isCompassSlotCalibrated(params, 1), isTrue);
    });
  });

  group('isCompassSlotCalibrated', () {
    test('default identity matrix and scale=0 are not calibration data', () {
      final params = <String, dynamic>{
        'COMPASS_DEV_ID': 0x0D0001,
        'COMPASS_USE': 1,
        'COMPASS_OFS_X': 0.0,
        'COMPASS_OFS_Y': 0.0,
        'COMPASS_OFS_Z': 0.0,
        'COMPASS_DIA_X': 1.0,
        'COMPASS_DIA_Y': 1.0,
        'COMPASS_DIA_Z': 1.0,
        'COMPASS_ODI_X': 0.0,
        'COMPASS_ODI_Y': 0.0,
        'COMPASS_ODI_Z': 0.0,
        'COMPASS_SCALE': 0.0,
      };

      expect(isCompassSlotCalibrated(params, 0), isFalse);
    });

    test('slot 3 scalar scale and offsets are recognized', () {
      final params = <String, dynamic>{
        'COMPASS_DEV_ID3': 0x110001,
        'COMPASS_OFS3_X': 0.0,
        'COMPASS_OFS3_Y': 0.0,
        'COMPASS_OFS3_Z': 0.0,
        'COMPASS_SCALE3': 1.08,
      };

      expect(isCompassSlotCalibrated(params, 2), isTrue);
    });

    test('missing device id is never calibrated even with offsets', () {
      final params = <String, dynamic>{'COMPASS_OFS2_X': 25.0};

      expect(isCompassSlotCalibrated(params, 1), isFalse);
    });
  });

  group('compassSlotExternal', () {
    test('0 internal, 1 external, 2 forced external', () {
      expect(compassSlotExternal({'COMPASS_EXTERNAL': 0}, 0), isFalse);
      expect(compassSlotExternal({'COMPASS_EXTERNAL': 1}, 0), isTrue);
      expect(compassSlotExternal({'COMPASS_EXTERNAL': 2}, 0), isTrue);
      expect(compassSlotExternal({'COMPASS_EXTERN2': 1}, 1), isTrue);
      expect(compassSlotExternal({'COMPASS_EXTERN3': 0}, 2), isFalse);
    });
  });

  group('CompassCalReport status', () {
    test('cal_status 6..10 are failures not success', () {
      for (final status in [5, 6, 7, 8, 9, 10]) {
        final report = CompassCalReport(
          compassId: 1,
          calMask: 2,
          calStatus: status,
          autosaved: 0,
          fitness: 99,
          ofsX: 0,
          ofsY: 0,
          ofsZ: 0,
        );
        expect(report.isSuccess, isFalse, reason: 'status=$status');
        expect(report.isFailure, isTrue, reason: 'status=$status');
      }
    });

    test('autosaved=0 success is not confirmed saved', () {
      const report = CompassCalReport(
        compassId: 0,
        calMask: 1,
        calStatus: 4,
        autosaved: 0,
        fitness: 12,
        ofsX: 1,
        ofsY: 2,
        ofsZ: 3,
      );
      expect(report.isSuccess, isTrue);
      expect(report.isSaved, isFalse);
    });
  });

  group('OverviewHealthEvaluator compass slot handling', () {
    TelemetryData telemetry({required int health}) {
      final t = TelemetryData()
        ..autopilotType = MavlinkCommandBuilder.MAV_AUTOPILOT_ARDUPILOTMEGA
        ..mavType = 1
        ..sensorsPresent = MavSysStatusSensor.mag
        ..sensorsEnabled = MavSysStatusSensor.mag
        ..sensorsHealth = health;
      return t;
    }

    test('slot 2 calibrated compass is healthy', () {
      final params = <String, dynamic>{
        'ARMING_CHECK': 1,
        'COMPASS_DEV_ID2': 0x0D0D01,
        'COMPASS_USE2': 1,
        'COMPASS_OFS2_X': 12.0,
        'COMPASS_OFS2_Y': -5.0,
        'COMPASS_OFS2_Z': 7.0,
      };
      final report = OverviewHealthEvaluator.evaluate(
        telemetry: telemetry(health: MavSysStatusSensor.mag),
        parameters: params,
        isConnected: true,
        labels: _labels(),
      );
      final compass = report.items.firstWhere((item) => item.id == 'compass');
      expect(compass.level, OverviewHealthLevel.ok);
    });

    test('slot 2 uncalibrated fails even with default DIA=1', () {
      final params = <String, dynamic>{
        'ARMING_CHECK': 1,
        'COMPASS_DEV_ID2': 0x0D0D01,
        'COMPASS_USE2': 1,
        'COMPASS_OFS2_X': 0.0,
        'COMPASS_OFS2_Y': 0.0,
        'COMPASS_OFS2_Z': 0.0,
        'COMPASS_DIA2_X': 1.0,
        'COMPASS_DIA2_Y': 1.0,
        'COMPASS_DIA2_Z': 1.0,
        'COMPASS_SCALE2': 0.0,
      };
      final report = OverviewHealthEvaluator.evaluate(
        telemetry: telemetry(health: MavSysStatusSensor.mag),
        parameters: params,
        isConnected: true,
        labels: _labels(),
      );
      final compass = report.items.firstWhere((item) => item.id == 'compass');
      expect(compass.level, OverviewHealthLevel.fault);
      expect(compass.detail, 'not calibrated');
    });
  });

  test('official ArduPilot compass calibration command IDs', () {
    expect(MavlinkCommandBuilder.MAV_CMD_DO_START_MAG_CAL_EXTENDED, 42424);
    expect(MavlinkCommandBuilder.MAV_CMD_DO_ACCEPT_MAG_CAL, 42425);
    expect(MavlinkCommandBuilder.MAV_CMD_DO_CANCEL_MAG_CAL, 42426);
  });
}
