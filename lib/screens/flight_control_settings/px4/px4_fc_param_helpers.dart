import 'package:flutter/material.dart';
import '../../../services/parameter_metadata_service.dart';

int? px4ParamInt(Map<String, dynamic> parameters, String name) {
  try {
    final key = parameters.keys.firstWhere(
      (k) => k.toString().toUpperCase() == name.toUpperCase(),
    );
    final v = parameters[key];
    if (v == null) return null;
    return v is int ? v : (v as num).toInt();
  } catch (_) {
    return null;
  }
}

bool px4HasParam(Map<String, dynamic> parameters, String name) {
  try {
    parameters.keys.firstWhere(
      (k) => k.toString().toUpperCase() == name.toUpperCase(),
    );
    return true;
  } catch (_) {
    return false;
  }
}

String? px4ParamDescription(
  BuildContext context,
  String paramName, {
  required int mavType,
  required int autopilotType,
}) {
  final locale = Localizations.localeOf(context);
  final meta = ParameterMetadataService.instance.getParameterMetadata(
    paramName,
    mavType: mavType,
    autopilotType: autopilotType,
    locale: locale,
  );
  return meta?.description;
}
