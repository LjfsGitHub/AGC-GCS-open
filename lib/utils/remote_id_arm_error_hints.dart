import '../l10n/app_localizations.dart';

/// Maps raw [OPEN_DRONE_ID_ARM_STATUS.error] strings (often English or vendor
/// tokens such as `LQC LOC OP_LOC`) to a localized user hint.
String openDroneIdArmErrorUserHint(String rawError, AppLocalizations loc) {
  final t = rawError.trim();
  if (t.isEmpty) return '';
  final lower = t.toLowerCase();

  if (lower.contains('bad loc')) return loc.remoteIdArmErrBadLocData;
  if (lower.contains('bad sys')) return loc.remoteIdArmErrBadSysData;
  if (lower.contains('bad id_1') || lower.contains('bad id_2')) {
    return loc.remoteIdArmErrBadId;
  }
  if (lower.contains('self_id')) return loc.remoteIdArmErrBadSelfId;
  if (lower.contains('op_id')) return loc.remoteIdArmErrBadOpId;

  if (lower.contains('arm_status not available')) {
    return loc.remoteIdArmErrArmStatusNotAvailable;
  }
  if (lower.contains('system not available')) {
    return loc.remoteIdArmErrSystemNotAvailable;
  }
  if (lower.contains('operator location must be set') ||
      (lower.contains('operator') &&
          lower.contains('location') &&
          lower.contains('must'))) {
    return loc.remoteIdArmErrOperatorLocation;
  }
  if (lower.contains('ua_type') && lower.contains('basic')) {
    return loc.remoteIdArmErrUaTypeBasicId;
  }
  if (lower.contains('lost transmitter')) {
    return loc.remoteIdArmErrLostTransmitter;
  }

  final upperTokens =
      t.toUpperCase().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toSet();
  final parts = <String>[];
  if (upperTokens.contains('LQC')) parts.add(loc.remoteIdArmErrorTokenLqc);
  if (upperTokens.contains('LOC')) parts.add(loc.remoteIdArmErrorTokenLoc);
  if (upperTokens.contains('OP_LOC')) {
    parts.add(loc.remoteIdArmErrorTokenOpLoc);
  }
  if (parts.isNotEmpty) return parts.join(' ');

  return loc.remoteIdArmErrorHintGeneric;
}

/// Tooltip for the top-bar Remote ID icon.
String remoteIdArmStatusTooltip({
  required int? armStatus,
  required String? armError,
  required AppLocalizations loc,
}) {
  if (armStatus == null) return '';
  final isGood = armStatus == 0; // MAV_ODID_ARM_STATUS_GOOD_TO_ARM
  final raw = armError?.trim();
  if (isGood && (raw == null || raw.isEmpty)) {
    return loc.remoteIdArmTooltipOk;
  }
  if (raw != null && raw.isNotEmpty) {
    final hint = openDroneIdArmErrorUserHint(raw, loc);
    return '$raw\n${loc.remoteIdArmErrorHintPrefix}$hint';
  }
  return '${loc.remoteIdArmTooltipPreArm}\n'
      '${loc.remoteIdArmErrorHintPrefix}${loc.remoteIdArmErrorHintGeneric}';
}
