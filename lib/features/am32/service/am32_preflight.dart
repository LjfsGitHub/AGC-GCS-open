import '../../../protocol/mavlink_command_builder.dart';
import '../../../services/connection_service.dart';
import '../../../services/esc_protocol_service.dart';
import '../am32_failure.dart';
import 'am32_serial_link.dart';

class Am32PreflightResult {
  final List<Am32PreflightIssue> issues;
  bool get ok => !issues.any((i) => i.blocking);
  bool get hasWarnings => issues.isNotEmpty;

  const Am32PreflightResult(this.issues);
}

class Am32Preflight {
  /// MAV_TYPE: 1=固定翼, 2=多旋翼, 10=地面车, 11=飞艇, 19=垂直起降, …
  static bool _isCopterLike(int? mavType) =>
      mavType == 2 || mavType == 13 || mavType == 14 || mavType == 15;

  static bool _isPlaneLike(int? mavType) =>
      mavType == 1 || mavType == 19 || mavType == 20;

  static bool _isRoverLike(int? mavType) =>
      mavType == 10 || mavType == 11 || mavType == 12;

  static Am32PreflightResult check({
    required Am32ConnectionMode mode,
    required ConnectionService connection,
    required Map<String, num> parameters,
    int? autopilotType,
    int? mavType,
  }) {
    final issues = <Am32PreflightIssue>[];
    final params = Map<String, dynamic>.from(parameters);
    final esc = EscProtocolService.instance;

    if (!connection.isConnected) {
      issues.add(const Am32PreflightIssue(
        Am32PreflightMsg.notConnected,
        blocking: true,
      ));
      return Am32PreflightResult(issues);
    }

    switch (mode) {
      case Am32ConnectionMode.directUsb:
        if (connection.currentType != ConnectionType.usb) {
          issues.add(const Am32PreflightIssue(
            Am32PreflightMsg.directNeedsUsb,
            blocking: true,
          ));
        }
        issues.add(const Am32PreflightIssue(Am32PreflightMsg.directHint));
        return Am32PreflightResult(issues);
      case Am32ConnectionMode.apPassthroughUsb:
        if (connection.currentType != ConnectionType.usb) {
          issues.add(const Am32PreflightIssue(
            Am32PreflightMsg.usbPassthroughNeedsUsb,
            blocking: true,
          ));
        }
        break;
      case Am32ConnectionMode.apPassthroughBluetooth:
        if (connection.currentType != ConnectionType.bluetooth) {
          issues.add(const Am32PreflightIssue(
            Am32PreflightMsg.btNeedsBt,
            blocking: true,
          ));
        }
        issues.add(const Am32PreflightIssue(Am32PreflightMsg.btUnstable));
        break;
    }

    if (autopilotType != MavlinkCommandBuilder.MAV_AUTOPILOT_ARDUPILOTMEGA) {
      issues.add(const Am32PreflightIssue(Am32PreflightMsg.notArdupilot));
      return Am32PreflightResult(issues);
    }

    final isDshot = _isDshotParam(parameters);
    if (!isDshot) {
      issues.add(const Am32PreflightIssue(Am32PreflightMsg.suggestDshot));
    }

    final blhChannels = esc.findBlheliPassthroughChannels(params);
    final otype = parameters['SERVO_BLH_OTYPE'];
    final mask = parameters['SERVO_BLH_MASK']?.toInt() ?? 0;
    final auto = parameters['SERVO_BLH_AUTO']?.toInt() ?? 0;
    final hasMotPwm = _isDshotKey(parameters, 'MOT_PWM_TYPE') ||
        _isDshotKey(parameters, 'Q_M_PWM_TYPE');

    // 多旋翼 / Rover：MOT_PWM_TYPE DShot + SERVO_BLH_AUTO=1 即可，不必强求 OTYPE
    if (_isCopterLike(mavType) || _isRoverLike(mavType)) {
      if (!hasMotPwm && !isDshot) {
        // suggestDshot 已加
      } else if (auto == 0 && mask == 0) {
        issues.add(const Am32PreflightIssue(Am32PreflightMsg.blhAuto));
      }
    } else if (_isPlaneLike(mavType)) {
      // 固定翼：通常需 SERVO_BLH_OTYPE + MASK（或 AUTO）
      final otypeInt = otype?.toInt() ?? 0;
      if (otypeInt == 0 && !hasMotPwm) {
        issues.add(const Am32PreflightIssue(Am32PreflightMsg.blhOtype));
      }
      if (auto == 0 && mask == 0 && blhChannels.isNotEmpty) {
        issues.add(Am32PreflightIssue(
          Am32PreflightMsg.blhMask,
          args: {'channels': blhChannels.join(', S')},
        ));
      } else if (auto == 0 &&
          mask != 0 &&
          blhChannels.isNotEmpty &&
          !esc.maskCoversChannels(mask, blhChannels)) {
        issues.add(Am32PreflightIssue(
          Am32PreflightMsg.blhMask,
          args: {'channels': blhChannels.join(', S')},
        ));
      }
    } else {
      // 未知机型：宽松检查
      if ((otype == null || otype.toInt() == 0) && !hasMotPwm) {
        issues.add(const Am32PreflightIssue(Am32PreflightMsg.blhOtype));
      }
      if (auto == 0 && mask == 0 && blhChannels.isNotEmpty) {
        issues.add(Am32PreflightIssue(
          Am32PreflightMsg.blhMask,
          args: {'channels': blhChannels.join(', S')},
        ));
      }
    }

    issues.add(const Am32PreflightIssue(Am32PreflightMsg.safety));
    return Am32PreflightResult(issues);
  }

  static bool _isDshotKey(Map<String, num> params, String key) {
    final v = params[key];
    if (v is! num) return false;
    final t = v.toInt();
    return t >= 4 && t <= 7;
  }

  static bool _isDshotParam(Map<String, num> params) {
    for (final key in ['MOT_PWM_TYPE', 'Q_M_PWM_TYPE', 'SERVO_BLH_OTYPE']) {
      if (_isDshotKey(params, key)) return true;
    }
    return false;
  }
}
