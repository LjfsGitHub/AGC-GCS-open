import 'package:flutter/foundation.dart';

class DualStreamThermalState {
  const DualStreamThermalState({
    this.primaryUrl,
    this.thermalUrl,
    this.isPipEnabled = false,
    this.isThermalVisible = false,
    this.isThermalActive = false,
    this.isPipMode = false,
    this.lastError,
  });

  final String? primaryUrl;
  final String? thermalUrl;
  final bool isPipEnabled;
  final bool isThermalVisible;
  final bool isThermalActive;
  final bool isPipMode;
  final String? lastError;

  DualStreamThermalState copyWith({
    String? primaryUrl,
    String? thermalUrl,
    bool? isPipEnabled,
    bool? isThermalVisible,
    bool? isThermalActive,
    bool? isPipMode,
    String? lastError,
    bool clearLastError = false,
  }) {
    return DualStreamThermalState(
      primaryUrl: primaryUrl ?? this.primaryUrl,
      thermalUrl: thermalUrl ?? this.thermalUrl,
      isPipEnabled: isPipEnabled ?? this.isPipEnabled,
      isThermalVisible: isThermalVisible ?? this.isThermalVisible,
      isThermalActive: isThermalActive ?? this.isThermalActive,
      isPipMode: isPipMode ?? this.isPipMode,
      lastError: clearLastError ? null : (lastError ?? this.lastError),
    );
  }
}

class DualStreamThermalManager {
  DualStreamThermalManager._();
  static final DualStreamThermalManager _instance =
      DualStreamThermalManager._();
  factory DualStreamThermalManager() => _instance;

  final ValueNotifier<DualStreamThermalState> state =
      ValueNotifier<DualStreamThermalState>(const DualStreamThermalState());

  void setPrimaryUrl(String? url) {
    state.value = state.value.copyWith(primaryUrl: url);
  }

  void setThermalUrl(String? url) {
    state.value = state.value.copyWith(thermalUrl: url);
  }

  void setPipEnabled(bool enabled) {
    state.value = state.value.copyWith(isPipEnabled: enabled);
  }

  void applySession({
    String? primaryUrl,
    String? thermalUrl,
    bool? pipEnabled,
  }) {
    state.value = state.value.copyWith(
      primaryUrl: primaryUrl,
      thermalUrl: thermalUrl,
      isPipEnabled: pipEnabled,
    );
  }

  void toggleThermalVisibility() {
    state.value = state.value.copyWith(
      isThermalVisible: !state.value.isThermalVisible,
    );
  }

  void togglePipMode() {
    state.value = state.value.copyWith(isPipMode: !state.value.isPipMode);
  }

  void markThermalActive(bool active) {
    state.value = state.value.copyWith(isThermalActive: active);
  }

  void setError(String? error) {
    state.value = state.value.copyWith(lastError: error);
  }

  void clearError() {
    state.value = state.value.copyWith(clearLastError: true);
  }
}
