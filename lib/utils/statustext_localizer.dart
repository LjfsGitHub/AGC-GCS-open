import '../l10n/app_localizations.dart';

import 'accel_cal_instruction_localizer.dart';
import 'ap_statustext_catalog.dart';
import 'mission_current_display.dart';
import 'mission_status_token_localizer.dart';
import 'zh_hant_table.dart';
import '../utils/app_text.dart';

class StatusTextLocalizer {
  /// 繁体（TW / HK / MO / Hant）需要把简体输出转字形。
  ///
  /// ARB 的 `zh_TW` 译文本身已是繁体，而 `ApStatustextCatalog` 与部分手写规则
  /// 产出的仍是简体，所以统一在出口做一次转换（已是繁体时该转换无副作用）。
  static bool _isHant(String localeName) {
    final n = localeName.toLowerCase().replaceAll('-', '_');
    return n.contains('hant') || n == 'zh_tw' || n == 'zh_hk' || n == 'zh_mo';
  }

  static String localize(
    String raw, {
    required AppLocalizations loc,
  }) {
    final text = _localizeImpl(raw, loc: loc);
    return _isHant(loc.localeName) ? toTraditionalChinese(text) : text;
  }

  static String _localizeImpl(
    String raw, {
    required AppLocalizations loc,
  }) {
    var text = raw.trim();
    if (text.isEmpty) return raw;
    // 规整空白，避免固件端出现多空格导致规则不命中
    text = text.replaceAll(RegExp(r'\s+'), ' ');

    final hlMatch =
        RegExp(r'^HL:\s*(.+)$', caseSensitive: false).firstMatch(text);
    if (hlMatch != null) {
      return _localizeHlFailureFlags(hlMatch.group(1)!, loc);
    }

    if (RegExp(r'^High\s+Latency\s+enabled\.?$', caseSensitive: false)
        .hasMatch(text)) {
      return loc.statusTextHighLatencyEnabled;
    }
    if (RegExp(r'^High\s+Latency\s+disabled\.?$', caseSensitive: false)
        .hasMatch(text)) {
      return loc.statusTextHighLatencyDisabled;
    }

    text = text.replaceFirst(
      RegExp(r'^PreArm:\s*', caseSensitive: false),
      '${loc.statusTextPrefixPreArm} ',
    );
    text = text.replaceFirst(
      RegExp(r'^Arm:\s*', caseSensitive: false),
      '${loc.statusTextPrefixArm} ',
    );

    // 强兜底：某些固件的模式名会带特殊字符，先统一处理“Flight mode ... restored”
    final flightModeRestoredMatch = RegExp(
      r'Flight\s*mode\s*(.+?)\s*restored',
      caseSensitive: false,
    ).firstMatch(text);
    if (flightModeRestoredMatch != null) {
      final mode = flightModeRestoredMatch.group(1)?.trim() ?? '';
      if (mode.isNotEmpty) {
        text = text.replaceFirst(
          flightModeRestoredMatch.group(0)!,
          loc.statusTextFlightModeRestored(mode),
        );
      }
    }

    final exactPhraseMap = <String, String>{
      '3D Accel calibration needed': loc.statusText3dAccelCalibrationNeeded,
      'Accelerometer calibration completed':
          loc.statusTextAccelerometerCalibrationCompleted,
      'Beginning INS calibration. Do not move plane':
          loc.statusTextBeginningInsCalibrationDoNotMovePlane,
      'Beginning INS calibration, Do not move plane':
          loc.statusTextBeginningInsCalibrationDoNotMovePlane,
      'Accels calibrated requires reboot':
          loc.statusTextAccelsCalibratedRequiresReboot,
      'Accels inconsistent': loc.statusTextAccelsInconsistent,
      'Accels not healthy': loc.statusTextAccelsNotHealthy,
      'ADSB threat detected': loc.statusTextAdsbThreatDetected,
      'AHRS: not using configured AHRS type':
          loc.statusTextAhrsNotUsingConfiguredType,
      'AHRS: waiting for home': loc.statusTextAhrsWaitingForHome,
      'AHRS not healthy': loc.statusTextAhrsNotHealthy,
      'AHRS: DCM active': loc.statusTextAhrsDcmActive,
      'AHRS: EKF2 active': loc.statusTextAhrsEkf2Active,
      'AHRS: EKF3 active': loc.statusTextAhrsEkf3Active,
      'Must be disarmed for motor test':
          loc.statusTextMustBeDisarmedForMotorTest,
      "ArduPilot Ready": loc.statusTextArdupilotReady,
      "Initialising ArduPilot": loc.statusTextInitialisingArdupilot,
      "Calibrating barometer": loc.statusTextCalibratingBarometer,
      "Baro: no sensors found, skipping calibration": loc.statusTextBaroNoSensorsSkippingCalibration,
      "Baro: skipping calibration after WDG reset": loc.statusTextBaroSkippingCalibrationAfterWdgReset,
      "No airspeed sensor": loc.statusTextNoAirspeedSensor,
      "Airspeed: skipping cal": loc.statusTextAirspeedSkippingCal,
      "Warning: Arming Checks Disabled": loc.statusTextWarningArmingChecksDisabled,
      "Config Error: fix problem then reboot": loc.statusTextConfigErrorFixProblemThenReboot,
      "Clearing Mission": loc.statusTextClearingMission,
      "Mission continue": loc.statusTextMissionContinue,
      "Mission: Returned to interrupted WP": loc.statusTextMissionReturnedToInterruptedWp,
      "Flight plan received": loc.statusTextFlightPlanReceived,
      "Flight plan update rejected": loc.statusTextFlightPlanUpdateRejected,
      "Mission upload timeout": loc.statusTextMissionUploadTimeout,
      "Mission complete, changing mode to RTL":
          loc.statusTextMissionCompleteChangingModeToRtl,
      "Auto mission changed, restarted command":
          loc.statusTextAutoMissionChangedRestartedCommand,
      "Auto mission changed but failed to restart command":
          loc.statusTextAutoMissionChangedFailedRestartCommand,
      "Auto: Missing Takeoff Cmd": loc.statusTextAutoMissingTakeoffCmd,
      "Aircraft in auto without a running mission":
          loc.statusTextAircraftInAutoWithoutRunningMission,
      "Takeoff waypoint required": loc.statusTextTakeoffWaypointRequired,
      "Mode change to AUTO RTL failed: No landing sequence found":
          loc.statusTextModeChangeAutoRtlFailedNoLandingSequence,
      "Mode change to AUTO RTL failed: No return path found":
          loc.statusTextModeChangeAutoRtlFailedNoReturnPath,
      "Mode change to AUTO RTL failed: No return path or landing sequence found":
          loc.statusTextModeChangeAutoRtlFailedNoReturnPathOrLanding,
      "Loiter orbits complete": loc.statusTextLoiterOrbitsComplete,
      "Loiter time complete": loc.statusTextLoiterTimeComplete,
      "Loiter to alt complete": loc.statusTextLoiterToAltComplete,
      "Reached altitude": loc.statusTextReachedAltitude,
      "Need mavlink2 for item transfer": loc.statusTextNeedMavlink2ForItemTransfer,
      "got MISSION_ITEM; GCS should send MISSION_ITEM_INT":
          loc.statusTextGotMissionItemUseMissionItemInt,
      "got MISSION_REQUEST; use MISSION_REQUEST_INT!":
          loc.statusTextGotMissionRequestUseMissionRequestInt,
      "Starting VTOL land approach path":
          loc.statusTextStartingVtolLandApproachPath,
      "Unable to start find a landing abort sequence":
          loc.statusTextUnableToStartFindLandingAbortSequence,
      "NavScript time out": loc.statusTextNavScriptTimeOut,
      "NavScriptTime timed out": loc.statusTextNavScriptTimeTimedOut,
      "Failed to allocate window for INS": loc.statusTextFailedToAllocateWindowForIns,
      "INS: unable to initialise driver": loc.statusTextInsUnableToInitialiseDriver,
      "Skipping INS calibration": loc.statusTextSkippingInsCalibration,
      "TCAL finished all IMUs": loc.statusTextTcalFinishedAllImus,
      "Beginning INS calibration. Do not move vehicle": loc.statusTextBeginningInsCalibrationDoNotMoveVehicle,
      "Flight mode change failed": loc.statusTextFlightModeChangeFailed,
      "Must be armed for takeoff": loc.statusTextMustBeArmedForTakeoff,
      "Land complete": loc.statusTextLandComplete,
      "Parachute: Released": loc.statusTextParachuteReleased,
      "ODID: lost operator location": loc.statusTextOdidLostOperatorLocation,
      "ODID: lost transmitter": loc.statusTextOdidLostTransmitter,
      "ODID: transmitter OK": loc.statusTextOdidTransmitterOk,
      "Landing sequence start": loc.statusTextLandingSequenceStart,
      "Landing sequence active": loc.statusTextLandingSequenceActive,
      "Terrain: Allocation failed": loc.statusTextTerrainAllocationFailed,
      "Starting ESC calibration": loc.statusTextStartingEscCalibration,
      "Takeoff waiting for rudder release": loc.statusTextTakeoffWaitingForRudderRelease,
      "Disarm: rudder disarm disabled": loc.statusTextDisarmRudderDisarmDisabled,
      "Rudder disarm: disabled": loc.statusTextRudderDisarmDisabled,
      "Rudder disarm disabled": loc.statusTextRudderDisarmDisabled,
      "Failed to Set Field Elevation: Armed": loc.statusTextFailedToSetFieldElevationArmed,
      "Cannot calibrate with Q_TRIM_PITCH set": loc.statusTextCannotCalibrateWithQTrimPitchSet,
      "Ground start": loc.statusTextGroundStart,
      "Ground start with delay": loc.statusTextGroundStartWithDelay,
      "Climbing to TKOFF alt then loitering":
          loc.statusTextClimbingToTkoffAltThenLoitering,
      "Above TKOFF alt - loitering": loc.statusTextAboveTkoffAltLoitering,
      "Throttle armed": loc.statusTextThrottleArmed,
      "Throttle disarmed": loc.statusTextThrottleDisarmed,
      "Timeout AUTO": loc.statusTextTimeoutAuto,
      "Bad launch AUTO": loc.statusTextBadLaunchAuto,
      "Already flying - no takeoff": loc.statusTextAlreadyFlyingNoTakeoff,
      "Entered VTOL mode": loc.statusTextEnteredVtolMode,
      "Exited VTOL mode": loc.statusTextExitedVtolMode,
      "Invalid VTOL mode": loc.statusTextInvalidVtolMode,
      "VTOL not available": loc.statusTextVtolNotAvailable,
      "VTOL transition only in AUTO": loc.statusTextVtolTransitionOnlyInAuto,
      "Transition airspeed wait": loc.statusTextTransitionAirspeedWait,
      "Transition done": loc.statusTextTransitionDone,
      "Transition failed, exceeded time limit": loc.statusTextTransitionFailedExceededTimeLimit,
      "Transition FW done": loc.statusTextTransitionFwDone,
      "Failed to complete takeoff within time limit": loc.statusTextFailedCompleteTakeoffWithinTimeLimit,
      "Failed to complete takeoff, excessive wind": loc.statusTextFailedCompleteTakeoffExcessiveWind,
      "User Takeoff only in GUIDED mode": loc.statusTextUserTakeoffOnlyInGuidedMode,
      "Engine running": loc.statusTextEngineRunning,
      "Starting engine": loc.statusTextStartingEngine,
      "Stopped engine": loc.statusTextStoppedEngine,
      "Engine: already running": loc.statusTextEngineAlreadyRunning,
      "Engine: Above redline RPM": loc.statusTextEngineAboveRedlineRpm,
      "Engine max crank attempts reached": loc.statusTextEngineMaxCrankAttemptsReached,
      "Engine: start control disabled by aux function": loc.statusTextEngineStartControlDisabledByAux,
      "Uncommanded engine stop": loc.statusTextUncommandedEngineStop,
      "Unknown EFI type": loc.statusTextUnknownEfiType,
      "SmartRTL deactivated: init failed": loc.statusTextSmartRtlDeactivatedInitFailed,
      "SmartRTL Low on space!": loc.statusTextSmartRtlLowOnSpace,
      "Terminating due to dual loss": loc.statusTextTerminatingDueToDualLoss,
      "Terminating due to fence breach": loc.statusTextTerminatingDueToFenceBreach,
      "Terminating due to RC failure": loc.statusTextTerminatingDueToRcFailure,
      "Unable to terminate, termination is not configured": loc.statusTextUnableToTerminateNotConfigured,
      "AFS not enabled, can't terminate the vehicle": loc.statusTextAfsNotEnabledCantTerminate,
      "AFS State: AFS_AUTO": loc.statusTextAfsStateAfsAuto,
      "AFS State: AFS_AUTO, GCS now OK": loc.statusTextAfsStateAfsAutoGcsOk,
      "AFS State: AFS_AUTO, GPS now OK": loc.statusTextAfsStateAfsAutoGpsOk,
      "AFS State: DATA_LINK_LOSS": loc.statusTextAfsStateDataLinkLoss,
      "AFS State: GPS_LOSS": loc.statusTextAfsStateGpsLoss,
      "ADSB: IDENT!": loc.statusTextAdsbIdent,
      "ADSB: Unable to initialize ADSB driver": loc.statusTextAdsbUnableInitializeDriver,
      "ADSB: Unable to initialize ADSB vehicle list": loc.statusTextAdsbUnableInitializeVehicleList,
      "Landing abort sequence start": loc.statusTextLandingAbortSequenceStart,
      "Land descend started": loc.statusTextLandDescendStarted,
      "Land final started": loc.statusTextLandFinalStarted,
      "Landing configuration error, invalid LAND_TYPE": loc.statusTextLandingConfigErrorInvalidLandType,
      "In landing sequence: mission reset": loc.statusTextInLandingSequenceMissionReset,
      "Unable to restart landing sequence": loc.statusTextUnableRestartLandingSequence,
      "Unable to start landing sequence": loc.statusTextUnableStartLandingSequence,
      "LandingGear: DEPLOY": loc.statusTextLandingGearDeploy,
      "LandingGear: RETRACT": loc.statusTextLandingGearRetract,
      "Manual recovery started": loc.statusTextManualRecoveryStarted,
      "Return path active": loc.statusTextReturnPathActive,
      "Return path started": loc.statusTextReturnPathStarted,
      "Rejecting RTL: closer land if mis continued": loc.statusTextRejectingRtlCloserLand,
      "Min Alt fence enabled (auto enable)": loc.statusTextMinAltFenceEnabledAuto,
      "Payload place aborted": loc.statusTextPayloadPlaceAborted,
      "Out of memory for upload": loc.statusTextOutOfMemoryForUpload,
      "Restored watchdog home": loc.statusTextRestoredWatchdogHome,
      "Soaring: Disabled.": loc.statusTextSoaringDisabled,
      "Soaring: Enabled, automatic mode changes.": loc.statusTextSoaringEnabledAutomaticModeChanges,
      "Soaring: Enabled, manual mode changes.": loc.statusTextSoaringEnabledManualModeChanges,
      "NET: Initialized": loc.statusTextNetInitialized,
      "NET: backend failed": loc.statusTextNetBackendFailed,
      "NET: backend init failed": loc.statusTextNetBackendInitFailed,
      "FlowCal: failed to start": loc.statusTextFlowCalFailedToStart,
      "failed to initialize MAVFTP": loc.statusTextFailedToInitializeMavftp,
      "FTP disabled": loc.statusTextFtpDisabled,
      "Compass cal requires reboot after priority change":
          loc.statusTextCompassCalRequiresRebootAfterPriorityChange,
      "Compass cal object not initialised":
          loc.statusTextCompassCalObjectNotInitialised,
      "Compass cal requires GPS lock": loc.statusTextCompassCalRequiresGpsLock,
      "CompassCalibrator: Cannot start compass thread.":
          loc.statusTextCompassCalibratorCannotStartThread,
      "Compass calibration failed to start":
          loc.statusTextCompassCalibrationFailedToStart,
      "Disarm to allow compass calibration":
          loc.statusTextDisarmToAllowCompassCalibration,
      "Mag: no position available": loc.statusTextMagNoPositionAvailable,
      "Mag: WMM table error": loc.statusTextMagWmmTableError,
      "Q_ENABLE 0": loc.statusTextQEnableZero,
      "HAL_QUADPLANE_ENABLED=0": loc.statusTextHalQuadplaneEnabledZero,
      "Not enough memory for quadplane":
          loc.statusTextNotEnoughMemoryForQuadplane,
      "trim over maximum of 10 degrees": loc.statusTextTrimOverMaximumTenDegrees,
      "unsupported trim rotation": loc.statusTextUnsupportedTrimRotation,
      'Airspeed 1 not healthy': loc.statusTextAirspeed1NotHealthy,
      'Alt disparity': loc.statusTextAltDisparity,
      'Altitude disparity': loc.statusTextAltitudeDisparity,
      'Auto mode not armable': loc.statusTextAutoModeNotArmable,
      'Battery below minimum arming capacity':
          loc.statusTextBatteryBelowMinArmingCapacity,
      'Battery below minimum arming voltage':
          loc.statusTextBatteryBelowMinArmingVoltage,
      'Battery unhealthy': loc.statusTextBatteryUnhealthy,
      'Battery failsafe': loc.statusTextBatteryFailsafe,
      'Battery low voltage failsafe': loc.statusTextBatteryLowVoltageFailsafe,
      'Battery critical voltage failsafe':
          loc.statusTextBatteryCriticalVoltageFailsafe,
      'Battery low capacity failsafe':
          loc.statusTextBatteryLowCapacityFailsafe,
      'Battery critical capacity failsafe':
          loc.statusTextBatteryCriticalCapacityFailsafe,
      'Battery failsafe misconfiguration':
          loc.statusTextBatteryFailsafeMisconfiguration,
      'Battery capacity failsafe critical >= low':
          loc.statusTextBatteryCapacityFailsafeCriticalGteLow,
      'Battery voltage failsafe critical >= low':
          loc.statusTextBatteryVoltageFailsafeCriticalGteLow,
      'Compass not calibrated': loc.statusTextCompassNotCalibrated,
      'Compass calibrated requires reboot':
          loc.statusTextCompassCalibratedRequiresReboot,
      'Compass calibration running': loc.statusTextCompassCalibrationRunning,
      'Compass offsets too high': loc.statusTextCompassOffsetsTooHigh,
      'Compasses inconsistent': loc.statusTextCompassesInconsistent,
      'Check mag field': loc.statusTextCheckMagField,
      'EKF attitude is bad': loc.statusTextEkfAttitudeBad,
      'EKF position variance': loc.statusTextEkfPositionVariance,
      'EKF velocity variance': loc.statusTextEkfVelocityVariance,
      'EKF compass variance': loc.statusTextEkfCompassVariance,
      'EKF height variance': loc.statusTextEkfHeightVariance,
      'Fence requires position': loc.statusTextFenceRequiresPosition,
      'Fence enabled, need position estimate':
          loc.statusTextFenceEnabledNeedPositionEstimate,
      'GPS Glitch': loc.statusTextGpsGlitch,
      'GPS blending unhealthy': loc.statusTextGpsBlendingUnhealthy,
      'GPS glitching': loc.statusTextGpsGlitching,
      'High GPS HDOP': loc.statusTextHighGpsHdop,
      'Home too far from EKF origin': loc.statusTextHomeTooFarFromEkfOrigin,
      'Gyros inconsistent': loc.statusTextGyrosInconsistent,
      'Gyros not calibrated': loc.statusTextGyrosNotCalibrated,
      'Gyros not healthy': loc.statusTextGyrosNotHealthy,
      'Need Alt Estimate': loc.statusTextNeedAltEstimate,
      'Need Position Estimate': loc.statusTextNeedPositionEstimate,
      'Need 3D Fix': loc.statusTextNeed3dFix,
      'RC not calibrated': loc.statusTextRcNotCalibrated,
      'RC not found': loc.statusTextRcNotFound,
      'RC calibrating': loc.statusTextRcCalibrating,
      'RTL mode not armable': loc.statusTextRtlModeNotArmable,
      'Safety Switch': loc.statusTextSafetySwitch,
      'Waiting for RC': loc.statusTextWaitingForRc,
      'Throttle failsafe': loc.statusTextThrottleFailsafe,
      'Throttle below failsafe': loc.statusTextThrottleBelowFailsafe,
      'Vehicle too far from EKF origin':
          loc.statusTextVehicleTooFarFromEkfOrigin,
      'winch unhealthy': loc.statusTextWinchUnhealthy,
      'Check Board Voltage': loc.statusTextCheckBoardVoltage,
      'Hardware safety switch': loc.statusTextHardwareSafetySwitch,
      'System not Initialized': loc.statusTextSystemNotInitialized,
      'No SD card': loc.statusTextNoSdCard,
      'Logging failed': loc.statusTextLoggingFailed,
      'Logging not started': loc.statusTextLoggingNotStarted,
      'Check fence': loc.statusTextCheckFence,
      'Fences invalid': loc.statusTextFencesInvalid,
      'Fences enabled, but none selected':
          loc.statusTextFencesEnabledButNoneSelected,
      'terrain disabled': loc.statusTextTerrainDisabled,
      'terrain required but disabled': loc.statusTextTerrainRequiredButDisabled,
      'terrain data expired, possible errors':
          loc.statusTextTerrainDataExpiredPossibleErrors,
      'waiting for terrain data': loc.statusTextWaitingForTerrainData,
      'Mode requires mission': loc.statusTextModeRequiresMission,
      'Mode not QMODE': loc.statusTextModeNotQmode,
      'In landing sequence': loc.statusTextInLandingSequence,
      'Q_ASSIST_SPEED is not set': loc.statusTextQAssistSpeedNotSet,
      'Quadplane enabled but not running':
          loc.statusTextQuadplaneEnabledButNotRunning,
      'quadplane needs SCHED_LOOP_RATE >= 100':
          loc.statusTextQuadplaneNeedsSchedLoopRate,
      'set Q_FWD_THR_USE to 0': loc.statusTextSetQFwdThrUseToZero,
      'set TAILSIT_ENABLE 0 or TILT_ENABLE 0':
          loc.statusTextSetTailsitOrTiltEnableZero,
      'tailsitter setup not complete, reboot':
          loc.statusTextTailsitterSetupNotCompleteReboot,
      'tiltrotor setup not complete, reboot':
          loc.statusTextTiltrotorSetupNotCompleteReboot,
      'unset one of RTL_AUTOLAND or Q_RTL_MODE':
          loc.statusTextUnsetRtlAutolandOrQRtlMode,
      'FS_GCS_ENABLE=2 removed, see FS_OPTIONS':
          loc.statusTextFsGcsEnableRemovedSeeFsOptions,
      'GCS failsafe on': loc.statusTextGcsFailsafeOn,
      'Radio failsafe on': loc.statusTextRadioFailsafeOn,
      'Motors Emergency Stopped': loc.statusTextMotorsEmergencyStopped,
      'Motor Interlock Enabled': loc.statusTextMotorInterlockEnabled,
      'Motor Interlock not configured': loc.statusTextMotorInterlockNotConfigured,
      'Motors: Check frame class and type':
          loc.statusTextMotorsCheckFrameClassAndType,
      'Motors: Check MOT_PWM_MIN and MOT_PWM_MAX':
          loc.statusTextMotorsCheckMotPwmRange,
      'Motors: MOT_SPIN_ARM > MOT_SPIN_MIN':
          loc.statusTextMotorsSpinArmGreaterThanSpinMin,
      'Motors: no SERVOx_FUNCTION set to MotorX':
          loc.statusTextMotorsNoServoFunctionSetToMotor,
      'Invalid MultiCopter FRAME_CLASS':
          loc.statusTextInvalidMulticopterFrameClass,
      'Inverted flight option not supported':
          loc.statusTextInvertedFlightOptionNotSupported,
      'Leaning': loc.statusTextLeaning,
      'Interlock/E-Stop Conflict (TradHeli only)':
          loc.statusTextInterlockEstopConflictTradHeliOnly,
      'Collective below failsafe (TradHeli only)':
          loc.statusTextCollectiveBelowFailsafeTradHeliOnly,
      'OpenDroneID: ARM_STATUS not available':
          loc.statusTextOpenDroneIdArmStatusNotAvailable,
      'OpenDroneID: SYSTEM not available':
          loc.statusTextOpenDroneIdSystemNotAvailable,
      'OpenDroneID: operator location must be set':
          loc.statusTextOpenDroneIdOperatorLocationMustBeSet,
      'OpenDroneID: UA_TYPE required in BasicID':
          loc.statusTextOpenDroneIdUaTypeRequiredInBasicId,
      'RTL_ALT_TYPE is above-terrain but no rangefinder':
          loc.statusTextRtlAltTypeAboveTerrainNoRangefinder,
      'RTL_ALT_TYPE is above-terrain but no terrain data':
          loc.statusTextRtlAltTypeAboveTerrainNoTerrainData,
      'RTL_ALT_TYPE is above-terrain but RTL_ALT>RNGFND_MAX':
          loc.statusTextRtlAltTypeAboveTerrainAltExceedsRangefinder,
      'Check ACRO_BAL_ROLL/PITCH': loc.statusTextCheckAcroBalRollPitch,
      'Check ANGLE_MAX': loc.statusTextCheckAngleMax,
      'Check FS_THR_VALUE': loc.statusTextCheckFsThrValue,
      'Check PILOT_SPEED_UP': loc.statusTextCheckPilotSpeedUp,
      'Check Q_ANGLE_MAX': loc.statusTextCheckQAngleMax,
      'Mode not armable': loc.statusTextModeNotArmableGeneric,
      'Invalid THR_FS_VALUE for reversed throttle input':
          loc.statusTextInvalidThrFsValueForReversedThrottle,
      'VTOL Fwd Throttle iz not zero':
          loc.statusTextVtolFwdThrottleIsNotZero,
      'OA requires reboot': loc.statusTextOaRequiresReboot,
      'AP_Relay not available': loc.statusTextApRelayNotAvailable,
      'Auxiliary authorisation refused':
          loc.statusTextAuxiliaryAuthorisationRefused,
      'Too many auxiliary authorisers':
          loc.statusTextTooManyAuxiliaryAuthorisers,
      'memory low for auxiliary authorisation':
          loc.statusTextMemoryLowForAuxiliaryAuthorisation,
      'Disarm Switch on': loc.statusTextDisarmSwitchOn,
      'Downloading logs': loc.statusTextDownloadingLogs,
      'Mount: check TYPE': loc.statusTextMountCheckType,
      'Mount: not healthy': loc.statusTextMountNotHealthy,
      'Param storage failed': loc.statusTextParamStorageFailed,
      'parameter storage full': loc.statusTextParameterStorageFull,
      'Terrain out of memory': loc.statusTextTerrainOutOfMemory,
      'vehicle outside fence': loc.statusTextVehicleOutsideFence,
      'Fence breach cleared': loc.statusTextFenceBreachCleared,
      'VisOdom: not healthy': loc.statusTextVisOdomNotHealthy,
      'VisOdom: out of memory': loc.statusTextVisOdomOutOfMemory,
      'No sufficiently close rally point located':
          loc.statusTextNoCloseRallyPointLocated,
      'No mission library present': loc.statusTextNoMissionLibraryPresent,
      'No rally library present': loc.statusTextNoRallyLibraryPresent,
      'Chute has no channel': loc.statusTextChuteHasNoChannel,
      'Chute has no relay': loc.statusTextChuteHasNoRelay,
      'Chute is released': loc.statusTextChuteIsReleased,
      "Can't check rally without position":
          loc.statusTextCannotCheckRallyWithoutPosition,
      'ADSB out of memory': loc.statusTextAdsbOutOfMemory,
      'Batch sampling requires reboot':
          loc.statusTextBatchSamplingRequiresReboot,
      'BendyRuler OA requires reboot':
          loc.statusTextBendyRulerOaRequiresReboot,
      'CrashDump data detected': loc.statusTextCrashDumpDataDetected,
      'Dijkstra OA requires reboot':
          loc.statusTextDijkstraOaRequiresReboot,
      'DroneCAN: Failed to access storage!':
          loc.statusTextDroneCanFailedAccessStorage,
      'Duplicate Aux Switch Options':
          loc.statusTextDuplicateAuxSwitchOptions,
      'EKF3 waiting for GPS config data':
          loc.statusTextEkf3WaitingForGpsConfigData,
      'Failed to open mission.stg': loc.statusTextFailedToOpenMissionStg,
      'FENCE_MARGIN is less than FENCE_RADIUS':
          loc.statusTextFenceMarginLessThanFenceRadius,
      'FENCE_MARGIN too big': loc.statusTextFenceMarginTooBig,
      'ESC: Change to MSP mode': loc.statusTextEscChangeToMspMode,
      'ESC: Change to BLHeli mode': loc.statusTextEscChangeToBlheliMode,
      'FETtec: Invalid motor mask': loc.statusTextFettecInvalidMotorMask,
      'FETtec: No uart': loc.statusTextFettecNoUart,
      'FETtec: Not initialised': loc.statusTextFettecNotInitialised,
      'FFT calibrating noise': loc.statusTextFftCalibratingNoise,
      'FFT self-test failed, max error Hz':
          loc.statusTextFftSelfTestFailedMaxErrorHz,
      'FFT still analyzing': loc.statusTextFftStillAnalyzing,
      'Generator: Not healthy': loc.statusTextGeneratorNotHealthy,
      'Generator: No backend driver': loc.statusTextGeneratorNoBackendDriver,
      'In OSD menu': loc.statusTextInOsdMenu,
      'Margin is less than inclusion circle radius':
          loc.statusTextMarginLessThanInclusionCircleRadius,
      'Multiple SERIAL ports configured for RC input':
          loc.statusTextMultipleSerialPortsForRcInput,
      'Multiple SERIAL ports configured for RC in':
          loc.statusTextMultipleSerialPortsForRcInput,
      'Requested rate too fast. Increase SCHED_LOOP_RATE':
          loc.statusTextRequestedRateTooFastIncreaseSchedLoopRate,
      'Same rfnd on different CAN ports':
          loc.statusTextSameRangefinderOnDifferentCanPorts,
      'temperature cal running': loc.statusTextTemperatureCalRunning,
      'BTN_PINx=y, set SERVOz_FUNCTION=-1': loc
          .statusTextPinConflictSetServoFunction('BTN', 'x', 'y', 'z'),
      'DroneCAN: Duplicate Node x../y!':
          loc.statusTextDronecanDuplicateNode('x..', 'y'),
      'EKF3 Roll/Pitch inconsistent by x degs':
          loc.statusTextEkf3RollPitchInconsistentBy('x'),
      'EKF3 Yaw inconsistent by x degs':
          loc.statusTextEkf3YawInconsistentBy('x'),
      'FETtec: Invalid pole count x':
          loc.statusTextFettecInvalidPoleCount('x'),
      'FETtec: x of y ESCs are not running':
          loc.statusTextFettecEscNotRunning('x', 'y'),
      'FETtec: x of y ESCs are not sending telem':
          loc.statusTextFettecEscNotSendingTelem('x', 'y'),
      'FFT config MAXHZ xHz > yHz': loc.statusTextFftConfigMaxHz('x', 'y'),
      'FFT: calibrated xHz/xHz/xHz':
          loc.statusTextFftCalibratedTriple('x', 'x', 'x'),
      'FFT: resolution is xHz, increase length':
          loc.statusTextFftResolutionIncreaseLength('x'),
      'GPS Node x not set as instance y':
          loc.statusTextGpsNodeNotSetAsInstance('x', 'y'),
      'GPS x: Bad fix': loc.statusTextGpsBadFix('x'),
      'GPS x: not healthy': loc.statusTextGpsNotHealthy('x'),
      'GPS x: was not found': loc.statusTextGpsNotFound('x'),
      'Gyro x rate yHz < loop rate z Hz':
          loc.statusTextGyroRateBelowLoopRate('x', 'y', 'z'),
      'RELAYx_PIN=y invalid':
          loc.statusTextPinAssignmentInvalid('RELAY', 'x', 'y'),
      'RELAYx_PIN=y, set SERVx_FUNCTION=-1':
          loc.statusTextPinConflictSetServoFunction('RELAY', 'x', 'y', 'x'),
      'RNGFNDx_PIN=y invalid':
          loc.statusTextPinAssignmentInvalid('RNGFND', 'x', 'y'),
      'RNGFNDx_PIN=y, set SERVOx_FUNCTION=-1':
          loc.statusTextPinConflictSetServoFunction('RNGFND', 'x', 'y', 'x'),
      'RPMx_PIN=y invalid': loc.statusTextPinAssignmentInvalid('RPM', 'x', 'y'),
      'RPMx_PIN=y, set SERVOx_FUNCTION=-1':
          loc.statusTextPinConflictSetServoFunction('RPM', 'x', 'y', 'x'),
      'Proximity x deg, ym (want > Zm)':
          loc.statusTextProximityTooClose('x', 'y', 'Z'),
    };
    exactPhraseMap.forEach((en, localized) {
      text = text.replaceAll(RegExp(RegExp.escape(en), caseSensitive: false), localized);
    });

    final regexRules = <MapEntry<RegExp, String Function(Match)>>[
      MapEntry(
        RegExp(r'EKF3\s+IMU(\d+)\s+tilt alignment complete',
            caseSensitive: false),
        (m) => loc.statusTextEkf3ImuTiltAlignmentComplete(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'EKF3\s+IMU(\d+)\s+initiali[sz]ed', caseSensitive: false),
        (m) => loc.statusTextEkf3ImuInitialised(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'EKF3\s+IMU(\d+)\s+initial yaw alignment complete',
            caseSensitive: false),
        (m) => loc.statusTextEkf3ImuInitialYawAlignmentComplete(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'EKF3\s+IMU(\d+)\s+origin set', caseSensitive: false),
        (m) => loc.statusTextEkf3ImuOriginSet(m.group(1)!),
      ),
      MapEntry(
        RegExp(
            r'EKF3\s+IMU(\d+)\s+MAG(\d+)\s+initial yaw alignment complete',
            caseSensitive: false),
        (m) => loc.statusTextEkf3ImuMagInitialYawAlignmentComplete(
          m.group(1)!,
          m.group(2)!,
        ),
      ),
      MapEntry(
        RegExp(
            r'EKF3\s+IMU(\d+)\s+MAG(\d+)\s+in-flight yaw alignment complete',
            caseSensitive: false),
        (m) => loc.statusTextEkf3ImuMagInFlightYawAlignmentComplete(
          m.group(1)!,
          m.group(2)!,
        ),
      ),
      MapEntry(
        RegExp(r'EKF2\s+IMU(\d+)\s+tilt alignment complete',
            caseSensitive: false),
        (m) => loc.statusTextEkf2ImuTiltAlignmentComplete(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'EKF2\s+IMU(\d+)\s+initiali[sz]ed', caseSensitive: false),
        (m) => loc.statusTextEkf2ImuInitialised(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'EKF2\s+IMU(\d+)\s+initial yaw alignment complete',
            caseSensitive: false),
        (m) => loc.statusTextEkf2ImuInitialYawAlignmentComplete(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'EKF2\s+IMU(\d+)\s+origin set', caseSensitive: false),
        (m) => loc.statusTextEkf2ImuOriginSet(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'ESC:\s*ESC:\s*(\d+)\s+motors mask=(0x[0-9A-Fa-f]+)',
            caseSensitive: false),
        (m) => loc.statusTextEscMotorsMask(m.group(1)!, m.group(2)!),
      ),
      MapEntry(
        RegExp(r'ESC:\s*(\d+)\s+motors mask=(0x[0-9A-Fa-f]+)',
            caseSensitive: false),
        (m) => loc.statusTextEscMotorsMask(m.group(1)!, m.group(2)!),
      ),
      MapEntry(
        RegExp(r'ESC:\s*BLHeli installed on port\s*(\d+)',
            caseSensitive: false),
        (m) => loc.statusTextEscBlheliInstalledOnPort(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'(.+)\[(\d+)\]:\s*no sensor found', caseSensitive: false),
        (m) => loc.statusTextSensorNotFound(m.group(1)!, m.group(2)!),
      ),
      MapEntry(
        RegExp(r'Airspeed\s+(\d+)\s+init failed', caseSensitive: false),
        (m) => loc.statusTextAirspeedInitFailed(m.group(1)!),
      ),
      MapEntry(
        // 固件常见拼写：initialized / initalized（少一个 i）
        RegExp(r'Airspeed\s+(\d+)\s+not init(?:i)?alized, cannot cal',
            caseSensitive: false),
        (m) => loc.statusTextAirspeedNotInitializedCannotCal(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'AHRS:\s*(.+?)\s*active', caseSensitive: false),
        (m) => loc.statusTextAhrsFilterActive(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'Barometer\s+(\d+)\s+calibration complete', caseSensitive: false),
        (m) => loc.statusTextBarometerCalibrationComplete(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'Airspeed\s+(\d+)\s+calibrated$', caseSensitive: false),
        (m) => loc.statusTextAirspeedCalibrated(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'Airspeed\s+(\d+)\s+calibrated, offset = ([0-9.]+)', caseSensitive: false),
        (m) => loc.statusTextAirspeedCalibratedWithOffset(m.group(1)!, m.group(2)!),
      ),
      MapEntry(
        RegExp(r'Airspeed\s+(\d+)\s+calibration started', caseSensitive: false),
        (m) => loc.statusTextAirspeedCalibrationStarted(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'Airspeed\s+(\d+)\s+unhealthy', caseSensitive: false),
        (m) => loc.statusTextAirspeedUnhealthy(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'QuadPlane initiali[sz]ed, (.+)', caseSensitive: false),
        (m) => loc.statusTextQuadplaneInitialisedFrame(m.group(1)!.trim()),
      ),
      MapEntry(
        RegExp(r'Unsupported FTP:\s*(\d+)', caseSensitive: false),
        (m) => loc.statusTextUnsupportedFtpOpcode(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'Config Error: Unsupported Q_FRAME_CLASS (\d+)',
            caseSensitive: false),
        (m) => loc.statusTextUnsupportedQFrameClass(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'Allocation Error: Unable to allocate (.+)',
            caseSensitive: false),
        (m) => loc.statusTextAllocationErrorUnableToAllocate(m.group(1)!.trim()),
      ),
      MapEntry(
        RegExp(r'EKF3\s+IMU(\d+)\s+forced reset', caseSensitive: false),
        (m) => loc.statusTextEkf3ImuForcedReset(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'EKF3\s+IMU(\d+)\s+yaw aligned(?: to GPS velocity| using GPS)?', caseSensitive: false),
        (m) => loc.statusTextEkf3ImuYawAligned(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'EKF3\s+IMU(\d+)\s+stopped aiding', caseSensitive: false),
        (m) => loc.statusTextEkf3ImuStoppedAiding(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'EKF3\s+IMU(\d+)\s+started relative aiding', caseSensitive: false),
        (m) => loc.statusTextEkf3ImuStartedRelativeAiding(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'EKF3\s+IMU(\d+)\s+is using GPS', caseSensitive: false),
        (m) => loc.statusTextEkf3ImuIsUsingGps(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'GPS\s+(\d+):\s*detected\s+(.+)', caseSensitive: false),
        (m) => loc.statusTextGpsDetected(m.group(1)!, m.group(2)!),
      ),
      MapEntry(
        RegExp(r'ESC:\s*bad channel\s*(\d+)', caseSensitive: false),
        (m) => loc.statusTextEscBadChannel(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'ESC:\s*Running test on channel\s*(\d+)', caseSensitive: false),
        (m) => loc.statusTextEscRunningTestOnChannel(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'ESC:\s*Test\s+(PASSED|FAILED)', caseSensitive: false),
        (m) => loc.statusTextEscTestResult(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'Field Elevation Set:\s*([0-9.]+)m', caseSensitive: false),
        (m) => loc.statusTextFieldElevationSet(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'Mission:\s*(\d+)\s+(\S+)$', caseSensitive: false),
        (m) => loc.statusTextMissionTwoItems(
          MissionCurrentDisplay.formatMissionStatusSeq(m.group(1)!),
          _localizeMissionItem(m.group(2)!, loc),
        ),
      ),
      MapEntry(
        RegExp(r'Mission:\s*(\d+)\s+(\S+)\s+(\d+)$', caseSensitive: false),
        (m) => loc.statusTextMissionThreeItems(
          MissionCurrentDisplay.formatMissionStatusSeq(m.group(1)!),
          _localizeMissionItem(m.group(2)!, loc),
          m.group(3)!,
        ),
      ),
      MapEntry(
        RegExp(r'Mission:\s*(\d+)\s+Jump\s+(\d+)/(\d+|unlimited)', caseSensitive: false),
        (m) => loc.statusTextMissionJump(
          MissionCurrentDisplay.formatMissionStatusSeq(m.group(1)!),
          m.group(2)!,
          m.group(3)!,
        ),
      ),
      MapEntry(
        RegExp(r'Reached waypoint\s*#(\d+)\s*dist\s*(\d+)m', caseSensitive: false),
        (m) => loc.statusTextReachedWaypoint(m.group(1)!, m.group(2)!),
      ),
      MapEntry(
        RegExp(r'Passed waypoint\s*#(\d+)\s*dist\s*(\d+)m', caseSensitive: false),
        (m) => loc.statusTextPassedWaypoint(m.group(1)!, m.group(2)!),
      ),
      MapEntry(
        RegExp(r'Reached command\s*#(\d+)', caseSensitive: false),
        (m) => loc.statusTextReachedCommand(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'Delaying\s*(\d+)\s*sec', caseSensitive: false),
        (m) => loc.statusTextDelayingSeconds(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'Takeoff level-off starting at\s*([0-9.]+)m', caseSensitive: false),
        (m) => loc.statusTextTakeoffLevelOffStartingAt(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'Autoland direction=\s*(\d+)', caseSensitive: false),
        (m) => loc.statusTextAutolandDirection(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'Triggered AUTO\.\s*GPS speed\s*=\s*([0-9.]+)', caseSensitive: false),
        (m) => loc.statusTextTriggeredAutoGpsSpeed(m.group(1)!),
      ),
      MapEntry(
        RegExp(
          r'Armed AUTO,\s*xaccel\s*=\s*([0-9.]+)\s*m/s/s,\s*waiting\s*([0-9.]+)\s*sec',
          caseSensitive: false,
        ),
        (m) => loc.statusTextArmedAutoXaccelWaiting(m.group(1)!, m.group(2)!),
      ),
      MapEntry(
        RegExp(
          r'Takeoff timeout:\s*([0-9.]+)\s*m/s speed\s*<\s*4m/s',
          caseSensitive: false,
        ),
        (m) => loc.statusTextTakeoffTimeoutLowSpeed(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'Takeoff complete at\s*([0-9.]+)m', caseSensitive: false),
        (m) => loc.statusTextTakeoffCompleteAt(m.group(1)!),
      ),
      MapEntry(
        RegExp(
          r'Takeoff to\s*([0-9.]+)m\s*for\s*([0-9.]+)m\s*heading\s*([0-9.]+)\s*deg',
          caseSensitive: false,
        ),
        (m) => loc.statusTextTakeoffToAltDistHeading(
          m.group(1)!,
          m.group(2)!,
          m.group(3)!,
        ),
      ),
      MapEntry(
        RegExp(r'Mission:\s*starting circle\s*(\d+)/(\d+)', caseSensitive: false),
        (m) => loc.statusTextMissionStartingCircle(m.group(1)!, m.group(2)!),
      ),
      MapEntry(
        RegExp(r'Watchdog:\s*resume WP\s*(\d+)', caseSensitive: false),
        (m) => loc.statusTextWatchdogResumeWp(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'Loiter to alt was stuck at\s*(\d+)', caseSensitive: false),
        (m) => loc.statusTextLoiterToAltStuckAt(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'Skipping invalid cmd\s*#(\d+)', caseSensitive: false),
        (m) => loc.statusTextSkippingInvalidCmd(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'Only\s*(\d+)\s*items are supported', caseSensitive: false),
        (m) => loc.statusTextOnlyItemsSupported(m.group(1)!),
      ),
      MapEntry(
        RegExp(
          r'Holding course\s*(\d+)\s*at\s*([0-9.]+)m/s\s*\(([0-9.]+)\)',
          caseSensitive: false,
        ),
        (m) => loc.statusTextHoldingCourse(
          m.group(1)!,
          m.group(2)!,
          m.group(3)!,
        ),
      ),
      MapEntry(
        RegExp(r'Reached descent rate\s*([0-9.]+)\s*m/s', caseSensitive: false),
        (m) => loc.statusTextReachedDescentRate(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'Set airspeed\s*(\d+)\s*m/s', caseSensitive: false),
        (m) => loc.statusTextSetAirspeed(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'Set groundspeed\s*(\d+)', caseSensitive: false),
        (m) => loc.statusTextSetGroundspeed(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'Set inverted\s*(\d+)', caseSensitive: false),
        (m) => loc.statusTextSetInverted(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'Set throttle\s*(\d+)', caseSensitive: false),
        (m) => loc.statusTextSetThrottle(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'Selected an approach path of\s*([0-9.]+)', caseSensitive: false),
        (m) => loc.statusTextSelectedApproachPath(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'EKF2\s+IMU(\d+)\s+forced reset', caseSensitive: false),
        (m) => loc.statusTextEkf2ImuForcedReset(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'EKF2\s+IMU(\d+)\s+has stopped aiding', caseSensitive: false),
        (m) => loc.statusTextEkf2ImuStoppedAiding(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'EKF2\s+IMU(\d+)\s+is using GPS', caseSensitive: false),
        (m) => loc.statusTextEkf2ImuIsUsingGps(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'EKF2\s+IMU(\d+)\s+is using external nav data', caseSensitive: false),
        (m) => loc.statusTextEkf2ImuIsUsingExternalNav(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'EKF3\s+IMU(\d+)\s+emergency yaw reset', caseSensitive: false),
        (m) => loc.statusTextEkf3ImuEmergencyYawReset(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'EKF3\s+IMU(\d+)\s+GSF: not enough memory', caseSensitive: false),
        (m) => loc.statusTextEkf3ImuGsfNotEnoughMemory(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'EKF3\s+IMU(\d+)\s+is using external nav data', caseSensitive: false),
        (m) => loc.statusTextEkf3ImuIsUsingExternalNav(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'EKF3\s+IMU(\d+)\s+is using range beacons', caseSensitive: false),
        (m) => loc.statusTextEkf3ImuIsUsingRangeBeacons(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'EKF3\s+IMU(\d+)\s+MAG(\d+)\s+ground mag anomaly, yaw re-aligned', caseSensitive: false),
        (m) => loc.statusTextEkf3ImuMagGroundMagAnomaly(m.group(1)!, m.group(2)!),
      ),
      MapEntry(
        RegExp(r'Battery\s+(\d+)\s+is\s+(\S+)\s+([0-9.]+)V used\s+([0-9.]+)\s+mAh', caseSensitive: false),
        (m) => loc.statusTextBatteryStatus(m.group(1)!, m.group(2)!, m.group(3)!, m.group(4)!),
      ),
      MapEntry(
        RegExp(r'ADSB:\s*Found transceiver on channel\s+(\d+)', caseSensitive: false),
        (m) => loc.statusTextAdsbFoundTransceiverOnChannel(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'Aborting termination due to\s+(.+)', caseSensitive: false),
        (m) => loc.statusTextAbortingTerminationDueTo(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'Mag:\s*Compass\s+#(\d+)\s+with DEVID\s+(\d+)\s+removed', caseSensitive: false),
        (m) => loc.statusTextMagCompassDevidRemoved(m.group(1)!, m.group(2)!),
      ),
      MapEntry(
        RegExp(r'Mag:\s*Compass\s+#(\d+)\s+with DEVID\s+(\d+)\s+replaced', caseSensitive: false),
        (m) => loc.statusTextMagCompassDevidReplaced(m.group(1)!, m.group(2)!),
      ),
      MapEntry(
        RegExp(r'CAN\[(\d+)\]\s+(.+)', caseSensitive: false),
        (m) => loc.statusTextCanBusMessage(m.group(1)!, m.group(2)!),
      ),
      MapEntry(
        RegExp(r'Beginning\s+INS\s+calibration[.,]?\s*Do\s+not\s+move\s+plane',
            caseSensitive: false),
        (_) => loc.statusTextBeginningInsCalibrationDoNotMovePlane,
      ),
      MapEntry(
        RegExp(r'([A-Za-z][A-Za-z0-9_]*)\s*mode\s*not\s*armable',
            caseSensitive: false),
        (m) => loc.statusTextModeNotArmable(m.group(1)!.toUpperCase()),
      ),
      MapEntry(
        RegExp(r'Check mag field.*', caseSensitive: false),
        (_) => loc.statusTextCheckMagField,
      ),
      MapEntry(
        RegExp(r'Compass\s*([0-9xX]+)\s*not healthy', caseSensitive: false),
        (m) => loc.statusTextCompassNotHealthy(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'DroneCAN:\s*Duplicate Node\s*([0-9xX.]+)/([0-9xX]+)!',
            caseSensitive: false),
        (m) => loc.statusTextDronecanDuplicateNode(m.group(1)!, m.group(2)!),
      ),
      MapEntry(
        RegExp(r'DroneCAN:\s*Failed to add Node\s*([0-9xX]+)!',
            caseSensitive: false),
        (m) => loc.statusTextDronecanFailedAddNode(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'DroneCAN:\s*Node\s*([0-9xX]+)\s*unhealthy!',
            caseSensitive: false),
        (m) => loc.statusTextDronecanNodeUnhealthy(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'EKF3([0-9xX]*)\s*vel error\s*([0-9.xXyYzZ]+)',
            caseSensitive: false),
        (m) => loc.statusTextEkf3VelError(
          m.group(1)!.isEmpty ? '3' : m.group(1)!,
          m.group(2)!,
        ),
      ),
      MapEntry(
        RegExp(r'Flight\s*mode\s*(.+?)\s*restored',
            caseSensitive: false),
        (m) => loc.statusTextFlightModeRestored(m.group(1)!.trim()),
      ),
      MapEntry(
        RegExp(r'Bad parameter:\s*([A-Z0-9_]+)\s*must be >\s*0',
            caseSensitive: false),
        (m) => loc.statusTextBadParameterMustBeGreaterThanZero(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'Board\s*\(([^)]+)\)\s*out of range\s*([0-9.]+)-([0-9.]+)v',
            caseSensitive: false),
        (m) => loc.statusTextBoardVoltageOutOfRange(
          m.group(1)!,
          m.group(2)!,
          m.group(3)!,
        ),
      ),
      MapEntry(
        RegExp(r'Servo voltage to low\s*\(([^)]+)\s*<\s*([0-9.]+)v\)',
            caseSensitive: false),
        (m) => loc.statusTextServoVoltageTooLow(m.group(1)!, m.group(2)!),
      ),
      MapEntry(
        RegExp(r'Scripting:\s*(.+?)\s*failed to start', caseSensitive: false),
        (m) => loc.statusTextScriptingFailedToStart(m.group(1)!.trim()),
      ),
      MapEntry(
        RegExp(r'Scripting:\s*(.+?)\s*out of memory', caseSensitive: false),
        (m) => loc.statusTextScriptingOutOfMemory(m.group(1)!.trim()),
      ),
      MapEntry(
        RegExp(r'Scripting:\s*(loaded|running)\s*CRC incorrect want:\s*([^\s]+)',
            caseSensitive: false),
        (m) => loc.statusTextScriptingCrcIncorrect(
          m.group(1)!.toLowerCase(),
          m.group(2)!,
        ),
      ),
      MapEntry(
        RegExp(r'Failed to create log directory\s+(.+?)\s*:\s*([A-Z_]+)',
            caseSensitive: false),
        (m) => loc.statusTextFailedCreateLogDirectory(
          m.group(1)!.trim(),
          m.group(2)!.trim(),
        ),
      ),
      MapEntry(
        RegExp(r'Invalid\s+(FENCE_[A-Z_]+)\s+value', caseSensitive: false),
        (m) => loc.statusTextInvalidFenceValue(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'(FENCE_[A-Z_]+)\s*<\s*(FENCE_[A-Z_]+)', caseSensitive: false),
        (m) => loc.statusTextFenceValueLessThan(m.group(1)!, m.group(2)!),
      ),
      MapEntry(
        RegExp(r'(BTN|RELAY|RNGFND|RPM)_PIN([0-9xX]+)=([0-9xXyYzZ]+)\s*invalid',
            caseSensitive: false),
        (m) => loc.statusTextPinAssignmentInvalid(
          m.group(1)!.toUpperCase(),
          m.group(2)!,
          m.group(3)!,
        ),
      ),
      MapEntry(
        RegExp(
            r'(BTN|RELAY|RNGFND|RPM)_PIN([0-9xX]+)=([0-9xXyYzZ]+),\s*set\s*(?:SERVO|SERV)([0-9xXyYzZ]+)_FUNCTION=-1',
            caseSensitive: false),
        (m) => loc.statusTextPinConflictSetServoFunction(
          m.group(1)!.toUpperCase(),
          m.group(2)!,
          m.group(3)!,
          m.group(4)!,
        ),
      ),
      MapEntry(
        RegExp(r'RNGFND([0-9xX]*)_PIN\s*not set', caseSensitive: false),
        (m) => loc.statusTextRangefinderPinNotSet(
          m.group(1)!.isEmpty ? 'x' : m.group(1)!,
        ),
      ),
      MapEntry(
        RegExp(r'RPM([0-9xX]*)_PIN\s*not set', caseSensitive: false),
        (m) => loc.statusTextRpmPinNotSet(
          m.group(1)!.isEmpty ? 'x' : m.group(1)!,
        ),
      ),
      MapEntry(
        RegExp(r'(Roll|Pitch|Yaw|Throttle)\s*radio\s*max\s*too\s*low',
            caseSensitive: false),
        (m) => loc.statusTextRadioMaxTooLow(_rcAxisLabel(m.group(1)!, loc)),
      ),
      MapEntry(
        RegExp(r'(Roll|Pitch|Yaw|Throttle)\s*radio\s*min\s*too\s*high',
            caseSensitive: false),
        (m) => loc.statusTextRadioMinTooHigh(_rcAxisLabel(m.group(1)!, loc)),
      ),
      MapEntry(
        RegExp(r'Missing mission item:\s*(.+)', caseSensitive: false),
        (m) => loc.statusTextMissingMissionItem(m.group(1)!.trim()),
      ),
      MapEntry(
        RegExp(r'Motors:\s*MOT_SPIN_MIN too high.*', caseSensitive: false),
        (_) => loc.statusTextMotorsSpinMinTooHigh,
      ),
      MapEntry(
        RegExp(r'Proximity\s*([0-9.]+)\s*deg,\s*([0-9.]+)\s*m\s*\(want >\s*([0-9.]+)\s*m\)',
            caseSensitive: false),
        (m) => loc.statusTextProximityTooClose(
          m.group(1)!,
          m.group(2)!,
          m.group(3)!,
        ),
      ),
      MapEntry(
        RegExp(r'GPS\s*([0-9]+)\s*:\s*Bad fix', caseSensitive: false),
        (m) => loc.statusTextGpsBadFix(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'GPS\s*([0-9]+)\s*:\s*No fix', caseSensitive: false),
        (m) => loc.statusTextGpsNoFix(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'GPS\s*([0-9]+)\s*:\s*not healthy', caseSensitive: false),
        (m) => loc.statusTextGpsNotHealthy(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'GPS\s*([0-9]+)\s*:\s*was not found', caseSensitive: false),
        (m) => loc.statusTextGpsNotFound(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'GPS\s*([0-9xX]+)\s*still configuring this GPS',
            caseSensitive: false),
        (m) => loc.statusTextGpsStillConfiguring(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'GPS\s*([0-9xX]+)\s*:\s*primary but TYPE 0',
            caseSensitive: false),
        (m) => loc.statusTextGpsPrimaryButTypeZero(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'GPS([0-9xX]+)\s*yaw not available', caseSensitive: false),
        (m) => loc.statusTextGpsYawNotAvailable(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'GPS Node\s*([0-9xX]+)\s*not set as instance\s*([0-9xX]+)',
            caseSensitive: false),
        (m) => loc.statusTextGpsNodeNotSetAsInstance(m.group(1)!, m.group(2)!),
      ),
      MapEntry(
        RegExp(r'Compass\s*([0-9]+)\s*not healthy', caseSensitive: false),
        (m) => loc.statusTextCompassNotHealthy(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'GPS alt error\s*([0-9.]+)m', caseSensitive: false),
        (m) => loc.statusTextGpsAltError(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'GPS alt error\s*([0-9.xX]+)m\s*\(see BARO_ALTERR_MAX\)',
            caseSensitive: false),
        (m) => loc.statusTextGpsAltErrorSeeBaroAlterrMax(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'GPS and AHRS differ by\s*([0-9.]+)m', caseSensitive: false),
        (m) => loc.statusTextGpsAhrsDifferBy(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'GPS and AHRS differ by\s*([0-9.xX]+)m', caseSensitive: false),
        (m) => loc.statusTextGpsAhrsDifferBy(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'GPS positions differ by\s*([0-9.]+)m', caseSensitive: false),
        (m) => loc.statusTextGpsPositionsDifferBy(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'GPS positions differ by\s*([0-9.xX]+)m',
            caseSensitive: false),
        (m) => loc.statusTextGpsPositionsDifferBy(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'EKF3 Yaw inconsistent by\s*([0-9.]+)\s*degs',
            caseSensitive: false),
        (m) => loc.statusTextEkf3YawInconsistentBy(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'EKF3 Roll/Pitch inconsistent by\s*([0-9.]+)\s*degs',
            caseSensitive: false),
        (m) => loc.statusTextEkf3RollPitchInconsistentBy(m.group(1)!),
      ),
      MapEntry(
        RegExp(
            r'Gyro\s*([0-9]+)\s*rate\s*([0-9.]+)\s*Hz\s*<\s*loop rate\s*([0-9.]+)\s*Hz',
            caseSensitive: false),
        (m) => loc.statusTextGyroRateBelowLoopRate(
          m.group(1)!,
          m.group(2)!,
          m.group(3)!,
        ),
      ),
      MapEntry(
        RegExp(
            r'Gyro\s*([0-9xX]+)\s*rate\s*([0-9.xXyYzZ]+)\s*Hz\s*<\s*loop rate\s*([0-9.xXyYzZ]+)\s*Hz',
            caseSensitive: false),
        (m) => loc.statusTextGyroRateBelowLoopRate(
          m.group(1)!,
          m.group(2)!,
          m.group(3)!,
        ),
      ),
      MapEntry(
        RegExp(r'heater temp low\s*\(([^)]+)\s*<\s*([0-9.]+)\)',
            caseSensitive: false),
        (m) => loc.statusTextHeaterTempLow(m.group(1)!, m.group(2)!),
      ),
      MapEntry(
        RegExp(r'Internal errors\s*([^\s]+)\s*l:([0-9%u]+)\s*(.*)',
            caseSensitive: false),
        (m) => loc.statusTextInternalErrors(
          m.group(1)!,
          m.group(2)!,
          m.group(3)!.trim(),
        ),
      ),
      MapEntry(
        RegExp(r'Main loop slow\s*\(([0-9.xXyYzZ]+)Hz\s*<\s*([0-9.]+)Hz\)',
            caseSensitive: false),
        (m) => loc.statusTextMainLoopSlow(m.group(1)!, m.group(2)!),
      ),
      MapEntry(
        RegExp(r'Mode channel and RCx_OPTION conflict', caseSensitive: false),
        (_) => loc.statusTextModeChannelAndRcxOptionConflict,
      ),
      MapEntry(
        // 与 ap_message 同一坑：ArduPilot 的 GCS_SEND_TEXT 有的写 `ID %u`，
        // 有的写 `ID (%u)`，编号两侧的冒号/等号/括号都要容忍。
        RegExp(
            r'Requested\s+rate\s+for\s+message\s+ID\s*[:(=]?\s*([0-9A-Za-z_]+)\)?\s+too\s+fast\.\s+Increase\s+SCHED_LOOP_RATE',
            caseSensitive: false),
        (m) => loc
            .statusTextRequestedRateForMessageTooFastIncreaseSchedLoopRate(
                m.group(1)!),
      ),
      MapEntry(
        RegExp(
            r'Requested\s+rate\s*(?:for\s*)?(?:message|msg)?\s*(?:ID)?\s*[:(=]?\s*([0-9A-Za-z_]+)\)?\s+too\s+fast(?:\s*[,.;:]?\s*Increase\s+SCHED_LOOP_RATE)?\.?',
            caseSensitive: false),
        (m) => loc
            .statusTextRequestedRateForMessageTooFastIncreaseSchedLoopRate(
                m.group(1)!),
      ),
      MapEntry(
        RegExp(
            r'Requested\s+(?:stream\s+)?rate\s*(?:for\s*)?(?:message|msg)?\s*(?:ID)?\s*[:(=]?\s*([0-9A-Za-z_]+)\)?.*(?:too\s+high|too\s+fast)(?:\s*[,.;:]?\s*Increase\s+SCHED_LOOP_RATE)?\.?',
            caseSensitive: false),
        (m) => loc
            .statusTextRequestedRateForMessageTooFastIncreaseSchedLoopRate(
                m.group(1)!),
      ),
      MapEntry(
        RegExp(
            r'Requested\s+rate\s+too\s+fast(?:\s*[,.;:]?\s*Increase\s+SCHED_LOOP_RATE)?\.?',
            caseSensitive: false),
        (_) => loc.statusTextRequestedRateTooFastIncreaseSchedLoopRate,
      ),
      MapEntry(
        RegExp(
            r'Requested\s+(?:stream\s+)?rate\s+too\s+high(?:\s*[,.;:]?\s*Increase\s+SCHED_LOOP_RATE)?\.?',
            caseSensitive: false),
        (_) => loc.statusTextRequestedRateTooFastIncreaseSchedLoopRate,
      ),
      MapEntry(
        // ArduPilot 原文带括号：「No ap_message for mavlink id (111)」。
        // 冒号/等号/左括号都要能吃掉，末尾右括号一并匹配，
        // 否则 group(1) 会捕获到字面量 "id"，译文变成「消息 ID id ... 映射 (111)」。
        RegExp(
            r'No\s+ap_message\s+for\s+mavlink\s+(?:message|msg)?\s*(?:id)?\s*[:(=]?\s*([0-9A-Za-z_]+)\)?',
            caseSensitive: false),
        (m) => loc.statusTextNoApMessageForMavlinkId(m.group(1)!),
      ),
      MapEntry(
        RegExp(
            r'Unknown\s+ap_message\s+for\s+mavlink\s+(?:message|msg)?\s*(?:id)?\s*[:(=]?\s*([0-9A-Za-z_]+)\)?',
            caseSensitive: false),
        (m) => loc.statusTextUnknownApMessageForMavlinkId(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'No\s+ap_message\s+for\s+mavlink\s+(?:message|msg)?\s*(?:id)?',
            caseSensitive: false),
        (_) => loc.statusTextNoApMessageForMavlinkId('?'),
      ),
      MapEntry(
        RegExp(
            r'Unknown\s+ap_message\s+for\s+mavlink\s+(?:message|msg)?\s*(?:id)?',
            caseSensitive: false),
        (_) => loc.statusTextUnknownApMessageForMavlinkId('?'),
      ),
      MapEntry(
        RegExp(r'Increase\s+SCHED_LOOP_RATE\.?', caseSensitive: false),
        (_) => loc.statusTextIncreaseSchedLoopRate,
      ),
      MapEntry(
        RegExp(
            r'Multiple\s+SERIAL\s+ports\s+configured\s+for\s+RC\s+in(?:put)?',
            caseSensitive: false),
        (_) => loc.statusTextMultipleSerialPortsForRcInput,
      ),
      MapEntry(
        RegExp(r'OSD_TYPE2 not compatible with first OSD',
            caseSensitive: false),
        (_) => loc.statusTextOsdType2NotCompatibleWithFirstOsd,
      ),
      MapEntry(
        RegExp(r'PiccoloCAN:\s*Servo\s*([0-9xX]+)\s*not detected',
            caseSensitive: false),
        (m) => loc.statusTextPiccoloCanServoNotDetected(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'Pin\s*([0-9xX]+)\s*disabled\s*\(ISR flood\)',
            caseSensitive: false),
        (m) => loc.statusTextPinDisabledIsrFlood(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'PRX([0-9xX]+):\s*No Data', caseSensitive: false),
        (m) => loc.statusTextPrxNoData(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'PRX([0-9xX]+):\s*Not Connected', caseSensitive: false),
        (m) => loc.statusTextPrxNotConnected(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'Rangefinder\s*([0-9xX]+):\s*Not Connected',
            caseSensitive: false),
        (m) => loc.statusTextRangefinderNotConnected(m.group(1)!),
      ),
      MapEntry(
        RegExp(
            r'RC\s*(roll|pitch|yaw|throttle)\s*channel\s*max below\s*([0-9]+)',
            caseSensitive: false),
        (m) => loc.statusTextRcChannelMaxBelow(
          _rcAxisLabel(m.group(1)!, loc),
          m.group(2)!,
        ),
      ),
      MapEntry(
        RegExp(
            r'RC\s*(roll|pitch|yaw|throttle)\s*channel\s*min above\s*([0-9]+)',
            caseSensitive: false),
        (m) => loc.statusTextRcChannelMinAbove(
          _rcAxisLabel(m.group(1)!, loc),
          m.group(2)!,
        ),
      ),
      MapEntry(
        RegExp(r'(Roll|Pitch|Yaw|Throttle)\s*\(RCx\)\s*is not neutral',
            caseSensitive: false),
        (m) => loc.statusTextRcStickNotNeutral(_rcAxisLabel(m.group(1)!, loc)),
      ),
      MapEntry(
        RegExp(r'RCx_MAX is less than RCx_TRIM', caseSensitive: false),
        (_) => loc.statusTextRcxMaxLessThanTrim,
      ),
      MapEntry(
        RegExp(r'RCx_MIN is greater than RCx_TRIM', caseSensitive: false),
        (_) => loc.statusTextRcxMinGreaterThanTrim,
      ),
      MapEntry(
        RegExp(r'SERVOx_FUNCTION=([0-9xXyYzZ]+)\s*on disabled channel',
            caseSensitive: false),
        (m) => loc.statusTextServoxFunctionOnDisabledChannel(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'SERVOx_MAX is less than SERVOx_TRIM', caseSensitive: false),
        (_) => loc.statusTextServoxMaxLessThanTrim,
      ),
      MapEntry(
        RegExp(r'SERVOx_MIN is greater than SERVOx_TRIM', caseSensitive: false),
        (_) => loc.statusTextServoxMinGreaterThanTrim,
      ),
      MapEntry(
        RegExp(r'Same Node Id\s*([0-9]+)\s*set for multiple GPS',
            caseSensitive: false),
        (m) => loc.statusTextSameNodeIdForMultipleGps(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'Same Node Id\s*([0-9xX]+)\s*set for multiple GPS',
            caseSensitive: false),
        (m) => loc.statusTextSameNodeIdForMultipleGps(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'AIRSPEED_MIN too low\s*([0-9.xX<>]+)\s*m/s',
            caseSensitive: false),
        (m) => loc.statusTextAirspeedMinTooLow(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'ROLL_LIMIT_DEG too small\s*([0-9.xX]+)', caseSensitive: false),
        (m) => loc.statusTextRollLimitDegTooSmall(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'PTCH_LIM_MAX_DEG too small\s*([0-9.xX]+)',
            caseSensitive: false),
        (m) => loc.statusTextPtchLimMaxDegTooSmall(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'PTCH_LIM_MIN_DEG too large\s*([0-9.xX]+)',
            caseSensitive: false),
        (m) => loc.statusTextPtchLimMinDegTooLarge(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'Throttle trim not near center stick\s*([%0-9xX]+)',
            caseSensitive: false),
        (m) => loc.statusTextThrottleTrimNotNearCenterStick(m.group(1)!),
      ),
      MapEntry(
        RegExp(r'^Mode change to (.+?) denied, in fence recovery$',
            caseSensitive: false),
        (m) => loc.statusTextModeChangeDeniedInFenceRecovery(
          m.group(1)!.trim(),
        ),
      ),
      MapEntry(
        RegExp(
          r'^Mode change to (.+?) denied, GCS entry disabled \(FLTMODE_GCSBLOCK\)$',
          caseSensitive: false,
        ),
        (m) => loc.statusTextModeChangeDeniedGcsEntryDisabled(
          m.group(1)!.trim(),
        ),
      ),
      MapEntry(
        RegExp(r'^Mode change to (.+?) denied, while in breach$',
            caseSensitive: false),
        (m) => loc.statusTextModeChangeDeniedWhileInBreach(
          m.group(1)!.trim(),
        ),
      ),
      MapEntry(
        RegExp(r'^Mode change to (.+?) denied, (.+)$', caseSensitive: false),
        (m) => loc.statusTextModeChangeDeniedWithReason(
          m.group(1)!.trim(),
          _localizeModeChangeDeniedReason(m.group(2)!.trim(), loc),
        ),
      ),
    ];
    for (final rule in regexRules) {
      text = text.replaceAllMapped(rule.key, rule.value);
    }

    final tokenPairs = <MapEntry<String, String>>[
      MapEntry('failsafe', loc.statusTextTokenFailsafe),
      MapEntry('misconfiguration', loc.statusTextTokenMisconfiguration),
      MapEntry('not healthy', loc.statusTextTokenNotHealthy),
      MapEntry('not calibrated', loc.statusTextTokenNotCalibrated),
      MapEntry('calibration running', loc.statusTextTokenCalibrationRunning),
      MapEntry('requires reboot', loc.statusTextTokenRequiresReboot),
      MapEntry('inconsistent', loc.statusTextTokenInconsistent),
      MapEntry('critical', loc.statusTextTokenCritical),
      MapEntry('low', loc.statusTextTokenLow),
      MapEntry('battery', loc.statusTextTokenBattery),
      MapEntry('compass', loc.statusTextTokenCompass),
      MapEntry('airspeed', loc.statusTextTokenAirspeed),
      MapEntry('barometer', loc.statusTextTokenBarometer),
      MapEntry('gyro', loc.statusTextTokenGyro),
      MapEntry('accel', loc.statusTextTokenAccel),
      MapEntry('fence', loc.statusTextTokenFence),
      MapEntry('position estimate', loc.statusTextTokenPositionEstimate),
      MapEntry('not found', loc.statusTextTokenNotFound),
      MapEntry('waiting for home', loc.statusTextTokenWaitingForHome),
      MapEntry('not using configured', loc.statusTextTokenNotUsingConfigured),
    ];
    for (final pair in tokenPairs) {
      final pattern = pair.key.contains(' ')
          ? RegExp(pair.key, caseSensitive: false)
          : RegExp(r'\b${RegExp.escape(pair.key)}\b', caseSensitive: false);
      text = text.replaceAll(pattern, pair.value);
    }

    text = text.replaceAllMapped(
      RegExp(r'\bIMU([0-9]+)\s*:', caseSensitive: false),
      (m) => loc.statusTextImuPrefix(m.group(1)!),
    );
    text = text.replaceAll(
      RegExp(r'normal sampling', caseSensitive: false),
      loc.statusTextNormalSampling,
    );
    text = text.replaceAll(
      RegExp(r'fast sampling', caseSensitive: false),
      loc.statusTextFastSampling,
    );
    text = text.replaceAllMapped(
      RegExp(r'\bRCOuT\s*:', caseSensitive: false),
      (_) => loc.statusTextRcoutPrefix,
    );
    text = text.replaceAllMapped(
      RegExp(r' PWM:(\S+)\s+DS300:(\S+)\s+NeoP:(\S+)', caseSensitive: false),
      (m) => loc.statusTextRcoutOutputBanner(
        m.group(1)!,
        m.group(2)!,
        m.group(3)!,
      ),
    );
    text = text.replaceAllMapped(
      RegExp(r'^ChibiOS\s*:\s*', caseSensitive: false),
      (_) => loc.statusTextChibiosPrefix,
    );

    text = AccelCalInstructionLocalizer.localize(text, loc);

    text = text.replaceAllMapped(
      RegExp(
        r'^Trim\s*OK\s*:\s*roll\s*=\s*([-+0-9.eE]+)\s*pitch\s*=\s*([-+0-9.eE]+)\s*yaw\s*=\s*([-+0-9.eE]+)',
        caseSensitive: false,
      ),
      (m) => loc.statusTextTrimOkRollPitchYaw(
        m.group(1)!,
        m.group(2)!,
        m.group(3)!,
      ),
    );

    final fenceLocalized = _tryLocalizeArduPilotFenceMessage(text, loc);
    if (fenceLocalized != null) {
      text = fenceLocalized;
    }

    // ArduPilot 扩展目录：覆盖 arb/正则未命中的 GCS 原文（含航点/任务等）
    text = ApStatustextCatalog.localize(text, loc.localeName);
    text = _localizeMissionStatusLines(text, loc);

    return text;
  }

  /// 将目录输出的「任务：N 类型」中的 AP 短命令名本地化为可读标签。
  static String _localizeMissionStatusLines(String text, AppLocalizations loc) {
    text = text.replaceAllMapped(
      RegExp(r'^任务：(\d+)\s+(.+)$', caseSensitive: false),
      (m) => loc.statusTextMissionTwoItems(
        MissionCurrentDisplay.formatMissionStatusSeq(m.group(1)!),
        _localizeMissionItem(m.group(2)!.trim(), loc),
      ),
    );
    text = text.replaceAllMapped(
      RegExp(r'^任务：(\d+)\s+(.+)\s+(\d+)$', caseSensitive: false),
      (m) => loc.statusTextMissionThreeItems(
        MissionCurrentDisplay.formatMissionStatusSeq(m.group(1)!),
        _localizeMissionItem(m.group(2)!.trim(), loc),
        m.group(3)!,
      ),
    );
    return text;
  }

  static String _localizeMissionItem(String item, AppLocalizations loc) {
    return MissionStatusTokenLocalizer.localize(item, loc.localeName);
  }

  static String _localizeModeChangeDeniedReason(
    String reason,
    AppLocalizations loc,
  ) {
    final isZh = loc.localeName.toLowerCase().startsWith('zh');
    final isTw = loc.localeName == 'zh_TW';
    switch (reason.toLowerCase()) {
      case 'in fence recovery':
        return isTw ? '電子圍欄恢復中' : (isZh ? '电子围栏恢复中' : reason);
      case 'while in breach':
        return isTw ? '圍欄越界中' : (isZh ? '围栏越界中' : reason);
      default:
        if (reason.toLowerCase().contains('gcs entry disabled')) {
          return isZh
              ? AppText.ui('地面站切换已禁用 (FLTMODE_GCSBLOCK)')
              : reason;
        }
        return reason;
    }
  }

  /// ArduPilot AC_Fence::print_fence_message 输出，如 "Polygon fence breached"。
  static String? _tryLocalizeArduPilotFenceMessage(
    String text,
    AppLocalizations loc,
  ) {
    final marginNear = RegExp(
      r'^(.+?) fences? in ([0-9.+-]+)m$',
      caseSensitive: false,
    ).firstMatch(text);
    if (marginNear != null) {
      final types = _parseApFenceTypeList(marginNear.group(1)!.trim());
      if (types.isEmpty) return null;
      final typesLabel = _formatLocalizedFenceTypes(types, loc);
      final fenceWord = types.length > 1 ? 'fences' : 'fence';
      return loc.statusTextFenceMarginNearDynamic(
        typesLabel,
        fenceWord,
        marginNear.group(2)!,
      );
    }

    final fenceStatus = RegExp(
      r'^(.+?) fences?( breached| active| auto-enabled| auto-disabled| cleared margin breach)$',
      caseSensitive: false,
    ).firstMatch(text);
    if (fenceStatus == null) return null;

    final types = _parseApFenceTypeList(fenceStatus.group(1)!.trim());
    if (types.isEmpty) return null;

    final typesLabel = _formatLocalizedFenceTypes(types, loc);
    final fenceWord = types.length > 1 ? 'fences' : 'fence';
    switch (fenceStatus.group(2)!.trim().toLowerCase()) {
      case 'breached':
        return loc.statusTextFenceBreachedDynamic(typesLabel, fenceWord);
      case 'active':
        return loc.statusTextFenceActiveDynamic(typesLabel, fenceWord);
      case 'auto-enabled':
        return loc.statusTextFenceAutoEnabledDynamic(typesLabel, fenceWord);
      case 'auto-disabled':
        return loc.statusTextFenceAutoDisabledDynamic(typesLabel, fenceWord);
      case 'cleared margin breach':
        return loc.statusTextFenceClearedMarginBreachDynamic(
          typesLabel,
          fenceWord,
        );
      default:
        return null;
    }
  }

  static const _apFenceTypeNames = [
    'Max Alt',
    'Circle',
    'Polygon',
    'Min Alt',
  ];

  static List<String> _parseApFenceTypeList(String raw) {
    final normalized = raw.replaceAll(
      RegExp(r'\s+and\s+', caseSensitive: false),
      ', ',
    );
    final parts = normalized
        .split(',')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return const [];

    for (final part in parts) {
      final known = _apFenceTypeNames.any(
        (name) => name.toLowerCase() == part.toLowerCase(),
      );
      if (!known) return const [];
    }
    return parts;
  }

  static String _localizeApFenceType(String type, AppLocalizations loc) {
    switch (type.toLowerCase()) {
      case 'max alt':
        return loc.statusTextFenceTypeMaxAlt;
      case 'circle':
        return loc.statusTextFenceTypeCircle;
      case 'polygon':
        return loc.statusTextFenceTypePolygon;
      case 'min alt':
        return loc.statusTextFenceTypeMinAlt;
      default:
        return type;
    }
  }

  static String _formatLocalizedFenceTypes(
    List<String> types,
    AppLocalizations loc,
  ) {
    final labels = types.map((type) => _localizeApFenceType(type, loc)).toList();
    if (labels.length == 1) return labels.first;

    final isZh = loc.localeName.toLowerCase().startsWith('zh');
    if (isZh) {
      return labels.join('、');
    }
    if (labels.length == 2) {
      return '${labels[0]} and ${labels[1]}';
    }
    return '${labels.sublist(0, labels.length - 1).join(', ')} and ${labels.last}';
  }

  static String _localizeHlFailureFlags(String flagsRaw, AppLocalizations loc) {
    final tokenMap = <String, String Function()>{
      'GPS': () => loc.hlFailureFlagGps,
      'DIFF_PRESS': () => loc.hlFailureFlagDiffPress,
      'ABS_PRESS': () => loc.hlFailureFlagAbsPress,
      '3D_ACCEL': () => loc.hlFailureFlag3dAccel,
      '3D_GYRO': () => loc.hlFailureFlag3dGyro,
      '3D_MAG': () => loc.hlFailureFlag3dMag,
      'TERRAIN': () => loc.hlFailureFlagTerrain,
      'BATTERY': () => loc.hlFailureFlagBattery,
      'RC': () => loc.hlFailureFlagRc,
      'OFFBOARD': () => loc.hlFailureFlagOffboard,
      'ENGINE': () => loc.hlFailureFlagEngine,
      'GEOFENCE': () => loc.hlFailureFlagGeofence,
      'ESTIMATOR': () => loc.hlFailureFlagEstimator,
      'MISSION': () => loc.hlFailureFlagMission,
    };
    final localizedParts = flagsRaw
        .trim()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .map((token) => tokenMap[token.toUpperCase()]?.call() ?? token)
        .toList();
    return loc.statusTextHlFailurePrefix(localizedParts.join(' '));
  }

  static String _rcAxisLabel(String axis, AppLocalizations loc) {
    switch (axis.toLowerCase()) {
      case 'roll':
        return loc.statusTextAxisRoll;
      case 'pitch':
        return loc.statusTextAxisPitch;
      case 'yaw':
        return loc.statusTextAxisYaw;
      case 'throttle':
        return loc.statusTextAxisThrottle;
      default:
        return axis;
    }
  }
}
