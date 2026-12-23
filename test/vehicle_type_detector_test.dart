import 'package:agc_flutter/utils/mavlink_mission_command_catalog.dart';
import 'package:agc_flutter/utils/vehicle_type_detector.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('VehicleTypeDetector QuadPlane detection', () {
    test('keeps normal ArduPlane as plane', () {
      final vehicleType = VehicleTypeDetector.detectVehicleType(
        const {},
        1,
        firmwareName: 'ArduPlane',
      );

      expect(vehicleType, VehicleType.plane);
      final commands = MavlinkMissionCommandCatalog.dropdownEntriesFor(
        16,
        vehicleType: vehicleType,
      ).map((e) => e.id);
      expect(commands, contains(84));
      expect(commands, contains(85));
    });

    test('treats ArduPlane with Q_ENABLE=1 as VTOL', () {
      final vehicleType = VehicleTypeDetector.detectVehicleType(
        const {'Q_ENABLE': 1},
        1,
        firmwareName: 'ArduPlane',
      );

      expect(vehicleType, VehicleType.vtol);
      final commands = MavlinkMissionCommandCatalog.dropdownEntriesFor(
        16,
        vehicleType: vehicleType,
      ).map((e) => e.id);
      expect(commands, contains(83));
      expect(commands, contains(84));
      expect(commands, contains(85));
      expect(commands, contains(92));
      expect(commands, contains(93));
    });
  });

  group('VehicleTypeDetector MAV_TYPE coverage', () {
    test('recognizes all official multirotor MAV_TYPE values', () {
      for (final mavType in const [2, 13, 14, 15, 29, 35, 43]) {
        expect(
          VehicleTypeDetector.detectVehicleType(const {}, mavType),
          VehicleType.copter,
          reason: 'MAV_TYPE=$mavType should be Copter',
        );
      }
    });

    test('recognizes official VTOL MAV_TYPE values', () {
      for (final mavType in const [19, 20, 21, 22, 23, 24, 25]) {
        expect(
          VehicleTypeDetector.detectVehicleType(const {}, mavType),
          VehicleType.vtol,
          reason: 'MAV_TYPE=$mavType should be VTOL',
        );
      }
    });
  });
}
