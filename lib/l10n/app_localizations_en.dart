// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'AGC GCS';

  @override
  String get navHome => 'Home';

  @override
  String get navTelemetry => 'Telemetry';

  @override
  String get navTutorial => 'Tutorial';

  @override
  String get navTools => 'Tools';

  @override
  String get startFlight => 'Start Flight';

  @override
  String get startFlightSubtitle => 'Ready to fly. Start your mission';

  @override
  String get goAction => 'GO';

  @override
  String get videoTransmission => 'Video';

  @override
  String get dataAnalysis => 'Data Analysis';

  @override
  String get connectDeviceFirst => 'Please connect a device first';

  @override
  String get returnToHub => 'Hub';

  @override
  String get points => 'Points';

  @override
  String get login => 'Login / Account';

  @override
  String get loginToUseCloudFeatures => 'Sign in to use cloud config & points';

  @override
  String get firmwareVersion => 'Firmware';

  @override
  String get armStatus => 'Arm Status';

  @override
  String get battery => 'Battery';

  @override
  String get hubConnectSubtitle => 'Connect flight controller & devices';

  @override
  String get hubFlightControlSubtitle => 'Parameters & tuning';

  @override
  String get hubMissionSubtitle => 'Waypoints & routes';

  @override
  String get hubVideoSubtitle => 'Live video & FPV';

  @override
  String get hubDataSubtitle => 'Logs & replay';

  @override
  String get hubSystemSubtitle => 'General settings & tools';

  @override
  String get settings => 'Settings';

  @override
  String get systemSettings => 'System Settings';

  @override
  String get connectionSettings => 'Connection Settings';

  @override
  String get flightControlSettings => 'Flight Control Settings';

  @override
  String get parameterSettings => 'Parameter Settings';

  @override
  String get language => 'Language';

  @override
  String get languageSettings => 'Language Settings';

  @override
  String get darkMode => 'Dark Mode';

  @override
  String get switchAppTheme => 'Switch app theme';

  @override
  String get followSystem => 'Follow system';

  @override
  String get lightTheme => 'Light theme';

  @override
  String get darkTheme => 'Dark theme';

  @override
  String get glassStrength => 'Glass strength';

  @override
  String get glassStrengthDescription =>
      'Adjust transparency and blur for dark theme panels/cards to avoid solid black blocks.';

  @override
  String get lowPerformanceMode => 'Low performance mode';

  @override
  String get lowPerformanceModeDescription =>
      'Lower GPU and memory use: solid panels (no blur), smaller map tile cache, no Tianditu labels, simplified trail and mission overlays.';

  @override
  String get restoreDefault => 'Restore default';

  @override
  String get generalSettings => 'General Settings';

  @override
  String get storageSettings => 'Storage Settings';

  @override
  String get about => 'About';

  @override
  String get versionInfo => 'Version Information';

  @override
  String get userAgreement => 'User Agreement';

  @override
  String get privacyPolicy => 'Privacy Policy';

  @override
  String get notificationSettings => 'Notification Settings';

  @override
  String get manageNotificationPermissions => 'Manage notification permissions';

  @override
  String get mapCacheManagement => 'Map Cache Management';

  @override
  String get viewAndClearMapCache => 'View and clear map cache';

  @override
  String get offlineMapDownload => 'Offline Map Download';

  @override
  String get startOfflineMapDownload => 'Start offline map download';

  @override
  String get zoomRange => 'Zoom range';

  @override
  String get pleaseSelectDownloadArea =>
      'Please select an area to download first';

  @override
  String get pleaseSelectDownloadAreaHint =>
      'Click on the map to add vertices (at least 3 points) to form the blue area, then start downloading.';

  @override
  String get offlineMapCacheAutoEnabled =>
      'Offline map cache has been enabled automatically (offline map requires cache).';

  @override
  String get offlineMapDownloading => 'Downloading offline map…';

  @override
  String offlineMapProgress(
      Object completed, Object total, Object skipped, Object failed) {
    return 'Progress: $completed/$total (skipped $skipped, failed $failed)';
  }

  @override
  String get offlineMapDownloadCompleted => 'Offline map download completed';

  @override
  String get offlineMapDownloadCancelled => 'Offline map download cancelled';

  @override
  String get offlineMapDownloadFailed => 'Offline map download failed';

  @override
  String get offlineMapEstimateTitle => 'Estimate';

  @override
  String offlineMapEstimateTiles(Object tiles) {
    return 'Tiles (per zoom, excluding layers): $tiles';
  }

  @override
  String offlineMapEstimateRequests(Object requests, Object layers) {
    return 'Total requests: $requests (layers: $layers)';
  }

  @override
  String offlineMapEstimateSize(Object size) {
    return 'Estimated size: $size';
  }

  @override
  String get offlineMapEstimateUnavailable =>
      'Estimate unavailable (select an area first)';

  @override
  String offlineMapTooLarge(Object requests, Object size) {
    return 'Offline package is too large: $requests requests, about $size. Please reduce the area or zoom range.';
  }

  @override
  String get offlineMapTooLargeHint =>
      'The estimate is too large. Please reduce the area or zoom range.';

  @override
  String get offlineMapSelectArea => 'Draw area';

  @override
  String get offlineMapBrowseMode => 'Browse map';

  @override
  String get offlineMapUndoLastPoint => 'Undo last point';

  @override
  String get offlineMapLocateCurrentPosition => 'Locate current position';

  @override
  String get offlineMapLocationServiceDisabled =>
      'Location service is disabled';

  @override
  String get offlineMapLocationPermissionDenied => 'Location permission denied';

  @override
  String get offlineMapLocationPermissionDeniedForever =>
      'Location permission denied forever. Please enable it in system settings.';

  @override
  String get offlineMapLocationFailed => 'Location failed';

  @override
  String get offlineMapLocationFallbackToDefault =>
      'Location unavailable. Moved to the default location (Yangcheng Lake).';

  @override
  String get offlineMapDownloadedRegions => 'Downloaded regions';

  @override
  String get offlineMapNoDownloadedRegions =>
      'No downloaded regions yet (records will be saved after download completes).';

  @override
  String get offlineMapRegionTime => 'Time';

  @override
  String get offlineMapRegionRequests => 'Requests';

  @override
  String get offlineMapDeleteRegionRecordHint =>
      'Delete this region record (tiles stay in cache)';

  @override
  String get offlineMapDeleteRegionRecordNote =>
      'Note: deleting only removes the record and will not delete tiles. To remove tiles, use Map Cache Management.';

  @override
  String get offlineMapImportPackage => 'Import offline map package';

  @override
  String get offlineMapExportPackage => 'Export map package';

  @override
  String get offlineMapImportFromFile => 'Import from file';

  @override
  String get offlineMapPackageImporting => 'Importing offline map package…';

  @override
  String get offlineMapPackageExporting => 'Exporting offline map package…';

  @override
  String get offlineMapPackageImportCompleted => 'Offline map package imported';

  @override
  String get offlineMapPackageExportCompleted => 'Offline map package exported';

  @override
  String get offlineMapPackageImportFailed =>
      'Failed to import offline map package';

  @override
  String get offlineMapPackageExportFailed =>
      'Failed to export offline map package';

  @override
  String get offlineMapPackageInvalid =>
      'Invalid offline map package (missing or corrupt manifest.json)';

  @override
  String get offlineMapPackageNoTiles =>
      'No offline tiles to export for this region';

  @override
  String get offlineMapPackageConfirmImport => 'Confirm import';

  @override
  String get offlineMapPackageInfo => 'Package info';

  @override
  String offlineMapPackageSource(String source) {
    return 'Source: $source';
  }

  @override
  String offlineMapPackageZoom(int min, int max) {
    return 'Zoom: z$min-$max';
  }

  @override
  String offlineMapPackageTiles(int count) {
    return 'Tiles: $count';
  }

  @override
  String offlineMapPackageSize(String size) {
    return 'Size: $size';
  }

  @override
  String get offlineMapPackageSkipExisting => 'Skip existing tiles';

  @override
  String get offlineMapPackageOverwriteExisting => 'Overwrite existing tiles';

  @override
  String get offlineMapPackageTileCountMismatch =>
      'Import finished, but tile count differs from manifest';

  @override
  String get offlineMapPackageImportHint =>
      'Supports .agcmap.zip or .zip. Imported tiles work in offline mode.';

  @override
  String get offlineMapPackageSelectFile => 'Select map package file';

  @override
  String get offlineMapPackageSaveFile => 'Save map package';

  @override
  String get offlineMapPackageExportContent => 'Export content';

  @override
  String get offlineMapPackageExportCombined => 'Prefetch + cache';

  @override
  String get offlineMapPackageExportCombinedHint =>
      'Merge downloaded tiles with valid browsing cache. Prefetched tiles take priority.';

  @override
  String get offlineMapPackageExportPrefetch => 'Prefetched tiles only';

  @override
  String get offlineMapPackageExportPrefetchHint =>
      'Only export tiles downloaded from Offline Map Download.';

  @override
  String get offlineMapPackageExportCache => 'Browsing cache only';

  @override
  String get offlineMapPackageExportCacheHint =>
      'Only export valid tiles cached while browsing the map.';

  @override
  String get redownload => 'Redownload';

  @override
  String get downloadSettings => 'Download Settings';

  @override
  String get manageDownloadOptions => 'Manage download options';

  @override
  String get connection => 'Connection';

  @override
  String get notConnected => 'Not Connected';

  @override
  String get connected => 'Connected';

  @override
  String get connectedDevices => 'Connected devices';

  @override
  String get noConnectedDevices => 'No connected devices yet';

  @override
  String get personalization => 'Personalization';

  @override
  String get mapSettings => 'Map Settings';

  @override
  String get vectorMap => 'Vector Map';

  @override
  String get telemetrySettings => 'Telemetry Settings';

  @override
  String get loadTelemetrySettingsFailed => 'Failed to load telemetry settings';

  @override
  String get relativeToAir => 'Speed relative to air';

  @override
  String get interfaceSettings => 'Interface Settings';

  @override
  String get interfaceMainPanelLayout => 'Main panel layout';

  @override
  String get interfaceMainPanelLayoutHint =>
      'Attitude indicator and bottom status bar are bound as one unit. Position can be adjusted by dragging on the main panel.';

  @override
  String get interfaceBottomAreaSize => 'Bottom area size';

  @override
  String get interfaceAttitudeIndicatorStyle => 'Attitude indicator style';

  @override
  String get interfaceAttitudeStyleDefault => 'Default style';

  @override
  String get interfaceAttitudeStyleMp => 'MP style';

  @override
  String get interfaceAttitudeStyleHud => 'HUD style';

  @override
  String get interfaceScreenOrientation => 'Screen orientation';

  @override
  String get interfaceScreenOrientationHint =>
      'Set global orientation mode: Auto rotate / Portrait only / Landscape only';

  @override
  String get orientationAutoRotate => 'Auto rotate';

  @override
  String get orientationPortraitOnly => 'Portrait only';

  @override
  String get orientationLandscapeOnly => 'Landscape only';

  @override
  String get orientationSwitchedToAutoRotate => 'Switched to auto rotate';

  @override
  String get orientationSwitchedToPortraitOnly => 'Switched to portrait only';

  @override
  String get orientationSwitchedToLandscapeOnly => 'Switched to landscape only';

  @override
  String get voiceSettings => 'Voice Broadcast Settings';

  @override
  String get voiceControl => 'Voice control';

  @override
  String get voiceControlShortSubtitle =>
      'On-device speech for commands and telemetry Q&A. Connect the vehicle before sending flight commands. Enabling this does not require a link.';

  @override
  String get voiceWakePrefixLabel => 'Wake phrase (optional)';

  @override
  String get voiceWakePrefixHint => 'e.g. wake words';

  @override
  String get voiceAllowModeSwitch => 'Allow voice flight mode changes';

  @override
  String get voiceGuidedRequiresArmed => 'Guided moves require armed';

  @override
  String get voiceAllowArmTakeoffLand =>
      'Allow voice arm / disarm / takeoff / land';

  @override
  String get voiceAllowArmTakeoffLandHint =>
      'Off by default. Requires phrases like \"confirm arm\", \"confirm takeoff\"; high risk of misuse—use only in safe conditions.';

  @override
  String get voiceMaxGuidedDistance => 'Max guided distance (meters)';

  @override
  String get voiceControlEnabled => 'Enable voice control';

  @override
  String get voiceMicPermissionRequired =>
      'Voice control needs microphone permission. Please allow it in system settings.';

  @override
  String get voiceOpenPermissionSettings => 'App settings';

  @override
  String get voiceSpeechRecognitionPermissionRequired =>
      'Speech recognition permission is required (separate from the microphone on iOS). Allow it for AGC in Settings.';

  @override
  String get voiceSpeechUnavailableShort =>
      'Speech recognition is not available on this device. Check the system speech service.';

  @override
  String get voiceRecognizerUnavailableAutoDisabled =>
      'This device does not support speech recognition. Voice control has been turned off automatically.';

  @override
  String get voiceAutoListeningStatus => 'Auto-listening — speak anytime';

  @override
  String get voiceControlPhraseHints =>
      'Examples: RTL / go home / RTH, pause or stop mission, resume route, orbit / circle; modes: drift, brake, autotune, guided no GPS, plane training / thermal / Q modes; relative altitude, \"fly at / hold at … m\" (relative to home), cardinal + distance (e.g. east 50 m, forward 100 m), heading (e.g. nose north, heading 90°). Ask heading, distance to home, battery, mode, altitude, speed, GPS, armed, link, summary. \"Confirm arm / disarm / takeoff / land\" only if the arm/takeoff/land switch is enabled. Wake phrase: say it first (listening animation), then the command—or both in one utterance.';

  @override
  String get voiceVoiceControlDisabledHint =>
      'Turn on \"Enable voice control\" to start listening.';

  @override
  String get voiceVoiceControlRecognitionStillBackground =>
      'Voice actions are off; recognition may still run in the background.';

  @override
  String get voiceSettingsMenuSubtitle =>
      'Spoken alerts and flight status (TTS). Not microphone flight commands.';

  @override
  String get voiceControlMenuSubtitle =>
      'Microphone speech for flight commands and Q&A. Different from Voice Broadcast Settings above.';

  @override
  String voiceWakePrefixMismatch(String prefix) {
    return 'Say your wake phrase first: \"$prefix\" (edit in Voice control).';
  }

  @override
  String get voiceWakeListeningHint => 'Awake — say your command';

  @override
  String get voiceSttPreferOnDevice => 'Prefer on-device speech recognition';

  @override
  String get voiceSttPreferOnDeviceHint =>
      'Try on poor networks; falls back if unavailable.';

  @override
  String get voiceSttDictationMode => 'Dictation listen mode';

  @override
  String get voiceSttDictationModeHint =>
      'May work better for long phrases; switch off if recognition gets worse.';

  @override
  String get voiceUnknownCommandSnack => 'Unrecognized voice command';

  @override
  String get voiceQueryBatteryLabel => 'Battery';

  @override
  String get voiceQueryFlightModeLabel => 'Flight mode';

  @override
  String get voiceQueryAltitudeLabel => 'Altitude';

  @override
  String get voiceQuerySpeedLabel => 'Speed';

  @override
  String get voiceQueryGpsLabel => 'GPS';

  @override
  String get voiceQueryArmedLabel => 'Armed state';

  @override
  String get voiceQueryLinkLabel => 'Link';

  @override
  String get voiceQuerySummaryLabel => 'Status summary';

  @override
  String get voiceQueryOrbitLabel => 'Orbit';

  @override
  String get voiceQueryPauseMissionLabel => 'Pause mission';

  @override
  String get voiceQueryResumeMissionLabel => 'Resume mission';

  @override
  String get voiceQueryHomeRefreshLabel => 'Refresh home';

  @override
  String get voiceQueryHeadingLabel => 'Heading';

  @override
  String get voiceQueryDistanceHomeLabel => 'Distance to home';

  @override
  String get voiceParsedAbsoluteAlt => 'Altitude rel. home';

  @override
  String get voiceParsedYawHeading => 'Heading';

  @override
  String get voiceParsedArm => 'Confirm arm';

  @override
  String get voiceParsedDisarm => 'Confirm disarm';

  @override
  String get voiceParsedTakeoff => 'Confirm takeoff';

  @override
  String get voiceParsedLand => 'Confirm land';

  @override
  String get voiceDirNorthShort => 'N';

  @override
  String get voiceDirEastShort => 'E';

  @override
  String get voiceDirSouthShort => 'S';

  @override
  String get voiceDirWestShort => 'W';

  @override
  String get logFile => 'Log File';

  @override
  String get notCreated => 'Not Created';

  @override
  String get mainMenu => 'Main Menu';

  @override
  String get missionPlanning => 'Mission Planning';

  @override
  String get flightData => 'Flight Data';

  @override
  String get moreData => 'More Data';

  @override
  String get moreDataSpeedMotion => 'Speed & Motion';

  @override
  String get moreDataAttitude => 'Attitude';

  @override
  String get moreDataBatteryPower => 'Battery & Power';

  @override
  String get moreDataLinkRc => 'Link / RC';

  @override
  String get moreDataSystemInfo => 'System Info';

  @override
  String get moreDataMissionNav => 'Mission / Nav';

  @override
  String get moreDataSensors => 'Sensors';

  @override
  String get moreDataCourseOverGround => 'Course (COG)';

  @override
  String get moreDataLocalX => 'Local X (NED)';

  @override
  String get moreDataLocalY => 'Local Y (NED)';

  @override
  String get moreDataLocalZ => 'Local Z (NED)';

  @override
  String get moreDataVerticalAccuracy => 'Vertical Accuracy';

  @override
  String get moreDataGps2Fix => 'GPS2 Fix';

  @override
  String get moreDataGps2Satellites => 'GPS2 Satellites';

  @override
  String get moreDataRtkGps1 => 'RTK GPS1';

  @override
  String get moreDataRtkGps2 => 'RTK GPS2';

  @override
  String get moreDataRtkSatellites => 'RTK Satellites';

  @override
  String get moreDataRtkHealth => 'RTK Health';

  @override
  String get moreDataRtkAccuracy => 'RTK Accuracy';

  @override
  String get moreDataAirSpeed => 'Airspeed';

  @override
  String get moreDataVx => 'Vx';

  @override
  String get moreDataVy => 'Vy';

  @override
  String get moreDataVz => 'Vz';

  @override
  String get moreDataLocalVx => 'Local Vx';

  @override
  String get moreDataLocalVy => 'Local Vy';

  @override
  String get moreDataLocalVz => 'Local Vz';

  @override
  String get moreDataRollSpeed => 'Roll Rate';

  @override
  String get moreDataPitchSpeed => 'Pitch Rate';

  @override
  String get moreDataYawSpeed => 'Yaw Rate';

  @override
  String get moreDataCurrent => 'Current';

  @override
  String get moreDataBatteryRemaining => 'Battery Remaining';

  @override
  String get moreDataCpuLoad => 'CPU Load';

  @override
  String get moreDataVcc => 'Vcc';

  @override
  String get moreDataServoVoltage => 'Servo Voltage';

  @override
  String get moreDataLinkQualityGcs => 'GCS Link Quality';

  @override
  String get moreDataRcChannels => 'RC Channels';

  @override
  String get moreDataCrsfUplinkRssi => 'Uplink RSSI';

  @override
  String get moreDataCrsfDownlinkRssi => 'Downlink RSSI';

  @override
  String get moreDataCrsfUplinkSnr => 'Uplink SNR';

  @override
  String get moreDataCrsfDownlinkSnr => 'Downlink SNR';

  @override
  String get moreDataCrsfRfMode => 'RF Mode';

  @override
  String get moreDataCrsfTxPower => 'TX Power';

  @override
  String get moreDataPrearm => 'Pre-arm';

  @override
  String get moreDataPrearmOk => 'OK';

  @override
  String get moreDataPrearmFail => 'Failed';

  @override
  String get moreDataCustomMode => 'Custom Mode';

  @override
  String get moreDataSystemId => 'System ID';

  @override
  String get moreDataComponentId => 'Component ID';

  @override
  String get moreDataMavType => 'MAV Type';

  @override
  String get moreDataAutopilot => 'Autopilot';

  @override
  String get moreDataFcModel => 'FC Model';

  @override
  String get moreDataBootTime => 'Boot Time';

  @override
  String get moreDataLastUpdate => 'Last Update';

  @override
  String get moreDataMissionCount => 'Mission Count';

  @override
  String get moreDataMissionCurrent => 'Current Seq';

  @override
  String get moreDataNavWpDist => 'WP Distance';

  @override
  String get moreDataNavAltError => 'Alt Error';

  @override
  String get moreDataNavAspdError => 'Airspeed Error';

  @override
  String get moreDataNavXtrackError => 'X-track Error';

  @override
  String get moreDataNavBearing => 'Nav Bearing';

  @override
  String get moreDataImuAccel => 'Acceleration';

  @override
  String get moreDataImuGyro => 'Gyroscope';

  @override
  String get moreDataImuMag => 'Magnetometer';

  @override
  String get moreDataDistanceSensor => 'Range';

  @override
  String get moreDataDistanceSensorType => 'Range Type';

  @override
  String get moreDataNotAvailable => '--';

  @override
  String moreDataSecondsAgo(int seconds) {
    return '${seconds}s ago';
  }

  @override
  String moreDataMinutesAgo(int minutes) {
    return '${minutes}m ago';
  }

  @override
  String moreDataBootDuration(int hours, int minutes, int seconds) {
    return '${hours}h ${minutes}m ${seconds}s';
  }

  @override
  String get locate => 'Locate';

  @override
  String get useManualCoordinates => 'Use manual coordinates';

  @override
  String get noValidCoordinates => 'No valid coordinates yet';

  @override
  String get invalidCoordinates => 'Invalid coordinates';

  @override
  String get openMapFailed => 'Failed to open map';

  @override
  String get waypointList => 'Waypoint List';

  @override
  String get flightControllerManual => 'Flight Controller Manual';

  @override
  String get viewDetailedDocumentation => 'View Detailed Documentation';

  @override
  String get videoSettings => 'Video Settings';

  @override
  String get simplifiedChinese => 'Simplified Chinese';

  @override
  String get english => 'English';

  @override
  String get traditionalChinese => 'Traditional Chinese';

  @override
  String get selectLanguage => 'Select Language';

  @override
  String get currentLanguage => 'Current Language';

  @override
  String get cancel => 'Cancel';

  @override
  String get confirm => 'Confirm';

  @override
  String get friendlyReminderTitle => 'Friendly reminder';

  @override
  String get flightComplianceReminderMessage =>
      'Please comply with all applicable aviation regulations and fly legally and responsibly. Before flight, complete registration with UOM and relevant authorities as required. Do not exceed authorized altitude limits. Protect the safety of yourself and others.\n\nSafety notice:\n1. This app is a flight assistance tool. It does not replace the pilot\'s judgement and control. The pilot bears full responsibility for flight safety.\n2. Before take-off, verify aircraft status, battery, propellers, GPS and home-point settings, and confirm that flight is permitted in the current airspace.\n3. Parameter writing, firmware updates, payload release carry risk and may cause loss of control or a crash. Operate cautiously in an open, safe area.\n4. Do not fly over people, in airport protection zones, in no-fly zones, or beyond visual line of sight.\n\nTapping \"Acknowledge\" confirms that you understand and accept these risks.';

  @override
  String get flightComplianceConfirm => 'Acknowledge';

  @override
  String get ok => 'OK';

  @override
  String get save => 'Save';

  @override
  String get load => 'Load';

  @override
  String get reset => 'Reset';

  @override
  String get enable => 'Enable';

  @override
  String get enabled => 'Enabled';

  @override
  String get disable => 'Disable';

  @override
  String get disabled => 'Disabled';

  @override
  String get aiLocked => 'Locked';

  @override
  String get normal => 'Normal';

  @override
  String get reversed => 'Reversed';

  @override
  String get connect => 'Connect';

  @override
  String get disconnect => 'Disconnect';

  @override
  String get add => 'Add';

  @override
  String get edit => 'Edit';

  @override
  String get delete => 'Delete';

  @override
  String get clear => 'Clear';

  @override
  String get upload => 'Upload';

  @override
  String get download => 'Download';

  @override
  String get calibration => 'Calibration';

  @override
  String get parameters => 'Parameters';

  @override
  String get mode => 'Mode';

  @override
  String get firmware => 'Firmware';

  @override
  String get update => 'Update';

  @override
  String get firmwareUpdate => 'Firmware Update';

  @override
  String get flightMode => 'Flight Mode';

  @override
  String get flightStatus => 'Flight Status';

  @override
  String get armedStatus => 'Armed Status';

  @override
  String get flightModeSettings => 'Flight Mode Settings';

  @override
  String get waypoint => 'Waypoint';

  @override
  String get takeoff => 'Takeoff';

  @override
  String get land => 'Land';

  @override
  String get returnToLaunch => 'Return to Launch';

  @override
  String get loiter => 'Loiter';

  @override
  String get infiniteLoiter => 'Infinite Loiter';

  @override
  String get unknown => 'Unknown';

  @override
  String get complete => 'Complete';

  @override
  String get draw => 'Draw';

  @override
  String get area => 'Area';

  @override
  String get uploading => 'Uploading...';

  @override
  String get downloading => 'Download';

  @override
  String get home => 'Home';

  @override
  String get altitude => 'Altitude';

  @override
  String get coordinates => 'Coordinates';

  @override
  String get finish => 'Finish';

  @override
  String get setAndReboot => 'Set and Reboot';

  @override
  String get confirmSetting => 'Confirm Setting';

  @override
  String get retry => 'Retry';

  @override
  String get appInitializationFailed => 'App initialization failed';

  @override
  String get errorMessage => 'Error message';

  @override
  String get enableVoiceBroadcast => 'Enable Voice Broadcast';

  @override
  String get alarmSettings => 'Alarm Settings';

  @override
  String get broadcastSettings => 'Broadcast Settings';

  @override
  String get speedAlarm => 'Speed Alarm';

  @override
  String get voltageAlarm => 'Voltage Alarm';

  @override
  String get altitudeAlarm => 'Altitude Alarm';

  @override
  String get flightModeBroadcast => 'Flight Mode Broadcast';

  @override
  String get unlockStatusBroadcast => 'Unlock Status Broadcast';

  @override
  String get testVoiceBroadcast => 'Test Voice Broadcast';

  @override
  String get telemetryBroadcastInterval => 'Telemetry Broadcast Interval';

  @override
  String get telemetryBroadcastIntervalDescription =>
      'Set the time interval for telemetry status broadcast (seconds)';

  @override
  String get kmh => 'km/h';

  @override
  String get voltage => 'Voltage';

  @override
  String get selectFlightMode => 'Select Flight Mode';

  @override
  String get refreshParameters => 'Refresh Parameters';

  @override
  String get dtuFcAllParamsHint =>
      'On 4G DTU: use each settings sub-page to view or edit parameters. Use \"Refresh Parameters\" below only when you need a full download.';

  @override
  String get noParametersAvailableClickRefresh =>
      'No parameters available\nPlease click \"Refresh Parameters\" to load';

  @override
  String get importParameters => 'Import Parameters';

  @override
  String get exportParameters => 'Export Parameters';

  @override
  String get uploadParamConfig => 'Share Config';

  @override
  String get downloadParamConfig => 'Download Network Config';

  @override
  String get paramConfigUploader => 'Uploader';

  @override
  String get paramConfigAircraftModel => 'Aircraft/Frame';

  @override
  String get paramConfigCategory => 'Category';

  @override
  String get paramConfigWingspan => 'Wingspan';

  @override
  String get paramConfigSize => 'Size';

  @override
  String get paramConfigDescription => 'Description';

  @override
  String get paramConfigSelectImage => 'Select Preview Image';

  @override
  String get paramConfigFromGallery => 'From Gallery';

  @override
  String get paramConfigTakePhoto => 'Take Photo';

  @override
  String get paramConfigUploadSuccess => 'Config uploaded successfully';

  @override
  String get paramConfigUploadFailed => 'Config upload failed';

  @override
  String get paramConfigUploadRateLimited =>
      'Upload too frequent, please try again later (max 3 per 60 seconds)';

  @override
  String get paramConfigDownloadSuccess =>
      'Config downloaded and parameters imported';

  @override
  String get paramConfigDownloadFailed => 'Config download failed';

  @override
  String get paramConfigLoginFailed => 'Login failed, check network';

  @override
  String get paramConfigNoParams => 'Connect and load parameters first';

  @override
  String get paramConfigUnknownVehicle =>
      'Unknown vehicle type, upload not supported';

  @override
  String get paramConfigNoConfigs => 'No configs in this category';

  @override
  String get paramConfigDetail => 'Config Details';

  @override
  String get paramConfigLoadingParams => 'Loading parameters…';

  @override
  String get paramConfigConfirmImport => 'Confirm Import';

  @override
  String get paramConfigFrameSubtype => 'Frame Subtype';

  @override
  String get paramConfigUploadTime => 'Upload Time';

  @override
  String get paramConfigFlightControllerModel => 'Flight Controller Model';

  @override
  String get paramConfigUnknownFcModel => 'Unknown flight controller model';

  @override
  String get paramConfigParamCount => 'Parameters';

  @override
  String get paramConfigParamCategory => 'Parameter categories';

  @override
  String get paramConfigAllParams => 'All parameters';

  @override
  String get paramConfigViewAllParams => '≡ View all parameters →';

  @override
  String get paramConfigVersion => 'Version';

  @override
  String get paramConfigValidationFillAll =>
      'Please fill in uploader, wingspan and description';

  @override
  String get paramConfigValidationFillAllRover =>
      'Please fill in uploader, size and description';

  @override
  String get paramConfigValidationDescMin =>
      'Description must be at least 20 characters';

  @override
  String get paramConfigValidationImageRequired =>
      'Please select a preview image to upload config';

  @override
  String get paramConfigRequireConnection =>
      'Please establish connection first';

  @override
  String get paramConfigRequireMavlink =>
      'Share config requires MAVLink firmware';

  @override
  String get paramConfigImportingProgress => 'Importing parameters…';

  @override
  String get paramConfigImportDoneRestart =>
      'Import complete. Please restart the flight controller for parameters to take effect';

  @override
  String get paramConfigVtolMismatchMessage =>
      'Current frame type does not match the selected config (VTOL vs non-VTOL). Parameters may be incompatible. Import anyway?';

  @override
  String get paramApplyHardwareWiringHint =>
      'Please confirm that your actual hardware wiring (ESC protocol, motor/servo channels, etc.) matches the parameters about to be written before continuing.';

  @override
  String get paramConfigImportAnyway => 'Import Anyway';

  @override
  String get paramConfigDownloadsSuffix => ' downloads';

  @override
  String get qEnableSwitchLabel => 'QuadPlane (Q_ENABLE)';

  @override
  String get qEnableRestartPrompt =>
      'QuadPlane switch has been set. Reboot is required for it to take effect. Reboot now?';

  @override
  String get rebootFlightController => 'Reboot Flight Controller';

  @override
  String get startCalibration => 'Start Calibration';

  @override
  String get continueCalibration => 'Continue Calibration';

  @override
  String get saveCalibration => 'Save Calibration';

  @override
  String get cancelCalibration => 'Cancel Calibration';

  @override
  String get startTest => 'Start Test';

  @override
  String get continueUpload => 'Continue Upload';

  @override
  String get startFirmwareFlash => 'Start Firmware Flash';

  @override
  String get calculateAndSet => 'Calculate and Set';

  @override
  String get applyParameters => 'Apply Parameters';

  @override
  String get confirmAndSetRootParameter => 'Confirm and Set Root Parameter';

  @override
  String get rebootLater => 'Reboot Later';

  @override
  String get rebootNow => 'Reboot Now';

  @override
  String get stillSave => 'Still Save';

  @override
  String get confirmCancel => 'Confirm Cancel';

  @override
  String get close => 'Close';

  @override
  String get preset => 'Preset';

  @override
  String get clearAll => 'Clear All';

  @override
  String get write => 'Write';

  @override
  String get local => 'Local';

  @override
  String get network => 'Network';

  @override
  String get reinitializeUsbNetworkCard => 'Reinitialize USB Network Card';

  @override
  String get trackLineColor => 'Track Line Color';

  @override
  String get trackLineWidth => 'Track Line Width';

  @override
  String get thick => 'Thick';

  @override
  String get medium => 'Medium';

  @override
  String get thin => 'Thin';

  @override
  String get aircraftIcon => 'Aircraft Icon';

  @override
  String get virtualJoystick => 'Virtual Joystick';

  @override
  String get elrsTransmitterSettings => 'ELRS transmitter (USB)';

  @override
  String get elrsAndroidOnlyMessage =>
      'ELRS USB transmitter is only supported on Android in this version.';

  @override
  String get elrsTransmitterSettingsSubtitle =>
      'USB link, CRSF params and telemetry';

  @override
  String get elrsUsbDevices => 'USB devices';

  @override
  String get elrsRefreshDeviceList => 'Refresh list';

  @override
  String get elrsConnect => 'Connect';

  @override
  String get elrsDisconnect => 'Disconnect';

  @override
  String get elrsNoUsbDevices => 'No USB devices';

  @override
  String get elrsFieldDeviceName => 'Device name';

  @override
  String get elrsFieldSerial => 'Serial';

  @override
  String get elrsFieldHwVer => 'Hardware';

  @override
  String get elrsFieldFwVer => 'Firmware';

  @override
  String get elrsFieldFieldCount => 'Field count';

  @override
  String get elrsFieldParamVer => 'Param version';

  @override
  String get elrsLinkPower => 'Power↑';

  @override
  String get elrsLinkRate => 'Rate';

  @override
  String get elrsLinkLqUp => 'LQ↑';

  @override
  String get elrsLinkLqDown => 'LQ↓';

  @override
  String get elrsAuthorized => 'Hardware authorized';

  @override
  String get rcInputMode => 'RC output';

  @override
  String get rcInputModeMavlink => 'Autopilot (MAVLink)';

  @override
  String get rcInputModeElrs => 'Transmitter (CRSF USB)';

  @override
  String get rcInputModeHint =>
      'Only one on-screen control layer at a time. ELRS mode requires Android USB to the module.';

  @override
  String get elrsTransmitterControl => 'ELRS on-screen control';

  @override
  String get elrsTransmitterControlEnable => 'Show ELRS control layer';

  @override
  String get elrsNavConnect => 'USB';

  @override
  String get elrsNavMainOutput => 'Main / RC';

  @override
  String get elrsNavModel => 'Model & CH';

  @override
  String get elrsNavModule => 'Module';

  @override
  String get elrsModelSettingsTitle => 'Model settings';

  @override
  String get elrsChannelInputTitle => 'Channel input';

  @override
  String get elrsChannelMixTitle => 'Channel mix';

  @override
  String get elrsChannelOutputTitle => 'Channel output';

  @override
  String get elrsStickTrimTitle => 'Stick trim';

  @override
  String get elrsOverlayAuxChannelsTitle => 'AUX channels CH5–9';

  @override
  String get elrsJoystickType => 'Virtual stick type';

  @override
  String get elrsJoystickPro => 'Pro';

  @override
  String get elrsJoystickSimple => 'Simple';

  @override
  String get elrsVoltageTelemetry => 'Voltage telemetry';

  @override
  String get elrsCellCount => 'Cells (S)';

  @override
  String get elrsVoltCalibration => 'Calibration (V)';

  @override
  String get elrsChannel => 'Channel';

  @override
  String get elrsMinMax => 'Limits (µs)';

  @override
  String get elrsDirection => 'Direction';

  @override
  String get elrsForward => 'Normal';

  @override
  String get elrsReverse => 'Reverse';

  @override
  String get elrsInputSource => 'Source';

  @override
  String get elrsRatio => 'Ratio';

  @override
  String get elrsExpo => 'Expo';

  @override
  String get elrsDeadzone => 'Deadzone';

  @override
  String get elrsAddMix => '+ Add mix';

  @override
  String get elrsReset => 'Reset';

  @override
  String get elrsTrimThrottle => 'Throttle trim';

  @override
  String get elrsTrimYaw => 'Yaw trim';

  @override
  String get elrsTrimPitch => 'Pitch trim';

  @override
  String get elrsTrimRoll => 'Roll trim';

  @override
  String get elrsModuleReadField => 'Read field';

  @override
  String get elrsModuleFieldIndex => 'Field index';

  @override
  String get elrsModuleRead => 'Read';

  @override
  String get elrsModuleRawJson => 'Raw response';

  @override
  String get elrsModuleAutoScan =>
      'Reading module parameters from transmitter…';

  @override
  String get elrsModuleRescan => 'Rescan';

  @override
  String get elrsModuleNeedUsb => 'Connect the ELRS USB transmitter first';

  @override
  String get elrsModuleNoFieldCount =>
      'Field count not received yet (device info frame). Tap Rescan or reconnect USB; the app also probes the parameter list after connect.';

  @override
  String get elrsModuleNoRows => 'No parameter rows to display';

  @override
  String get elrsModuleFolder => 'Folder';

  @override
  String get elrsModuleChunksIncomplete => 'Incomplete chunks; summary only';

  @override
  String elrsModuleShownOfTotal(int shown, int total) {
    return 'Showing $shown / $total fields (others are often hidden or timed out)';
  }

  @override
  String get virtualJoystickDescription =>
      'Show on-screen joysticks to control the aircraft via MAVLink when no physical RC is connected.';

  @override
  String get virtualJoystickHandMode => 'Stick layout';

  @override
  String get americanHand => 'American (Mode 2)';

  @override
  String get japaneseHand => 'Japanese (Mode 1)';

  @override
  String get virtualJoystickThrottleCenter => 'Throttle stick auto-center';

  @override
  String get virtualJoystickRequiresMavlink =>
      'Virtual joystick is only available when connected via MAVLink.';

  @override
  String get virtualJoystickSettings =>
      'Configure virtual joystick hand mode and throttle behavior';

  @override
  String get virtualJoystickThrottleCenterHint =>
      'When enabled, the throttle stick returns to center automatically; when disabled, the throttle stays at current position';

  @override
  String get virtualJoystickDirectControl => 'Direct control without receiver';

  @override
  String get virtualJoystickDirectControlHint =>
      'Continuously sends RC_CHANNELS_OVERRIDE for all vehicle types (multicopter, fixed-wing, rover, boat, etc.) without a physical receiver, same as Mission Planner joystick. Check RC_OPTIONS on the FC if it still fails. Overrides physical RC when both are connected.';

  @override
  String get currentColor => 'Current Color';

  @override
  String get clickToChange => 'Click to Change';

  @override
  String get selectColor => 'Select Color';

  @override
  String get positionInformation => 'Position Information';

  @override
  String get longitude => 'Longitude';

  @override
  String get latitude => 'Latitude';

  @override
  String get longitudeCopiedToClipboard => 'Longitude copied to clipboard';

  @override
  String get latitudeCopiedToClipboard => 'Latitude copied to clipboard';

  @override
  String get relativeAltitude => 'Relative Altitude';

  @override
  String get fixType => 'Fix Type';

  @override
  String get satelliteCount => 'Satellite Count';

  @override
  String get horizontalAccuracy => 'Horizontal Accuracy';

  @override
  String get altitudeSettings => 'Altitude Settings';

  @override
  String get relativeAltitudeDescription =>
      'Altitude relative to takeoff point';

  @override
  String get absoluteAltitude => 'Absolute Altitude';

  @override
  String get absoluteAltitudeDescription => 'Altitude relative to sea level';

  @override
  String get relativeAltitudeM => 'Relative Alt. (m)';

  @override
  String get absoluteAltitudeM => 'Altitude MSL (m)';

  @override
  String get missionAltitudeConfirmHint =>
      'Altitudes are relative to HOME, not sea level (MSL).';

  @override
  String get terrainAltitudeM => 'Terrain Alt. (m)';

  @override
  String get missionAltModeTitle => 'Alt Mode';

  @override
  String get missionAltModeRelative => 'Relative';

  @override
  String get missionAltModeAbsolute => 'Absolute';

  @override
  String get missionAltModeTerrain => 'Terrain';

  @override
  String get missionDefaultAltTitle => 'Default Alt (m)';

  @override
  String get missionVerifyHeight => 'Verify Height';

  @override
  String get guidedAltRelativeHomeM => 'Relative to HOME (m)';

  @override
  String get guidedAltFrameTitle => 'Altitude Frame';

  @override
  String get guidedAltFrameAbsolute => 'Absolute';

  @override
  String get guidedAltFrameRelative => 'Relative';

  @override
  String get guidedAltFrameTerrain => 'Terrain';

  @override
  String get guidedCopterRelativeOnlyHint =>
      'Multicopter always flies at relative-to-HOME altitude.';

  @override
  String get missionHomePlanningHint =>
      'Planned HOME (MSL) differs from onboard RTL HOME; upload can sync via DO_SET_HOME.';

  @override
  String get speedSettings => 'Speed Settings';

  @override
  String get groundSpeed => 'Ground Speed';

  @override
  String get groundSpeedDescription => 'Speed relative to ground';

  @override
  String get airspeed => 'Airspeed';

  @override
  String get welcomeToApp =>
      'Welcome to AGC GCS. This privacy policy aims to help you understand how we collect, use, and protect your personal information. Please read the following carefully:';

  @override
  String get weCollectInformation =>
      'We collect the following necessary information to provide drone control and monitoring services:';

  @override
  String get locationInformation => 'Location Information';

  @override
  String get weUseInformation => 'We use the collected information for:';

  @override
  String get weProtectInformation =>
      'We take strict security measures to protect your personal information and will not disclose your data to third parties.';

  @override
  String get yourRights =>
      'You have the right to access, modify, or delete your personal information. For assistance, please contact us.';

  @override
  String get policyUpdates =>
      'We may update this privacy policy from time to time. Updated policies will be announced within the app.';

  @override
  String get disagree => 'Disagree';

  @override
  String get agreeAndContinue => 'Agree and Continue';

  @override
  String get userCenter => 'User Center';

  @override
  String get username => 'Username';

  @override
  String get editProfile => 'Edit Profile';

  @override
  String get history => 'History';

  @override
  String get myFavorites => 'My Favorites';

  @override
  String get downloadManagement => 'Download Management';

  @override
  String get helpCenter => 'Help Center';

  @override
  String get aboutUs => 'About Us';

  @override
  String get logout => 'Logout';

  @override
  String get parameterValidation => 'Parameter Validation';

  @override
  String get error => 'Error';

  @override
  String get warning => 'Warning';

  @override
  String get information => 'Information';

  @override
  String get info => 'Info';

  @override
  String get allParametersValidated => 'All parameters validated successfully!';

  @override
  String get optimizationSuggestions => 'Optimization Suggestions';

  @override
  String get downloadDemData => 'Download DEM Data';

  @override
  String get region => 'Region';

  @override
  String get estimatedSize => 'Estimated Size';

  @override
  String get confirmDownloadDemData =>
      'Are you sure you want to download DEM data for this region?';

  @override
  String get requestingServer => 'Requesting server...';

  @override
  String downloadingProgress(String progress) {
    return 'Downloading: $progress%';
  }

  @override
  String get downloadFailed => 'Download failed';

  @override
  String get logTimeUnknown => 'Time unknown';

  @override
  String get areaAlreadyDownloaded => 'This area has already been downloaded';

  @override
  String get loadKnowledgeBaseFailed => 'Failed to load knowledge base';

  @override
  String get pleaseEnterUrl => 'Please enter URL';

  @override
  String get loadingContentFromUrl => 'Loading content from URL...';

  @override
  String get successfullyAddedFromUrl =>
      'Successfully added knowledge base entry from URL';

  @override
  String get loadFromUrlFailed => 'Failed to load from URL';

  @override
  String get pleaseEnterWebsiteUrl => 'Please enter website URL';

  @override
  String get confirmBatchImport => 'Confirm Batch Import';

  @override
  String get batchImportDescription =>
      'Batch importing website content may take a long time (several minutes to tens of minutes) and will consume network traffic.';

  @override
  String get suggestions => 'Suggestions:';

  @override
  String get continueText => 'Continue?';

  @override
  String get clearExpiredCache => 'Expired cache cleared';

  @override
  String get clearExpiredCacheFailed => 'Failed to clear expired cache';

  @override
  String get clearFailed => 'Clear failed';

  @override
  String get clearAllCache => 'Clear All Cache';

  @override
  String get confirmClearAllCache =>
      'Are you sure you want to clear all map cache? This operation cannot be undone.';

  @override
  String get allCacheCleared => 'All cache cleared';

  @override
  String get clearAllCacheFailed => 'Failed to clear all cache';

  @override
  String get sequenceNumber => 'Sequence Number';

  @override
  String get altitudeM => 'Altitude (m)';

  @override
  String get command => 'Command';

  @override
  String get noWaypointData => 'No waypoint data available';

  @override
  String get openFolder => 'Open Folder';

  @override
  String get confirmClear => 'Confirm Clear';

  @override
  String get confirmClearAllWaypoints =>
      'Are you sure you want to clear all waypoints?';

  @override
  String get confirmImport => 'Confirm Import';

  @override
  String get confirmReboot => 'Confirm Reboot';

  @override
  String get calibrationIncomplete => 'Calibration Incomplete';

  @override
  String get confirmSave => 'Confirm Save';

  @override
  String get confirmCancelCalibration =>
      'Are you sure you want to cancel RC calibration? All unsaved calibration data will be lost.';

  @override
  String get startRcCalibration => 'Start RC Calibration';

  @override
  String get cannotCalibrate => 'Cannot Calibrate';

  @override
  String get fcUnlockedCalibrateWarning =>
      'Flight controller is unlocked. Please lock it before calibration.\nCalibration must be performed in locked state.';

  @override
  String get fcNotConnectedCalibrateWarning =>
      'Not connected to flight controller. Please connect first before calibration.';

  @override
  String importComplete(int count) {
    return 'Import complete: $count items';
  }

  @override
  String get cannotGetParameterConfig => 'Cannot Get Parameter Config';

  @override
  String get detectedQuadplaneMode => 'Detected Quadplane Mode';

  @override
  String get confirmSetSingleEngineTailParameters =>
      'Confirm Set Single Engine Tail Parameters';

  @override
  String get confirmSetSingleEngineVTailParameters =>
      'Confirm Set Single Engine V-Tail Parameters';

  @override
  String get confirmSetSingleEngineFlyingWingParameters =>
      'Confirm Set Single Engine Flying Wing Parameters';

  @override
  String get confirmSetDualEngineTailParameters =>
      'Confirm Set Dual Engine Tail Parameters';

  @override
  String get confirmSetDualEngineVTailParameters =>
      'Confirm Set Dual Engine V-Tail Parameters';

  @override
  String get confirmSetY3QuadplaneTailParameters =>
      'Confirm Set Y3 Quadplane (Tail) Parameters';

  @override
  String get confirmSetY3QuadplaneVTailParameters =>
      'Confirm Set Y3 Quadplane (V-Tail) Parameters';

  @override
  String get confirmSet4Plus1QuadplaneParameters =>
      'Confirm Set 4+1 Quadplane (Tail) Parameters';

  @override
  String get confirmSet4Plus2TiltParameters =>
      'Confirm Set 4+2 Tilt Parameters';

  @override
  String get confirmSetTwoAxisTiltParameters =>
      'Confirm Set Two-Axis Tilt Parameters';

  @override
  String get newVersionFound => 'New Version Found';

  @override
  String get updateContent => 'Update Content';

  @override
  String get updateLater => 'Update Later';

  @override
  String get updateNow => 'Update Now';

  @override
  String get noUpdateNotes => 'No Update Notes';

  @override
  String get searchParameterName => 'Search parameter name...';

  @override
  String get requestingParameterList => 'Requesting parameter list...';

  @override
  String get refreshingParameters => 'Refreshing parameters...';

  @override
  String get pidNamedRefreshSubtitle =>
      'Requesting parameters from the flight controller by name. With many entries this can take tens of seconds.';

  @override
  String pidNamedRefreshProgress(int received, int total) {
    return 'Received $received / $total';
  }

  @override
  String get parameterName => 'Parameter Name';

  @override
  String get parameterValue => 'Parameter Value';

  @override
  String get parameterDescription => 'Parameter Description';

  @override
  String get parameterNoLocalDocumentation =>
      'No description in the bundled parameter metadata (often for newly added firmware parameters). Check the ArduPilot documentation or parameter list for your vehicle type.';

  @override
  String get fixedWingPidSettings => 'Fixed Wing PID Settings';

  @override
  String get basicTuning => 'Basic Tuning';

  @override
  String get debugSettingsDescription =>
      'Debug settings for adjusting aircraft flight characteristics.';

  @override
  String get frameSettings => 'Frame Settings';

  @override
  String get videoTransmissionSettings => 'Video Transmission Settings';

  @override
  String get receiverSettings => 'Receiver Settings';

  @override
  String get gpsSettings => 'GPS Settings';

  @override
  String get gpsModeLabel => 'GPS Mode';

  @override
  String get gpsModeSerial => 'Serial GPS';

  @override
  String get gpsModeCan => 'CAN GPS';

  @override
  String get gpsSerialPort => 'GPS Port';

  @override
  String get gpsCanBus => 'CAN Bus';

  @override
  String get gpsCanBus1 => 'CAN1';

  @override
  String get gpsCanBus2 => 'CAN2';

  @override
  String get confirmSetGpsParameters => 'Confirm GPS Parameter Settings';

  @override
  String gpsConfirmSerial(int port) {
    return 'Mode: Serial GPS, Port $port';
  }

  @override
  String gpsConfirmCan(String canBus) {
    return 'Mode: CAN GPS, $canBus';
  }

  @override
  String gpsParametersSetSerial(int port, String rebootHint) {
    return 'GPS parameters set: Serial GPS, Port $port\n$rebootHint';
  }

  @override
  String gpsParametersSetCan(String canBus, String rebootHint) {
    return 'GPS parameters set: CAN GPS, $canBus\n$rebootHint';
  }

  @override
  String get gpsRebootHint =>
      'Please power cycle the flight controller for GPS/CAN settings to take effect';

  @override
  String get notConnectedCannotSetGpsParameters =>
      'Not connected to flight controller, cannot set GPS parameters';

  @override
  String gpsPortConflictWarning(int port, int protocol) {
    return 'Warning: Port $port is currently protocol $protocol; applying will overwrite existing configuration';
  }

  @override
  String gpsClearSerialGpsPortsHint(String ports) {
    return 'Serial GPS ports will be cleared: $ports';
  }

  @override
  String get gpsRevertCanGpsModeHint =>
      'Will exit CAN GPS mode (GPS back to serial AUTO); CAN bus settings are kept for ESCs and other devices';

  @override
  String get launchSettings => 'Fixed Wing Settings';

  @override
  String get quadplaneSettings => 'Quadplane Settings';

  @override
  String get copterSettings => 'Copter Settings';

  @override
  String port(int port) {
    return 'Port';
  }

  @override
  String get none => 'None';

  @override
  String get channel => 'Channel';

  @override
  String get navigationControl => 'Navigation Control';

  @override
  String get angleLimits => 'Angle Limits';

  @override
  String get servoControl => 'Servo Control (Servo to Control Surface Mapping)';

  @override
  String get needEnableQuadplaneMode => 'Need to Enable Quadplane Mode';

  @override
  String get needDisableQuadplaneMode => 'Need to Disable Quadplane Mode';

  @override
  String get launchAndRtlParameters => 'Launch and RTL Parameters';

  @override
  String get wingspanSelection => 'Wingspan Selection';

  @override
  String get servoChannelConfiguration => 'Servo Channel Configuration';

  @override
  String parameterSetSuccessfully(String paramName, String paramValue) {
    return 'Parameter $paramName set successfully: $paramValue';
  }

  @override
  String parameterSetCommandSent(
      String paramName, String paramValue, String currentValue) {
    return 'Parameter $paramName set command sent\nExpected: $paramValue, Current: $currentValue\nPlease check if flight controller supports this parameter';
  }

  @override
  String parameterSetFailed(String paramName) {
    return 'Parameter $paramName set failed\nPlease check connection status';
  }

  @override
  String batchParametersSaveSuccess(int count) {
    return 'Saved $count parameter(s)';
  }

  @override
  String parameterSetException(String error) {
    return 'Parameter set exception: $error';
  }

  @override
  String parameterExportedTo(String filename) {
    return 'Parameters exported to: $filename';
  }

  @override
  String get confirmRebootFc =>
      'Are you sure you want to reboot the flight controller?\n';

  @override
  String parameterImportComplete(int successCount, int errorCount) {
    return 'Parameter import complete: $successCount succeeded, $errorCount failed\n\n';
  }

  @override
  String get saveParameterFile => 'Save Parameter File';

  @override
  String get parameterCategoryCanSettings => 'CAN Settings';

  @override
  String get parameterCategoryGpsSettings => 'GPS Settings';

  @override
  String get parameterCategoryImuSettings => 'IMU Settings';

  @override
  String get parameterCategorySerialSettings => 'Serial Settings';

  @override
  String get parameterCategoryRcSettings => 'RC Settings';

  @override
  String get parameterCategoryBatterySettings => 'Battery Settings';

  @override
  String get parameterCategoryFlightModes => 'Flight Modes';

  @override
  String get parameterCategoryWaypointNavigation => 'Waypoint Navigation';

  @override
  String get parameterCategoryArmingSettings => 'Arming Settings';

  @override
  String get parameterCategoryMagnetometer => 'Magnetometer';

  @override
  String get parameterCategoryAttitude => 'Attitude';

  @override
  String get parameterCategoryServo => 'Servo';

  @override
  String get parameterCategoryMotor => 'Motor';

  @override
  String get parameterCategoryCompass => 'Compass';

  @override
  String get parameterCategoryEsc => 'ESC';

  @override
  String get parameterCategoryFailsafe => 'Failsafe';

  @override
  String get parameterCategorySafetySettings => 'Safety Settings';

  @override
  String get parameterCategoryBoardSettings => 'Board Settings';

  @override
  String get parameterCategoryObstacleAvoidance => 'Obstacle Avoidance';

  @override
  String get parameterCategoryNavigation => 'Navigation';

  @override
  String get parameterCategoryEkfFilter => 'EKF Filter';

  @override
  String get parameterCategoryEkf2Filter => 'EKF2 Filter';

  @override
  String get parameterCategoryEkf3Filter => 'EKF3 Filter';

  @override
  String parameterLoadingProgress(String percent) {
    return 'Loading parameters... $percent%';
  }

  @override
  String parameterReceivedCount(int count) {
    return 'Received: $count';
  }

  @override
  String get noMatchingParametersFound => 'No matching parameters found';

  @override
  String get noParametersInCategory => 'No parameters in this category';

  @override
  String get parameterSettingNotSupportedInCrsf =>
      'CRSF protocol does not support parameter setting';

  @override
  String get parameterCannotSetNotConnected =>
      'Not connected, unable to set parameter';

  @override
  String get parameterSelectFileTitle => 'Select parameter file';

  @override
  String get parameterFileSelectionTimedOut =>
      'File selection timed out, please retry';

  @override
  String get parameterSelectParamFileTitle => 'Select parameter file (.param)';

  @override
  String get parameterNoValidParamsInFile =>
      'No valid parameters found in file';

  @override
  String get parameterCannotImportNotConnected =>
      'Not connected, unable to import parameters';

  @override
  String parameterImportCompletedNoReboot(int successCount, int errorCount) {
    return 'Import completed: succeeded $successCount, failed $errorCount\nNo parameter was written successfully, reboot was not executed';
  }

  @override
  String parameterImportFailed(String error) {
    return 'Parameter import failed: $error';
  }

  @override
  String get parameterNoParamsToExport => 'No parameters available for export';

  @override
  String parameterExportFailed(String error) {
    return 'Parameter export failed: $error';
  }

  @override
  String get parameterCannotResetNotConnected =>
      'Not connected, unable to reset parameters';

  @override
  String get parameterConfirmResetAllTitle =>
      'Confirm resetting all parameters';

  @override
  String get parameterConfirmResetAllContent =>
      'This operation will reset all parameters to default values.\n\nWarning:\n1. All custom parameters will be cleared\n2. The flight controller will reboot automatically\n3. Connection will be temporarily disconnected after reboot\n\nAre you sure you want to continue?';

  @override
  String get parameterResetCompletedAllRestored =>
      'Parameter reset complete\nAll parameters have been restored to defaults';

  @override
  String get parameterResetCompletedPartialStillLoading =>
      'Parameters have been reset\nSome parameters may still be loading. Please click \"Refresh Parameters\" later to verify.';

  @override
  String get parameterResetFailedCannotSendReboot =>
      'Parameter reset failed: unable to send reboot command, please check connection status';

  @override
  String parameterResetFailed(String error) {
    return 'Parameter reset failed: $error';
  }

  @override
  String get parameterCannotRebootNotConnected =>
      'Not connected, unable to reboot flight controller';

  @override
  String parameterRebootConfirmDisconnectHint(String confirmText) {
    return '$confirmText Connection will disconnect after reboot, and reconnection is required.';
  }

  @override
  String get parameterFcRebootingPleaseWait =>
      'Flight controller rebooting, please wait...';

  @override
  String get parameterRebootCommandSentAutoLoad =>
      'Reboot command sent. Parameters will auto-load after reconnect...';

  @override
  String get parameterAutoReconnectFailedManualReconnect =>
      'Auto reconnect failed. Please reconnect manually in connection settings and refresh after connection succeeds.';

  @override
  String get parameterReconnectedAutoLoading =>
      'Reconnected, auto-loading parameters...';

  @override
  String get parameterFailedToSendReboot => 'Failed to send reboot command';

  @override
  String get quickSettingsOpenIpcVideoTransmitter =>
      'OpenIPC Video Transmitter';

  @override
  String get quickSettingsSbusReceiver => 'SBUS (Receiver)';

  @override
  String get quickSettingsElrsReceiver => 'ELRS (Receiver)';

  @override
  String get quickSettingsMlrsReceiver => 'MLRS (Receiver)';

  @override
  String quickSettingsVideoTransmissionParamsSet(String type) {
    return 'Video transmission parameters set: $type';
  }

  @override
  String get quickSettingsSignInRequiredNetworkConfig =>
      'Please sign in before using upload/download network configuration';

  @override
  String get quickSettingsLoadingCategories => 'Loading categories...';

  @override
  String get quickSettingsNoSubcategoriesInCategory =>
      'No subcategories under this category';

  @override
  String get quickSettingsLoadingConfigurations => 'Loading configurations...';

  @override
  String get quickSettingsDailyDownloadLimitReached =>
      'This configuration has been downloaded 3 times today and reached the daily limit. Please try again tomorrow.';

  @override
  String get quickSettingsDownloadPermissionCheckFailed =>
      'Failed to check download permissions';

  @override
  String get quickSettingsNameRefreshUnsupportedInProtocol =>
      'Current protocol does not support name-based parameter refresh';

  @override
  String get quickSettingsCurrentFrameConfiguration =>
      'Current frame configuration';

  @override
  String get quickSettingsFrameParamsApplied => 'Frame parameters applied';

  @override
  String get quickSettingsConfigureVehicleParams =>
      'Configure vehicle parameters';

  @override
  String get quickSettingsVehicleConfigHint =>
      'Tap the button above to open the vehicle configuration page, select vehicle/boat type and size, then apply optimized parameters with one click.';

  @override
  String get quickSettingsDownloadCountRecordFailed =>
      'Download completed, but failed to record download count';

  @override
  String get quickSettingsMultirotorPresetHint =>
      'Multirotor frame preset. Applying it will reboot the flight controller and write remaining parameters.';

  @override
  String quickSettingsFcModelNotSupportFrameProfile(String modelName) {
    return '$modelName does not support this frame parameter profile yet';
  }

  @override
  String get quickSettingsFrameQuadPlus => 'Quad +';

  @override
  String get quickSettingsFrameQuadX => 'Quad X';

  @override
  String get quickSettingsFrameQuadWide => 'Quad Wide';

  @override
  String get quickSettingsFrameQuadHTail => 'Quad H Tail';

  @override
  String get quickSettingsFrameQuadVTail => 'Quad V Tail';

  @override
  String get quickSettingsFrameQuadATail => 'Quad A Tail';

  @override
  String get quickSettingsFrameHexPlus => 'Hexa +';

  @override
  String get quickSettingsFrameHexX => 'Hexa X';

  @override
  String get quickSettingsFrameY6 => 'Y6';

  @override
  String get quickSettingsFrameY6B => 'Y6B';

  @override
  String get quickSettingsFrameY6F => 'Y6F';

  @override
  String get quickSettingsFrameOcta => 'Octa';

  @override
  String get quickSettingsFrameOctaX => 'Octa X';

  @override
  String get quickSettingsFrameOctaQuad => 'Octa Quad';

  @override
  String get quickSettingsFrameOctaQuadX => 'Octa Quad X';

  @override
  String get quickSettingsFrameTri => 'Tri';

  @override
  String get quickSettingsServoMapSingleEngineTail =>
      'S1: Throttle\nS2: None\nS3: Aileron\nS4: Aileron\nS5: Elevator\nS6: Rudder\nS7-S12: None';

  @override
  String get quickSettingsServoMapSingleEngineVTail =>
      'S1: Throttle\nS2: None\nS3: Aileron\nS4: Aileron\nS5: VTailLeft\nS6: VTailRight';

  @override
  String get quickSettingsServoMapSingleEngineFlyingWing =>
      'S1: Throttle\nS2: None\nS3: ElevonLeft\nS4: ElevonRight';

  @override
  String get quickSettingsServoMapTwinEngineTail =>
      'S1: Throttle 1\nS2: Throttle 2\nS3: Aileron\nS4: Aileron\nS5: Elevator\nS6: Rudder';

  @override
  String get quickSettingsServoMapTwinEngineVTail =>
      'S1: Throttle 1\nS2: Throttle 2\nS3: Aileron\nS4: Aileron\nS5: VTailLeft\nS6: VTailRight';

  @override
  String get quickSettingsServoMapY3VtolTail =>
      'S1: Motor2 (Y3 front-right)\nS2: Motor1 (Y3 front-left)\nS3: TiltMotorLeft\nS4: TiltMotorRight\nS5: Left Aileron\nS6: Right Aileron\nS7: Elevator\nS8: Rudder\nS11: Motor4 (Y3 rear thrust)';

  @override
  String get quickSettingsServoMapY3VtolVTail =>
      'S1: Motor2 (Y3 front-right)\nS2: Motor1 (Y3 front-left)\nS3: TiltMotorLeft\nS4: TiltMotorRight\nS5: Left Aileron\nS6: Right Aileron\nS7: VTailLeft\nS8: VTailRight\nS11: Motor4 (Y3 rear thrust)';

  @override
  String get quickSettingsServoMap4Plus1Vtol =>
      'S1: Motor1 (VTOL front-left)\nS2: Motor2 (VTOL front-right)\nS3: Elevator\nS4: Rudder\nS5: Left Aileron\nS6: Right Aileron\nS7: Motor3 (VTOL rear-left)\nS8: Motor4 (VTOL rear-right)\nS11: Throttle (forward motor)';

  @override
  String get quickSettingsServoMap4Plus2Tilt =>
      'S1: Motor1 (front-right, tilt)\nS2: Motor2 (rear-left, fixed)\nS3: Tilt servo left\nS4: Tilt servo right\nS5: Left aileron\nS6: Right aileron\nS7: Motor3 (front-left, tilt)\nS8: Motor4 (rear-right, fixed)\nS9: Elevator\nS10: Rudder';

  @override
  String get quickSettingsServoMapTwoAxisTilt =>
      'S1: Motor1 (front-left VTOL)\nS2: Motor2 (front-right VTOL)\nS3: Left Aileron\nS4: Right Aileron\nS5: TiltMotorLeft\nS6: TiltMotorRight\nS7-S12: Keep default\n\nFor dual tilt-motor layouts (e.g. V-22)';

  @override
  String get quickSettingsServoFunctionNone => 'None';

  @override
  String get quickSettingsServoFunctionThrottle => 'Throttle';

  @override
  String get quickSettingsServoFunctionMotor1 => 'Motor1';

  @override
  String get quickSettingsServoFunctionMotor2 => 'Motor2';

  @override
  String get quickSettingsServoFunctionMotor3 => 'Motor3';

  @override
  String get quickSettingsServoFunctionMotor4 => 'Motor4';

  @override
  String get quickSettingsServoFunctionTiltMotorLeft => 'TiltMotorLeft';

  @override
  String get quickSettingsServoFunctionTiltMotorRight => 'TiltMotorRight';

  @override
  String get quickSettingsServoFunctionAileron => 'Aileron';

  @override
  String get quickSettingsServoFunctionElevator => 'Elevator';

  @override
  String get quickSettingsServoFunctionRudder => 'Rudder';

  @override
  String get quickSettingsServoFunctionVTailLeft => 'VTailLeft';

  @override
  String get quickSettingsServoFunctionVTailRight => 'VTailRight';

  @override
  String get quickSettingsServoFunctionElevonLeft => 'ElevonLeft';

  @override
  String get quickSettingsServoFunctionElevonRight => 'ElevonRight';

  @override
  String quickSettingsServoFunctionGeneric(int function) {
    return 'Function $function';
  }

  @override
  String get videoRecording => 'Video Recording';

  @override
  String get startRecording => 'Start Recording';

  @override
  String get recordingInProgress => 'Recording in Progress';

  @override
  String recordingStartFailed(String error) {
    return 'Recording start failed: $error';
  }

  @override
  String get recordingStartFailedGeneral => 'Recording start failed';

  @override
  String get recordingStartFailedVideoNotEnabled =>
      'Recording start failed, please ensure video is enabled';

  @override
  String get recordingStartFailedVideoSourceNotSupported =>
      'Recording start failed, current video source does not support recording';

  @override
  String get recordingStartFailedVideoNotConnected =>
      'Recording start failed, please ensure video is connected';

  @override
  String get savePath => 'Save Path';

  @override
  String get cannotOpenFileManager => 'Cannot open file manager';

  @override
  String get reinitializeException => 'Reinitialize exception';

  @override
  String recordingStoppedFileSaved(String filename) {
    return 'Recording stopped\nFile saved: $filename';
  }

  @override
  String get basicPid => 'Basic PID';

  @override
  String get quadplanePid => 'Quadplane PID';

  @override
  String get extendedTuning => 'Extended Tuning';

  @override
  String get hoverRate => 'Hover Rate';

  @override
  String get period => 'Period';

  @override
  String get damping => 'Damping';

  @override
  String get timeConstant => 'Time Constant';

  @override
  String get otherMix => 'Other Mix';

  @override
  String get rudderMix => 'Rudder Mix';

  @override
  String get cruise => 'Cruise';

  @override
  String get min => 'Min:';

  @override
  String get max => 'Max:';

  @override
  String get rotationRate => 'Rotation Rate';

  @override
  String get navigationAngle => 'Navigation Angle';

  @override
  String get turnMax => 'Turn Max';

  @override
  String get basicAdjustment => 'Basic Adjustment';

  @override
  String get climbSensitivity => 'Climb Sensitivity';

  @override
  String get spinWhenArmed => 'Spin When Armed';

  @override
  String get spinWhenArmedDescription =>
      'Adjust the amount of motor spin to identify when armed. Should be less than \"Min Thrust\".';

  @override
  String get minThrust => 'Min Thrust';

  @override
  String get minThrustDescription =>
      'Adjust the minimum thrust value required for vehicle movement. Should be greater than \"Spin When Armed\".';

  @override
  String get autoTuning => 'Auto Tuning';

  @override
  String get inFlightTuning => 'In-Flight Tuning';

  @override
  String get throttleAcceleration => 'Throttle Acceleration';

  @override
  String get throttleRate => 'Throttle Rate';

  @override
  String get altitudeHold => 'Altitude Hold';

  @override
  String get speed => 'Speed';

  @override
  String get radius => 'Radius (m)';

  @override
  String get climbSpeed => 'Climb Speed';

  @override
  String get descentSpeed => 'Descent Speed';

  @override
  String get loiterSpeed => 'Loiter Speed';

  @override
  String get noConnectionCannotLoadParameters =>
      'Not connected to flight controller, cannot load parameters';

  @override
  String get selectFirmwareFile => 'Select Firmware File';

  @override
  String get firmwareDirectoryNotFound => 'Firmware directory not found';

  @override
  String get firmwareDownloadComplete => 'Firmware download complete';

  @override
  String get operationFailed => 'Operation failed';

  @override
  String get networkError => 'Network error';

  @override
  String get parseError => 'Parse error';

  @override
  String get noFirmwareFilesInDirectory =>
      'No available firmware files or subdirectories in this directory';

  @override
  String get downloadCenter => 'Download Center';

  @override
  String get feidanTechnology => 'Feidan Technology';

  @override
  String get fileName => 'File Name';

  @override
  String get fileSize => 'Size';

  @override
  String get fileDate => 'Date';

  @override
  String get selectFlightControllerModel => 'Select Flight Controller Model';

  @override
  String get editorOptions => 'Editor Options';

  @override
  String get displayName => 'Display Name';

  @override
  String get hdLayout => 'HD Layout';

  @override
  String get showGrid => 'Show Grid';

  @override
  String get unsavedChanges => 'Unsaved changes';

  @override
  String get confirmWrite => 'Confirm Write';

  @override
  String get saveCurrentLayout => 'Save Current Layout';

  @override
  String get systemPreset => 'System Preset';

  @override
  String get notStarted => 'Not Started';

  @override
  String get sixPointCalibration => '6-Point Calibration';

  @override
  String get levelCalibration => 'Level Calibration';

  @override
  String get calibrationSuccess => 'Calibration Success';

  @override
  String get accelerometerCalibration => 'Accelerometer Calibration';

  @override
  String get compassCalibration => 'Compass Calibration';

  @override
  String get airspeedCalibration => 'Airspeed Calibration';

  @override
  String get rcSettings => 'RC Settings';

  @override
  String get other => 'Other';

  @override
  String get batteryMonitoring => 'Battery Monitoring';

  @override
  String get batteryCapacity => 'Battery Capacity';

  @override
  String get minArmVoltage => 'Min Arm Voltage';

  @override
  String get basicSettings => 'Basic Settings';

  @override
  String get sensorSettings => 'Sensor Settings';

  @override
  String get hideAdvanced => 'Hide Advanced';

  @override
  String get showAdvanced => 'Show Advanced';

  @override
  String get voltageMeasurementPort => 'Voltage Measurement Port';

  @override
  String get currentMeasurementPort => 'Current Measurement Port';

  @override
  String get voltageMultiplier => 'Voltage Multiplier';

  @override
  String get ampPerVolt => 'Amps/Volt';

  @override
  String get currentCompensation => 'Current Compensation';

  @override
  String get currentOffset => 'Current Offset';

  @override
  String get battery2 => 'Battery 2';

  @override
  String get testDuration => 'Test Duration';

  @override
  String get test => 'Test';

  @override
  String get testInSequence => 'Test in Sequence';

  @override
  String get motorTestEnabled => 'Motor Test Enabled';

  @override
  String get enableMotorTest => 'Enable Motor Test';

  @override
  String get currentCompensationDescription =>
      'Zero offset for calibrating current detection';

  @override
  String get sensorPreset => 'Sensor Preset';

  @override
  String get selectSensorPresetDescription =>
      'Select common battery sensor presets to automatically configure voltage multiplier, amps/volt, etc. Select \"Other\" to configure manually.';

  @override
  String get calculate => 'Calculate';

  @override
  String get enterValue => 'Enter Value';

  @override
  String get selectedMonitorSum => 'Selected Monitor Sum';

  @override
  String get noAction => 'No Action';

  @override
  String get returnToHome => 'Return to Home';

  @override
  String get terminate => 'Terminate';

  @override
  String get generalFailsafeTrigger => 'General Failsafe Trigger';

  @override
  String get groundStationFailsafe => 'Ground Station Failsafe';

  @override
  String get shortLossOfControlSettings => 'Short Loss of Control Settings';

  @override
  String get shortLossOfControlAction => 'Short Loss of Control Action';

  @override
  String get shortLossOfControlTimeout => 'Short Loss of Control Timeout';

  @override
  String get seconds => 'Seconds';

  @override
  String get longLossOfControlSettings => 'Long Loss of Control Settings';

  @override
  String get longLossOfControlAction => 'Long Loss of Control Action';

  @override
  String get longLossOfControlTimeout => 'Long Loss of Control Timeout';

  @override
  String get rcFailsafe => 'RC Failsafe';

  @override
  String get groundStationTimeout => 'Ground Station Timeout';

  @override
  String get lowVoltageAction => 'Low Voltage Action:';

  @override
  String get cannotIdentifyFirmwareType => 'Cannot identify firmware type';

  @override
  String get channelOutputSettings => 'Channel Output Settings';

  @override
  String get motorTest => 'Motor Test';

  @override
  String get escCalibration => 'ESC Calibration';

  @override
  String get escCalRemovePropsWarning =>
      'Remove all propellers before ESC calibration!';

  @override
  String get escCalAllMotorsNote =>
      'Calibrates all motor ESCs at once (not one-by-one). Complete RC calibration first if required.';

  @override
  String get escCalNotConnected => 'Connect to the flight controller first.';

  @override
  String get escCalStartAll => 'Start ESC Calibration (All Motors)';

  @override
  String get escCalStartVtolAll => 'Start VTOL ESC Calibration (All Motors)';

  @override
  String get escCalSetParamFailed =>
      'Failed to set parameter. Ensure firmware is ArduPilot Copter 3.3+ or compatible.';

  @override
  String get escCalCommandFailed => 'Failed to send calibration command.';

  @override
  String get escCalCopterStarted =>
      'ESC_CALIBRATION=3 set. Follow the steps below, then power cycle.';

  @override
  String get escCalQuadPlaneStarted =>
      'Q_ESC_CAL=1 set automatically — no need to change it in the parameter list. Switch to QSTABILIZE and follow the steps below.';

  @override
  String get escCalCopterTitle => 'ArduCopter — All ESCs (MOT_PWM)';

  @override
  String get escCalCopterStepsTitle => 'Next steps (manual power cycle):';

  @override
  String get escCalCopterSteps =>
      'Disconnect USB and battery so the FC powers off\nConnect battery only\nPress the safety switch if equipped\nWait for ESC beeps indicating calibration complete\nPower cycle normally\nUse Motor Test tab to verify each motor';

  @override
  String get escCalQuadPlaneTitle =>
      'QuadPlane VTOL — All VTOL Motor ESCs (Q_M_PWM)';

  @override
  String get escCalQuadPlaneModeLabel => 'Calibration mode:';

  @override
  String get escCalQuadPlaneMode1 =>
      'Mode 1 — Throttle stick controls all VTOL motors when armed';

  @override
  String get escCalQuadPlaneMode1Hint =>
      'Recommended; throttle stick sets max then min';

  @override
  String get escCalQuadPlaneMode2 =>
      'Mode 2 — Full throttle on all VTOL motors when armed';

  @override
  String get escCalQuadPlaneMode2Hint =>
      'Armed outputs maximum PWM to all VTOL motors';

  @override
  String get escCalQuadPlaneActiveHint =>
      'Calibration in progress — Q_ESC_CAL resets automatically when done; tap Cancel ESC calibration to exit early, or reboot the FC.';

  @override
  String get escCalQuadPlaneStepsMode1Title => 'VTOL ESC calibration steps:';

  @override
  String get escCalQuadPlaneStepsMode1 =>
      'Remove props; power FC only (USB), ESCs unpowered\nSwitch to QSTABILIZE; disable safety switch if equipped (Q_ESC_CAL=1 was set by Start — do not change it manually)\nArm; move throttle stick to maximum (disarmed output is 0 with Q_ESC_CAL=1 — arming is required)\nConnect battery to ESCs; wait for beeps\nLower throttle to minimum and disarm\nConfirm the UI shows Q_ESC_CAL=0 (FC resets automatically); if still 1, reboot the FC or tap Cancel ESC calibration';

  @override
  String get escCalQuadPlaneStepsMode2Title =>
      'VTOL ESC calibration steps (mode 2):';

  @override
  String get escCalQuadPlaneStepsMode2 =>
      'Remove props; power FC only (USB), ESCs unpowered\nSwitch to QSTABILIZE; disable safety switch if equipped (set Q_ESC_CAL=2 manually or use mode 2 start)\nArm (all VTOL motors at full throttle; disarmed output is 0 — arming is required)\nConnect battery to ESCs; wait for beeps\nDisarm\nConfirm the UI shows Q_ESC_CAL=0 (FC resets automatically); if still 1, reboot the FC or tap Cancel ESC calibration';

  @override
  String get escCalPx4Title => 'PX4 — All ESC PWM Min/Max';

  @override
  String get escCalPx4UsbNote =>
      'USB connection required; radio link alone may not work.';

  @override
  String get escCalPx4Started => 'ESC calibration command sent.';

  @override
  String get escCalPx4Idle => 'Press Start, then follow on-screen prompts.';

  @override
  String get escCalPx4ConnectBattery => 'Connect battery now (when safe).';

  @override
  String get escCalPx4Calibrating => 'Calibrating ESCs…';

  @override
  String get escCalPx4Success =>
      'ESC calibration complete. You may disconnect the battery.';

  @override
  String get escCalPx4Failed => 'ESC calibration failed';

  @override
  String get escCalPx4Steps =>
      'Remove all propellers\nUse USB connection\nPress Start ESC Calibration\nConnect battery when prompted\nWait for completion message\nUse Motor Test tab to verify';

  @override
  String get escCalDshotSkipMessage =>
      'DShot/digital ESC protocol detected — PWM endpoint calibration is usually not required.';

  @override
  String get escCalUnsupported =>
      'Automatic ESC calibration is not available for this vehicle type.';

  @override
  String get escCalCruiseOnlyIntro =>
      'This aircraft uses throttle-channel ESCs. Use the cruise/throttle guide below (no one-click MAVLink command).';

  @override
  String get escCalCruiseThrottleTitle => 'Cruise / forward throttle ESC';

  @override
  String get escCalCruiseThrottleSubtitle =>
      'For Throttle (function 70) channels — e.g. pusher on 4+1. ESC self-learn; not Q_ESC_CAL. If wired to the FC throttle output, a disarmed FC usually holds throttle at minimum — remove props and arm (or use MANUAL with safety off) so the stick moves the output; direct RC-to-ESC wiring needs no arming.';

  @override
  String get escCalCruiseMethod1Title => 'Method A — RC + ESC learn mode';

  @override
  String get escCalCruiseMethod1Steps =>
      'Remove propeller\nIf ESC is on FC throttle output: arm FC after props removed (safety switch off); skip if wired direct to receiver\nSet RC throttle to maximum\nPower the ESC\nWait for ESC beep (max registered)\nSet RC throttle to minimum\nWait for confirmation beep\nDisarm when finished';

  @override
  String get escCalGoToMotorTest => 'Go to Motor Test to verify';

  @override
  String get escCalCancel => 'Stop ESC Calibration';

  @override
  String get escCalCancelHint =>
      'Exit calibration early if not finished (sets Q_ESC_CAL / ESC_CALIBRATION to 0).';

  @override
  String escCalQEscCalStillActive(int value) {
    return 'Q_ESC_CAL is still $value. It resets automatically when calibration finishes; if not, reboot the FC or tap Cancel ESC calibration.';
  }

  @override
  String get escCalCancelDone => 'ESC calibration stopped.';

  @override
  String get escCalCancelFailed => 'Failed to stop ESC calibration.';

  @override
  String get escProtocolTitle => 'ESC output protocol';

  @override
  String get escProtocolRebootHint =>
      'Parameter saved. Reboot the flight controller for changes to take effect.';

  @override
  String get escProtocolDshotNoCalHint => 'No PWM endpoint calibration needed';

  @override
  String get escProtocolGroupTitle => 'Timer groups';

  @override
  String get escProtocolGroupHwdef => 'Hardware groups (board library)';

  @override
  String get escProtocolGroupRcOut => 'Active output (RCOut banner)';

  @override
  String get escProtocolGroupRcOutPrimaryHint =>
      'Runtime groups reported by the flight controller — authoritative.';

  @override
  String get escProtocolGroupHwdefFallbackHint =>
      'RCOut not received yet; board library reference below (may be inaccurate).';

  @override
  String get escProtocolServoOverrideTitle => 'Cruise/pusher channel override';

  @override
  String get escProtocolGlobalHint =>
      'Only one protocol per timer group; configure global type or per-channel override here.';

  @override
  String get escProtocolPwmMin => 'PWM minimum';

  @override
  String get escProtocolPwmMax => 'PWM maximum';

  @override
  String get escProtocolPwmUnit => 'μs';

  @override
  String get escProtocolPx4NoEditable =>
      'Read-only display; edit in the parameter list.';

  @override
  String get escProtocolPx4Fallback =>
      'No editable PX4 protocol parameters found. Search PWM, DSHOT, or UAVCAN in parameters.';

  @override
  String get escProtocolBoardLabel => 'Detected board';

  @override
  String get escProtocolGroupUnknownBoard =>
      'Unknown board; showing RCOut active protocol only.';

  @override
  String escProtocolGroupId(int id) {
    return 'Group $id';
  }

  @override
  String get escProtocolRcOutInit => 'RCOut initializing…';

  @override
  String get escProtocolRcOutPending =>
      'Waiting for RCOut STATUSTEXT (usually within seconds after connect).';

  @override
  String get escProtocolChannelMapping => 'Channel function mapping';

  @override
  String get all => 'All';

  @override
  String get powerSettingsDescription =>
      'Power settings, used to configure battery monitoring and power management parameters.';

  @override
  String get battery1 => 'Battery 1';

  @override
  String get minArmingVoltage => 'Min Arming Voltage';

  @override
  String get parametersSavedRestartRequired =>
      'Parameters saved. Please manually restart the flight controller for changes to take effect.';

  @override
  String get portName => 'Port Name';

  @override
  String get baudRate => 'Baud Rate';

  @override
  String get protocol => 'Protocol';

  @override
  String get options => 'Options';

  @override
  String selectSerialPortBaudRate(int portNum) {
    return 'Select Serial Port $portNum Baud Rate';
  }

  @override
  String serialPortBaudRateSet(int portNum, int baudRate) {
    return 'Serial Port $portNum baud rate set to $baudRate';
  }

  @override
  String selectSerialPortProtocol(int portNum) {
    return 'Select Serial Port $portNum Protocol';
  }

  @override
  String get pleaseConnectFlightController =>
      'Please connect flight controller first';

  @override
  String get rotorSpeedControl => 'Rotor Speed Control';

  @override
  String get rotorStartTime => 'Rotor Start Time';

  @override
  String get rotorStartTimeDescription =>
      'Time for rotor to start from idle to set speed';

  @override
  String get idleCollective => 'Idle Collective';

  @override
  String get idleCollectiveDescription =>
      'Collective percentage when rotor is idle';

  @override
  String get rotorSpeedSetpoint => 'Rotor Speed Setpoint';

  @override
  String get rotorSpeedSetpointDescription => 'Target rotor speed';

  @override
  String get minCollective => 'Min Collective';

  @override
  String get minCollectiveDescription =>
      'PWM pulse width (µs) at minimum collective blade pitch (H_COL_MIN)';

  @override
  String get maxCollective => 'Max Collective';

  @override
  String get maxCollectiveDescription =>
      'PWM pulse width (µs) at maximum collective blade pitch (H_COL_MAX)';

  @override
  String get helicopterType => 'Rotor Head Type';

  @override
  String get heliFrameType => 'Frame Type';

  @override
  String get heliFrameTypeDescription => 'Select helicopter frame type';

  @override
  String get helicopterTypeTraditional => 'Traditional Helicopter';

  @override
  String get helicopterTypeCoaxial => 'Coaxial (Twin Rotor)';

  @override
  String get rscMode => 'RSC Mode';

  @override
  String get rscModeNone => 'None (Fixed Throttle)';

  @override
  String get rscModeThrottleCurve => 'Throttle Curve';

  @override
  String get rscModeExternalGov => 'External Governor';

  @override
  String get rscModeEscGov => 'ESC Governor';

  @override
  String get rscModeArotor => 'A Rotor';

  @override
  String get rscModeARotorBailout => 'A Rotor Bailout';

  @override
  String get rscModeDescription => 'Rotor speed control mode';

  @override
  String get midCollective => 'Mid Collective';

  @override
  String get midCollectiveDescription =>
      'PWM (µs) at zero collective pitch / zero lift (H_COL_MID)';

  @override
  String get colAngMin => 'Min Pitch Angle';

  @override
  String get colAngMinDescription => 'Pitch angle at minimum collective';

  @override
  String get colAngMax => 'Max Pitch Angle';

  @override
  String get colAngMaxDescription => 'Pitch angle at maximum collective';

  @override
  String get helicopterSwashplateSettings => 'Swashplate Servos';

  @override
  String get svManual => 'Servo Manual Test';

  @override
  String get svManualDescription => 'Enable to test servos on ground';

  @override
  String get cycMax => 'Max Cyclic';

  @override
  String get cycMaxDescription => 'Max pitch/roll cyclic angle';

  @override
  String get swLin => 'Linear Mix';

  @override
  String get swLinDescription => 'CCPM linear mixing compensation';

  @override
  String get swRot => 'Rotational Mix';

  @override
  String get swRotDescription => 'CCPM rotational mixing compensation';

  @override
  String get helicopterTailSettings => 'Tail Rotor';

  @override
  String get tailType => 'Tail Type';

  @override
  String get tailTypeDescription => 'Tail rotor control method';

  @override
  String get tailTypeNone => 'No Tail';

  @override
  String get tailTypeServo => 'Servo Tail';

  @override
  String get tailTypeExternalGyro => 'External Gyro';

  @override
  String get tailTypeDDVP => 'DD Variable Pitch';

  @override
  String get tailTypeDDFP => 'DD Fixed Pitch';

  @override
  String get tailSpeed => 'Tail Speed';

  @override
  String get tailSpeedDescription => 'Tail rotor target RPM';

  @override
  String get gyroGain => 'Gyro Gain';

  @override
  String get gyroGainDescription => 'Tail gyro gain';

  @override
  String get tailDeadzone => 'Tail Deadzone';

  @override
  String get tailDeadzoneDescription => 'Tail output deadzone';

  @override
  String get helicopterVibrationSettings => 'Vibration Suppression';

  @override
  String get vibeFreq => 'Rotor Frequency';

  @override
  String get vibeFreqDescription => 'Main rotor vibration frequency';

  @override
  String get notchEnable => 'Notch Filter';

  @override
  String get notchEnableDescription => 'Rotor frequency notch filter';

  @override
  String get notchFreq => 'Notch Frequency';

  @override
  String get notchFreqDescription => 'Notch filter center frequency';

  @override
  String get notchBandwidth => 'Notch Bandwidth';

  @override
  String get notchBandwidthDescription => 'Notch filter bandwidth';

  @override
  String get pitchIGain => 'Pitch I Gain';

  @override
  String get pitchIGainDescription => 'Pitch axis integral gain';

  @override
  String get pitchDGain => 'Pitch D Gain';

  @override
  String get pitchDGainDescription => 'Pitch axis derivative gain';

  @override
  String get rollIGain => 'Roll I Gain';

  @override
  String get rollIGainDescription => 'Roll axis integral gain';

  @override
  String get rollDGain => 'Roll D Gain';

  @override
  String get rollDGainDescription => 'Roll axis derivative gain';

  @override
  String get yawIGain => 'Yaw I Gain';

  @override
  String get yawIGainDescription => 'Yaw axis integral gain';

  @override
  String get yawDGain => 'Yaw D Gain';

  @override
  String get yawDGainDescription => 'Yaw axis derivative gain';

  @override
  String get pidGain => 'PID Gain';

  @override
  String get pitchPGain => 'Pitch P Gain';

  @override
  String get pitchPGainDescription =>
      'Proportional gain for pitch attitude control';

  @override
  String get rollPGain => 'Roll P Gain';

  @override
  String get rollPGainDescription =>
      'Proportional gain for roll attitude control';

  @override
  String get yawPGain => 'Yaw P Gain';

  @override
  String get yawPGainDescription =>
      'Proportional gain for yaw attitude control';

  @override
  String get collectiveSettings => 'Collective Settings';

  @override
  String get throttleRampTime => 'Throttle Ramp Time';

  @override
  String get throttleRampTimeDescription =>
      'Time for throttle to ramp from idle to flight idle';

  @override
  String get governorSettings => 'Governor Settings';

  @override
  String get governorRpmSetting => 'Rotor RPM Setting';

  @override
  String get governorRpmSettingDescription =>
      'Main rotor RPM maintained by governor';

  @override
  String get governorRange => 'Governor Range';

  @override
  String get governorRangeDescription =>
      'RPM range within which governor operates';

  @override
  String get governorTorqueLimiter => 'Torque Limiter';

  @override
  String get governorTorqueLimiterDescription =>
      'Auto throttle torque rise percentage';

  @override
  String get governorCompensation => 'Torque Compensation';

  @override
  String get governorCompensationDescription =>
      'Compensates for density altitude changes';

  @override
  String get governorDroop => 'Droop Compensation';

  @override
  String get governorDroopDescription => 'Speed droop response under load';

  @override
  String get governorFeedForward => 'Feed Forward';

  @override
  String get governorFeedForwardDescription =>
      'Throttle response to sudden loading';

  @override
  String get swashplateSettings => 'Swashplate Settings';

  @override
  String get swashplateType => 'Swashplate Type';

  @override
  String get swashplateTypeDescription =>
      'Swashplate mechanical structure type';

  @override
  String get swashplateColDir => 'Collective Direction';

  @override
  String get swashplateColDirDescription =>
      'Direction of collective pitch vs pitch';

  @override
  String get swashplateLinServo => 'Linearize Swash Servos';

  @override
  String get swashplateLinServoDescription =>
      'Compensates for non-linear output due to servo arm rotation';

  @override
  String get swashplateCycMax => 'Max Cyclic Pitch';

  @override
  String get swashplateCycMaxDescription =>
      'PWM value for maximum swashplate tilt angle';

  @override
  String get vibrationSettings => 'Vibration Settings';

  @override
  String get harmonicNotchEnable => 'Harmonic Notch Filter';

  @override
  String get harmonicNotchEnableDescription => 'Enable harmonic notch filter';

  @override
  String get harmonicNotchFreq => 'Center Frequency';

  @override
  String get harmonicNotchFreqDescription => 'Notch filter center frequency';

  @override
  String get harmonicNotchBw => 'Bandwidth';

  @override
  String get harmonicNotchBwDescription => 'Notch filter bandwidth';

  @override
  String get harmonicNotchAtt => 'Attenuation';

  @override
  String get harmonicNotchAttDescription => 'Notch filter attenuation';

  @override
  String get steeringSettings => 'Steering Settings';

  @override
  String get steeringPGain => 'Steering P Gain';

  @override
  String get steeringPGainDescription =>
      'Proportional gain for steering servo, controls steering response speed';

  @override
  String get steeringIGain => 'Steering I Gain';

  @override
  String get steeringIGainDescription =>
      'Integral gain for steering servo, used to eliminate steady-state error';

  @override
  String get steeringDGain => 'Steering D Gain';

  @override
  String get steeringDGainDescription =>
      'Differential gain for steering servo, used to reduce overshoot';

  @override
  String get throttleTrim => 'Throttle Trim';

  @override
  String get throttleTrimDescription =>
      'Throttle center trim value, used to compensate for vehicle straight-line travel';

  @override
  String get brakeSettings => 'Brake Settings';

  @override
  String get brakeRate => 'Brake Rate';

  @override
  String get brakeRateDescription => 'Deceleration rate for braking';

  @override
  String get waypointSpeed => 'Waypoint Speed';

  @override
  String get turnOff => 'Turn Off';

  @override
  String get turnOn => 'Enable';

  @override
  String get motorTestDisabled => 'Motor test disabled';

  @override
  String position(String lat, String lon) {
    return 'Position';
  }

  @override
  String get reverse => 'Reverse';

  @override
  String get function => 'Function';

  @override
  String get center => 'Center';

  @override
  String get option => 'Option';

  @override
  String get frame => 'Frame';

  @override
  String get rc => 'RC';

  @override
  String get sensor => 'Sensor';

  @override
  String get power => 'Power';

  @override
  String get safety => 'Safety';

  @override
  String get notSet => 'Not Set';

  @override
  String get frameType => 'Frame Type';

  @override
  String get frameTypeSelection => 'Frame Type Selection';

  @override
  String get frameModel => 'Frame Model';

  @override
  String get firmwareType => 'Firmware Type';

  @override
  String get roll => 'Roll';

  @override
  String get pitch => 'Pitch';

  @override
  String get yaw => 'Yaw';

  @override
  String get throttle => 'Throttle';

  @override
  String get aileron => 'Aileron';

  @override
  String get elevator => 'Elevator';

  @override
  String get rudder => 'Rudder';

  @override
  String get notDetected => 'Not Detected';

  @override
  String get notEnabled => 'Not Enabled';

  @override
  String get unhealthy => 'Unhealthy';

  @override
  String get notReady => 'Not Ready';

  @override
  String get ready => 'Ready';

  @override
  String get flightModeChannel => 'Flight Mode Channel';

  @override
  String get otherChannelSwitchOptions => 'Other Channel Switch Options';

  @override
  String get trajectoryLineColor => 'Trajectory Line Color';

  @override
  String get trajectoryLineWidth => 'Trajectory Line Width';

  @override
  String get l1ControlTurnControl => 'L1 Control - Turn Control';

  @override
  String get maxClimb => 'Max Climb (m/s)';

  @override
  String get minDescent => 'Min Descent (m/s)';

  @override
  String get maxDescent => 'Max Descent (m/s)';

  @override
  String get pitchSuppression => 'Pitch Suppression';

  @override
  String get pTo => 'P To';

  @override
  String get rollPitchSensitivity => 'Roll/Pitch Sensitivity';

  @override
  String get rollPitchSensitivityDescription =>
      'Slide right if vehicle responds slowly, slide left if too responsive.';

  @override
  String get climbSensitivityDescription =>
      'Slide right for more aggressive climb, slide left for gentler climb.';

  @override
  String get throttle0To100 => 'Throttle 0-100%';

  @override
  String get unknownDevice => 'Unknown Device';

  @override
  String get standardSerial => 'Standard Serial';

  @override
  String get standardSerialPort => 'Communication Port';

  @override
  String get mayBeOccupied => 'May be occupied';

  @override
  String get noUsbDevicesFound => 'No USB devices found';

  @override
  String get cannotAccessPort => 'Cannot access serial port';

  @override
  String get refreshDeviceListFailed =>
      'Failed to refresh serial port device list';

  @override
  String get pleaseSelectUsbDevice => 'Please select a USB device first';

  @override
  String get usbSerialConnectionSuccess => 'USB serial connection successful';

  @override
  String get usbSerialConnectionFailed => 'USB serial connection failed';

  @override
  String get selectFirmwareDirectory => 'Select Firmware Directory';

  @override
  String get firmwareFileNotFound => 'Firmware file not found';

  @override
  String get firmwareFileOrSubdirectoryNotFound =>
      'No firmware files or subdirectories available in this directory';

  @override
  String get fileNameColumn => 'File Name';

  @override
  String get sizeColumn => 'Size';

  @override
  String get dateColumn => 'Date';

  @override
  String get missionUploadSuccess => 'Mission upload successful';

  @override
  String missionDownloadComplete(int count) {
    return 'Loaded $count waypoints';
  }

  @override
  String get syncHomeToFcAfterUpload => 'Sync HOME';

  @override
  String get syncHomeToFcAfterUploadTooltip =>
      'After a successful upload, send MAV_CMD_DO_SET_HOME so the vehicle HOME/RTL reference matches mission item 0. Some firmware may reject this without GPS lock.';

  @override
  String get getLocationTimeout => 'Get Location Timeout';

  @override
  String get editHomePoint => 'Edit HOME Point';

  @override
  String get centerDisplay => 'Center Display';

  @override
  String get setHomeToMyLocation => 'Set to my location';

  @override
  String get relativeWaypointTitle => 'Relative waypoint';

  @override
  String get relativeWaypointReferenceLabel => 'Reference point';

  @override
  String get relativeWaypointRefHome => 'HOME';

  @override
  String get relativeWaypointRefSelected => 'Selected waypoint';

  @override
  String get relativeWaypointRefLast => 'Last waypoint';

  @override
  String get relativeWaypointBearingLabel => 'Bearing (true north, °)';

  @override
  String get relativeWaypointDistanceLabel => 'Distance (m)';

  @override
  String get relativeWaypointTrueNorthHint =>
      '0° = north, 90° = east. Uses true north, not magnetic declination.';

  @override
  String get relativeWaypointInvalidDistance =>
      'Enter a distance greater than 0';

  @override
  String get relativeWaypointInvalidBearing =>
      'Enter a valid bearing (degrees)';

  @override
  String get relativeWaypointAddTooltip =>
      'Add waypoint by bearing and distance';

  @override
  String get waypointInsertAbove => 'Insert waypoint above';

  @override
  String get waypointInsertBelow => 'Insert waypoint below';

  @override
  String get missionSelectAll => 'Select all';

  @override
  String get missionClearSelection => 'Clear selection';

  @override
  String get missionRotateAroundWaypoint => 'Rotate around waypoint';

  @override
  String get missionPivotWaypoint => 'Pivot (rotation center)';

  @override
  String get missionRotationAngle => 'Angle (°, clockwise)';

  @override
  String get missionRotationTrueNorthHint =>
      'Rotation is in the map plane; clockwise from above.';

  @override
  String get missionNoWaypointsSelected => 'No waypoints selected';

  @override
  String get missionInvalidRotationAngle => 'Enter a valid angle (degrees)';

  @override
  String get missionRotateBaselineTitle => 'Route rotation';

  @override
  String get missionRotatePoint1Label => 'Point 1';

  @override
  String get missionRotatePoint2Label => 'Point 2';

  @override
  String get missionRotateNorthAngleLabel => 'Angle from north (°, clockwise)';

  @override
  String get missionRotateNorthAngleHint =>
      '0° = north, 90° = east. True north, clockwise.';

  @override
  String get missionRotateAction => 'Rotate';

  @override
  String get missionRotateBaselineTooFewPoints =>
      'At least two baseline points (HOME or mission items) are required.';

  @override
  String get missionRotateSamePoints =>
      'Point 1 and point 2 cannot be the same location.';

  @override
  String get missionRotatePivotNotSelected =>
      'Select waypoints that include point 1 (or use HOME as point 1).';

  @override
  String get missionTranslateTitle => 'Route translation';

  @override
  String get missionTranslateReferenceLabel => 'Reference point';

  @override
  String get missionTranslateModeLabel => 'Translation mode';

  @override
  String get missionTranslateModePrecise => 'Precise move';

  @override
  String get missionTranslateAngleLabel => 'Angle (°, clockwise from north)';

  @override
  String get missionTranslateDistanceLabel => 'Relative distance (m)';

  @override
  String get missionTranslateHint =>
      'Displacement is defined from the reference point: same bearing and distance applied as a uniform shift to selected waypoints.';

  @override
  String get missionTranslateAction => 'Translate';

  @override
  String get missionTranslateInvalidAngle => 'Enter a valid angle (degrees)';

  @override
  String get missionTranslateInvalidDistance =>
      'Enter a distance greater than 0 (meters)';

  @override
  String get missionTranslateModeCoordinate => 'Specify latitude & longitude';

  @override
  String get missionTranslateCoordFormatToggleTooltip =>
      'Switch between decimal degrees and DMS';

  @override
  String get missionTranslateInvalidLon =>
      'Enter a valid longitude (-180 to 180)';

  @override
  String get missionTranslateInvalidLat => 'Enter a valid latitude (-90 to 90)';

  @override
  String get missionTranslateInvalidDms =>
      'Enter valid degrees, minutes, and seconds';

  @override
  String get missionAdvancedSettings => 'Advanced';

  @override
  String get missionAdvancedSettingsTitle => 'Advanced settings';

  @override
  String get missionAdvancedTurnMode => 'Turn mode';

  @override
  String get missionAdvancedClimbMode => 'Climb mode';

  @override
  String get missionAdvancedClosedRoute => 'Closed route';

  @override
  String get missionAdvancedLoopBehavior => 'Loop';

  @override
  String get missionAdvancedLoopRepeatCount => 'Loop count';

  @override
  String get missionAdvancedFinishAction => 'After mission';

  @override
  String get missionAdvancedReturnPoint => 'Return point';

  @override
  String get missionAdvancedStartPoint => 'Start point';

  @override
  String get missionAdvancedUploadNotAppliedHint =>
      'Settings are saved with the mission. Closed route, loops, and finish actions are written into the uploaded mission; turn/climb behavior may still depend on firmware.';

  @override
  String get missionAdvancedInfiniteLoopRtlWarning =>
      'Infinite repeat with \"Return to home\" as the end action may be unexpected. Continue?';

  @override
  String get missionAdvancedClosedRouteFewPointsHint =>
      'Few waypoints: a closed route may have limited effect.';

  @override
  String get missionTurnModeStopTurning => 'Stop turning';

  @override
  String get missionTurnModeFixedPointTurn => 'Fixed-point turn';

  @override
  String get missionTurnModeCoordinated => 'Coordinated turn';

  @override
  String get missionTurnModeAdaptiveCoordinated => 'Adaptive coordinated turn';

  @override
  String get missionTurnModeNoTurn => 'No turn';

  @override
  String get missionClimbModeCoordinated => 'Coordinated climb';

  @override
  String get missionClimbModeSegmented => 'Fixed-point climb';

  @override
  String get missionLoopNone => 'No loop';

  @override
  String get missionLoopFinite => 'Repeat N times';

  @override
  String get missionLoopInfinite => 'Repeat until stopped';

  @override
  String get missionFinishNone => 'None';

  @override
  String get missionFinishRtl => 'Return to home';

  @override
  String get missionFinishLoiter => 'Loiter';

  @override
  String get missionFinishLand => 'Land';

  @override
  String get missionRefTakeoff => 'Takeoff point';

  @override
  String get missionRefHome => 'HOME';

  @override
  String get missionRefCustom => 'Custom';

  @override
  String get missionStartTakeoff => 'Takeoff point';

  @override
  String get missionStartNearest => 'Nearest to first waypoint';

  @override
  String get missionStartCustom => 'Custom';

  @override
  String get missionClosedYes => 'Yes';

  @override
  String get missionClosedNo => 'No';

  @override
  String get altitudeMeters => 'Altitude (m)';

  @override
  String get noWaypoints =>
      'No waypoints\nClick on the map or the \"Add Waypoint\" button to add';

  @override
  String get loiterTurns => 'Loiter Turns';

  @override
  String get loiterTime => 'Loiter Time';

  @override
  String get loiterToAlt => 'Loiter to Alt';

  @override
  String get splineWaypoint => 'Spline Waypoint';

  @override
  String get vtolTakeoff => 'VTOL Takeoff';

  @override
  String get vtolLand => 'VTOL Land';

  @override
  String get jump => 'Jump';

  @override
  String get changeSpeed => 'Change Speed';

  @override
  String get missionDoChangeSpeedNoGeoSubtitle =>
      'No lat/lon — speed command only (not a waypoint)';

  @override
  String get setServo => 'Set Servo';

  @override
  String get digicamControl => 'Camera Control';

  @override
  String get imageStartCapture => 'Start Capture';

  @override
  String get imageStopCapture => 'Stop Capture';

  @override
  String get videoStartCapture => 'Start Recording';

  @override
  String get videoStopCapture => 'Stop Recording';

  @override
  String get testUpload => 'Test Upload';

  @override
  String get testUploadDescription =>
      'This will test upload 1 waypoint (including HOME point, 2 mission items total).\n\nTest location: Yangcheng Lake (31.4°N, 120.7°E)\nTest mode features:\n• No timeout limit, will wait for flight controller response indefinitely\n• Used for debugging MISSION_COUNT response issues\n\nContinue?';

  @override
  String get missionEmptyCannotUpload => 'Mission is empty, cannot upload';

  @override
  String get missionValidationFailed => 'Mission validation failed';

  @override
  String get showDialogError =>
      'Error occurred while showing confirmation dialog, please retry';

  @override
  String get fcUninitialized => 'Flight Controller Uninitialized';

  @override
  String get fcUninitializedDescription =>
      'The flight controller is currently in an uninitialized state (MAV_STATE_UNINIT), usually caused by PreArm check failures.\n\nThe flight controller may reject mission upload (return MISSION_ACK type=15).\n\nRecommendations:\n• Check and complete accelerometer calibration\n• Check and complete compass calibration (ensure compass is healthy)\n• Wait for GPS fix\n• Check other PreArm check items\n\nStill attempt to upload?';

  @override
  String uploadMissionError(String error) {
    return 'Error occurred while uploading mission: $error';
  }

  @override
  String get needAtLeast3Points =>
      'At least 3 points are required to form an area';

  @override
  String areaDrawingComplete(int count) {
    return 'Area drawing complete, $count points total';
  }

  @override
  String get clickMapToDrawArea =>
      'Tap the map to add corners (at least 3), then tap the Area button in the bottom bar to generate waypoints';

  @override
  String get pleaseDrawAreaFirst => 'Please draw an area first';

  @override
  String generatedWaypoints(int count) {
    return 'Generated $count waypoints';
  }

  @override
  String get missionEmptyCannotSave => 'Mission is empty, cannot save';

  @override
  String get missionSaveSuccess => 'Mission saved successfully';

  @override
  String get missionSaveFailed => 'Mission save failed';

  @override
  String get missionLoadSuccess => 'Mission loaded successfully';

  @override
  String get missionLoadFailed => 'Mission load failed or cancelled';

  @override
  String get enterValidLatLon => 'Please enter valid latitude and longitude';

  @override
  String get latitudeRangeError => 'Latitude must be between -90 and 90';

  @override
  String get longitudeRangeError => 'Longitude must be between -180 and 180';

  @override
  String parametersLoaded(int count) {
    return 'Loaded $count parameters';
  }

  @override
  String get notConnectedCannotRefresh =>
      'Not connected to flight controller, cannot refresh parameters';

  @override
  String get exitApp => 'Exit App';

  @override
  String get exitConfirmDialogTitle => 'Exit Confirmation';

  @override
  String get confirmExitApp => 'Are you sure you want to exit the app?';

  @override
  String get exit => 'Exit';

  @override
  String get armed => 'Armed';

  @override
  String get disarmed => 'Disarmed';

  @override
  String get readyToArm => 'Ready to arm';

  @override
  String get notReadyToArm => 'Not Ready to Arm';

  @override
  String get mapFollowModeEnabled => 'Map follow mode enabled';

  @override
  String get mapFollowModeDisabled => 'Map follow mode disabled';

  @override
  String get locatedToAircraft => 'Located to aircraft position';

  @override
  String get locatedToPhone => 'Located to phone position';

  @override
  String get locatedToDefault => 'Located to default position (Yangcheng Lake)';

  @override
  String get locationPermissionDenied => 'Location Permission Denied';

  @override
  String get satelliteMap => 'Satellite Map';

  @override
  String get tianditu => 'Tianditu';

  @override
  String get googleMap => 'Google Map';

  @override
  String get gaodeMap => 'Gaode Map';

  @override
  String switchedTo(String layerName) {
    return 'Switched to: $layerName';
  }

  @override
  String get communicationNotConnected => 'Communication Not Connected';

  @override
  String get lockCommandSent =>
      'Lock command sent\nWaiting for flight controller confirmation...';

  @override
  String get lockCommandFailed =>
      'Failed to send lock command: connection not established or send error';

  @override
  String get forceLockCommandSent =>
      'Force disarm command sent\nWaiting for flight controller confirmation...';

  @override
  String get unlockCommandSent =>
      'Unlock command sent\nWaiting for flight controller confirmation...';

  @override
  String get unlockCommandFailed =>
      'Failed to send unlock command: connection not established or send error';

  @override
  String get forceUnlockCommandSent =>
      'Force arm command sent\nWaiting for flight controller confirmation...';

  @override
  String get notConnectedCannotMove =>
      'Not connected to flight controller, cannot move';

  @override
  String get protocolNotSupportedMove =>
      'Current protocol does not support move function (MAVLink only)';

  @override
  String get guidedModeOptions => 'Guided Mode Options';

  @override
  String get selectAction => 'Select Action:';

  @override
  String get moveToHere => 'Move to Here';

  @override
  String get pauseResume => 'Pause/Resume';

  @override
  String get orbitFlight => 'Orbit Flight';

  @override
  String get aircraftNotArmed => 'Aircraft not armed, please arm first';

  @override
  String get cannotGetAircraftPosition =>
      'Cannot get aircraft current position';

  @override
  String targetTooFar(String distance) {
    return 'Target position is ${distance}km away from aircraft, exceeds 5km limit\nPlease select a position within 5km of the aircraft';
  }

  @override
  String targetPosition(String lat, String lon) {
    return 'Target Position: $lat, $lon';
  }

  @override
  String distance(String distanceM, String distanceKm) {
    return 'Distance: ${distanceM}m (${distanceKm}km)';
  }

  @override
  String get enterTargetAltitude =>
      'Please enter target altitude (meters, relative to takeoff point):';

  @override
  String get altitudeExample => 'e.g.: 50';

  @override
  String get altitudeMustBePositive => 'Altitude must be greater than 0';

  @override
  String get setGuidedModeFailed => 'Failed to set GUIDED mode';

  @override
  String moveCommandSent(String lat, String lon, String alt, String dist) {
    return 'Move command sent\nPosition: $lat, $lon\nAltitude: ${alt}m\nDistance: ${dist}m';
  }

  @override
  String get moveCommandFailed => 'Failed to send move command';

  @override
  String moveFailed(String error) {
    return 'Move failed: $error';
  }

  @override
  String get rtlCommandSent => 'RTL command sent';

  @override
  String get rtlCommandFailed => 'RTL command send failed';

  @override
  String rtlFailed(String error) {
    return 'RTL failed: $error';
  }

  @override
  String get landCommandSent => 'Land command sent';

  @override
  String get landCommandFailed => 'Land command send failed';

  @override
  String landFailed(String error) {
    return 'Land failed: $error';
  }

  @override
  String get enterTakeoffAltitude =>
      'Please enter target altitude (meters, relative to takeoff point):';

  @override
  String takeoffCommandSent(String alt) {
    return 'Takeoff command sent\nTarget altitude: ${alt}m';
  }

  @override
  String get takeoffCommandFailed => 'Takeoff command send failed';

  @override
  String takeoffFailed(String error) {
    return 'Takeoff failed: $error';
  }

  @override
  String get pause => 'Pause';

  @override
  String get resume => 'Resume';

  @override
  String pauseCommandSent(String action) {
    return '$action command sent';
  }

  @override
  String pauseCommandFailed(String action) {
    return '$action command send failed';
  }

  @override
  String pauseFailed(String action, String error) {
    return '$action failed: $error';
  }

  @override
  String centerPosition(String lat, String lon) {
    return 'Center Position: $lat, $lon';
  }

  @override
  String get enterOrbitRadius => 'Please enter orbit radius (meters):';

  @override
  String get radiusExample => 'e.g.: 50';

  @override
  String get radiusMustBePositive => 'Radius must be greater than 0';

  @override
  String orbitCommandSent(String lat, String lon, String radius) {
    return 'Orbit command sent\nCenter: $lat, $lon\nRadius: ${radius}m';
  }

  @override
  String get orbitCommandFailed => 'Orbit command send failed';

  @override
  String orbitFailed(String error) {
    return 'Orbit failed: $error';
  }

  @override
  String flightModeSwitchCommandSent(String mode) {
    return 'Flight mode switch command sent: $mode\nWaiting for flight controller confirmation...';
  }

  @override
  String get flightModeSwitchCommandFailed =>
      'Failed to send flight mode switch command: connection not established or send error';

  @override
  String get djiO3O4 => 'DJI O3\\O4';

  @override
  String get snailVideoTransmitter => 'Snail Video Transmitter';

  @override
  String get analogVideoTransmitter => 'Analog Video';

  @override
  String get analogVtxControlTitle => 'Analog VTX Control';

  @override
  String get analogVtxControlPort => 'VTX Control Serial Port';

  @override
  String get analogVtxNotSupported =>
      'VTX parameters are not supported on this firmware';

  @override
  String get analogVtxFrequency => 'Frequency (MHz)';

  @override
  String analogVtxSerialConflict(int port, String protocol) {
    return 'Serial port $port is in use ($protocol). Choose another VTX port.';
  }

  @override
  String get siyiReceiver => 'SIYI';

  @override
  String get confirmSetVideoTransmissionParameters =>
      'Confirm Set Video Transmission Parameters';

  @override
  String videoTransmissionType(String type) {
    return 'Video Transmission Type: $type';
  }

  @override
  String get confirmApplySettings =>
      'Are you sure you want to apply these settings?';

  @override
  String get notConnectedCannotSetVideoTransmission =>
      'Not connected to flight controller, cannot set video transmission parameters';

  @override
  String videoTransmissionParametersSet(String type, int port) {
    return 'Video transmission parameters set: $type, Port $port';
  }

  @override
  String get notConnectedCannotSetTelemetryPort =>
      'Not connected to flight controller, cannot set telemetry port parameters';

  @override
  String telemetryPortParametersSet(int port) {
    return 'Telemetry port parameters set: Port $port';
  }

  @override
  String setRssiParametersFailed(String error) {
    return 'Failed to set RSSI parameters: $error';
  }

  @override
  String get notConnectedCannotSetReceiverParameters =>
      'Not connected to flight controller, cannot set receiver parameters';

  @override
  String receiverParametersSet(String type, int port, String telemetryPort) {
    return 'Receiver parameters set: $type, Port $port$telemetryPort\nPlease disconnect USB, power cycle the flight controller for RSSI configuration to take effect';
  }

  @override
  String get loadingParameters => 'Loading parameters...';

  @override
  String get noParameterData =>
      'No parameter data\nPlease load parameters first';

  @override
  String serialPortProtocolSet(int portNum, String protocol) {
    return 'Serial port $portNum protocol set to $protocol';
  }

  @override
  String serialPortOptions(int portNum) {
    return 'Serial port $portNum options';
  }

  @override
  String serialPortOptionsUpdated(int portNum) {
    return 'Serial port $portNum options updated';
  }

  @override
  String get helicopterSettings => 'Helicopter Settings';

  @override
  String get roverSettings => 'Rover Settings';

  @override
  String get roverSettingsInMainMenu =>
      'Rover/boat tuning is under Flight Control Settings → Quick Settings → Rover/Boat tab.';

  @override
  String get roverSteeringGuideFooter =>
      'Matches ArduPilot `AP_MotorsUGV::frame_type`: `FRAME_TYPE` is only 0=default/undefined, 1=Omni3, 2=OmniX, 3=OmniPlus, 4=Omni3Mecanum. Ackermann / skid steer are not types 4 or 5 — keep 0 and set `SERVOn_FUNCTION` (e.g. GroundSteering, Throttle) under Outputs.';

  @override
  String get roverSteeringHint0 =>
      'Default / undefined (0): non-omni layouts (Ackermann, skid steering, etc.). Configure servo/motor functions on Outputs.';

  @override
  String get roverSteeringHint1 =>
      'Omni3 (1): three-wheel omnidirectional layout; tight turns, spin in place.';

  @override
  String get roverSteeringHint2 =>
      'OmniX (2): four mecanum wheels in X-style roller orientation; strafe and rotate.';

  @override
  String get roverSteeringHint3 =>
      'OmniPlus (3): four mecanum wheels in Plus-style roller orientation vs OmniX.';

  @override
  String get roverSteeringHint4 =>
      'Omni3Mecanum (4): three-wheel mecanum-style omni; wire motors per ArduPilot Rover docs.';

  @override
  String get roverFrameTypeList0 => 'Default / undefined (0)';

  @override
  String get roverFrameTypeList1 => 'Omni3 (1)';

  @override
  String get roverFrameTypeList2 => 'OmniX (2)';

  @override
  String get roverFrameTypeList3 => 'OmniPlus (3)';

  @override
  String get roverFrameTypeList4 => 'Omni3Mecanum (4)';

  @override
  String get osdNoteRoverFirmware =>
      'Rover/Boat (ArduRover) uses the same ArduPilot OSD parameter namespace as other AP vehicles. Mission Planner does not ship a separate Rover-only OSD resource pack — which items appear depends on your OSD hardware and firmware build.';

  @override
  String get helicopterSettingsInMainMenu =>
      'Helicopter-specific settings can be found in the \"Helicopter Settings\" menu in the main settings interface';

  @override
  String get hdVideoTransmissionType => 'HD Video Transmission Type';

  @override
  String get videoTransmissionPortSettings =>
      'Video Transmission Port Settings';

  @override
  String portNumber(int port) {
    return 'Port $port';
  }

  @override
  String get receiverType => 'Receiver Type';

  @override
  String get receiverPort => 'Receiver Port';

  @override
  String get telemetryPort => 'Telemetry Port';

  @override
  String get noneOption => 'None';

  @override
  String get takeoffAltitude => 'Takeoff Altitude';

  @override
  String get takeoffDistance => 'Takeoff Distance';

  @override
  String get takeoffLevelAltitude => 'Takeoff Level Altitude';

  @override
  String get takeoffLevelPitch => 'Takeoff Level Pitch';

  @override
  String get meters => 'm';

  @override
  String get degrees => '°';

  @override
  String get takeoffAltitudeDescription => 'Target altitude when auto takeoff';

  @override
  String get takeoffDistanceDescription =>
      'Target distance for takeoff roll in fixed-wing mode';

  @override
  String get takeoffLevelAltitudeDescription =>
      'Target altitude for level flight after takeoff in fixed-wing mode';

  @override
  String get takeoffLevelPitchDescription =>
      'Pitch angle for level flight after takeoff in fixed-wing mode';

  @override
  String get confirmSetReceiverParameters => 'Confirm Set Receiver Parameters';

  @override
  String receiverClearOtherRcinPortsHint(String ports) {
    return 'Serial RCIN ports will be cleared: $ports';
  }

  @override
  String receiverTypeLabel(String type) {
    return 'Receiver Type: $type';
  }

  @override
  String receiverPortLabel(int port) {
    return 'Receiver Port: $port';
  }

  @override
  String telemetryPortLabel(int port) {
    return 'Telemetry Port: $port';
  }

  @override
  String get vistaSkyEnd => 'DJI Vista Sky End';

  @override
  String get takeoffMinAcceleration => 'Takeoff Min Acceleration';

  @override
  String get rtlAltitude => 'RTL Altitude';

  @override
  String get rtlAltitudeReference => 'RTL Altitude Reference';

  @override
  String get finalLoiterAltitude => 'Final loiter altitude:';

  @override
  String get takeoffMinAccelerationDescription =>
      'Minimum acceleration required for takeoff in fixed-wing mode';

  @override
  String get rtlAltitudeDescription =>
      'Target altitude in RTL mode (Fixed-wing: 0-1000m, default 100m)';

  @override
  String get rtlAltitudeReferenceDescription =>
      'RTL altitude reference: 0=Relative to HOME, 1=Relative to terrain (Fixed-wing only)';

  @override
  String get finalLoiterAltitudeDescription =>
      'Final loiter altitude (Fixed-wing: 0-1000m, 0 means direct landing, default 0)';

  @override
  String get cmPerS2 => 'cm/s²';

  @override
  String get takeoffMaxThrottle => 'Takeoff Max Throttle';

  @override
  String get takeoffMaxThrottleDescription =>
      'Maximum throttle percentage allowed during auto takeoff';

  @override
  String get rtlLoiterTime => 'RTL Loiter Time';

  @override
  String get rtlLoiterTimeDescription =>
      'Loiter time above HOME after RTL (Fixed-wing: 0-3600s, default 0)';

  @override
  String get autoLand => 'Auto Land';

  @override
  String get autoLandDescription =>
      'Automatically start landing sequence (Fixed-wing: 0=Disabled, 1=Enabled, 2=Enabled only when DO_LAND_START mission item exists)';

  @override
  String get descentSpeedDescription =>
      'Final descent speed (Fixed-wing: 0.5-5 m/s, default 2 m/s)';

  @override
  String get rtlLoiterRadius => 'RTL Loiter Radius';

  @override
  String get rtlLoiterRadiusDescription =>
      'Loiter radius after reaching RTL point (Multirotor)';

  @override
  String get loiterRadius => 'Loiter Radius';

  @override
  String get loiterRadiusDescription =>
      'Loiter radius (Fixed-wing unit: meters, Multirotor unit: centimeters)';

  @override
  String get navL1Period => 'Navigation L1 Period';

  @override
  String get navL1PeriodDescription =>
      'Period of L1 navigation controller in fixed-wing mode';

  @override
  String get centimeters => 'cm';

  @override
  String get metersPerSecond => 'm/s';

  @override
  String get metersOrCentimeters => 'm/cm';

  @override
  String get degreesPerSecond => '°/s';

  @override
  String get percent => '%';

  @override
  String get secondsUnit => 's';

  @override
  String get milliseconds => 'ms';

  @override
  String get inputValue => 'Input Value';

  @override
  String get maxTiltAngle => 'Max Tilt Angle';

  @override
  String get maxTiltAngleDescription =>
      'Maximum tilt angle of tiltrotor motors, ensuring it does not exceed safe angle during transition';

  @override
  String get tiltRateUp => 'Tilt Rate Up';

  @override
  String get tiltRateUpDescription => 'Upward tilt rate of tiltrotor motors';

  @override
  String get tiltRateDown => 'Tilt Rate Down';

  @override
  String get tiltRateDownDescription =>
      'Downward tilt rate of tiltrotor motors';

  @override
  String get tiltMask => 'Tilt Motor Mask';

  @override
  String get tiltMaskDescription =>
      'For tiltrotor aircraft, specifies which motors have tilt capability. Bit mask: 1=motor1, 2=motor2, 4=motor3, 8=motor4, etc.';

  @override
  String get tiltType => 'Tiltrotor Type';

  @override
  String get tiltTypeDescription =>
      'Tiltrotor type (effective when Q_TILT_MASK is non-zero): 0=Continuous, 1=Binary, 2=Vectored yaw, 3=Bicopter';

  @override
  String get tiltYawAngle => 'Tilt Yaw Angle';

  @override
  String get tiltYawAngleDescription =>
      'Tilt angle at minimum tilt servo output in VTOL mode. Use with Q_TILT_TYPE=2 for vectored yaw; also limits bicopter tilt (Q_TILT_TYPE=3) forward range in VTOL.';

  @override
  String get transitionTime => 'Transition Time';

  @override
  String get transitionTimeDescription =>
      'Time required to transition from fixed-wing mode to rotor mode (or vice versa)';

  @override
  String get backTransitionTime => 'Back Transition Time';

  @override
  String get backTransitionTimeDescription =>
      'Time required to transition back from rotor mode to fixed-wing mode';

  @override
  String get transitionMaxPitch => 'Transition Max Pitch';

  @override
  String get transitionMaxPitchDescription =>
      'Maximum pitch angle limit during transition';

  @override
  String get transitionDeceleration => 'Transition Deceleration';

  @override
  String get transitionDecelerationDescription =>
      'Deceleration during transition';

  @override
  String get multirotorModeSpeed => 'Multirotor Mode Speed';

  @override
  String get multirotorModeSpeedDescription =>
      'Maximum airspeed when transitioning from fixed-wing mode to multirotor mode';

  @override
  String get fixedWingModeSpeed => 'Fixed Wing Mode Speed';

  @override
  String get fixedWingModeSpeedDescription =>
      'Minimum airspeed when transitioning from multirotor mode to fixed-wing mode';

  @override
  String get fixedWingModeMinAltitude => 'Fixed Wing Mode Min Altitude';

  @override
  String get fixedWingModeMinAltitudeDescription =>
      'Minimum altitude when transitioning from multirotor mode to fixed-wing mode';

  @override
  String get verticalForwardAltitude => 'Vertical Forward Altitude';

  @override
  String get verticalForwardAltitudeDescription =>
      'Altitude in vertical forward flight mode';

  @override
  String get verticalForwardGain => 'Vertical Forward Gain';

  @override
  String get verticalForwardGainDescription =>
      'Gain coefficient for vertical forward flight mode';

  @override
  String get assistAngle => 'Assist Angle';

  @override
  String get assistAngleDescription =>
      'Maximum pitch angle to enable multirotor assist in fixed-wing mode, assist is enabled when exceeding this angle';

  @override
  String get assistSpeed => 'Assist Speed';

  @override
  String get assistSpeedDescription =>
      'Minimum airspeed threshold to enable VTOL motor assist in fixed-wing mode';

  @override
  String get assistAltitude => 'Assist Altitude';

  @override
  String get assistAltitudeDescription =>
      'Altitude threshold to enable multirotor assist';

  @override
  String get assistDelay => 'Assist Delay';

  @override
  String get assistDelayDescription =>
      'Delay time before enabling multirotor assist';

  @override
  String get landSpeed => 'Land Speed';

  @override
  String get landSpeedDescription =>
      'Descent speed during vertical landing in VTOL mode';

  @override
  String get finalLandSpeed => 'Final Land Speed';

  @override
  String get finalLandSpeedDescription =>
      'Final descent speed when approaching ground in VTOL mode';

  @override
  String get finalLandAltitude => 'Final Land Altitude';

  @override
  String get finalLandAltitudeDescription =>
      'Altitude at which final landing phase begins';

  @override
  String get landAngle => 'Land Angle';

  @override
  String get landAngleDescription =>
      'Maximum pitch angle during landing in VTOL mode';

  @override
  String get landAltitudeChangeRate => 'Land Altitude Change Rate';

  @override
  String get landAltitudeChangeRateDescription =>
      'Altitude change rate during landing';

  @override
  String get landIceCut => 'Land ICE Cut';

  @override
  String get landIceCutDescription =>
      'Whether to cut ICE (internal combustion engine) during landing';

  @override
  String get idleAfterArm => 'Idle After Arm';

  @override
  String get idleAfterArmDescription =>
      'MOT_SPIN_ARM / Q_M_SPIN_ARM matches Mission Planner: normalized 0–1 on full throttle span (10% → 0.1, never 10). If the FC shows ~10/15 scale, divide by 100 elsewhere or fix here before save.';

  @override
  String get motorMinSpeed => 'Motor Min Speed';

  @override
  String get motorMinSpeedDescription =>
      'MOT_SPIN_MIN / Q_M_SPIN_MIN: 0–1 scale (15% → 0.15). Avoid whole-number percent mistakes.';

  @override
  String get motorMaxSpeed => 'Motor Max Speed';

  @override
  String get motorMaxSpeedDescription =>
      'MOT_SPIN_MAX / Q_M_SPIN_MAX: 0–1 scale (95% → 0.95). Avoid whole-number entries.';

  @override
  String get hoverThrottle => 'Hover Throttle';

  @override
  String get hoverThrottleDescription =>
      'MOT_THST_HOVER / Q_M_THST_HOVER (0-1).';

  @override
  String get hoverLearnTime => 'Hover throttle learning';

  @override
  String get hoverLearnTimeDescription =>
      '0=Disabled, 1=Learn in flight (not saved), 2=Learn and save to Q_M_THST_HOVER';

  @override
  String get motorMinPwm => 'Motor Min PWM';

  @override
  String get motorMinPwmDescription =>
      'Minimum PWM value for motor (typically 1000)';

  @override
  String get motorMaxPwm => 'Motor Max PWM';

  @override
  String get motorMaxPwmDescription =>
      'Maximum PWM value for motor (typically 2000)';

  @override
  String get throttleCurveExpo => 'Throttle Curve';

  @override
  String get throttleCurveExpoDescription =>
      'Throttle curve exponent (0-1), affects mid-range throttle sensitivity';

  @override
  String get yawHeadroom => 'Yaw Headroom';

  @override
  String get yawHeadroomDescription =>
      'Yaw control headroom (deg/s) for sufficient yaw authority';

  @override
  String get rollRateMax => 'Roll Rate Max';

  @override
  String get rollRateMaxDescription => 'Maximum roll rate (deg/s)';

  @override
  String get pitchRateMax => 'Pitch Rate Max';

  @override
  String get pitchRateMaxDescription => 'Maximum pitch rate (deg/s)';

  @override
  String get yawRateMax => 'Yaw Rate Max';

  @override
  String get yawRateMaxDescription => 'Maximum yaw rate (deg/s)';

  @override
  String get motorPwmType => 'Motor PWM Type';

  @override
  String get motorPwmTypeDescription =>
      'Motor PWM signal type (e.g., DSHOT, PWM, etc.)';

  @override
  String get multirotorModeMaxAngle => 'Multirotor Mode Max Angle';

  @override
  String get multirotorModeMaxAngleDescription =>
      'Maximum tilt angle in multirotor mode (value×100=actual angle)';

  @override
  String get multirotorModeMaxPitch => 'Multirotor Mode Max Pitch';

  @override
  String get multirotorModeMaxPitchDescription =>
      'Maximum pitch angle in multirotor mode';

  @override
  String get multirotorModeAngle => 'Multirotor Mode Angle';

  @override
  String get multirotorModeAngleDescription =>
      'Maximum pitch angle when transitioning from fixed-wing mode to multirotor mode';

  @override
  String get loiterSpeedDescription =>
      'Horizontal movement speed during hover in VTOL mode';

  @override
  String get loiterRadiusVtol => 'Loiter Radius';

  @override
  String get loiterRadiusVtolDescription =>
      'Loiter radius during hover in VTOL mode';

  @override
  String get loiterMaxAcceleration => 'Loiter Max Acceleration';

  @override
  String get loiterMaxAccelerationDescription =>
      'Maximum acceleration in loiter mode';

  @override
  String get loiterMaxAngle => 'Loiter Max Angle';

  @override
  String get loiterMaxAngleDescription => 'Maximum tilt angle in loiter mode';

  @override
  String get loiterBrakeAcceleration => 'Loiter Brake Acceleration';

  @override
  String get loiterBrakeAccelerationDescription =>
      'Acceleration during loiter braking';

  @override
  String get loiterBrakeDelay => 'Loiter Brake Delay';

  @override
  String get loiterBrakeDelayDescription => 'Delay time before loiter braking';

  @override
  String get loiterBrakeJerk => 'Loiter Brake Jerk';

  @override
  String get loiterBrakeJerkDescription => 'Jerk during loiter braking';

  @override
  String get loiterMinAltitude => 'Loiter Min Altitude';

  @override
  String get loiterMinAltitudeDescription => 'Minimum altitude in loiter mode';

  @override
  String get loiterMaxAltitude => 'Loiter Max Altitude';

  @override
  String get loiterMaxAltitudeDescription =>
      'Maximum allowed hover altitude in VTOL mode';

  @override
  String get rtlAltitudeVtol => 'RTL Altitude';

  @override
  String get rtlAltitudeVtolDescription =>
      'Safe altitude to climb to during RTL in VTOL mode';

  @override
  String get rtlMinAltitude => 'RTL Min Altitude';

  @override
  String get rtlMinAltitudeDescription => 'Minimum altitude limit in RTL mode';

  @override
  String get rtlSpeed => 'RTL Speed';

  @override
  String get rtlSpeedDescription => 'Target airspeed in RTL mode';

  @override
  String get rtlMode => 'RTL Mode';

  @override
  String get rtlModeDescription =>
      'Q_RTL_MODE (ArduPilot): 0=Disabled, 1=Enabled (switch to QRTL within RTL_RADIUS), 2=VTOL approach, 3=QRTL Always';

  @override
  String get maxVerticalVelocity => 'Max Vertical Velocity';

  @override
  String get maxVerticalVelocityDescription =>
      'Maximum allowed climb/descent speed in VTOL mode';

  @override
  String get maxZAxisAcceleration => 'Max Z-Axis Acceleration';

  @override
  String get maxZAxisAccelerationDescription =>
      'Maximum allowed vertical acceleration in VTOL mode';

  @override
  String get waypointSpeedDescription =>
      'Horizontal movement speed in waypoint navigation mode';

  @override
  String get waypointSpeedUp => 'Waypoint Speed Up';

  @override
  String get waypointSpeedUpDescription =>
      'Climb speed in waypoint navigation mode';

  @override
  String get waypointSpeedDown => 'Waypoint Speed Down';

  @override
  String get waypointSpeedDownDescription =>
      'Descent speed in waypoint navigation mode';

  @override
  String get waypointRadius => 'Waypoint Radius';

  @override
  String get waypointRadiusDescription =>
      'Radius to reach waypoint in waypoint navigation (different from loiter radius)';

  @override
  String get waypointAcceleration => 'Waypoint Acceleration';

  @override
  String get waypointAccelerationDescription =>
      'Horizontal acceleration in waypoint navigation';

  @override
  String get waypointZAxisAcceleration => 'Waypoint Z-Axis Acceleration';

  @override
  String get waypointZAxisAccelerationDescription =>
      'Vertical acceleration in waypoint navigation';

  @override
  String get waypointJerk => 'Waypoint Jerk';

  @override
  String get waypointJerkDescription => 'Jerk in waypoint navigation';

  @override
  String get waypointTerrainMargin => 'Waypoint Terrain Margin';

  @override
  String get waypointTerrainMarginDescription =>
      'Safety margin from terrain in waypoint navigation';

  @override
  String get degreesTimes100 => 'deg×100';

  @override
  String get cmPerS => 'cm/s';

  @override
  String currentWingspan(String wingspan) {
    return 'Current Wingspan: $wingspan';
  }

  @override
  String get tecsControl => 'TECS Control (Energy Management System)';

  @override
  String get tecsTimeConstant => 'TECS Time Constant';

  @override
  String get tecsTimeConstantDescription =>
      'Time constant of the total energy control system';

  @override
  String get speedWeight => 'Speed Weight';

  @override
  String get speedWeightDescription =>
      'Weight ratio between speed and altitude in TECS controller';

  @override
  String get maxPitchAngle => 'Max Pitch Angle';

  @override
  String get maxPitchAngleDescription =>
      'Maximum pitch angle allowed for the aircraft';

  @override
  String get minPitchAngle => 'Min Pitch Angle';

  @override
  String get minPitchAngleDescription =>
      'Minimum pitch angle allowed for the aircraft';

  @override
  String get maxClimbRate => 'Max Climb Rate';

  @override
  String get maxClimbRateDescription => 'Maximum climb speed allowed by TECS';

  @override
  String get maxDescentRate => 'Max Descent Rate';

  @override
  String get maxDescentRateDescription =>
      'Maximum descent speed allowed by TECS';

  @override
  String get altitudeControlFrequency => 'Altitude Control Frequency';

  @override
  String get altitudeControlFrequencyDescription =>
      'Frequency of TECS altitude controller';

  @override
  String get navL1Damping => 'L1 Damping Coefficient';

  @override
  String get navL1DampingDescription =>
      'Damping coefficient of L1 navigation controller';

  @override
  String get crossTrackIntegral => 'Cross Track Integral';

  @override
  String get crossTrackIntegralDescription =>
      'Integral gain for L1 navigation cross track';

  @override
  String get maxRollAngle => 'Max Roll Angle';

  @override
  String get maxRollAngleDescription =>
      'Maximum roll angle allowed for the aircraft';

  @override
  String get angleMax => 'Stabilize Mode Max Angle';

  @override
  String get angleMaxDescription =>
      'Maximum tilt angle allowed in stabilize mode';

  @override
  String get pitchRateP => 'Pitch Rate P';

  @override
  String get pitchRatePDescription => 'P gain for pitch angle rate control';

  @override
  String get pitchRateI => 'Pitch Rate I';

  @override
  String get pitchRateIDescription => 'I gain for pitch angle rate control';

  @override
  String get pitchRateD => 'Pitch Rate D';

  @override
  String get pitchRateDDescription => 'D gain for pitch angle rate control';

  @override
  String get pitchRateFF => 'Pitch Rate FF';

  @override
  String get pitchRateFFDescription =>
      'Feedforward gain for pitch angle rate control';

  @override
  String get pitchRateIMax => 'Pitch Rate I Max';

  @override
  String get pitchRateIMaxDescription =>
      'Integral limit for pitch angle rate control';

  @override
  String get rollRateP => 'Roll Rate P';

  @override
  String get rollRatePDescription => 'P gain for roll angle rate control';

  @override
  String get rollRateI => 'Roll Rate I';

  @override
  String get rollRateIDescription => 'I gain for roll angle rate control';

  @override
  String get rollRateD => 'Roll Rate D';

  @override
  String get rollRateDDescription => 'D gain for roll angle rate control';

  @override
  String get rollRateFF => 'Roll Rate FF';

  @override
  String get rollRateFFDescription =>
      'Feedforward gain for roll angle rate control';

  @override
  String get rollRateIMax => 'Roll Rate I Max';

  @override
  String get rollRateIMaxDescription =>
      'Integral limit for roll angle rate control';

  @override
  String get pitchToServoP => 'Pitch to Servo P';

  @override
  String get pitchToServoPDescription =>
      'P gain from pitch angle to servo output';

  @override
  String get pitchTimeConstant => 'Pitch Time Constant';

  @override
  String get pitchTimeConstantDescription =>
      'Time constant from pitch angle to servo output';

  @override
  String get pitchMaxRiseRate => 'Pitch Max Rise Rate';

  @override
  String get pitchMaxRiseRateDescription => 'Maximum rise rate of pitch servo';

  @override
  String get pitchMaxDescentRate => 'Pitch Max Descent Rate';

  @override
  String get pitchMaxDescentRateDescription =>
      'Maximum descent rate of pitch servo';

  @override
  String get rollToServoP => 'Roll to Servo P';

  @override
  String get rollToServoPDescription =>
      'P gain from roll angle to servo output';

  @override
  String get rollTimeConstant => 'Roll Time Constant';

  @override
  String get rollTimeConstantDescription =>
      'Time constant from roll angle to servo output';

  @override
  String get rollMaxRate => 'Roll Max Rate';

  @override
  String get rollMaxRateDescription => 'Maximum rate of roll servo';

  @override
  String get yawRollCoordination => 'Yaw Roll Coordination';

  @override
  String get yawRollCoordinationDescription =>
      'Roll coordination ratio in yaw control';

  @override
  String get yawIntegral => 'Yaw Integral';

  @override
  String get yawIntegralDescription => 'Integral gain for yaw control';

  @override
  String get yawDamping => 'Yaw Damping';

  @override
  String get yawDampingDescription => 'Damping coefficient for yaw control';

  @override
  String get yawIMax => 'Yaw I Max';

  @override
  String get yawIMaxDescription => 'Integral limit for yaw control';

  @override
  String get pidRateControl => 'PID Rate Control (Pitch and Roll Rate PID)';

  @override
  String currentFrameType(String type) {
    return 'Current Frame Type: $type';
  }

  @override
  String get frameTypeNotSet => 'Frame Type Not Set';

  @override
  String unknownFrameType(int value) {
    return 'Unknown ($value)';
  }

  @override
  String inferredSize(String label, String range) {
    return 'Inferred Size: $label ($range)';
  }

  @override
  String get sizeCategory => 'Size Category';

  @override
  String get configurePresetParameters => 'Configure Preset Parameters';

  @override
  String recommended(String value) {
    return 'Recommended: $value';
  }

  @override
  String get autoDetecting => 'Auto Detecting...';

  @override
  String get pleaseSelectFlightControllerModel =>
      'Please select flight controller model first';

  @override
  String get flightControllerManualNotAvailable =>
      'Flight controller manual not available for this model';

  @override
  String get redetect => 'Redetect';

  @override
  String get missionSimHudTitle => 'Mission Sim';

  @override
  String get missionSimStatePaused => 'Paused';

  @override
  String get missionSimStateRunning => 'Running';

  @override
  String get missionSimHudWp => 'WP';

  @override
  String get missionSimHudGs => 'GS';

  @override
  String get missionSimHudAlt => 'Alt';

  @override
  String get missionSimHudTime => 'Time';

  @override
  String get missionSimHudProgress => 'Progress';

  @override
  String get missionSimPreviewNote => 'Preview';

  @override
  String get missionSimCompletedHint => 'Simulation completed';

  @override
  String get missionSimNoPath => 'No path';

  @override
  String get missionSimFlightTitle => 'Flight Sim';

  @override
  String get missionSimVehicle => 'Vehicle';

  @override
  String get missionSimVehicleMultirotor => 'Multirotor';

  @override
  String get missionSimVehicleFixedWing => 'Fixed-wing';

  @override
  String get missionSimVehicleVtol => 'VTOL';

  @override
  String missionSimSpeedMultiplier(Object multiplier) {
    return '${multiplier}x speed';
  }

  @override
  String get missionSimResume => 'Resume';

  @override
  String get missionSimPause => 'Pause';

  @override
  String get missionSimFollowMap => 'Follow map';

  @override
  String get missionSimStart => 'Start sim';

  @override
  String get missionSimStop => 'Stop';

  @override
  String get missionSimReset => 'Reset';

  @override
  String get missionInsertTakeoffLoiter => 'Insert takeoff loiter';

  @override
  String get missionInsertLandingLoiter => 'Insert landing loiter';

  @override
  String get missionInsertFixedWingLandingPattern =>
      'Insert fixed-wing landing';

  @override
  String get missionSimToolbar => 'Sim toolbar';

  @override
  String missionLoiterTemplateInserted(Object template) {
    return 'Inserted $template';
  }

  @override
  String get missionFixedWingLandingDistanceTooSmall =>
      'Landing distance is too small';

  @override
  String get missionFixedWingLandingInvalidOptionalAlt =>
      'Invalid optional altitude value';

  @override
  String get missionFixedWingLandingPatternSubtitle =>
      'Configure fixed-wing landing pattern';

  @override
  String get missionLatitudeShort => 'Lat';

  @override
  String get missionLongitudeShort => 'Lon';

  @override
  String get missionFixedWingLandingFinalApproachBearing =>
      'Final approach bearing (deg)';

  @override
  String get missionFixedWingLandingDistLandToApproach =>
      'Land point to approach distance (m)';

  @override
  String get missionFixedWingLandingDistApproachToPreApproach =>
      'Approach to pre-approach distance (m)';

  @override
  String get missionFixedWingLandingCollinearHint =>
      'Land point / approach / pre-approach should be approximately collinear';

  @override
  String get missionLandingLoiterAltLabel => 'Landing loiter altitude (m)';

  @override
  String get missionLoiterRadiusLabel => 'Loiter radius (m)';

  @override
  String get missionLoiterClockwise => 'Clockwise';

  @override
  String get missionFixedWingLandingHeadingToNext =>
      'Heading to next waypoint (deg)';

  @override
  String get missionFixedWingLandingXtrackLabel => 'Cross-track limit (m)';

  @override
  String get missionFixedWingLandingPreLoiterTitle => 'Pre-landing loiter';

  @override
  String get missionFixedWingLandingPreLoiterSubtitle =>
      'Optional loiter before final approach';

  @override
  String get missionFixedWingLandingPreLoiterDistance =>
      'Pre-loiter offset distance (m)';

  @override
  String get missionFixedWingLandingPreLoiterTurns => 'Pre-loiter turns';

  @override
  String get missionFixedWingLandingPreLoiterAltOptional =>
      'Pre-loiter altitude (optional, m)';

  @override
  String get missionLandAbortAltLabel => 'Abort altitude (m)';

  @override
  String get missionTakeoffLoiterSheetTitle => 'Takeoff loiter settings';

  @override
  String get missionLandingLoiterSheetTitle => 'Landing loiter settings';

  @override
  String get missionTakeoffLoiterSheetSubtitle =>
      'Configure optional loiter after takeoff';

  @override
  String get missionLandingLoiterSheetSubtitle =>
      'Configure loiter and abort options before landing';

  @override
  String get missionTakeoffClimbAltLabel => 'Takeoff climb altitude (m)';

  @override
  String get missionTakeoffLoiterAltLabel => 'Takeoff loiter altitude (m)';

  @override
  String get missionTakeoffLoiterNorthOffsetLabel =>
      'Takeoff loiter north offset (m)';

  @override
  String get missionOptionalWgs84Title => 'Optional WGS84 coordinates';

  @override
  String get missionLandingLoiterSouthOffsetLabel =>
      'Landing loiter south offset (m)';

  @override
  String get frameClass => 'Frame Class';

  @override
  String currentValueInvalid(String value) {
    return 'Current Value: $value (Invalid)';
  }

  @override
  String get pleaseSelect => 'Please Select';

  @override
  String get descriptionLabel => 'Description';

  @override
  String get pendingSupport => 'Pending Support';

  @override
  String get frameTypeSettingDescription =>
      'Frame type settings will affect flight controller control parameters and flight characteristics. Please select according to the actual frame type used.';

  @override
  String get singleEngineTail => 'Single Engine Tail';

  @override
  String get singleEngineVTail => 'Single Engine V-Tail';

  @override
  String get singleEngineFlyingWing => 'Single Engine Flying Wing';

  @override
  String get dualEngineTail => 'Dual Engine Tail';

  @override
  String get dualEngineVTail => 'Dual Engine V-Tail';

  @override
  String get twoAxisTilt => 'Two-Axis Tilt';

  @override
  String get singleEngineFixedWing => 'Single Engine Fixed Wing';

  @override
  String get dualEngineFixedWing => 'Dual Engine Fixed Wing';

  @override
  String get vtolFixedWing => 'VTOL Fixed Wing';

  @override
  String get singleEngineTailDescription =>
      'Single Engine Tail Fixed Wing:\n\nInterface Description:\n- Main Wing: 2 servos (aileron control)\n- Tail: 2 servos (elevator and rudder)\n- Engine: 1 motor/engine\n- Application: Standard fixed-wing aircraft, suitable for beginners';

  @override
  String get singleEngineVTailDescription =>
      'Single Engine V-Tail Fixed Wing:\n\nInterface Description:\n- Main Wing: 2 servos (aileron control)\n- V-Tail: 2 servos (mixed elevator and rudder control)\n- Engine: 1 motor/engine\n- Application: V-tail design, simple structure';

  @override
  String get singleEngineFlyingWingDescription =>
      'Single Engine Flying Wing Fixed Wing:\n\nInterface Description:\n- Flying Wing: 2-4 servos (elevon mixed control)\n- Engine: 1 motor/engine\n- Application: Tailless design, low drag, suitable for high-speed flight';

  @override
  String get dualEngineTailDescription =>
      'Dual Engine Tail Fixed Wing:\n\nInterface Description:\n- Main Wing: 2 servos (aileron control)\n- Tail: 2 servos (elevator and rudder)\n- Engines: 2 motors/engines (one on each side)\n- Application: Twin-engine design, more thrust, suitable for large fixed-wing';

  @override
  String get dualEngineVTailDescription =>
      'Dual Engine V-Tail Fixed Wing:\n\nInterface Description:\n- Main Wing: 2 servos (aileron control)\n- V-Tail: 2 servos (mixed elevator and rudder control)\n- Engines: 2 motors/engines (one on each side)\n- Application: Twin-engine V-tail design, combining twin-engine thrust and V-tail advantages';

  @override
  String get twoAxisTiltDescription =>
      'Two-Axis Tilt Fixed Wing:\n\nInterface Description:\n- Tilt Rotors: 2 tiltable motors (on both sides of wing)\n- Main Wing: 2 servos (aileron control)\n- Application: Simplified tilt design, vertical takeoff and landing + fixed-wing flight';

  @override
  String get detectedVtolMode => 'VTOL Mode Detected';

  @override
  String fcInVtolMode(String frameType) {
    return 'Flight controller is currently in VTOL mode (Q_ENABLE = 1).\n\nTo set $frameType fixed-wing parameters, please follow these steps:\n';
  }

  @override
  String get step1DisableQEnable =>
      '1. Click the button below to set Q_ENABLE = 0';

  @override
  String get step2WaitReboot =>
      '2. Wait for flight controller reboot (about 10-30 seconds)';

  @override
  String step3ClickAgain(String frameType) {
    return '3. After reboot completes, click \"$frameType\" again to write parameters\n\n';
  }

  @override
  String get setQEnableToZero => 'Set Q_ENABLE = 0 now?';

  @override
  String settingQEnableFailed(String error) {
    return 'Failed to set Q_ENABLE: $error';
  }

  @override
  String willSetServoFunctions(String functions) {
    return 'Will set the following servo functions:\n\n$functions';
  }

  @override
  String get cannotGetConfiguration => 'Cannot get configuration';

  @override
  String parametersSetSuccessfully(String frameType, String summary) {
    return '$frameType parameters set successfully!\n\n$summary';
  }

  @override
  String parameterSettingFailed(String error) {
    return 'Parameter setting failed: $error';
  }

  @override
  String get notConnectedCannotSetParameters =>
      'Not connected, cannot set parameters';

  @override
  String get fcRebootComplete =>
      'Flight controller reboot complete, automatically loading latest parameters...';

  @override
  String get rebootTimeout =>
      'Reboot timeout, please manually check connection status and refresh parameters';

  @override
  String servoChannelsSet(int success, int total) {
    return 'Servo channels set ($success/$total)';
  }

  @override
  String flightModePresetSet(int count) {
    return 'Flight mode presets set ($count)';
  }

  @override
  String powerPresetSet(int count) {
    return 'Power settings presets set ($count)';
  }

  @override
  String failsafePresetSet(int count) {
    return 'Failsafe presets set ($count)';
  }

  @override
  String servoChannelsSetCount(int count) {
    return 'Servo channels set ($count)';
  }

  @override
  String preArmParametersSet(int count) {
    return 'PreArm required parameters set ($count/3)';
  }

  @override
  String pidPresetSet(int count) {
    return 'PID parameter presets set ($count)';
  }

  @override
  String armingPresetSet(int count) {
    return 'Arming safety presets set ($count)';
  }

  @override
  String navigationPresetSet(int count) {
    return 'Navigation parameter presets set ($count)';
  }

  @override
  String get needToEnableVtol => 'Need to Enable VTOL Function First';

  @override
  String get qEnableNotSetToOne =>
      'Detected that Q_ENABLE parameter is not set to 1.\n\n';

  @override
  String get pleaseFollowSteps => 'Please follow these steps:\n';

  @override
  String get step1SetQEnableToOne => '1. Set Q_ENABLE to 1';

  @override
  String step3ClickAgainVtol(String frameType) {
    return '3. After reboot completes, click \"$frameType\" again to write parameters\n\n';
  }

  @override
  String get setQEnableToOne => 'Set Q_ENABLE = 1 now?';

  @override
  String get y3VtolTail => 'Y3 VTOL (Tail)';

  @override
  String get y3VtolVTail => 'Y3 VTOL (V-Tail)';

  @override
  String get fourPlusOneVtol => '4+1 VTOL (Tail)';

  @override
  String get fourPlusTwoTilt => '4+2 Tilt';

  @override
  String get y3VtolTailDescription =>
      'Y3 VTOL (Tail) Fixed Wing:\n\nInterface Description:\n- Vertical Takeoff: 3 motors (Y-layout)\n- Main Wing: 2 servos (aileron control)\n- Tail: 2 servos (elevator and rudder)\n- Propulsion: 1 motor/engine (rear)\n- Tilt: 2 tilt servos\n- Application: Vertical takeoff and landing, no runway required, suitable for complex terrain';

  @override
  String get y3VtolVTailDescription =>
      'Y3 VTOL (V-Tail) Fixed Wing:\n\nInterface Description:\n- Vertical Takeoff: 3 motors (Y-layout)\n- Main Wing: 2 servos (aileron control)\n- V-Tail: 2 servos (mixed elevator and rudder control)\n- Application: Y3 vertical takeoff and landing + V-tail fixed-wing cruise';

  @override
  String get fourPlusOneVtolDescription =>
      '4+1 VTOL (Tail) Fixed Wing:\n\nInterface Description:\n- Vertical Takeoff: 4 motors (quadrotor layout)\n- Main Wing: 2 servos (aileron control)\n- Tail: 2 servos (elevator + rudder)\n- Propulsion: 1 motor/engine (rear propulsion)\n- Application: Quadrotor vertical takeoff and landing + fixed-wing cruise, combining advantages of both modes';

  @override
  String get fourPlusTwoTiltDescription =>
      '4+2 Tilt (Tail) Fixed Wing:\n\nInterface Description:\n- Vertical Takeoff: 4 motors (first two tilt, last two fixed)\n- Main Wing: 2 servos (aileron control)\n- Tail: 2 servos (elevator and rudder)\n- Application: Tilt-rotor design, vertical takeoff and landing + fixed-wing cruise';

  @override
  String get cannotSendRebootCommand =>
      'Cannot send reboot command, please check connection status';

  @override
  String frameParameterConfigNotImplemented(String frameType) {
    return '$frameType parameter configuration not implemented';
  }

  @override
  String get notConnectedCannotReboot =>
      'Not connected, cannot reboot flight controller';

  @override
  String get cannotRebootDuringCalibration =>
      'Calibration is in progress. Cancel or finish calibration before rebooting the flight controller.';

  @override
  String get rebootCommandFailed => 'Reboot command failed';

  @override
  String fcRebootCompleteReloadParams(String frameType) {
    return 'Flight controller reboot complete, automatically loading parameters...\n\nPlease click \"$frameType\" again to write parameters';
  }

  @override
  String get rebootTimeoutCheckConnection =>
      'Reboot timeout, please manually check connection status';

  @override
  String get cannotGetPresetConfig =>
      'Cannot get preset configuration for this frame type';

  @override
  String get willApplyPresetParameters =>
      'Will apply the following preset parameters:';

  @override
  String get apply => 'Apply';

  @override
  String get baseParameters => 'Base Parameters';

  @override
  String get motorParameters => 'Motor Parameters';

  @override
  String get filterParameters => 'Filter Parameters';

  @override
  String get safetyParameters => 'Safety Parameters';

  @override
  String get pidParameters => 'PID Parameters';

  @override
  String get pidNoSuggestedParametersForExport =>
      'No suggested parameters available for export';

  @override
  String get pidTemporaryFileCreatedAndOpenAttempted =>
      'Temporary file created and open attempted';

  @override
  String pidExportFailed(String error) {
    return 'Export failed: $error';
  }

  @override
  String get pidNoWritableFinalSuggestions =>
      'No final suggested parameters can be written, or writing is in progress';

  @override
  String get pidCrsfNotSupportParameterWrite =>
      'CRSF protocol does not support parameter write';

  @override
  String get pidFcNotConnectedConnectMavlinkFirst =>
      'Flight controller not connected. Please connect via MAVLink before writing';

  @override
  String pidTotalItems(int count) {
    return '\n... Total $count items';
  }

  @override
  String get pidConfirmWriteToFlightController =>
      'Confirm write to flight controller';

  @override
  String pidWriteToFcRiskPrompt(int count, String preview) {
    return 'Will write $count final suggested parameters to the currently connected flight controller via MAVLink (RAM takes effect immediately).\n\nPlease re-check vehicle type, connection, and values; incorrect writes may cause flight risks.\n\nPreview:\n$preview';
  }

  @override
  String get pidConfirmWrite => 'Confirm Write';

  @override
  String get pidFcNotConnectedCannotWrite =>
      'Flight controller not connected, cannot write';

  @override
  String get navigationParameters => 'Navigation Parameters';

  @override
  String get armingParameters => 'Arming Parameters';

  @override
  String get multirotorLabel => 'Multirotor';

  @override
  String get fixedWingLabel => 'Fixed Wing';

  @override
  String get helicopterLabel => 'Helicopter';

  @override
  String get roverLabel => 'Rover';

  @override
  String get boatLabel => 'Boat';

  @override
  String get submarineLabel => 'Submarine';

  @override
  String presetParametersAppliedSuccessfully(int count) {
    return 'Preset parameters applied successfully ($count parameters)';
  }

  @override
  String presetParametersPartiallyApplied(int success, int fail) {
    return 'Preset parameters partially applied (Success: $success, Failed: $fail)';
  }

  @override
  String get mapSource => 'Map Source';

  @override
  String get tiandituMap => 'Tianditu';

  @override
  String get tiandituMapDescription => 'Use Tianditu as map source';

  @override
  String get googleMapDescription => 'Use Google Map as map source';

  @override
  String get gaodeMapDescription => 'Use Gaode Map as map source';

  @override
  String get layerType => 'Layer Type';

  @override
  String get satelliteImage => 'Satellite Image';

  @override
  String get satelliteImageDescription => 'Display satellite imagery';

  @override
  String get vectorMapDescription => 'Display vector map';

  @override
  String get cacheSettings => 'Cache Settings';

  @override
  String get enableOfflineMapCache => 'Enable Offline Map Cache';

  @override
  String get offlineMapCacheEnabled =>
      'Enabled: Map areas you browse will be cached automatically, available offline';

  @override
  String get offlineMapCacheDisabled =>
      'Disabled: Maps will be loaded directly from network, no cache saved';

  @override
  String get offlineMapCacheEnabledMessage => 'Offline map cache enabled';

  @override
  String get offlineMapCacheDisabledMessage => 'Offline map cache disabled';

  @override
  String get feidanGroundStation => 'AGC GCS';

  @override
  String get version => 'Version';

  @override
  String get buildNumber => 'Build Number';

  @override
  String get loading => 'Loading…';

  @override
  String get copyright => 'Copyright';

  @override
  String get feidanTechnologyCompany => 'Suzhou Feidan Technology Co., Ltd.';

  @override
  String get contactUs => 'Contact Us';

  @override
  String get officialWebsite => 'Official Website';

  @override
  String get view => 'View';

  @override
  String get bluetoothConnection => 'Bluetooth Connection';

  @override
  String get linkProtocol => 'Link Protocol';

  @override
  String get autoDetect => 'Auto detect';

  @override
  String get forceCrsfElrs => 'Force CRSF (ELRS)';

  @override
  String get forceMavlink2 => 'Force MAVLink2';

  @override
  String get searching => 'Searching...';

  @override
  String get search => 'Search';

  @override
  String get rename => 'Rename';

  @override
  String get noDevicesFound => 'No devices found';

  @override
  String get pleaseEnableBluetooth => 'Please enable Bluetooth';

  @override
  String get selectConnectionMethod => 'Select Connection Method';

  @override
  String get connectionStatus => 'Connection Status';

  @override
  String get disconnecting => 'Disconnecting...';

  @override
  String get connecting => 'Connecting...';

  @override
  String get deviceNotPaired => 'Device not paired, auto-pairing...';

  @override
  String get classicBluetoothConnectionSuccess =>
      'Classic Bluetooth connection successful';

  @override
  String get classicBluetoothConnectionFailed =>
      'Classic Bluetooth connection failed';

  @override
  String get bluetoothConnectionSuccess => 'Bluetooth connection successful';

  @override
  String get bluetoothConnectionFailed => 'Bluetooth connection failed';

  @override
  String get classicBluetoothShort => 'Classic';

  @override
  String get bluetoothPermissionRequiredReadPaired =>
      'Bluetooth permission is required to read paired devices.\n\nGrant Bluetooth permission in Settings and try again.';

  @override
  String get bluetoothPermissionRequiredScanDevices =>
      'Bluetooth permission is required to scan devices (Android 12+ needs Bluetooth Scan/Connect).\n\nGrant Bluetooth permission in Settings and try again.';

  @override
  String get sppBluetoothConnectionFailedDetailed =>
      'SPP Bluetooth connection failed.\n\nPossible reasons:\n1. Device does not support SPP service or port is incorrect\n   -> Solution: ensure the device supports SPP/serial protocol and check device documentation\n2. Device is too far away or there is signal interference\n   -> Solution: move closer to the device (recommended within 1 meter) and reduce interference\n3. Device requires a specific connection sequence or initialization\n   -> Solution: reboot the device and retry, or follow the device guide\n4. Windows Bluetooth driver issue\n   -> Solution: update the Bluetooth driver or restart Bluetooth service\n5. Device is occupied by another application\n   -> Solution: close other apps that may be using this device\n\nDebug tips:\n- Check detailed logs in Flutter console (including error codes)\n- In debug mode, C++ logs are printed to Visual Studio output window\n- Common error codes:\n  * 10061: connection refused (SPP unsupported or wrong port)\n  * 10060: connection timeout (device too far away)\n  * 10064: host unreachable (device is off)\n  * 10048: address already in use (port occupied)';

  @override
  String sppBluetoothConnectionException(String error) {
    return 'SPP Bluetooth connection exception: $error\n\nPossible reasons:\n1. Device is already connected by system\n2. Device does not support SPP service';
  }

  @override
  String get devicePairingFailedRetry =>
      'Device pairing failed. Check whether the device is pairable and try again.';

  @override
  String deviceLabel(String id) {
    return 'Device: $id';
  }

  @override
  String get deviceAliasHint => 'Alias (leave blank to use device name)';

  @override
  String get devicePairingFailed =>
      'Device pairing failed, please check if device is pairable or try again';

  @override
  String currentFlightControllerSerialConfig(String port) {
    return 'Current Flight Controller Serial Config ($port)';
  }

  @override
  String get mismatch => 'Mismatch';

  @override
  String get shouldBeMavlink2 => 'Should be MAVLink2';

  @override
  String get refreshDevices => 'Refresh Devices';

  @override
  String get bluetooth => 'Bluetooth';

  @override
  String get usbConnectionShort => 'USB';

  @override
  String get usbSerialConnection => 'USB Serial Connection';

  @override
  String get noSerialDevicesFound =>
      'No serial devices found. Please ensure device is connected and correct drivers are installed.';

  @override
  String get refreshSerialDeviceListFailed =>
      'Failed to refresh serial device list';

  @override
  String get hostAddress => 'Host Address';

  @override
  String get tcpConnectionTitle => 'TCP Connection';

  @override
  String get udpConnectionTitle => 'UDP Connection';

  @override
  String get udpMode => 'UDP Mode';

  @override
  String get multiDeviceAdditionalTcpConnection =>
      'Multi-device: Additional TCP/UDP connection';

  @override
  String get addAsMultiDeviceConnection => 'Add as multi-device connection';

  @override
  String get multiDeviceAdditionalSerialConnection =>
      'Multi-device: Additional serial connection';

  @override
  String get addAsMultiDeviceSerialConnection => 'Add as multi-device serial';

  @override
  String get pleaseEnterValidHostAndPort =>
      'Please enter a valid host address and port';

  @override
  String addedHostPort(String hostPort) {
    return 'Added $hostPort';
  }

  @override
  String get addFailed => 'Add failed';

  @override
  String get tcpConnectionSuccess => 'TCP connection successful';

  @override
  String get tcpConnectionFailed => 'TCP connection failed';

  @override
  String get dtuCloudConnectionTitle => '4G Data Link';

  @override
  String get dtuCloudLoginRequired => 'Please log in to use 4G data link';

  @override
  String get dtuCloudManageImei => 'Manage IMEI bindings';

  @override
  String get dtuCloudSelectImei => 'Select IMEI';

  @override
  String get dtuCloudNoBinding => 'No IMEI bound yet. Add one first.';

  @override
  String get dtuCloudConnectionSuccess => '4G data link connected';

  @override
  String get dtuCloudConnectionFailed => '4G data link connection failed';

  @override
  String get dtuCloudDtuOnline => 'DTU online';

  @override
  String get dtuCloudDtuOffline => 'DTU offline';

  @override
  String get dtu4gSettingsTitle => '4G Data Link / Locator';

  @override
  String get dtu4gSettingsSubtitle => 'Manage IMEI and 4G modules';

  @override
  String get dtu4gConnectionSection => 'Connection';

  @override
  String get dtu4gConnectMode => 'Connection mode';

  @override
  String get dtu4gModeTelemetry => 'Telemetry + GPS';

  @override
  String get dtu4gModeLocatorOnly => 'Locator only';

  @override
  String get dtu4gSwitchConnectionTitle => 'Switch to 4G connection?';

  @override
  String dtu4gSwitchConnectionMessage(String linkType) {
    return 'Currently connected via $linkType. Connecting 4G will disconnect the current link. Continue?';
  }

  @override
  String get dtu4gAgcSessionInUse =>
      'Another client is using the 4G data link. Disconnect it first or use Locator only.';

  @override
  String get dtu4gAgcSessionInUseTitle => '4G data link in use';

  @override
  String get dtu4gAgcSessionInUseMessage =>
      'Another client is using the 4G data link for this device. Disconnect it and connect on this device?';

  @override
  String get dtu4gAgcSessionReplace => 'Disconnect and connect';

  @override
  String get dtu4gSerialBridgeTitle => 'Serial bridge (Windows)';

  @override
  String get dtu4gSerialBridgeEnable => 'Enable virtual COM passthrough';

  @override
  String get dtu4gSerialBridgeInternalPort =>
      'AGC port (one side of com0com pair)';

  @override
  String get dtu4gSerialBridgeExternalPort =>
      'Third-party app port (paired side)';

  @override
  String get dtu4gSerialBridgePassthroughHint =>
      'When enabled, AGC stops parsing telemetry. Connect Mission Planner / INAV Configurator to the third-party port above. 4G latency is higher than USB.';

  @override
  String get dtu4gSerialBridgeNeedTelemetry =>
      'Connect 4G in Telemetry + GPS mode first';

  @override
  String get dtu4gSerialBridgeAssistConflict =>
      'Remote assist is active; serial bridge unavailable';

  @override
  String get dtu4gSerialBridgeActive => 'Serial bridge active';

  @override
  String get dtu4gSerialBridgeProbeOk => 'Port available';

  @override
  String get dtu4gSerialBridgeProbeFail =>
      'Cannot open port. Install com0com and configure a COM pair.';

  @override
  String get dtu4gSerialBridgeStartFailed => 'Failed to start serial bridge';

  @override
  String get dtu4gSerialBridgeTestPort => 'Test port';

  @override
  String dtu4gSerialBridgePortNotFound(String port) {
    return 'Cannot open $port: COM port not found. Install com0com and configure a COM10/COM11 pair.';
  }

  @override
  String get dtu4gSerialBridgeCom0comMissing =>
      'com0com driver not detected. Re-run the AGC installer with \"4G serial bridge\" checked, or install com0com manually.';

  @override
  String dtu4gSerialBridgePortBusy(String port) {
    return 'Cannot open $port: port is in use by another program.';
  }

  @override
  String get dtu4gSerialBridgeCom0comInstallHint =>
      'Check \"4G serial bridge\" during setup, or run scripts\\install_com0com_pair.ps1 as administrator.';

  @override
  String get dtuRemoteAssistTitle => 'Remote assist';

  @override
  String get dtuRemoteAssistHostTab => 'Allow remote assist';

  @override
  String get dtuRemoteAssistRemoteTab => 'Assist another device';

  @override
  String get dtuRemoteAssistVerifyCode => 'Verification code';

  @override
  String get dtuRemoteAssistVerifyPolicy => 'Code validity';

  @override
  String get dtuRemoteAssistPolicyOnce => 'One-time';

  @override
  String get dtuRemoteAssistPolicyToday => 'Today';

  @override
  String get dtuRemoteAssistPolicyPermanent => 'Permanent';

  @override
  String get dtuRemoteAssistPolicyPermanentWarning =>
      'Permanent codes are risky if leaked. Prefer one-time.';

  @override
  String get dtuRemoteAssistEnable => 'Enable remote assist';

  @override
  String get dtuRemoteAssistRevoke => 'Revoke remote assist';

  @override
  String get dtuRemoteAssistShareHint =>
      'Share IMEI and verification code with the other party';

  @override
  String get dtuRemoteAssistActive => 'Remote assist enabled';

  @override
  String get dtuRemoteAssistInactive => 'Remote assist not enabled';

  @override
  String get dtuRemoteAssistRemoteConnected => 'Remote party connected';

  @override
  String get dtuRemoteAssistConnectRemote => 'Connect to remote device';

  @override
  String get dtuRemoteAssistDisconnectAllTitle => 'Disconnect current links?';

  @override
  String get dtuRemoteAssistDisconnectAllMessage =>
      'Remote assist requires disconnecting all local links (Bluetooth, USB, TCP, UDP, 4G). Continue?';

  @override
  String get dtuRemoteAssistDisconnectAndConnect =>
      'Disconnect all and connect';

  @override
  String get dtuRemoteAssistConnectionSuccess => 'Remote assist connected';

  @override
  String get dtuRemoteAssistConnectionFailed =>
      'Remote assist connection failed';

  @override
  String get dtuRemoteAssistInvalidVerifyCode =>
      'Invalid or expired verification code';

  @override
  String get dtuRemoteAssistNotEnabled =>
      'Remote assist is not enabled on the target device';

  @override
  String get dtuRemoteAssistKickedLocal =>
      'Remote party connected; local 4G link closed';

  @override
  String get dtuRemoteAssistInProgress => 'Remote assist';

  @override
  String get remoteAssistGuestConnected => 'Remote connected';

  @override
  String get remoteConnectionTitle => 'Remote connection';

  @override
  String get dtuRemoteAssistDisconnectRemote => 'Disconnect remote';

  @override
  String get dtuRemoteAssistDisconnected => 'Remote assist disconnected';

  @override
  String get dtuRemoteAssistOpenFrom4g => 'Remote assist tuning';

  @override
  String get remoteAssistModeMavlink => 'Generic MAVLink';

  @override
  String get remoteAssistModeDtu4g => '4G module';

  @override
  String get remoteAssistConnectFcFirst =>
      'Connect to the flight controller (USB/Bluetooth/TCP/UDP) before enabling remote assist';

  @override
  String get remoteAssistSessionIdLabel => 'Session ID';

  @override
  String get remoteAssistSessionIdInvalid => 'Invalid session ID';

  @override
  String get remoteAssistSessionIdCopied => 'Session ID copied';

  @override
  String get remoteAssistShareSessionHint =>
      'Share the session ID and verification code with the other party';

  @override
  String get remoteAssistWaitingGuest =>
      'Remote assist enabled, waiting for guest to connect…';

  @override
  String get remoteAssistStreaming => 'Guest connected, streaming data';

  @override
  String get remoteAssistMenuSubtitle =>
      'Generic MAVLink / 4G module remote assist';

  @override
  String remoteAssistSessionPrefix(String sessionId) {
    return 'Session: $sessionId';
  }

  @override
  String get dtuRemoteOnline => 'Remote online';

  @override
  String dtuRemoteIdLabel(String id) {
    return 'Remote ID $id';
  }

  @override
  String get dtuRemoteAssistHostWarningTitle => 'Remote assist active';

  @override
  String dtuRemoteAssistHostWarningMessage(String guestId) {
    return 'Your flight controller is connected by remote user (ID: $guestId). If this was not you, disconnect remote access or revoke the assist code now.';
  }

  @override
  String dtuRemoteAssistHostWarningBanner(String guestId) {
    return 'Remote assist · ID $guestId. Disconnect now if this was not you.';
  }

  @override
  String get dtuRemoteAssistRevokeRemoteSession => 'Disconnect remote session';

  @override
  String dtu4gConnectedSummary(String mode) {
    return 'Connected · $mode';
  }

  @override
  String get dtu4gGpsInterval => 'GPS update interval';

  @override
  String dtu4gGpsIntervalCurrent(int seconds) {
    return 'Module setting: ${seconds}s';
  }

  @override
  String get dtu4gGpsIntervalApply => 'Apply GPS interval';

  @override
  String get dtu4gGpsIntervalRangeError => 'GPS interval must be 1–60 seconds';

  @override
  String get dtu4gLbsLocate => 'Cell tower (LBS)';

  @override
  String dtu4gLastRefresh(String time) {
    return 'Last refresh: $time';
  }

  @override
  String get dtu4gMgmtRequiredForWrite =>
      'Management channel offline; writes disabled';

  @override
  String get dtu4gRebootConfirm =>
      'Reboot the 4G module? Connection will pause briefly.';

  @override
  String get dtu4gTrackHistory => 'Track history';

  @override
  String get dtu4gTrackFrom => 'From';

  @override
  String get dtu4gTrackTo => 'To';

  @override
  String get dtu4gTrackQuery => 'Query track';

  @override
  String dtu4gTrackPointCount(int count) {
    return '$count points';
  }

  @override
  String get dtu4gTrackShowOnMap => 'Show on main map';

  @override
  String get dtu4gTrackShownOnMap => 'Track overlay enabled on main map';

  @override
  String get dtu4gTrackEmpty => 'No track data';

  @override
  String get dtu4gTrackHideOnMap => 'Clear map track';

  @override
  String get dtu4gNavigate => 'Navigate';

  @override
  String get dtu4gCopyCoordinates => 'Copy coordinates';

  @override
  String get dtu4gCoordinatesCopied => 'Coordinates copied to clipboard';

  @override
  String get dtu4gNavigateTarget => '4G locator';

  @override
  String get dtu4gNavigateFallbackCopied =>
      'No map app found; coordinates copied to clipboard';

  @override
  String get dtu4gStatusNoResponse => 'Online·unresponsive';

  @override
  String get dtu4gStatusGpsStale => 'Online·GPS stale';

  @override
  String get dtu4gStatusNoResponseHint =>
      'TCP is up but no module data for 3+ minutes; module may be hung';

  @override
  String dtu4gLastSeen(String time) {
    return 'Last activity: $time';
  }

  @override
  String get dtuModuleStatusTitle => 'Module status';

  @override
  String get dtuModuleRefresh => 'Refresh';

  @override
  String get dtuModuleMgmtOnline => 'Mgmt channel online';

  @override
  String get dtuModuleMgmtOffline => 'Mgmt channel offline';

  @override
  String get dtuModuleCsq => 'Signal CSQ';

  @override
  String get dtuModuleVbat => 'Battery level';

  @override
  String get dtuModuleIccid => 'ICCID';

  @override
  String get dtuModuleFirmware => 'Firmware';

  @override
  String get dtuModuleRefreshFailed => 'Failed to refresh module status';

  @override
  String get dtuModuleSelectImeiFirst => 'Select an IMEI first';

  @override
  String get dtuModuleAdvancedTitle => 'Advanced parameters';

  @override
  String get dtuModuleGetCmd => 'Query command (config,get,...)';

  @override
  String get dtuModuleSetCmd => 'Set command (config,set,...)';

  @override
  String get dtuModuleSendQuery => 'Query';

  @override
  String get dtuModuleSendSet => 'Set';

  @override
  String get dtuModuleSetConfirm =>
      'Send this set command to the module? Network may drop briefly; MAVLink may take 10–30 s to recover.';

  @override
  String get dtuModuleSetSuccess => 'Set command sent';

  @override
  String get dtuModuleSetFailed => 'Set failed';

  @override
  String get dtuModuleCmdResult => 'Response';

  @override
  String get dtuModuleNoData => 'No data';

  @override
  String dtuModuleVbatValue(String value) {
    return '$value%';
  }

  @override
  String dtuModuleVbatMv(String value) {
    return '$value mV';
  }

  @override
  String get dtuModuleConnectionTitle => 'Connection';

  @override
  String get dtuModuleDtuChannel => 'DTU link';

  @override
  String get dtuModuleAgcChannel => 'AGC client';

  @override
  String get dtuModuleMgmtChannel => 'Mgmt channel';

  @override
  String get dtuModuleAgcOnline => 'AGC online';

  @override
  String get dtuModuleAgcOffline => 'AGC offline';

  @override
  String get dtuModuleGps => 'GPS';

  @override
  String dtuModuleGpsFormat(String lat, String lon) {
    return '$lat, $lon';
  }

  @override
  String get dtuModuleQuickRead => 'Quick read';

  @override
  String get dtuModuleQuickSet => 'Quick set (tap to fill, then edit)';

  @override
  String get dtuModuleCustomQuery => 'Custom query';

  @override
  String get dtuModuleCustomSet => 'Custom set';

  @override
  String get dtuModuleReboot => 'Reboot';

  @override
  String get dtuModuleRebootViaDtuPair =>
      'Remote reboot is available when data link is online, even if management channel has no uplink';

  @override
  String get dtuModuleInvalidToken => 'Session expired. Please sign in again.';

  @override
  String get dtuModuleUpdatedAt => 'Updated';

  @override
  String get dtuModuleTapToExpand => 'Module config';

  @override
  String get dtuImeiBindingTitle => 'IMEI Bindings';

  @override
  String get dtuImeiAdd => 'Add IMEI';

  @override
  String get dtuImeiAlias => 'Alias (optional)';

  @override
  String get dtuImeiInputHint => '15-digit IMEI';

  @override
  String get dtuImeiBindSuccess => 'IMEI bound successfully';

  @override
  String get dtuImeiBindFailed => 'Failed to bind IMEI';

  @override
  String get dtuImeiUnbindConfirm => 'Unbind this IMEI?';

  @override
  String get dtuImeiUnbindSuccess => 'Unbound';

  @override
  String get dtuImeiAlreadyBound =>
      'This IMEI is already bound to another account';

  @override
  String get dtuImeiMustBe15Digits => 'IMEI must be exactly 15 digits';

  @override
  String get dtuImeiInvalid => 'Invalid IMEI';

  @override
  String get dtuImeiBindingNotFound => 'IMEI binding not found';

  @override
  String get dtuImeiNotBoundToUser => 'This IMEI is not bound to your account';

  @override
  String get dtuCloudRequestFailed => 'Request failed';

  @override
  String get dtuModuleCmdTimeout =>
      'Module command timed out. Please try again later.';

  @override
  String get dtuModuleRebootUnverified =>
      'Reboot command was sent, but the module did not disconnect. Enable remote control in Web UI (Basic → Remote control = On) and ensure channel 2 is connected on port 5002.';

  @override
  String get dtuCloudApiOutdated =>
      '4G data link service is outdated and missing module management APIs. Please ask the administrator to update the cloud server.';

  @override
  String get dtuModuleMgmtOfflineHint =>
      'Management channel offline. Ensure DTU channel 2 is configured for port 5002 and remote control is enabled.';

  @override
  String dtuCloudServiceUnavailable(int status) {
    return '4G data link service temporarily unavailable ($status). Please try again later.';
  }

  @override
  String get dtuModuleStatusResponseError => 'Unexpected status response';

  @override
  String get dtuModuleCmdEmpty => 'Command cannot be empty';

  @override
  String get dtuModuleCmdNotAllowed => 'Command not allowed';

  @override
  String get dtuModuleCmdResponseError => 'Unexpected command response';

  @override
  String get dtuModuleTelemetryResponseError => 'Unexpected telemetry response';

  @override
  String get dtuCloudTrackStorageNotConfigured =>
      'Track storage is not configured on the server';

  @override
  String get dtuCloudRankingsNotConfigured =>
      'Speed rankings are not configured on the server';

  @override
  String get dtuSpeedTestUploadTitle => 'Speed test complete';

  @override
  String dtuSpeedTestUploadMessage(String speed, String duration) {
    return 'Max speed $speed km/h$duration. Upload to RC speed rankings?';
  }

  @override
  String get dtuSpeedTestUploadConfirm => 'Upload to rankings';

  @override
  String get dtuSpeedTestSkipUpload => 'Not now';

  @override
  String get dtuSpeedMyRecords => 'My speed tests';

  @override
  String get dtuSpeedRecordUploaded => 'Uploaded';

  @override
  String get dtuSpeedRecordPending => 'Not uploaded';

  @override
  String get dtuSpeedRecordUpload => 'Upload';

  @override
  String get dtuSpeedRecordDelete => 'Delete';

  @override
  String get dtuSpeedRecordDeleteConfirm =>
      'Delete this uploaded record? It will be removed from rankings.';

  @override
  String get dtuSpeedRecordDeleteLocalConfirm => 'Delete this local record?';

  @override
  String get dtuSpeedUploadSuccess => 'Uploaded to rankings';

  @override
  String get dtuSpeedUploadFailed => 'Upload failed, please retry';

  @override
  String get dtuSpeedNoRecords =>
      'No speed tests yet. Finish a test to see records here';

  @override
  String get pleaseEnterValidPort => 'Please enter a valid port';

  @override
  String get pleaseEnterHostAddress => 'Please enter host address';

  @override
  String get udpConnectionSuccess => 'UDP connection successful';

  @override
  String get udpConnectionFailed => 'UDP connection failed';

  @override
  String get disconnected => 'Disconnected';

  @override
  String get disconnectErrorRetry =>
      'An error occurred while disconnecting, please try again.';

  @override
  String get usbResetWithDtrRtsOnConnect =>
      'Reset FC with DTR/RTS on connect (default: off)';

  @override
  String get usbAutoConnectFlightController =>
      'Auto-connect USB flight controller (Pixhawk/ArduPilot on plug-in or startup)';

  @override
  String get usbAutoConnectSikRadio => 'Auto-connect USB SiK radio';

  @override
  String get usbLatencyDebugHint =>
      'Debug hint: disconnect non-USB link first for USB latency test.';

  @override
  String get serverMode => 'Server Mode';

  @override
  String get clientMode => 'Client Mode';

  @override
  String get serverModeDescription =>
      'Server Mode: Bind to specified port to receive data';

  @override
  String get clientModeDescription =>
      'Client Mode: Send data to specified address';

  @override
  String get flightLogReplay => 'Flight Log Replay';

  @override
  String get back => 'Back';

  @override
  String get map => 'Map';

  @override
  String get goToStart => 'Go to Start';

  @override
  String get play => 'Play';

  @override
  String get stop => 'Stop';

  @override
  String get followAircraft => 'Follow Aircraft';

  @override
  String get closeFollow => 'Close Follow';

  @override
  String get fitPath => 'Fit Path';

  @override
  String get parameterSelection => 'Parameter Selection';

  @override
  String get viewChart => 'View Chart';

  @override
  String get pleaseSelectParameterToDisplay =>
      'Please select a parameter to display first';

  @override
  String get noGps => 'No GPS';

  @override
  String get noLock => 'No Lock';

  @override
  String get parseTimeout =>
      'Parse timeout, please check if file is corrupted or too large';

  @override
  String get loadLogFileFailed => 'Failed to load log file';

  @override
  String get unableToOpenUrl =>
      'Unable to open URL\n\nPlease check network connection or if URL is valid.';

  @override
  String get openSystemBrowserFailed => 'Failed to open system browser';

  @override
  String get loadFailed => 'Load Failed';

  @override
  String get unknownError => 'Unknown Error';

  @override
  String get downloadWebview2Runtime => 'Download WebView2 Runtime';

  @override
  String get solution => 'Solution';

  @override
  String get checkWebviewPlugin =>
      'If the problem persists, please check if the webview_flutter_windows plugin is correctly installed.';

  @override
  String get lock2d => '2D Lock';

  @override
  String get lock3d => '3D Lock';

  @override
  String get dgps => 'DGPS';

  @override
  String get rtkFloat => 'RTK Float';

  @override
  String get rtkFixed => 'RTK Fixed';

  @override
  String get calibrationProgress => 'Calibration Progress';

  @override
  String get calibrationFailed => 'Calibration Failed';

  @override
  String get commandDenied =>
      'Command denied (Possible reasons: Flight controller is unlocked, flight mode not allowed, other calibration in progress)';

  @override
  String get levelCalibrationNotSupported =>
      'Level calibration not supported\nThis firmware version may not support level calibration (param5=2)\nSuggestion: Try using \"6-Point Calibration\" feature, or update flight controller firmware to latest version';

  @override
  String get sixPointCalibrationNotSupported =>
      '6-Point calibration not supported\nThis firmware version may not support 6-point calibration (param5=1)\n\nSuggestions:\n1. Try using \"Level Calibration\" feature\n2. Check if flight controller firmware is ArduPilot\n3. Update flight controller firmware to latest version\n4. Confirm flight controller hardware supports accelerometer calibration';

  @override
  String get commandNotSupported =>
      'Command not supported (Possible reasons: Firmware version not supported, hardware not supported)';

  @override
  String get commandExecutionFailed =>
      'Command execution failed (Possible reasons: Sensor failure, calibration parameter error)';

  @override
  String get commandExecutionFailedGeneral => 'Command execution failed';

  @override
  String get placeAircraftLevel =>
      'Please place the aircraft level (right side up), keep still, and click \"Next Step\" when ready';

  @override
  String get levelCalibrationSuccess => 'Level calibration successful';

  @override
  String get nextStep => 'Next Step';

  @override
  String get currentStep => 'Current Step';

  @override
  String get calibrationInstructions => 'Calibration Instructions';

  @override
  String get calibrating => 'Calibrating...';

  @override
  String get calibrationStatus => 'Status';

  @override
  String get calibrationInProgress => 'Calibration in progress...';

  @override
  String get pleasePlaceAircraft =>
      'Keep the current orientation stable, click the \"Next Step\" button on the left when ready';

  @override
  String get fcPromptClickNext =>
      'Flight controller prompt: Click the \"Next Step\" button on the left to continue';

  @override
  String get accelCalStatusSucceededSuffix => 'succeeded';

  @override
  String get accelCalStatusFailedSuffix => 'failed';

  @override
  String get accelCalPlaceLevelPressKey =>
      'Place the vehicle level, then press any key to confirm.';

  @override
  String get accelCalPlaceLeftPressKey =>
      'Place the vehicle on its LEFT side down, then press any key to confirm.';

  @override
  String get accelCalPlaceRightPressKey =>
      'Place the vehicle on its RIGHT side down, then press any key to confirm.';

  @override
  String get accelCalPlaceNoseDownPressKey =>
      'Place the vehicle nose DOWN, then press any key to confirm.';

  @override
  String get accelCalPlaceNoseUpPressKey =>
      'Place the vehicle nose UP, then press any key to confirm.';

  @override
  String get accelCalPlaceOnBackPressKey =>
      'Place the vehicle on its BACK (upside down), then press any key to confirm.';

  @override
  String get calibrationInstructions6Point =>
      '6-Point Calibration Instructions:';

  @override
  String get calibrationInstructions6PointContent =>
      '1. Place the aircraft in 6 different orientations\n2. Click the \"Start Calibration\" button on the right\n3. Follow the flight controller prompts, place the aircraft in 6 positions in sequence\n4. Keep each position stable, click the \"Next Step\" button when ready';

  @override
  String get levelCalibrationInstructions => 'Level Calibration Instructions:';

  @override
  String get levelCalibrationInstructionsContent =>
      '1. Place the aircraft level (right side up)\n2. Click the \"Start Calibration\" button on the right\n3. Keep still, click the \"Next Step\" button when ready';

  @override
  String get compassCalibrationProgress => 'Calibration Progress';

  @override
  String get compassCalibrationStep => 'Step';

  @override
  String get compassCalibrationPreparing => 'Preparing...';

  @override
  String get compassCalibrationInstructions => 'Calibration Instructions:';

  @override
  String get compassCalibrationInstructionsContent =>
      '1. Place the aircraft on a level surface\n2. Rotate the aircraft as prompted by the flight controller\n3. Click the \"Start Calibration\" button';

  @override
  String get compassCalibrationFailedCommand =>
      'Calibration failed: Command send failed';

  @override
  String get compassCalibrationFallback =>
      'Fell back to standard calibration method (424)...';

  @override
  String get compassCalibrationFallbackFailed =>
      'Calibration failed: Fallback command failed';

  @override
  String get compassCalibrationAllFailed =>
      'Calibration failed: All commands failed';

  @override
  String get compassCalibrationFallback241 =>
      'Fell back to basic calibration method (241)...';

  @override
  String get compassCalibrationNotSupported =>
      'Calibration failed: Flight controller does not support compass calibration command\n\nTried all fallback methods (42424 -> 424 -> 241), but all failed';

  @override
  String get compassCalFailureHeadlineGeneric =>
      'Compass calibration could not be started.';

  @override
  String get compassCalFailureHeadlineDenied =>
      'The flight controller denied the compass calibration request (often: must be disarmed, safety switch, or prearm checks).';

  @override
  String get compassCalFailureHeadlineUnsupported =>
      'The flight controller reports this start-calibration command is unsupported (firmware or vehicle type).';

  @override
  String get compassCalFailureHeadlineFailed =>
      'The flight controller returned FAILED and did not enter compass calibration.';

  @override
  String compassCalFailureCommandsLine(String commands) {
    return 'Start commands actually sent this session: $commands';
  }

  @override
  String get compassCalFailureCommandsUnknown =>
      'Could not record the sent command sequence (see debug log tag COMPASS_CAL_DIAG).';

  @override
  String compassCalFailureLastAckLine(
      int commandId, int resultCode, String resultMeaning) {
    return 'Last COMMAND_ACK: command $commandId, result $resultCode ($resultMeaning)';
  }

  @override
  String get compassCalMavlinkResultAccepted => 'Accepted';

  @override
  String get compassCalMavlinkResultTempRejected => 'Temporarily rejected';

  @override
  String get compassCalMavlinkResultDenied => 'Denied';

  @override
  String get compassCalMavlinkResultUnsupported => 'Unsupported';

  @override
  String get compassCalMavlinkResultFailed => 'Failed';

  @override
  String get compassCalMavlinkResultInProgress => 'In progress';

  @override
  String get compassCalMavlinkResultCancelled => 'Cancelled';

  @override
  String compassCalMavlinkResultUnknown(int code) {
    return 'Unlisted result code ($code)';
  }

  @override
  String get compassCalibrationAllCommandsFailed =>
      'Calibration failed: All calibration commands failed';

  @override
  String get compassCalibrationSuccess => 'Calibration successful';

  @override
  String get compassCalibrationFailedStatus => 'Calibration failed';

  @override
  String get cancelCompassCalibration => 'Cancel Calibration';

  @override
  String get airspeedCalibrationAccepted => 'Calibration accepted';

  @override
  String get airspeedCalibrationTemporarilyRejected =>
      'Calibration temporarily rejected';

  @override
  String get airspeedCalibrationInProgress => 'Calibration in progress';

  @override
  String get airspeedCalibrationDenied => 'Calibration denied';

  @override
  String get airspeedCalibrationUnsupported => 'Calibration unsupported';

  @override
  String get airspeedCalibrationFailed => 'Calibration failed';

  @override
  String get airspeedCalibrationFallbackFailed =>
      'Calibration failed: Command send failed (fallback method)';

  @override
  String get airspeedCalibrationNotSupported =>
      'Calibration failed: Flight controller does not support airspeed calibration command\n\nTried:\n1. param6=2.0 (Airspeed calibration)\n2. param3=1.0 (Barometer and airspeed calibration)\n\nSuggestions:\n1. Check flight controller firmware version\n2. Confirm airspeed sensor is properly connected\n3. Check if ARSPD_ENABLE parameter is enabled';

  @override
  String get airspeedCalibrationDeniedMessage =>
      'Calibration failed: Flight controller denied airspeed calibration command';

  @override
  String get airspeedCalibrationSuccessBoth =>
      'Calibration successful (Airspeed and barometer)';

  @override
  String get airspeedCalibrationSuccess => 'Calibration successful';

  @override
  String get flightRecord => 'Flight Record';

  @override
  String get recordingStopped => 'Recording stopped';

  @override
  String get recordingStarted => 'Recording started';

  @override
  String get flightLogAutoRecordByArm => 'Start on arm, stop on disarm';

  @override
  String get flightLogAutoRecordByArmSubtitle =>
      'When off, use Start/Stop only';

  @override
  String get flightLogDisarmStopDelayLabel =>
      'Delay after disarm before stopping';

  @override
  String get flightLogSecondUnit => 's';

  @override
  String get confirmDelete => 'Confirm Delete';

  @override
  String get confirmDeleteFlightRecord =>
      'Are you sure you want to delete this flight record?';

  @override
  String get deleted => 'Deleted';

  @override
  String get recording => 'Recording...';

  @override
  String get notRecording => 'Not Recording';

  @override
  String get recordedEntries => 'Recorded';

  @override
  String get entries => 'entries';

  @override
  String get start => 'Start';

  @override
  String get loadBinFile => 'Load BIN File';

  @override
  String get noFlightRecords => 'No flight records';

  @override
  String get clickStartToRecord =>
      'Click the \"Start\" button to start recording flight data';

  @override
  String get selectMpFormatBinFile => 'Select MP Format BIN File';

  @override
  String get fileNotFound => 'File not found';

  @override
  String get fileTooLarge =>
      'File too large (over 100MB), please select a smaller file';

  @override
  String get cannotParseBinFile =>
      'Cannot parse BIN file, please confirm the file format is correct';

  @override
  String get loadBinFileFailed => 'Failed to load BIN file';

  @override
  String get external => 'External';

  @override
  String get duration => 'Duration';

  @override
  String get record => 'Record';

  @override
  String get replay => 'Replay';

  @override
  String get removed => 'Removed';

  @override
  String get localRecord => 'Local Record';

  @override
  String get flightControllerLog => 'Flight Controller Log';

  @override
  String get refreshList => 'Refresh List';

  @override
  String get noFlightControllerLogs => 'No flight controller logs';

  @override
  String get downloadComplete => 'Download complete, switched to local record';

  @override
  String get parametersCount => 'parameters';

  @override
  String get servoRollPid => 'Servo Roll Pid';

  @override
  String get servoPitchPid => 'Servo Pitch Pid';

  @override
  String get servoYaw => 'Servo Yaw';

  @override
  String get stabilizeRoll => 'Stabilize Roll';

  @override
  String get stabilizePitch => 'Stabilize Pitch';

  @override
  String get stabilizeYaw => 'Stabilize Yaw';

  @override
  String get hoverPid => 'Hover PID';

  @override
  String get lockPitchAndRoll => 'Lock Pitch and Roll values';

  @override
  String get maxClimbMs => 'Max Climb (m/s)';

  @override
  String get maxPitch => 'Max Pitch';

  @override
  String get minPitch => 'Min Pitch';

  @override
  String get airspeedMs => 'Airspeed m/s';

  @override
  String get ratio => 'Ratio';

  @override
  String get rcRollPitchSensitivity => 'RC Roll/Pitch Sensitivity';

  @override
  String get rcRollPitchSensitivityDescription =>
      'Slide left for gentler control feel, slide right for more responsive control feel.';

  @override
  String get autoTuningAxis => 'Auto tuning axis:';

  @override
  String get autoTuningSwitchChannel => 'Auto tuning switch channel:';

  @override
  String get channelOption6Tuning => 'Channel Option 6 (Tuning):';

  @override
  String get waypointNavigationCms => 'Waypoint Navigation (cm/s)';

  @override
  String get parameterSaveFailed =>
      'Parameter save failed, please check connection';

  @override
  String get parameterSaveException => 'Parameter save exception';

  @override
  String foundRelatedParameters(String params, String mavType) {
    return 'Found related parameters: $params\nBut cannot read FRAME_CLASS value\nmavType: $mavType\nPlease ensure connected and parameters loaded';
  }

  @override
  String get safetySettingsDescription =>
      'Safety settings, used to set triggers for return-to-home and landing functions, as well as the return-to-home and landing functions themselves.';

  @override
  String get battery1FailsafeTrigger => 'Battery 1 Failsafe Trigger';

  @override
  String get battery2FailsafeTrigger => 'Battery 2 Failsafe Trigger';

  @override
  String get criticalVoltageAction => 'Critical Voltage Action';

  @override
  String get lowVoltageThreshold => 'Low Voltage Threshold';

  @override
  String get criticalVoltageThreshold => 'Critical Voltage Threshold';

  @override
  String get lowMahThreshold => 'Low mAh Threshold';

  @override
  String get criticalMahThreshold => 'Critical mAh Threshold';

  @override
  String get throttlePwmThreshold => 'Throttle PWM Threshold';

  @override
  String get enableThrottlePwmFailsafe =>
      'Enable throttle PWM threshold failsafe (Fixed Wing: 0=Disabled, 1=Enabled)';

  @override
  String get throttlePwmThresholdDescription =>
      'Trigger failsafe when throttle PWM value is below this threshold';

  @override
  String get enableGroundStationFailsafe =>
      'Enable ground station connection timeout failsafe (Fixed Wing: 0=Disabled, 1=Enabled). When enabled, short and long loss of control will be triggered when GCS heartbeat is lost';

  @override
  String get shortLossOfControlActionDescription =>
      'Action to execute when short loss of control is triggered: 0=No change/CIRCLE, 1=Circle (CIRCLE), 2=Forward flight stabilize (FBWA, zero throttle), 3=Disabled, 4=Fly By Wire B (FBWB)';

  @override
  String get longLossOfControlActionDescription =>
      'Action to execute when long loss of control is triggered: 0=Continue, 1=Return to Home (RTL), 2=Glide (FBWA), 3=Open parachute';

  @override
  String get returnToLaunchRtl => 'Return to Launch (RTL)';

  @override
  String get rtlSettings => 'RTL Settings';

  @override
  String get maintainCurrentAltitudeRtl => 'Maintain Current Altitude RTL';

  @override
  String get climbToSpecificAltitudeRtl => 'Climb to Specific Altitude RTL';

  @override
  String get rtlOptionsDescription =>
      'Set RTL mode: Maintain current altitude or climb to specific altitude';

  @override
  String get loiterAtRtlPoint => 'Loiter at RTL point:';

  @override
  String get descendAtSpeed => 'Descend at speed:';

  @override
  String get armingCheck => 'Arming Check';

  @override
  String get armingCheckDescription =>
      'Configure pre-flight safety check items';

  @override
  String get armingCheckWarning =>
      'Warning: Disabling arming check may cause aircraft to lose control';

  @override
  String get warningDisableArmingCheck =>
      'Warning: Disabling arming check may cause aircraft to lose control';

  @override
  String get selectParameter => 'Select Parameter';

  @override
  String get onlyAlarm => 'Alarm Only';

  @override
  String get enableRtl => 'Enable RTL';

  @override
  String get alwaysRtl => 'Always RTL';

  @override
  String get continueMissionInAutoMode => 'Continue Mission in Auto Mode';

  @override
  String get alwaysLand => 'Always Land';

  @override
  String get batteryFailsafe => 'Battery Failsafe';

  @override
  String get platformNotSupportDfu =>
      'Current platform does not support DFU functionality';

  @override
  String get pleaseSelectDfuDevice => 'Please select a DFU device first';

  @override
  String get noDfuDeviceDetected => 'No DFU device detected';

  @override
  String get firmwareUpgradeDescription =>
      'Flash firmware to flight controller via USB cable';

  @override
  String get size => 'Size';

  @override
  String get date => 'Date';

  @override
  String get throttleFailsafe => 'Throttle Failsafe';

  @override
  String get throttleFailsafeActionLabel => 'Throttle Failsafe Action';

  @override
  String get disabledAlarmOnly => 'Disabled (Alarm Only)';

  @override
  String get throttlePwmThresholdEnable => 'Enable Throttle PWM Threshold';

  @override
  String get enableThrottlePwmFailsafeFixedWing =>
      'Enable throttle PWM threshold failsafe (Fixed Wing: 0=Disabled, 1=Enabled)';

  @override
  String get enableThrottlePwmFailsafeMultirotor =>
      'Enable throttle PWM threshold failsafe (Multirotor: 0=Disabled, 1=Alarm Only, 2=Enable RTL)';

  @override
  String get enableGroundStationFailsafeFixedWing =>
      'Enable ground station connection timeout failsafe (Fixed Wing: 0=Disabled, 1=Enabled)';

  @override
  String get enableGroundStationFailsafeMultirotor =>
      'Enable ground station connection timeout failsafe (Multirotor: 0=Disabled, 1=Alarm Only, 2=Enable RTL)';

  @override
  String get groundStationConnectionTimeoutDescription =>
      'Ground station connection timeout. Failsafe will be triggered if no ground station data is received within this time';

  @override
  String get rtlClimbAltitude => 'Target altitude to climb to during RTL';

  @override
  String get currentPlatformNotSupportDfu =>
      'Current platform does not support DFU function';

  @override
  String get scanningDfuDevices => 'Scanning DFU devices...';

  @override
  String get noDfuDevicesDetected => 'No DFU devices detected';

  @override
  String get dfuDevicesDetected => 'Detected';

  @override
  String get dfuDevices => 'DFU devices';

  @override
  String get scanDevicesFailed => 'Scan devices failed';

  @override
  String get selectFileFailed => 'Select file failed';

  @override
  String get gettingFirmwareList => 'Getting firmware list...';

  @override
  String get getFirmwareDirectoryFailed => 'Failed to get firmware directory';

  @override
  String get checkNetworkConnection => 'Please check network connection';

  @override
  String get noFirmwareDirectoryFound =>
      'No available firmware directory found';

  @override
  String get downloadingFirmware => 'Downloading firmware...';

  @override
  String get fileNotFound404 =>
      'File not found (404)\nPlease check network connection or if firmware file exists';

  @override
  String get noPermissionAccess => 'No permission access';

  @override
  String get networkTimeout =>
      'Network timeout\nPlease check network connection and retry';

  @override
  String get networkConnectionFailed =>
      'Network connection failed\nPlease check network settings';

  @override
  String get parseWebpageFailed =>
      'Failed to parse webpage\nPlease retry later';

  @override
  String get gettingDirectoryContent => 'Getting directory content...';

  @override
  String get getDirectoryContentFailed => 'Failed to get directory content';

  @override
  String get upgradeFirmware => 'Upgrade Firmware';

  @override
  String get flashFirmwareViaUsb => 'Flash Firmware via USB';

  @override
  String get refreshDeviceList => 'Refresh Device List';

  @override
  String get selectDevice => 'Select Device';

  @override
  String get startFlash => 'Start Flash';

  @override
  String get clearAllData => 'Clear All Data';

  @override
  String get eraseEntireFlash =>
      'When checked, will erase entire Flash memory, clearing all configuration and data';

  @override
  String get firmwareFile => 'Firmware File';

  @override
  String get fileNotSelected => 'File not selected';

  @override
  String get supportedFormats => 'Supported formats: .bin, .hex';

  @override
  String get status => 'Status';

  @override
  String get pleaseEnsure => 'Please ensure:';

  @override
  String get selectChannelSwitchOption => 'Select channel switch option';

  @override
  String get setChannelPositionsFlightModes =>
      'Set 6 positions of channel to corresponding flight modes';

  @override
  String get setChannelSwitchOptions =>
      'Set switch options for channels 5~16 (arm, RTL, etc. Channels 1~4 are stick channels, no selection provided)';

  @override
  String get rcAuxSwitchHighlightHint =>
      'Blue highlight: channel has a non-zero RC option and live PWM is clearly above trim (not “function running”). Option \"Do nothing\" rows are never highlighted.';

  @override
  String get noParametersData =>
      'No parameter data\nPlease load parameters first';

  @override
  String get connectingDevice => 'Connecting device...';

  @override
  String get connectDeviceFailed =>
      'Failed to connect device, please ensure USB permission is granted';

  @override
  String get clickAllowInPermissionDialog =>
      'Please click \"Allow\" in the permission dialog, then retry';

  @override
  String get startUploadingFirmware => 'Start uploading firmware...';

  @override
  String get firmwareUploadCompleteRestart =>
      'Firmware upload complete, please restart flight controller';

  @override
  String get erasing => 'Erasing...';

  @override
  String get flashing => 'Flashing...';

  @override
  String get verifying => 'Verifying...';

  @override
  String get completing => 'Completing...';

  @override
  String get uploadError => 'Error occurred during upload';

  @override
  String get uploadFailed => 'Upload failed';

  @override
  String get firmwareUploadSuccess =>
      'Firmware update successful.\n\nPlease disconnect USB, then reconnect flight controller to complete update.';

  @override
  String get uploadFailedError => 'Upload failed';

  @override
  String get pleaseSelectFirmwareFileFirst =>
      'Please select firmware file first';

  @override
  String get connectingDeviceFailed =>
      'Failed to connect device, please ensure USB permission is granted';

  @override
  String get uploadFirmwareFailed => 'Upload failed';

  @override
  String get uploadingFirmware => 'Upgrading firmware';

  @override
  String get doNotDisconnect => 'Do not disconnect!';

  @override
  String get connectTo => 'Connect to';

  @override
  String get channelSet => 'Channel set';

  @override
  String get getLocationFailed => 'Failed to get location';

  @override
  String get overviewDescription =>
      'See subsystem health at a glance; expand below for device and configuration details.';

  @override
  String get overviewSystemStatus => 'System status';

  @override
  String get overviewHealthOk => 'OK';

  @override
  String get overviewHealthFault => 'Fault';

  @override
  String get overviewHealthDisabled => 'Not enabled';

  @override
  String get overviewPrearmBannerOk => 'Ready to arm';

  @override
  String get overviewPrearmBannerFail => 'Not ready to arm';

  @override
  String get overviewDeviceDetails => 'Device & configuration details';

  @override
  String get overviewHealthGoToSettings => 'Go to settings';

  @override
  String overviewHealthAndMore(int count) {
    return 'and $count more';
  }

  @override
  String get overviewHealthMotor => 'Motors';

  @override
  String get overviewHealthPrearm => 'Pre-arm';

  @override
  String get overviewHealthLogging => 'Logging';

  @override
  String get overviewHealthAhrs => 'AHRS';

  @override
  String get overviewHealthGeofence => 'Geofence';

  @override
  String get overviewHealthObstacle => 'Obstacle avoidance';

  @override
  String get overviewHealthRcNotConnected => 'RC not connected';

  @override
  String get overviewHealthBatteryLow => 'Battery voltage or level low';

  @override
  String get overviewHealthLoggingNotReady => 'Logging system not ready';

  @override
  String get overviewHealthNotConfigured => 'Not configured';

  @override
  String get overviewHealthReferenceOnly => 'Reference only';

  @override
  String get overviewHealthCalibrateCompass => 'Complete compass calibration';

  @override
  String get overviewHealthCalibrateAccel =>
      'Complete accelerometer calibration';

  @override
  String get overviewHealthWaitGps => 'Wait for GPS lock';

  @override
  String get overviewHealthCheckRc => 'Check RC receiver connection';

  @override
  String get overviewHealthCheckPower =>
      'Check battery and power monitor settings';

  @override
  String get receiver => 'Receiver';

  @override
  String get noChangeCircle => 'No change/Circle';

  @override
  String get circle => 'Circle (CIRCLE)';

  @override
  String get forwardFlightStabilize =>
      'Forward flight stabilize (FBWA, zero throttle)';

  @override
  String get backwardFlightStabilize => 'Fly By Wire B (FBWB)';

  @override
  String get continueAction => 'Continue';

  @override
  String get glide => 'Glide (FBWA)';

  @override
  String get openParachute => 'Open parachute';

  @override
  String get allDisabled => 'All Disabled';

  @override
  String get allEnabled => 'All Enabled';

  @override
  String itemsEnabled(int count) {
    return '$count items enabled';
  }

  @override
  String get loadCacheInformationFailed => 'Failed to load cache information';

  @override
  String get clearFailedError => 'Clear failed';

  @override
  String get cacheInfoDescription =>
      '• Map cache automatically saves map areas you have browsed\n• Cache files will automatically expire after 30 days\n• Cache size limit is 500MB, oldest cache will be automatically cleared when exceeded\n• After clearing cache, cached map areas need to be re-downloaded';

  @override
  String confirmDeleteDemDataFull(
      String minLat, String maxLat, String minLon, String maxLon, String size) {
    return 'Are you sure you want to delete DEM data for this region?\n\nRegion: $minLat, $maxLat\n      $minLon, $maxLon\n\nSize: $size MB';
  }

  @override
  String get confirmClearUnusedDemCacheFull =>
      'Are you sure you want to clear all unused DEM cache?\n\n(Data unused for more than 90 days will be deleted)';

  @override
  String get regionBounds => 'Region';

  @override
  String longitudeRangeFull(String minLon, String maxLon) {
    return 'Longitude: $minLon ~ $maxLon';
  }

  @override
  String sizeMB(String size) {
    return 'Size: $size MB';
  }

  @override
  String downloadTimeFull(String date) {
    return 'Download Time: $date';
  }

  @override
  String cacheUsageFull(String used) {
    return 'Cache Usage: $used MB / 1000 MB';
  }

  @override
  String get setParameterFailed => 'Failed to set parameter';

  @override
  String get detailPage => 'Detail Page';

  @override
  String get projectTitle => 'Project Title';

  @override
  String get projectDescription =>
      'This is the detailed description of the project. More content can be displayed here, including various attributes and descriptions of the project.';

  @override
  String get detailInformation => 'Detail Information';

  @override
  String get createTime => 'Create Time';

  @override
  String get inProgress => 'In Progress';

  @override
  String get manager => 'Manager';

  @override
  String get exampleName => 'John Doe';

  @override
  String get operationSuccess => 'Operation Successful';

  @override
  String get executeOperation => 'Execute Operation';

  @override
  String get homePage => 'Home';

  @override
  String get welcomeToAgcFlutter => 'Welcome to AGC GCS';

  @override
  String get crossPlatformFramework => 'Cross-platform Application Framework';

  @override
  String get functionModule => 'Function Module';

  @override
  String get dataManagement => 'Data Management';

  @override
  String get recentActivity => 'Recent Activity';

  @override
  String get activityItem => 'Activity Item';

  @override
  String get activityDescription => 'This is activity description';

  @override
  String get clearAllOsdItems =>
      'Are you sure you want to clear all OSD items? This will disable all OSD display items.';

  @override
  String get allOsdItemsCleared => 'All OSD items cleared and saved to EEPROM';

  @override
  String get selectOsdPreset => 'Select OSD Preset';

  @override
  String get customPreset => 'Custom Preset';

  @override
  String get deletePreset => 'Delete Preset';

  @override
  String confirmDeletePreset(String presetName) {
    return 'Are you sure you want to delete preset \"$presetName\"?';
  }

  @override
  String get standardLayout => 'Standard Layout (30x16)';

  @override
  String get shortLossOfControlTimeoutDescription =>
      'Short loss of control timeout. When no signal is received for this duration, short loss of control is triggered (typically 1.5-2.5 seconds)';

  @override
  String get longLossOfControlTimeoutDescription =>
      'Long loss of control timeout. When no signal is received for this duration, long loss of control is triggered (typically 5-20 seconds)';

  @override
  String get refreshDevice => 'Refresh Device';

  @override
  String get resetParameter => 'Reset Parameter';

  @override
  String get confirmReset => 'Confirm Reset';

  @override
  String get manageKnowledgeBase => 'Manage Knowledge Base';

  @override
  String get visitDeepSeekPlatform => 'Visit DeepSeek Platform';

  @override
  String get testConnection => 'Test Connection';

  @override
  String get clearApiKey => 'Clear API Key';

  @override
  String get flightControlArmedCannotCalibrate =>
      'Flight control is armed. Please disarm the flight control before calibrating.\nCalibration must be performed in disarmed state.';

  @override
  String get notConnectedCannotCalibrate =>
      'Not connected to flight control. Please connect first before calibrating.';

  @override
  String confirmAccelerometerCalibration(String calibrationMode) {
    return 'Confirm $calibrationMode';
  }

  @override
  String startAccelerometerCalibration(
      String calibrationMode, String modeText) {
    return 'Are you sure you want to start accelerometer $calibrationMode?\n\nCalibration mode: $modeText\n\nPlease ensure:\n1. Aircraft is placed horizontally (face up)\n2. Aircraft is completely still\n3. Away from electromagnetic interference sources';
  }

  @override
  String get suggestCalibrateAccelerometerFirst =>
      'Suggest Calibrate Accelerometer First';

  @override
  String get accelerometerNotCalibratedSuggestion =>
      'Accelerometer may not be calibrated.\n\nSuggestions:\n1. Perform accelerometer calibration first\n2. Then perform compass calibration\n\nThis is the standard calibration process recommended by QGC.\n\nContinue with compass calibration?';

  @override
  String get confirmCompassCalibration => 'Confirm Calibration';

  @override
  String get startCompassCalibration =>
      'Are you sure you want to start compass calibration?\n\nPlease ensure:\n1. Accelerometer calibration has been completed first (recommended)\n2. Aircraft is away from metal objects';

  @override
  String get airspeedSensorNotDetected => 'Airspeed Sensor Not Detected';

  @override
  String get airspeedSensorNotDetectedMessage =>
      'Airspeed sensor device not detected (ARSPD_DEVID=0).\n\nPossible reasons:\n1. Airspeed sensor not connected\n2. Airspeed sensor not properly initialized\n3. Flight control firmware did not detect airspeed sensor\n\nSuggestions:\n1. Check airspeed sensor connection\n2. Restart flight control\n3. Check flight control firmware version';

  @override
  String get airspeedSensorNotEnabled => 'Airspeed Sensor Not Enabled';

  @override
  String get airspeedSensorNotEnabledMessage =>
      'Airspeed sensor is currently not enabled (ARSPD_USE=0).\n\nDo you want to enable the airspeed sensor and continue calibration?';

  @override
  String get startAirspeedCalibration =>
      'Are you sure you want to start airspeed calibration?\n\nPlease ensure:\n1. Airspeed sensor is properly connected\n2. Airspeed sensor is enabled (ARSPD_USE=1)\n3. Aircraft is in a still state';

  @override
  String get emergencyControlLog => 'Emergency Control Log';

  @override
  String get flightSafetyMonitoringSettings =>
      'Flight Safety Monitoring Settings';

  @override
  String get iUnderstandTheRisk => 'I Understand the Risk';

  @override
  String get overview => 'Overview';

  @override
  String get flightControlSettingsOverview =>
      'Flight Control Settings Overview';

  @override
  String get flightControlCalibration => 'Flight Control Calibration';

  @override
  String get accelerometerCompassRcCalibration =>
      'Accelerometer, Compass and RC Calibration';

  @override
  String get quickSettings => 'Quick Settings';

  @override
  String get frameVideoTransmitterReceiverSettings =>
      'Frame, Video Transmitter and Receiver Settings';

  @override
  String get portDescription => 'Port description';

  @override
  String get output => 'Output';

  @override
  String get channelOutputAndMotorTest => 'Channel Output and Motor Test';

  @override
  String get modeDescription => 'Mode description';

  @override
  String get failsafeSettings => 'Failsafe Settings';

  @override
  String get failsafeSettingsDescription => 'Failsafe settings description';

  @override
  String get powerSettings => 'Power Settings';

  @override
  String get batteryMonitoringAndPowerConfiguration =>
      'Battery Monitoring and Power Configuration';

  @override
  String get pidSettings => 'PID Settings';

  @override
  String get basicPidAndVtolPidSettings => 'Basic PID and VTOL PID Settings';

  @override
  String get steeringSpeedBrakeSettings =>
      'Steering, Speed, Brake and other Settings';

  @override
  String get rotorCollectiveSettings => 'Rotor, Collective and other Settings';

  @override
  String get allParameters => 'All Parameters';

  @override
  String get flightControlParameterConfiguration =>
      'Flight Control Parameter Configuration';

  @override
  String get hwidTitle => 'HW ID';

  @override
  String get hwidDescription =>
      'View flight controller sensor hardware device IDs and bus info';

  @override
  String get hwidNotConnected =>
      'Not connected to flight controller; cannot read hardware info';

  @override
  String get hwidLoading => 'Loading parameters, please wait…';

  @override
  String get hwidNoData =>
      'No *_ID / *_DEVID hardware parameters found. Connect an ArduPilot FC and sync parameters.';

  @override
  String get hwidColumnParam => 'Parameter';

  @override
  String get hwidColumnDevId => 'DevID';

  @override
  String get hwidColumnBusType => 'Bus Type';

  @override
  String get hwidColumnBus => 'Bus';

  @override
  String get hwidColumnAddress => 'Address';

  @override
  String get hwidColumnDevType => 'Device Type';

  @override
  String get droneId => 'Drone ID';

  @override
  String get droneIdDescription => 'OpenDroneID / Remote ID configuration';

  @override
  String get droneCan => 'DroneCAN';

  @override
  String get droneCanDescription =>
      'CAN bus and DroneCAN node configuration (MAVLink connection required)';

  @override
  String get droneCanConnectionMethod => 'Connection';

  @override
  String get droneCanNodeList => 'Node list';

  @override
  String get droneCanNoNodes =>
      'No nodes yet. Select CAN bus and wait for broadcasts';

  @override
  String get droneCanNodeId => 'Node ID';

  @override
  String get droneCanNodeName => 'Name';

  @override
  String get droneCanHealth => 'Health';

  @override
  String get droneCanMode => 'Mode';

  @override
  String get droneCanUptime => 'Uptime';

  @override
  String get droneCanDetail => 'Detail';

  @override
  String get droneCanRequestNodeInfo => 'Request node info';

  @override
  String get droneCanHealthOk => 'OK';

  @override
  String get droneCanHealthWarning => 'Warning';

  @override
  String get droneCanHealthError => 'Error';

  @override
  String get droneCanHealthCritical => 'Critical';

  @override
  String get droneCanModeOperational => 'Operational';

  @override
  String get droneCanModeInit => 'Initialization';

  @override
  String get droneCanModeMaintenance => 'Maintenance';

  @override
  String get droneCanModeSoftwareUpdate => 'Software update';

  @override
  String get droneCanModeOffline => 'Offline';

  @override
  String get droneCanHardwareVersion => 'HW Version';

  @override
  String get droneCanSoftwareVersion => 'SW Version';

  @override
  String get droneCanSoftwareCrc => 'SW CRC';

  @override
  String get droneCanQuickParamsTitle => 'Common CAN parameters';

  @override
  String get droneCanQuickParamsDescription =>
      'Physical layer, protocol and bitrate, DroneCAN node/option/pool, ESC and servo bitmasks, rates, KDE/PiccoloCAN, test parameters, plus global CAN (logging, SLCAN). Only parameters already reported by the autopilot are shown.';

  @override
  String get droneCanGlobalSection => 'CAN (global)';

  @override
  String droneCanBusSection(int busNumber) {
    return 'CAN$busNumber bus';
  }

  @override
  String get droneCanQuickParamsEmpty =>
      'No common CAN parameters in the current list. Connect the vehicle, wait for parameters to sync, or use All Parameters to search for CAN_.';

  @override
  String get droneCanPhysicalDriverRebootHint =>
      'Physical CAN driver (CAN_Px_DRIVER) was updated. Reboot the flight controller so dependent parameters appear correctly.';

  @override
  String get droneCanConnectSlcan => 'SLCAN (USB-CAN)';

  @override
  String get droneCanConnectMulticast => 'Multicast (UDP)';

  @override
  String get droneCanSlcanNotSupported =>
      'SLCAN serial is not supported on this platform (desktop Windows / Linux / macOS only).';

  @override
  String get droneCanMulticastNotSupported =>
      'UDP multicast is not supported on this platform.';

  @override
  String get droneCanSlcanSerialPort => 'Serial port';

  @override
  String get droneCanSlcanBaudRate => 'Baud rate';

  @override
  String get droneCanSlcanRefreshPorts => 'Refresh ports';

  @override
  String get droneCanSlcanStart => 'Start listening';

  @override
  String get droneCanSlcanStop => 'Stop listening';

  @override
  String get droneCanMulticastAddress => 'Multicast address';

  @override
  String get droneCanMulticastPort => 'Port';

  @override
  String get droneCanMulticastStart => 'Start receiving';

  @override
  String get droneCanMulticastStop => 'Stop receiving';

  @override
  String get droneCanSlcanSerialConflictHint =>
      'Do not use the same serial port as the main link; it will conflict.';

  @override
  String get droneCanTapStartFirst =>
      'Start receiving/listening first, then request node info.';

  @override
  String get emergencyControlAuthorization => 'Emergency Control Authorization';

  @override
  String get anomalyDetectionThreshold => 'Anomaly Detection Threshold';

  @override
  String get altitudeDescentRateThreshold => 'Altitude Descent Rate Threshold';

  @override
  String get attitudeAngleThreshold => 'Attitude Angle Threshold';

  @override
  String get angularVelocityThreshold => 'Angular Velocity Threshold';

  @override
  String get helloAiAssistant =>
      'Hello! I am an AI assistant and can help you with parameter settings, flight control status and other questions.';

  @override
  String sorryErrorOccurred(String error) {
    return 'Sorry, an error occurred while processing your question: $error';
  }

  @override
  String get positionedToPhoneLocation => 'Positioned to Phone Location';

  @override
  String get positionedToDefaultLocation =>
      'Positioned to Default Location (Yangcheng Lake)';

  @override
  String get enterValidMeasuredVoltage =>
      'Please enter a valid measured voltage value';

  @override
  String get flightControlVoltageInvalid =>
      'Flight control voltage is invalid, cannot calculate';

  @override
  String get calculatedVoltageMultiplierOutOfRange =>
      'Calculated voltage multiplier is out of valid range (0.001-100)';

  @override
  String voltageMultiplierUpdated(String value) {
    return 'Voltage multiplier updated to: $value';
  }

  @override
  String get osdLayoutDjiV1V2 =>
      'Standard OSD layout for DJI V1/V2 goggles (HD 60x22)';

  @override
  String get osdLayoutDjiV1RootWtfos =>
      'OSD layout for DJI V1 root WTFOS (HD 60x22)';

  @override
  String get osdLayoutCaddxAvatar =>
      'OSD layout for Caddx Avatar digital video transmitter (HD 60x22)';

  @override
  String get osdLayoutDjiG2 => 'OSD layout for DJI G2 goggles (HD 60x22)';

  @override
  String get osdLayoutAnalog =>
      'Classic OSD layout for analog video transmitter (Standard 30x16)';

  @override
  String get logCleared => 'Log Cleared';

  @override
  String get startRcCalibrationMessage =>
      'Make sure your transmitter is on, receiver is powered and connected\n\nMake sure motors have NO power/NO propellers!!!\n\nAfter clicking OK, move all sticks and switches to their limits so the red bars reach the boundaries.';

  @override
  String get recordTrimValues => 'Record Trim Values';

  @override
  String get recordTrimValuesMessage =>
      'Make sure all sticks are centered, throttle is at minimum, click OK to continue';

  @override
  String get rcCalibrationNote =>
      'Note: Unconnected channels show as 1500 ±2\nNormal values are around 1100 | 1900';

  @override
  String get enterValidMeasuredCurrent =>
      'Please enter a valid measured current value';

  @override
  String get flightControlCurrentInvalid =>
      'Flight control current is invalid, cannot calculate';

  @override
  String get calculatedAmpPerVoltOutOfRange =>
      'Calculated amp/volt is out of valid range (0.001-100)';

  @override
  String ampPerVoltUpdated(String value) {
    return 'Amp/Volt updated to: $value A/V';
  }

  @override
  String get addFromFile => 'Add from File';

  @override
  String get addFromUrl => 'Add from URL';

  @override
  String get addKnowledgeBaseContent => 'Add Knowledge Base Content';

  @override
  String get alignToAircraft => 'Align to Aircraft';

  @override
  String get alignToNorth => 'Align to North';

  @override
  String get alignedToAircraft => 'Aligned to Aircraft';

  @override
  String get alignedToNorth => 'Aligned to North';

  @override
  String get alreadyLatestVersion => 'Already Latest Version';

  @override
  String get checkUpdateFailed => 'Update check failed';

  @override
  String get angleFineTune => 'Angle Fine Tune';

  @override
  String get autoReceiveMavlinkData =>
      'Auto Receive MAVLink Data from IPC Device (Port 14550)';

  @override
  String get mavlinkAutostreamWriteUrl =>
      'MAVLink autostream (VIDEO_STREAM_INFORMATION writes to URL above)';

  @override
  String get mavlinkAutostreamAutoEnableVideo =>
      'Auto-enable video when camera URL is received';

  @override
  String get videoUdpRequiresGstreamer =>
      'UDP/MPEG-TS/TCP video requires GStreamer (ExoPlayer supports RTSP only)';

  @override
  String get videoUdpListenNoTcpTest =>
      'UDP listen mode needs no TCP test; GStreamer will wait for RTP on the local port after you start video';

  @override
  String videoRtspConnectSuccess(String hostPort) {
    return 'Connection successful ($hostPort), RTSP server is reachable';
  }

  @override
  String videoRtspUnableToConnect(String error) {
    return 'Unable to connect: $error';
  }

  @override
  String videoRtspTestFailed(String error) {
    return 'Test failed: $error';
  }

  @override
  String get videoQgcVendorQuickPresets =>
      'QGroundControl vendor quick presets';

  @override
  String get videoUvcUsbPreferenceHint =>
      'USB capture card / UVC camera. Select a device, tap Connect USB Video, then return to the main screen to preview.';

  @override
  String get videoUsbNicReinitSuccess => 'USB NIC reinitialized successfully';

  @override
  String get videoUsbNicReinitFailed => 'USB NIC reinitialization failed';

  @override
  String get openIpcVideoSource => 'OpenIPC Video Source';

  @override
  String get videoBackendLabel => 'Video backend';

  @override
  String get videoBackendAutoRecommended => 'Auto (recommended)';

  @override
  String get videoBackendVlcCompatible => 'VLC (compatible)';

  @override
  String get videoBackendExoPlayer => 'ExoPlayer';

  @override
  String get videoBackendGstreamerNative => 'GStreamer native';

  @override
  String get videoBackendVlcLatencyHint =>
      'Tip: VLC has relatively high latency (about 2-3 seconds). On the same device, QGC is near real-time because it uses GStreamer. On Android, choose \"Auto\" or \"ExoPlayer\" for lower latency closer to QGC.';

  @override
  String get videoLowLatencyModeHint =>
      'Low latency mode (reduce about 200ms, per QGC reference)';

  @override
  String get videoForceRtspOverTcpHint =>
      'Force RTSP over TCP (enable if the connection drops)';

  @override
  String get backgroundImportStarted =>
      'Background Import Started, check progress in AI Settings';

  @override
  String get bandwidthSettings => 'Bandwidth Settings';

  @override
  String get batchImportFailed => 'Batch Import Failed';

  @override
  String get batchImportFullDescription =>
      'Batch importing website content may take a long time (several minutes to tens of minutes) and will consume network traffic.\n\nSuggestions:\n• Ensure network connection is stable\n• Perform on WiFi\n• You can cancel the operation at any time\n\nContinue?';

  @override
  String get batchImportInProgress =>
      'Batch importing website content, please wait...';

  @override
  String get batchImportSuggestions =>
      'Suggestions:\n- Choose smaller websites for testing\n- Perform batch import on WiFi\n- Ensure device has sufficient storage space';

  @override
  String get batchImportTip =>
      'Tip: Batch import will automatically fetch all sub-link content from the website, which may take a long time. It is recommended to perform this on WiFi.\nMax pages range: 1-10000 (default 500)';

  @override
  String get batchImportWebsite => 'Batch Import Website';

  @override
  String get cacheCleared => 'Cache Cleared';

  @override
  String cacheFileCount(int count) {
    return '$count files';
  }

  @override
  String get cacheInformation => 'Cache Information';

  @override
  String get cacheOperations => 'Cache Operations';

  @override
  String get cachePath => 'Cache Path';

  @override
  String get cacheSize => 'Cache Size';

  @override
  String get cacheUsage => 'Cache Usage';

  @override
  String get channelSelection => 'Channel Selection';

  @override
  String get characters => 'Characters';

  @override
  String get clearCache => 'Clear Cache';

  @override
  String get clearExpiredCache30Days => 'Clear Expired Cache (30+ Days)';

  @override
  String get codec => 'Codec';

  @override
  String get confirmClearApiKey => 'Confirm Clear';

  @override
  String get confirmClearUnusedDemCache =>
      'Are you sure you want to clear all unused DEM cache?\n\nThis operation will delete all DEM cache files not associated with downloaded regions.';

  @override
  String get confirmDeleteDemData =>
      'Are you sure you want to delete the DEM data for this region?';

  @override
  String get confirmDeleteKnowledgeBaseEntry =>
      'Are you sure you want to delete this knowledge base entry?';

  @override
  String get confirmSetHomeLocation => 'Confirm Set Home Location';

  @override
  String get confirmUpgrade => 'Confirm Upgrade';

  @override
  String confirmUpgradeFirmware(String type) {
    return 'Confirm upgrade $type firmware';
  }

  @override
  String confirmWriteOsdPositions(int count) {
    return 'Are you sure you want to write $count OSD item position changes to flight controller and save to EEPROM?';
  }

  @override
  String get contentLength => 'Content Length';

  @override
  String get custom => 'Custom';

  @override
  String get deleteDemData => 'Delete DEM Data';

  @override
  String get deleteFailed => 'Delete Failed';

  @override
  String get description => 'Description';

  @override
  String get document => 'Document';

  @override
  String get downloadTime => 'Download Time';

  @override
  String get enableVideoDisplay => 'Enable Video Display';

  @override
  String get enterRtspStreamUrl => 'Enter RTSP Stream URL';

  @override
  String get rtspUrlEmptyHint => 'Please enter RTSP stream URL';

  @override
  String get rtspUsageHint =>
      'Before use, enable \"Enable Video Display\" and enter a valid RTSP address';

  @override
  String get rtspTimeoutSeconds => 'RTSP connection timeout (seconds)';

  @override
  String get videoStatusStarting => 'Starting...';

  @override
  String get videoStreamConnectFailed => 'Video stream connection failed';

  @override
  String get videoRtspTimeoutCheckAddress =>
      'Connection timed out. Please check RTSP address and network';

  @override
  String get videoRtspCannotPlayCheckAddress =>
      'Cannot play stream. Please verify RTSP address';

  @override
  String get videoRtspNetworkConnectFailed =>
      'Network connection failed. Check address/port or try RTSP over TCP';

  @override
  String get videoRtspNetworkUnreachable =>
      'Network unreachable. Please check device network connection';

  @override
  String get videoRtspAddressInvalid =>
      'Invalid RTSP address format. Please verify input';

  @override
  String get videoRtspConnectionResetHint =>
      'RTSP connection was reset by the server. Try H.264, enable RTSP over TCP, and ensure both devices are on the same network';

  @override
  String get videoRtspConnectionFailedQgcHint =>
      'RTSP connection failed. If QGC works but AGC fails, try H.264 or enable RTSP over TCP';

  @override
  String get videoStreamInitTimeout =>
      'Video stream initialization timed out. Please check RTSP address/network';

  @override
  String videoPlaybackError(Object error) {
    return 'Video playback error: $error';
  }

  @override
  String get enterStandbyMode => 'Enter Standby Mode';

  @override
  String get fileNotExists => 'File Not Exists';

  @override
  String get homeCommandSent => 'Home Command Sent';

  @override
  String get horizontalMotorUnlocked => 'Horizontal Motor Unlocked';

  @override
  String get knowledgeBaseEntries => 'Knowledge Base Entries';

  @override
  String get knowledgeBaseEntryDeleted => 'Knowledge Base Entry Deleted';

  @override
  String get knowledgeBaseManagement => 'Knowledge Base Management';

  @override
  String get knowledgeBaseTip =>
      'Tip:\n• Support automatic content fetching from web URLs\n• Support adding from local Markdown/Text files\n• Knowledge base content will be used for AI Q&A, can answer common questions without API Key\n• It is recommended to use the quick import button to import common documents first';

  @override
  String get leftLarge => 'Left Large';

  @override
  String get leftSmall => 'Left Small';

  @override
  String get loadFromFileFailed => 'Load From File Failed';

  @override
  String get loadingContentFromFile => 'Loading content from file...';

  @override
  String get longitudeRange => 'Longitude Range';

  @override
  String get maxPages => 'Max Pages:';

  @override
  String get motorTestInstructions =>
      'After setting the test duration and throttle percentage, click the \"Test\" button to start motor testing. Please ensure you have removed all propellers first.';

  @override
  String motorsDetected(int count, String channels) {
    return 'Detected $count motors: $channels';
  }

  @override
  String get noAvailableFrequencyScanned => 'No Available Frequency Scanned';

  @override
  String get noAvailableOsdItems => 'No Available OSD Items';

  @override
  String get noDownloadedDemData =>
      'No downloaded DEM data yet.\nTap \"Download All\" to start.';

  @override
  String get noKnowledgeBaseEntries =>
      'No Knowledge Base Entries\nClick \"Add from URL\" or \"Add from File\" above to add content';

  @override
  String get noMotorConfigurationDetected =>
      'No testable motor outputs found. Set SERVO*_FUNCTION to Motor1–8 (33–40). Motor test supports multirotor or VTOL lift motors only; fixed-wing cruise throttle is not supported.';

  @override
  String get motorTestScopeNote =>
      'Motor test supports multirotor or QuadPlane VTOL lift motors (SERVO*_FUNCTION=Motor1–8) only. Fixed-wing cruise throttle outputs cannot be tested here.';

  @override
  String get notConnectedCannotUpgrade =>
      'Device not connected, cannot upgrade firmware';

  @override
  String get osdLayoutChangesCancelled => 'OSD Layout Changes Cancelled';

  @override
  String get parameter => 'Parameter';

  @override
  String get pleaseEnterApiKey => 'Please Enter API Key';

  @override
  String get preparingUpgrade => 'Preparing Upgrade';

  @override
  String get privacyPolicyText =>
      'Welcome to AGC Ground Station (the \"App\"). This policy explains what personal information we collect, how we use, store and protect it, and the rights you have. By using the App you confirm that you have read and agree to this policy.\n\n1. Information we collect\na) Account information: email address, phone number, nickname and password provided at registration (passwords are stored encrypted and cannot be read by us). You may optionally upload an avatar.\nb) Location: with your permission, we access your device\'s precise location while you are using the App, to show your position on the map, plan waypoints and scan for nearby devices. The App does not track your location in the background.\nc) Flight and device data: flight logs, parameter configuration files and firmware files you import or upload, plus device identifiers and telemetry produced when connecting to an aircraft.\nd) Community content: posts, images, shared configurations and comments you publish in the community.\ne) After-sales information: order number, contact name, phone number, shipping address and photos you submit with a service ticket.\nf) Diagnostics: crash logs generated locally on your device, uploaded only when you actively export or report them.\n\n2. How we use information\n- To provide core features: sign-in, device connection, flight control, parameter tuning and firmware updates;\n- To display your community content and to operate reporting and blocking mechanisms;\n- To process after-sales tickets, point redemptions and order enquiries;\n- To diagnose crashes and improve stability.\n\n3. Third-party services and data sharing\nWe do not sell your personal information. Necessary data is sent to third parties only in the following cases:\n- Tencent Yuanqi (AI assistant): the question text and related context you send, used to generate answers. Please do not include sensitive personal information in your questions.\n- Tianditu / Google Maps: map tile requests carry the current map viewport.\n- CAAC UOM system: only after you enable \"UOM reporting\" and enter your own credentials, flight identification and location data is reported at the frequency you configure. The reporting entity and compliance responsibility remain yours.\n- Terrain elevation services (open-elevation / SRTM): coordinate points are sent to query elevation during waypoint planning and terrain analysis. These requests may reach servers outside your region; no request is made when offline DEM data is available on the device.\n- Our own servers: for sign-in, community, after-sales and configuration sharing.\n- System services: when you use system share, map navigation and similar features.\n\n4. Storage and retention\n- Account data is retained until you delete your account; deleted or anonymised within 30 days afterwards.\n- Community content is retained until you delete it or close your account.\n- After-sales tickets, orders and redemption records are retained for the period required by law.\n- Crash logs remain on your device by default.\n\n5. Your rights\n- Access and correction: view and edit your nickname, avatar, phone number and password in Account Settings.\n- Deletion: Account Settings > Delete Account permanently deletes your account and associated personal data (except transaction records we are legally required to keep).\n- Withdraw consent: you can disable location, photo library, microphone and Bluetooth permissions in system settings. The related features will stop working, other features are unaffected.\n- Community controls: delete your own posts and comments, and block other users.\n\n6. Minors\nThe App is intended for adult users capable of operating a drone. Users under 18 must use it under the guidance of a guardian and comply with local rules on minors operating drones.\n\n7. Data security\nWe protect your information with access controls and encrypted password storage. Please note that video transmission and local-network device communication may rely on the device\'s own security mechanisms.\n\n8. Contact us\nFor questions about this policy, to exercise your rights, or to check the status of a deletion request, contact contact@example.com. We respond within 15 business days.\n\n9. Changes\nUpdated versions are published in the App, and material changes are announced with an in-app dialog. Continued use constitutes acceptance.';

  @override
  String get prompt => 'Prompt';

  @override
  String get quickImportArduPilot => 'Quick Import: ArduPilot';

  @override
  String get quickImportFeidan => 'Quick Import: Feidan Technology';

  @override
  String get recommendedVersion => 'Recommended Version';

  @override
  String get refresh => 'Refresh';

  @override
  String get refreshCacheInformation => 'Refresh Cache Information';

  @override
  String get relayBoard => 'Relay Board';

  @override
  String get returnToZero => 'Return to Zero';

  @override
  String get rightLarge => 'Right Large';

  @override
  String get rightSmall => 'Right Small';

  @override
  String get saveFailedPleaseRetry => 'Save Failed, Please Retry';

  @override
  String get scan => 'Scan';

  @override
  String get scanTimeoutPleaseRetry => 'Scan Timeout, Please Retry';

  @override
  String get scanning => 'Scanning';

  @override
  String get scanningPleaseWait => 'Scanning, Please Wait';

  @override
  String get screenUi => 'Screen UI';

  @override
  String get selectDemDownloadRegion => 'Select DEM Download Region';

  @override
  String selectFirmwareFileFor(String type) {
    return 'Select firmware file for $type';
  }

  @override
  String get selectFrequency => 'Select Frequency';

  @override
  String get selectRegionToDownload => 'Select Region to Download';

  @override
  String get downloadAllDemData => 'Download All';

  @override
  String confirmDownloadAllDemData(String size) {
    return 'Download DEM data for the full China region (about $size MB) for 3D flight log terrain?\n\nContinue?';
  }

  @override
  String get sendFailedPleaseCheckConnection =>
      'Send Failed, Please Check Connection';

  @override
  String get setHome => 'Set Home';

  @override
  String get setHomeLocation => 'Set Home Location';

  @override
  String get signal => 'Signal';

  @override
  String get standby => 'Standby';

  @override
  String get standbyCommandSent => 'Standby Command Sent';

  @override
  String get standbyMode => 'Standby Mode';

  @override
  String get startBatchImport => 'Start Batch Import';

  @override
  String get successfullyAddedFromFile => 'Add from File';

  @override
  String get systemStatus => 'System Status';

  @override
  String get tagsHint => 'parameter,settings,calibration';

  @override
  String get tagsOptional => 'Tags (optional, comma-separated)';

  @override
  String get titleOptional => 'Title (Optional, auto-extracted from webpage)';

  @override
  String get unableToOpenWebPage => 'Unable to Open Web Page';

  @override
  String get unlockFailed => 'Unlock Failed';

  @override
  String get upgradeComplete => 'Upgrade Complete';

  @override
  String get upgradeFailed => 'Upgrade Failed';

  @override
  String get upgradeInProgressDoNotRepeat =>
      'Upgrade in progress, do not repeat operation';

  @override
  String upgrading(int progress) {
    return 'Upgrading: $progress%';
  }

  @override
  String upgradingFirmware(String type) {
    return 'Upgrading $type firmware';
  }

  @override
  String get verificationError => 'Verification process error';

  @override
  String get videoSourceType => 'Video Source Type';

  @override
  String get warningDoNotDisconnectDuringUpgrade =>
      'Warning: Do not disconnect during upgrade!';

  @override
  String get webUrl => 'Web URL';

  @override
  String get webpage => 'Webpage';

  @override
  String get websiteUrl =>
      'Website URL (will automatically fetch all sub-links)';

  @override
  String get success => 'Success';

  @override
  String get failed => 'Failed';

  @override
  String get disarm => 'Disarm';

  @override
  String get noEmergencyControlRecords => 'No Emergency Control Records';

  @override
  String get reason => 'Reason';

  @override
  String daysAgo(int days) {
    return '$days days ago';
  }

  @override
  String hoursAgo(int hours) {
    return '$hours hours ago';
  }

  @override
  String minutesAgo(int minutes) {
    return '$minutes minutes ago';
  }

  @override
  String get justNow => 'Just now';

  @override
  String get flightControllerCalibrationComplete =>
      'Flight Controller Calibration Complete';

  @override
  String get xCoordinate => 'X Coordinate';

  @override
  String get yCoordinate => 'Y Coordinate';

  @override
  String get parameterRange => 'Range';

  @override
  String get setButton => 'Set';

  @override
  String get dfuDevice => 'DFU Device';

  @override
  String get rtspStream => 'RTSP Stream';

  @override
  String get openIpcSettings => 'OpenIpc Settings';

  @override
  String get mavlinkData => 'MAVLink Data';

  @override
  String get aiSettings => 'AI Settings';

  @override
  String get afterSales => 'After-Sales';

  @override
  String get afterSalesSubmit => 'Submit';

  @override
  String get afterSalesQuery => 'Query Progress';

  @override
  String get afterSalesOrderNo => 'Order No.';

  @override
  String get afterSalesOrderNoHint => 'Enter order number';

  @override
  String get afterSalesOrderNoRequired => 'Please enter order number';

  @override
  String get afterSalesProductType => 'Product Type';

  @override
  String get afterSalesProductTypeHint => 'Enter product type';

  @override
  String get afterSalesProductTypeRequired => 'Please enter product type';

  @override
  String get afterSalesReturnTrackingNo => 'Return Tracking No.';

  @override
  String get afterSalesReturnTrackingHint => 'Enter return tracking number';

  @override
  String get afterSalesReturnTrackingRequired =>
      'Please enter return tracking number';

  @override
  String get afterSalesProductPhotos => 'Product Photos';

  @override
  String get afterSalesPhotoProductPhysical => 'Product Photo (Required)';

  @override
  String get afterSalesPhotoOrderScreenshot => 'Order Screenshot (Required)';

  @override
  String get afterSalesPhotoExtras => 'Extra Photos (Optional)';

  @override
  String get afterSalesPhotosRequired =>
      'Please upload product photo and order screenshot';

  @override
  String get afterSalesSelectPhoto => 'Select Photo';

  @override
  String get afterSalesSelectPhotos => 'Select Photos';

  @override
  String get afterSalesSubmitButton => 'Submit';

  @override
  String get afterSalesSubmitSuccess => 'Submitted successfully';

  @override
  String get afterSalesSubmitFailed => 'Submit failed';

  @override
  String get afterSalesQueryButton => 'Query';

  @override
  String get afterSalesMyList => 'My After-Sales';

  @override
  String get afterSalesStatusSubmitted => 'Submitted';

  @override
  String get afterSalesStatusReturningToService => 'Returning to Factory';

  @override
  String get afterSalesStatusInspecting => 'Inspecting';

  @override
  String get afterSalesStatusReturningToCustomer => 'On the Way Back';

  @override
  String get afterSalesStatusCompleted => 'Completed';

  @override
  String get afterSalesConfirmComplete => 'Confirm Complete';

  @override
  String get afterSalesRepairResult => 'Repair Result';

  @override
  String get afterSalesContactName => 'Contact Name';

  @override
  String get afterSalesContactNameHint => 'Enter contact name';

  @override
  String get afterSalesContactPhone => 'Phone';

  @override
  String get afterSalesContactPhoneHint => 'Enter phone number';

  @override
  String get afterSalesShippingAddress => 'Shipping Address';

  @override
  String get afterSalesShippingAddressHint =>
      'Enter shipping address for return';

  @override
  String get afterSalesDamageDescription => 'Problem Description';

  @override
  String get afterSalesDamageDescriptionHint =>
      'Describe the fault, damage, etc. to help us process quickly';

  @override
  String get afterSalesContactInfoSection => 'Contact & Shipping';

  @override
  String get aiServiceType => 'AI Service Type';

  @override
  String get localKnowledgeBase => 'Local Knowledge Base (Free)';

  @override
  String get localKnowledgeBaseTitle => 'Local Knowledge Base';

  @override
  String get localKnowledgeBaseDescription =>
      'Use local knowledge base to answer questions, no API Key needed, completely free';

  @override
  String get deepSeekAI => 'DeepSeek AI (Requires API Key)';

  @override
  String get deepSeekAIDescription =>
      'Use DeepSeek AI for enhanced answers, requires API Key configuration';

  @override
  String get localKnowledgeBaseMode =>
      'Local Knowledge Base Mode:\n• Completely free, no API Key needed\n• Based on imported documents and web content\n• Recommended to import ArduPilot and Feidan Technology documents in batches first\n• More content can be added in \"Knowledge Base Management\"';

  @override
  String get deepSeekAIMode =>
      'DeepSeek AI Mode:\n• Requires API Key configuration\n• Provides more intelligent answers\n• Can be used in combination with local knowledge base';

  @override
  String get rollChannel => 'Roll';

  @override
  String get pitchChannel => 'Pitch';

  @override
  String get yawChannel => 'Yaw';

  @override
  String get throttleChannel => 'Throttle';

  @override
  String get aileronChannel => 'Aileron';

  @override
  String get elevatorChannel => 'Elevator';

  @override
  String get rudderChannel => 'Rudder';

  @override
  String get flightModeNotSet => 'Not Set';

  @override
  String get gyroscope => 'Gyroscope';

  @override
  String get gyroscope2 => 'Gyroscope 2';

  @override
  String get accelerometer => 'Accelerometer';

  @override
  String get accelerometer2 => 'Accelerometer 2';

  @override
  String get compass => 'Compass';

  @override
  String get esc => 'ESC';

  @override
  String get compass2 => 'Compass 2';

  @override
  String get barometer => 'Barometer';

  @override
  String get gps => 'GPS';

  @override
  String get calibrated => 'Calibrated';

  @override
  String get notCalibrated => 'Not Calibrated';

  @override
  String get statusUnknown => 'Status unknown';

  @override
  String get detectedStatusUnknown => 'Detected (Status unknown)';

  @override
  String get detectedNotEnabled => 'Detected (Not Enabled)';

  @override
  String get battery1Monitor => 'Battery 1 Monitor';

  @override
  String get battery2Monitor => 'Battery 2 Monitor';

  @override
  String get battery1Capacity => 'Battery 1 Capacity';

  @override
  String get battery2Capacity => 'Battery 2 Capacity';

  @override
  String get gcsFailsafe => 'GCS Failsafe';

  @override
  String get ekfFailsafe => 'EKF Failsafe';

  @override
  String get battery1LowFailsafe => 'Battery 1 Low Failsafe';

  @override
  String get battery1CriticalFailsafe => 'Battery 1 Critical Failsafe';

  @override
  String get battery2LowFailsafe => 'Battery 2 Low Failsafe';

  @override
  String get battery2CriticalFailsafe => 'Battery 2 Critical Failsafe';

  @override
  String get rtl => 'RTL';

  @override
  String get gpsLocked => 'Locked';

  @override
  String get gpsNotLocked => 'Not Locked';

  @override
  String get satellites => 'satellites';

  @override
  String get compassSelection => 'Compass Selection (Multiple):';

  @override
  String get compassNotDetected => 'No Compass Detected';

  @override
  String get defaultValue => 'Default';

  @override
  String get aircraftOrientation => 'Aircraft Orientation (AHRS_ORIENTATION):';

  @override
  String get airspeedInformation => 'Airspeed Information:';

  @override
  String get model => 'Model';

  @override
  String get enableAirspeed => 'Enable Airspeed';

  @override
  String get airspeedCalibrationInstruction1 =>
      '1. Ensure the airspeed tube is not blocked and connected properly';

  @override
  String get airspeedCalibrationInstruction2 =>
      '2. The aircraft is in a stationary state';

  @override
  String get airspeedCalibrationInstruction3 =>
      '3. Calibrate in a windless environment (wind speed < 3 m/s)';

  @override
  String get airspeedCalibrationInstruction4 =>
      '4. Click \"Start Calibration\"';

  @override
  String get airspeedCalibrationInstruction5 =>
      '5. Important: The airspeed tube must remain open and not be blocked';

  @override
  String get airspeedCalibrationInstruction6 =>
      '6. Until calibration is complete (usually takes 5-10 seconds)';

  @override
  String get rcCalibrationInstructions => 'Calibration Instructions';

  @override
  String get rcCalibrationInstruction1 =>
      '1. After clicking \"Start Calibration\", move all joysticks and switches to their extreme positions';

  @override
  String get rcCalibrationInstruction2 =>
      '2. Observe the red bar reaching the boundary, record the maximum and minimum values';

  @override
  String get rcCalibrationInstruction3 =>
      '3. Click the \"Save Calibration\" button, the system will automatically record the mid-value and save the result';

  @override
  String get saving => 'Saving...';

  @override
  String get statusColon => 'Status: ';

  @override
  String voiceRecognized(String text) {
    return 'Recognized: $text';
  }

  @override
  String voiceCommand(String command) {
    return 'Command: $command';
  }

  @override
  String voiceError(String error) {
    return 'Error: $error';
  }

  @override
  String get voiceCommandLeft => 'Turn Left';

  @override
  String get voiceCommandRight => 'Turn Right';

  @override
  String get voiceCommandForward => 'Forward';

  @override
  String get voiceCommandBackward => 'Backward';

  @override
  String get voiceCommandAscend => 'Ascend';

  @override
  String get voiceCommandDescend => 'Descend';

  @override
  String get voiceCommandHoldAltitude => 'Hold Altitude';

  @override
  String get voiceCommandRtl => 'Return to Launch';

  @override
  String get voiceCommandLand => 'Land';

  @override
  String get voiceCommandHover => 'Hover';

  @override
  String get voiceCommandAltHold => 'Altitude Hold';

  @override
  String get voiceCommandGuided => 'Guided';

  @override
  String get voiceCommandArm => 'Arm';

  @override
  String get voiceCommandDisarm => 'Disarm';

  @override
  String get voiceCommandUnknown => 'Unknown Command';

  @override
  String get voiceCommandValidationFailed =>
      'Command validation failed: Current state does not allow this command';

  @override
  String get voiceCommandExecutionSuccess => 'Execution successful';

  @override
  String get voiceCommandExecutionFailed => 'Execution failed';

  @override
  String get voiceListening => 'Listening...';

  @override
  String get voiceNotListening => 'Not Listening';

  @override
  String get voiceStopListening => 'Stop Listening';

  @override
  String get voiceStartListening => 'Start Listening';

  @override
  String get webviewInitFailed => 'WebView initialization failed';

  @override
  String get webviewWindowsRequiresWebview2 =>
      'Windows platform requires WebView2 runtime support.';

  @override
  String get webviewInstallWebview2Step1 =>
      '1. Ensure Microsoft Edge WebView2 runtime is installed';

  @override
  String get webviewInstallWebview2Step2 => '2. Run: flutter pub get';

  @override
  String get webviewInstallWebview2Step3 => '3. Rebuild and launch the app';

  @override
  String get setupFailedCheckConnection =>
      'Setup failed, please check connection';

  @override
  String get firmwareUpgradeComplete => 'Firmware upgrade complete!';

  @override
  String get deviceWillAutoReboot => 'Device will automatically reboot';

  @override
  String get gpsStatus => 'GPS Status';

  @override
  String get satellitesUnit => 'satellites';

  @override
  String get loadingBinFile => 'Load BIN File';

  @override
  String get loadingBinFileProgress => 'Loading...';

  @override
  String get binFileLoadSuccess => 'BIN file loaded successfully';

  @override
  String get demDataDownloadComplete => 'DEM data download complete';

  @override
  String get demTerrainDataManagement => 'DEM Terrain Data Management';

  @override
  String get terrainDataManagement => 'Terrain Data Management';

  @override
  String get demTerrainTab => 'DEM (3D replay)';

  @override
  String get srtmTerrainTab => 'SRTM (FC terrain)';

  @override
  String get terrainLoadProgress => 'Terrain load progress';

  @override
  String get terrainLoadComplete => 'Complete';

  @override
  String get terrainLoadFailed => 'Terrain load failed';

  @override
  String get srtmPrefetchChina => 'Prefetch China region';

  @override
  String get srtmPrefetchChinaTitle => 'Prefetch SRTM tiles';

  @override
  String get srtmPrefetchChinaMessage =>
      'Download SRTM3 elevation tiles needed for mainland China (about one 1°×1° tile per degree). Used for the MAVLink terrain protocol. Large download; use Wi-Fi if possible. Continue?';

  @override
  String get srtmDownloading => 'Downloading SRTM tiles…';

  @override
  String get srtmDownloadComplete => 'SRTM tiles downloaded';

  @override
  String get srtmNoTilesCached => 'No SRTM tiles cached';

  @override
  String get srtmConfirmClearCache => 'Clear all cached SRTM tiles?';

  @override
  String srtmCacheSummary(int count, String sizeMb) {
    return '$count tiles cached, $sizeMb MB total';
  }

  @override
  String daysAgoUsed(int days) {
    return 'Used $days days ago';
  }

  @override
  String get urlFormatIncorrect =>
      'URL format is incorrect, please start with http:// or https://';

  @override
  String get aiAssistant => 'AI Assistant';

  @override
  String get aiTutorial => 'AI Tuning Tutorial';

  @override
  String get aiTuning => 'AI Tuning';

  @override
  String get openInSystemBrowser => 'Open in System Browser';

  @override
  String get inputYourQuestion => 'Enter your question...';

  @override
  String get send => 'Send';

  @override
  String get view3d => '3D View';

  @override
  String channelConfigNotImplemented(String modelName) {
    return 'Channel configuration for $modelName is not yet implemented';
  }

  @override
  String get quad4Plus1Tail => '4+1 VTOL (Tail)';

  @override
  String get quad4Plus2Tilt => '4+2 Tilt (Tail)';

  @override
  String get apiKeyValidationSuccess => 'API Key validation successful!';

  @override
  String get apiKeyValidationFailed =>
      'API Key validation failed, please check if it is correct';

  @override
  String apiKeyValidationError(String error) {
    return 'Validation error: $error';
  }

  @override
  String get apiKeySaved => 'API Key saved';

  @override
  String get apiKeyCleared => 'API Key cleared';

  @override
  String get confirmClearApiKeyMessage =>
      'Are you sure you want to clear the API Key? AI features will be unavailable after clearing.';

  @override
  String get featureSwitches => 'Feature Switches';

  @override
  String get enableAIFeature => 'Enable AI Feature';

  @override
  String get enableAIFeatureDescription =>
      'When enabled, AI assistant floating button and related features will be displayed';

  @override
  String get aiParameterValidation => 'AI Parameter Validation';

  @override
  String get aiParameterValidationDescription =>
      'When enabled, parameter detection will use AI for deep analysis';

  @override
  String get aiParameterValidationNotSupported =>
      'This page does not support AI parameter validation';

  @override
  String get aiSmartQA => 'AI Smart Q&A';

  @override
  String get aiSmartQADescription =>
      'When enabled, smart Q&A will use AI to enhance answers';

  @override
  String get aiReplySpeech => 'Speak AI replies';

  @override
  String get aiReplySpeechDescription =>
      'After each AI answer, read it aloud with text-to-speech. Requires voice broadcast enabled and device TTS support.';

  @override
  String get aiVoiceInput => 'Voice input';

  @override
  String get aiVoiceInputStop => 'Stop listening';

  @override
  String get aiVoiceInputUnavailable =>
      'Voice input is not available on this platform';

  @override
  String get aiVoiceInputInitFailed =>
      'Speech recognition unavailable. Check microphone and permissions.';

  @override
  String get aiRequiresLogin => 'Please sign in';

  @override
  String get aiRequiresLoginDescription =>
      'After signing in, you can enable and use AI Q&A, parameter validation, tuning suggestions, and more.';

  @override
  String get aiRequiresLoginToUse => 'Please sign in to use AI features.';

  @override
  String get knowledgeBaseSupportedContent =>
      'Supported content:\n• Auto-fetch content from web URLs\n• Add from local Markdown/Text files\n• Manually add custom content';

  @override
  String get deepSeekProvidesPowerfulAI =>
      'DeepSeek provides powerful AI capabilities:';

  @override
  String get enhancedParameterValidation =>
      'Enhanced parameter validation with more accurate suggestions';

  @override
  String get smartQA =>
      'Smart Q&A to answer flight controller related questions';

  @override
  String get sufficientFreeQuota =>
      'Sufficient free quota, suitable for daily use';

  @override
  String get apiKeyConfiguration => 'API Key Configuration';

  @override
  String get configured => 'Configured';

  @override
  String get notConfigured => 'Not Configured';

  @override
  String get pleaseEnterDeepSeekApiKey => 'Please enter DeepSeek API Key';

  @override
  String get knowledgeBaseImportProgress => 'Knowledge Base Import Progress';

  @override
  String get importing => 'Importing...';

  @override
  String get instructions => 'Instructions';

  @override
  String get instructionStep1 =>
      'Visit DeepSeek platform to register an account';

  @override
  String get instructionStep2 => 'Create API Key on API Keys page';

  @override
  String get instructionStep3 =>
      'Copy API Key and paste it into the input field above';

  @override
  String get instructionStep4 =>
      'Click \"Test Connection\" to validate API Key';

  @override
  String get instructionStep5 => 'Click \"Save\" after successful validation';

  @override
  String get apiKeySecurityNotice =>
      'API Key will be securely stored locally on the device and will not be uploaded to the server. Please keep your API Key safe and do not share it with others.';

  @override
  String get apiProvider => 'API Provider';

  @override
  String apiProviderSwitchedTo(String name) {
    return 'API provider switched to: $name';
  }

  @override
  String get takeoffSettings => 'Takeoff Settings';

  @override
  String get landingSettings => 'Landing Settings';

  @override
  String get otherSettings => 'Other Settings';

  @override
  String get tiltSettings => 'Tilt Settings';

  @override
  String get transitionSettings => 'Transition Settings';

  @override
  String get assistSettings => 'Assist Settings';

  @override
  String get motorSettings => 'Motor Settings';

  @override
  String get rateLimitSettings => 'Rate Limits';

  @override
  String get speedAndAngleSettings => 'Speed and Angle Settings';

  @override
  String get loiterSettings => 'Loiter Settings';

  @override
  String get verticalSpeedSettings => 'Vertical Speed Settings';

  @override
  String get waypointNavigationSettings => 'Waypoint Navigation Settings';

  @override
  String get copterPilotModeSettings => 'Pilot mode speeds';

  @override
  String get copterPilotSpeedHorizontal => 'Max horizontal speed (pilot)';

  @override
  String get copterPilotSpeedHorizontalDescription =>
      'PILOT_SPEED: maximum horizontal speed in Stabilize/AltHold/Loiter pilot input (cm/s, ArduCopter).';

  @override
  String get copterPilotClimbSpeed => 'Max climb speed (pilot)';

  @override
  String get copterPilotClimbSpeedDescription =>
      'PILOT_SPEED_UP: maximum climb rate from pilot stick (cm/s).';

  @override
  String get copterPilotDescentSpeed => 'Max descent speed (pilot)';

  @override
  String get copterPilotDescentSpeedDescription =>
      'PILOT_SPEED_DN: maximum descent rate from pilot stick (cm/s).';

  @override
  String get copterPilotAccelVertical => 'Max vertical acceleration (pilot)';

  @override
  String get copterPilotAccelVerticalDescription =>
      'PILOT_ACCEL_Z: maximum vertical acceleration from pilot stick (cm/s²).';

  @override
  String get copterRtlReturnSpeed => 'RTL return speed';

  @override
  String get copterRtlReturnSpeedDescription =>
      'RTL_SPEED: horizontal speed when RTL is active (cm/s). 0 means use WPNAV speed.';

  @override
  String get copterLandSettings => 'Landing settings';

  @override
  String get copterLandSpeed => 'Land speed';

  @override
  String get copterLandSpeedDescription =>
      'Final-stage vertical descent speed in LAND/RTL (LAND_SPD_MS in m/s; legacy LAND_SPEED in cm/s)';

  @override
  String get copterLandSpeedHigh => 'Land speed (high phase)';

  @override
  String get copterLandSpeedHighDescription =>
      'First-stage descent speed; 0 uses waypoint descent speed (WPNAV_SPEED_DN)';

  @override
  String get copterAcroRateSettings => 'Acro rate limits';

  @override
  String get copterAcroRollRate => 'Acro max roll rate';

  @override
  String get copterAcroRollRateDescription =>
      'MC_ACRO_R_RATE: maximum roll rate in Acro mode (deg/s).';

  @override
  String get copterAcroPitchRate => 'Acro max pitch rate';

  @override
  String get copterAcroPitchRateDescription =>
      'MC_ACRO_P_RATE: maximum pitch rate in Acro mode (deg/s).';

  @override
  String get copterAcroYawRate => 'Acro max yaw rate';

  @override
  String get copterAcroYawRateDescription =>
      'MC_ACRO_Y_RATE: maximum yaw rate in Acro mode (deg/s).';

  @override
  String get inavTabSetup => 'Status';

  @override
  String get inavTabCalibration => 'Calibration';

  @override
  String get inavTabMixer => 'Mixer';

  @override
  String get inavTabOutputs => 'Outputs';

  @override
  String get inavTabPorts => 'Ports';

  @override
  String get inavTabConfiguration => 'Configuration';

  @override
  String get inavTabFailsafe => 'Failsafe';

  @override
  String get inavTabPidTuning => 'Tuning';

  @override
  String get inavTabAdvancedTuning => 'Advanced Tuning';

  @override
  String get inavTabProgramming => 'Programming';

  @override
  String get inavTabReceiver => 'Receiver';

  @override
  String get inavTabModes => 'Modes';

  @override
  String get inavTabAdjustments => 'Adjustments';

  @override
  String get inavTabGps => 'GPS';

  @override
  String get inavTabMagnetometer => 'Magnetometer';

  @override
  String get inavMagHelp =>
      'Board alignment and compass calibration. Heading/Pitch/Roll values according to saved settings. North=0, East=90, South=180, West=270. Rotate the craft slowly on all axes when calibrating.';

  @override
  String get inavMagCalibrate => 'Calibrate compass';

  @override
  String get inavMagBoardAlignment => 'Board alignment (align_board_*)';

  @override
  String get inavMagBoardInfo =>
      'Board sensor orientation: align_board_roll, align_board_pitch, align_board_yaw.';

  @override
  String get inavMagRoll => 'Roll';

  @override
  String get inavMagPitch => 'Pitch';

  @override
  String get inavMagYaw => 'Yaw';

  @override
  String get inavTabMissionControl => 'Mission Control';

  @override
  String get inavTabOsd => 'OSD';

  @override
  String get inavTabLedStrip => 'LED Strip';

  @override
  String get inavTabSensors => 'Sensors';

  @override
  String get inavTabLogging => 'Tethered Logging';

  @override
  String get inavLoggingNote =>
      'Data will be logged in this tab <span style=\"color: red\">only</span>, leaving the tab will <span style=\"color: red\">cancel</span> logging and application will return to its normal <strong>\"configurator\"</strong> state.<br /> You are free to select the global update period, data will be written into the log file every <strong>1</strong> second for performance reasons.';

  @override
  String get inavLoggingSamplesSaved => 'Samples Saved:';

  @override
  String get inavLoggingLogSize => 'Log Size:';

  @override
  String get inavLoggingSpeed => 'Sample interval';

  @override
  String get inavLoggingStart => 'Start Logging';

  @override
  String get inavLoggingStop => 'Stop Logging';

  @override
  String get inavLoggingButtonLogFile => 'Select Log File';

  @override
  String get inavLoggingErrorOneProperty =>
      'Please select at least one property to log';

  @override
  String get inavLoggingErrorLogFile => 'Please select log file';

  @override
  String get inavLoggingErrorNotConnected =>
      'You need to <strong>connect</strong> first';

  @override
  String get inavTabOnboardLogging => 'Blackbox';

  @override
  String get inavTabCli => 'CLI';

  @override
  String get inavRefresh => 'Refresh';

  @override
  String get inavSave => 'Save';

  @override
  String get inavSaving => 'Saving…';

  @override
  String get inavReadOnly => 'Read only';

  @override
  String get inavCapabilities => 'Capabilities';

  @override
  String get inavConfiguratorVersion => 'Configurator version';

  @override
  String get inavFcFirmwareVersion => 'FC firmware version';

  @override
  String get inavSensorStatusGyro => 'Gyroscope';

  @override
  String get inavSensorStatusGyroShort => 'Gyro';

  @override
  String get inavSensorStatusAccel => 'Accelerometer';

  @override
  String get inavSensorStatusAccelShort => 'Accel';

  @override
  String get inavSensorStatusBaro => 'Barometer';

  @override
  String get inavSensorStatusBaroShort => 'Baro';

  @override
  String get inavSensorStatusMag => 'Magnetometer';

  @override
  String get inavSensorStatusMagShort => 'Mag';

  @override
  String get inavSensorStatusGps => 'GPS';

  @override
  String get inavSensorStatusGpsShort => 'GPS';

  @override
  String get inavSensorStatusSonar => 'Sonar / Range finder';

  @override
  String get inavSensorStatusSonarShort => 'Sonar';

  @override
  String get inavSensorAirspeed => 'Airspeed';

  @override
  String get inavSensorAirspeedShort => 'Speed';

  @override
  String get inavSensorOpticalFlow => 'Optical flow';

  @override
  String get inavSensorOpticalFlowShort => 'Flow';

  @override
  String get inavSensorDataFlashNotFound => 'No dataflash chip found';

  @override
  String get inavSensorDataFlashFreeSpace => 'Dataflash: free ';

  @override
  String get inavGpsStatus => 'GPS status';

  @override
  String get inavSensorsTitle => 'Sensors';

  @override
  String get inavBlackboxTitle => 'Blackbox';

  @override
  String get inavPortsTitle => 'Ports';

  @override
  String get inavFailsafeTitle => 'Failsafe';

  @override
  String get inavOsdTitle => 'OSD';

  @override
  String get inavAdjustmentsTitle => 'Adjustments';

  @override
  String get inavAdjustmentsNoDataHint =>
      'No adjustment data. Check connection or refresh.';

  @override
  String get inavProgrammingPlaceholder =>
      'INAV Programming: JavaScript script editing and upload not implemented yet.';

  @override
  String get inavTabSearch => 'Search';

  @override
  String get inavSearchHint => 'Search settings...';

  @override
  String get inavSearchNoResults => 'No matching settings found';

  @override
  String get inavProgrammingLogicConditions => 'Logic Conditions';

  @override
  String get inavProgrammingPidControllers => 'PID Controllers';

  @override
  String get inavNoLogicConditions => 'No logic conditions';

  @override
  String get inavNoProgrammablePids => 'No programmable PIDs';

  @override
  String get inavLogicId => '#';

  @override
  String get inavLogicEnabled => 'Enabled';

  @override
  String get inavLogicOp => 'Op';

  @override
  String get inavLogicAType => 'AType';

  @override
  String get inavLogicAVal => 'AVal';

  @override
  String get inavLogicBType => 'BType';

  @override
  String get inavLogicBVal => 'BVal';

  @override
  String get inavLogicActivator => 'Activator';

  @override
  String get inavLogicFlags => 'Flags';

  @override
  String get inavPidId => '#';

  @override
  String get inavPidEnabled => 'Enabled';

  @override
  String get inavPidSetpoint => 'Setpoint';

  @override
  String get inavPidMeasurement => 'Measurement';

  @override
  String get inavPidP => 'P';

  @override
  String get inavPidI => 'I';

  @override
  String get inavPidD => 'D';

  @override
  String get inavPidFF => 'FF';

  @override
  String get inavPidOutput => 'Output';

  @override
  String get inavPidTabMain => 'Main PID Gain';

  @override
  String get inavPidTabOther => 'Additional PID Gain';

  @override
  String get inavPidTabRates => 'Rates & Expo';

  @override
  String get inavPidTabFilters => 'Filters';

  @override
  String get inavPidTabMechanics => 'Mechanics';

  @override
  String get inavPidSelectDefaults => 'Select defaults';

  @override
  String get inavPidResetController => 'Reset PID';

  @override
  String get inavPidAxisRoll => 'Roll';

  @override
  String get inavPidAxisPitch => 'Pitch';

  @override
  String get inavPidAxisYaw => 'Yaw';

  @override
  String get inavPidProportional => 'Proportional (P)';

  @override
  String get inavPidIntegral => 'Integral (I)';

  @override
  String get inavPidDerivative => 'Derivative (D)';

  @override
  String get inavPidFeedForward => 'Feedforward';

  @override
  String get inavPidNoData => 'PID data not loaded';

  @override
  String get inavPidOtherTitle => 'Other PIDs';

  @override
  String get inavPidFiltersTitle => 'Filters';

  @override
  String get inavPidMechanicsTitle => 'Mechanics';

  @override
  String get inavPidRatesTitle => 'Rates & Expo';

  @override
  String get inavEzTuneTitle => 'EZ Tune';

  @override
  String get inavEzTuneEnabledTips =>
      'When enabled, Ez Tune overrides multiple INAV settings to simplify tuning with 7 sliders. Good for new users and quick tuning. Not recommended for advanced builds as it overrides all settings; PID settings on this tab will be overridden when Ez Tune is enabled.';

  @override
  String get inavEzTuneEnable => 'Enable';

  @override
  String get inavPreview => 'Preview';

  @override
  String get inavConfiguration => 'Configuration';

  @override
  String get inavEscProtocol => 'ESC protocol';

  @override
  String get inavServoRate => 'Servo rate';

  @override
  String get inav3dDeadbandLow => '3D deadband low';

  @override
  String get inav3dDeadbandHigh => '3D deadband high';

  @override
  String get inav3dNeutral => '3D neutral';

  @override
  String get inavMotors => 'Motors';

  @override
  String get inavMaster => 'Master';

  @override
  String get inavName => 'Name';

  @override
  String get inavMiddle => 'Middle';

  @override
  String get inavMin => 'Min';

  @override
  String get inavMax => 'Max';

  @override
  String get inavRate => 'Rate';

  @override
  String get inavReverse => 'Reverse';

  @override
  String get inavMotor => 'Motor';

  @override
  String get inavServo => 'Servo';

  @override
  String get inavServos => 'Servos';

  @override
  String get inavLiveMode => 'Live mode';

  @override
  String get inavUpdate => 'Update';

  @override
  String get inavAccelerationNoiseRms => 'Acceleration noise RMS';

  @override
  String get inavCurrentA => 'Current';

  @override
  String get inavVoltageV => 'Voltage [V]';

  @override
  String get inavMappingTable => 'Mapping table';

  @override
  String get inavOutputMappingNotLoaded => 'Output mapping not loaded';

  @override
  String get inavFunction => 'Function';

  @override
  String get inavMotorMixer => 'Motor mixer';

  @override
  String get inavThrottle => 'Throttle';

  @override
  String get inavRoll => 'Roll';

  @override
  String get inavPitch => 'Pitch';

  @override
  String get inavYaw => 'Yaw';

  @override
  String get inavAdd => 'Add';

  @override
  String get inavInput => 'Input';

  @override
  String get inavFixedValue => 'Fixed value';

  @override
  String get inavWeight => 'Weight';

  @override
  String get inavSpeed => 'Speed';

  @override
  String get inavActive => 'Active';

  @override
  String get inavServoMixer => 'Servo mixer';

  @override
  String get inavPwmOutputDisabledWarning =>
      'PWM output is disabled, and motor/servo outputs will not work. Please enable PWM_OUTPUT_ENABLE below.';

  @override
  String get inavPwmOutputEnableDetailed =>
      'Enable PWM output (PWM_OUTPUT_ENABLE)';

  @override
  String get inavMotorStopConfigMismatchWarning =>
      'Motor stop configuration does not match the current platform type. Please check MOTOR_STOP (motorstop_on_low).';

  @override
  String get inavMotorStopDetailed =>
      'Motor stop (MOTOR_STOP / motorstop_on_low)';

  @override
  String get inavIdleThrottleDetailed => 'Idle throttle (throttle_idle)';

  @override
  String get inavThrottleScaleDetailed => 'Throttle scale (throttle_scale)';

  @override
  String get inavMotorPolesDetailed => 'Motor poles (motor_poles)';

  @override
  String inavIdleThrottleDigitalTip(Object currentPercent) {
    return 'Tip: digital protocols (such as DShot) recommend idle throttle > 7% (current $currentPercent%).';
  }

  @override
  String inavIdleThrottleAnalogTip(Object currentPercent) {
    return 'Tip: analog protocols recommend idle throttle > 10% (current $currentPercent%).';
  }

  @override
  String get inavReversibleMotorsDetailed =>
      'Reversible motors (REVERSIBLE_MOTORS)';

  @override
  String get inavReversibleMotorsTip =>
      'Tip: enabling reversible motors requires ESC support for 3D/Reversible mode and proper deadband/neutral settings.';

  @override
  String inavMotorIndexShort(Object index) {
    return 'M$index';
  }

  @override
  String get inavMotorTestModeNotes =>
      'Motor test mode notes:\nRemove propellers and keep a safe distance.\nEntering test mode is not allowed while armed.';

  @override
  String get inavTestModeDisabledWhileArmed =>
      'Test mode (disabled while armed)';

  @override
  String get inavEnableMotorOutputControlTestMode =>
      'Enable motor output control (Enable test mode)';

  @override
  String inavOutputTimerLabel(
      Object ledSuffix, Object outputIndex, Object timerIndex) {
    return 'S$outputIndex$ledSuffix (Timer $timerIndex)';
  }

  @override
  String get inavThrottleRangeWarning => 'Throttle value should be in [0..1]';

  @override
  String get inavWizardAssignMotorIndexHint =>
      'Assign motor index for each motor position.\nEach index must be unique.';

  @override
  String inavMotorPosition(Object index) {
    return 'Motor position $index';
  }

  @override
  String get inavInvalidMotorMappingDuplicate =>
      'Invalid mapping (duplicate motor index).';

  @override
  String get inavApply => 'Apply';

  @override
  String inavMotorHash(Object index) {
    return 'Motor #$index';
  }

  @override
  String get inavEzTunePreview => 'PID preview';

  @override
  String get inavEzTuneRatePreview => 'Rate preview';

  @override
  String get inavPidStabilizedRates => 'Stabilized rates';

  @override
  String get inavPidStabilizedExpo => 'Stabilized expo';

  @override
  String get inavPidManualRates => 'Manual rates';

  @override
  String get inavPidManualExpo => 'Manual expo';

  @override
  String get inavPidLimits => 'Limits';

  @override
  String get inavPidRateDynamics => 'Rate dynamics';

  @override
  String get inavPidMainFilters => 'Main filters';

  @override
  String get inavPidAdvancedFilters => 'Advanced filters';

  @override
  String get inavPidDtermFilters => 'D-term filters';

  @override
  String get inavPidRpmFilters => 'RPM filters';

  @override
  String get inavPidITermMechanics => 'I-term mechanics';

  @override
  String get inavPidDTermMechanics => 'D-term mechanics';

  @override
  String get inavPidTpaMechanics => 'Thrust PID Attenuation';

  @override
  String get inavPidFwLevelTrim => 'FW level trim';

  @override
  String get inavPidNoRates => 'Rates data not loaded';

  @override
  String get inavPidNoRateProfile => 'Rate profile not loaded.';

  @override
  String get inavPidNoRateDynamics => 'Firmware did not return rate dynamics.';

  @override
  String get inavAdvTuningSectionLaunch => 'Launch';

  @override
  String get inavAdvTuningSectionFixedWingLanding =>
      'Fixed wing landing configuration';

  @override
  String get inavAdvTuningSectionPower => 'Power configuration';

  @override
  String get inavAdvTuningSectionFixedWingNav =>
      'Fixed wing navigation configuration';

  @override
  String get inavAdvTuningSectionMultiRotorNav =>
      'Multi-rotor navigation configuration';

  @override
  String get inavAdvTuningSectionMultirotorBraking =>
      'Multirotor braking configuration';

  @override
  String get inavAdvTuningSectionRth => 'RTH configuration';

  @override
  String get inavAdvTuningSectionGeozone => 'Geozone settings';

  @override
  String get inavAdvTuningSectionGeneralNav => 'General navigation settings';

  @override
  String get inavAdvTuningSectionWaypoint => 'Waypoint configuration';

  @override
  String get inavAdvTuningSectionAutoLanding => 'Auto landing settings';

  @override
  String get inavAdvTuningLaunchIdleThr => 'Idle throttle';

  @override
  String get inavAdvTuningLaunchIdleDelay => 'Idle motor delay';

  @override
  String get inavAdvTuningWiggleWakeIdle => 'Wiggle to wake idle';

  @override
  String get inavAdvTuningLaunchMaxAngle => 'Max angle';

  @override
  String get inavAdvTuningLaunchMotorDelay => 'Motor delay';

  @override
  String get inavAdvTuningLaunchMinTime => 'Min time';

  @override
  String get inavAdvTuningLaunchSpinupTime => 'Spinup time';

  @override
  String get inavAdvTuningLaunchThr => 'Launch throttle';

  @override
  String get inavAdvTuningLaunchClimbAngle => 'Climb angle';

  @override
  String get inavAdvTuningLaunchTimeout => 'Timeout';

  @override
  String get inavAdvTuningLaunchMaxAltitude => 'Max altitude';

  @override
  String get inavAdvTuningLaunchEndTime => 'End time';

  @override
  String get inavAdvTuningFwLandApproachLength => 'Approach length';

  @override
  String get inavAdvTuningFwLandFinalApproachPitch2throttle =>
      'Final approach pitch2throttle';

  @override
  String get inavAdvTuningFwLandGlideAlt => 'Glide altitude';

  @override
  String get inavAdvTuningFwLandFlareAlt => 'Flare altitude';

  @override
  String get inavAdvTuningFwLandGlidePitch => 'Glide pitch';

  @override
  String get inavAdvTuningFwLandFlarePitch => 'Flare pitch';

  @override
  String get inavAdvTuningFwLandMaxTailwind => 'Max tailwind';

  @override
  String get inavAdvTuningIdlePower => 'Idle power';

  @override
  String get inavAdvTuningCruisePower => 'Cruise power';

  @override
  String get inavAdvTuningCruiseSpeed => 'Cruise speed';

  @override
  String get inavAdvTuningRthEnergyMargin => 'RTH energy margin';

  @override
  String get inavAdvTuningMinThrottle => 'Min throttle';

  @override
  String get inavAdvTuningMaxThrottle => 'Max throttle';

  @override
  String get inavAdvTuningCruiseThrottle => 'Cruise throttle';

  @override
  String get inavAdvTuningAllowManualThrIncrease =>
      'Allow manual throttle increase';

  @override
  String get inavAdvTuningMinThrottleDownPitch => 'Min throttle down pitch';

  @override
  String get inavAdvTuningPitchToThrottle => 'Pitch to throttle';

  @override
  String get inavAdvTuningPitch2thrSmoothing => 'Pitch2thr smoothing';

  @override
  String get inavAdvTuningPitch2thrThreshold => 'Pitch2thr threshold';

  @override
  String get inavAdvTuningMaxBankAngle => 'Max bank angle';

  @override
  String get inavAdvTuningNavManualClimbRate => 'Manual climb rate';

  @override
  String get inavAdvTuningMaxClimbAngle => 'Max climb angle';

  @override
  String get inavAdvTuningMaxDiveAngle => 'Max dive angle';

  @override
  String get inavAdvTuningCruiseYawRate => 'Cruise yaw rate';

  @override
  String get inavAdvTuningLoiterRadius => 'Loiter radius';

  @override
  String get inavAdvTuningLoiterDirection => 'Loiter direction';

  @override
  String get inavAdvTuningControlSmoothness => 'Control smoothness';

  @override
  String get inavAdvTuningSoaringMotorStop => 'Soaring motor stop';

  @override
  String get inavAdvTuningSoaringPitchDeadband => 'Soaring pitch deadband';

  @override
  String get inavAdvTuningAltControlResponse => 'Alt control response';

  @override
  String get inavAdvTuningUserControlMode => 'User control mode';

  @override
  String get inavAdvTuningDefaultAutoSpeed => 'Default auto speed';

  @override
  String get inavAdvTuningMaxAutoSpeed => 'Max auto speed';

  @override
  String get inavAdvTuningMaxManualSpeed => 'Max manual speed';

  @override
  String get inavAdvTuningNavAutoClimbRate => 'Auto climb rate';

  @override
  String get inavAdvTuningAltholdThrottle => 'Alt-hold throttle';

  @override
  String get inavAdvTuningHoverThrottle => 'Hover throttle';

  @override
  String get inavAdvTuningWpSlowdown => 'WP slowdown';

  @override
  String get inavAdvTuningBrakingSpeedThreshold => 'Braking speed threshold';

  @override
  String get inavAdvTuningBrakingDisengageSpeed => 'Braking disengage speed';

  @override
  String get inavAdvTuningBrakingTimeout => 'Braking timeout';

  @override
  String get inavAdvTuningBrakingBoostFactor => 'Braking boost factor';

  @override
  String get inavAdvTuningBrakingBoostTimeout => 'Braking boost timeout';

  @override
  String get inavAdvTuningBoostSpeedThreshold => 'Boost speed threshold';

  @override
  String get inavAdvTuningBoostDisengageSpeed => 'Boost disengage speed';

  @override
  String get inavAdvTuningBrakingBankAngle => 'Braking bank angle';

  @override
  String get inavAdvTuningRthAltMode => 'RTH alt control mode';

  @override
  String get inavAdvTuningRthAltitude => 'RTH altitude';

  @override
  String get inavAdvTuningRthHomeAltitude => 'RTH home altitude';

  @override
  String get inavAdvTuningClimbFirst => 'Climb first';

  @override
  String get inavAdvTuningTwoStageClimbMode => 'Two stage climb mode';

  @override
  String get inavAdvTuningTwoStageAltitude => 'Two stage altitude';

  @override
  String get inavAdvTuningUseLinearDescent => 'Use linear descent';

  @override
  String get inavAdvTuningLinearDescentStartDistance =>
      'Linear descent start distance';

  @override
  String get inavAdvTuningClimbIgnoreEmerg => 'Climb ignore emergency';

  @override
  String get inavAdvTuningAltControlOverride => 'Alt control override';

  @override
  String get inavAdvTuningTrackbackMode => 'Trackback mode';

  @override
  String get inavAdvTuningTrackbackDistance => 'Trackback distance';

  @override
  String get inavAdvTuningSafehomeUsageMode => 'Safehome usage mode';

  @override
  String get inavAdvTuningSafehomeMaxDistance => 'Safehome max distance';

  @override
  String get inavAdvTuningTailFirst => 'Tail first';

  @override
  String get inavAdvTuningAllowLanding => 'Allow landing';

  @override
  String get inavAdvTuningMinRthDistance => 'Min RTH distance';

  @override
  String get inavAdvTuningAbortThreshold => 'Abort threshold';

  @override
  String get inavAdvTuningFailsafeMissionDelay => 'Failsafe mission delay';

  @override
  String get inavAdvTuningDetectionDistance => 'Detection distance';

  @override
  String get inavAdvTuningAvoidAltitudeRange => 'Avoid altitude range';

  @override
  String get inavAdvTuningSafeAltitudeDistance => 'Safe altitude distance';

  @override
  String get inavAdvTuningSafehomeAsInclusive => 'Safehome as inclusive';

  @override
  String get inavAdvTuningSafehomeZoneAction => 'Safehome zone action';

  @override
  String get inavAdvTuningMrStopDistance => 'MR stop distance';

  @override
  String get inavAdvTuningNoWayHomeAction => 'No way home action';

  @override
  String get inavAdvTuningMaxAltitude => 'Max altitude';

  @override
  String get inavAdvTuningOverridesMotorStop => 'Overrides motor stop';

  @override
  String get inavAdvTuningWaypointRadius => 'Waypoint radius';

  @override
  String get inavAdvTuningWaypointSafeDistance => 'Waypoint safe distance';

  @override
  String get inavAdvTuningLoadOnBoot => 'Load on boot';

  @override
  String get inavAdvTuningEnforceAltitude => 'Enforce altitude';

  @override
  String get inavAdvTuningFwTrackingAccuracy => 'FW tracking accuracy';

  @override
  String get inavAdvTuningFwTrackingMaxAngle => 'FW tracking max angle';

  @override
  String get inavAdvTuningFwTurnSmoothing => 'FW turn smoothing';

  @override
  String get inavAdvTuningMissionRestart => 'Mission restart';

  @override
  String get inavAdvTuningMaxAltVspd => 'Max alt VSPD';

  @override
  String get inavAdvTuningSlowdownMaxAlt => 'Slowdown max alt';

  @override
  String get inavAdvTuningSlowdownMinAlt => 'Slowdown min alt';

  @override
  String get inavAdvTuningMinAltVspd => 'Min alt VSPD';

  @override
  String get inavAdvTuningEmergencyDescentRate => 'Emergency descent rate';

  @override
  String get inavAdvTuningHeadingHoldRateLimit => 'Heading hold rate limit';

  @override
  String inavGvarLabel(String index) {
    return 'GVAR $index';
  }

  @override
  String get inavMixerWizard => 'Motor Mixer Wizard';

  @override
  String get inavApplyPresetTitle => 'Apply preset rules';

  @override
  String get inavApplyPresetContent =>
      'This will load the preset mixer rules and apply them to the flight controller. The controller will reboot after saving.';

  @override
  String get inavSaveAndReboot => 'Save & Reboot';

  @override
  String get inavPlatformConfig => 'Platform configuration';

  @override
  String get inavPlatformType => 'Platform type';

  @override
  String get inavMotorDirection => 'Motor direction';

  @override
  String get inavNormal => 'Normal';

  @override
  String get inavReversed => 'Reversed';

  @override
  String get inavMixerControlProfileLinking => 'Mixer control profile linking';

  @override
  String get inavTimerOutputs => 'Timer outputs';

  @override
  String get inavTimerAuto => 'AUTO';

  @override
  String get inavTimerMotors => 'MOTORS';

  @override
  String get inavTimerServos => 'SERVOS';

  @override
  String get inavMixerPreset => 'Mixer preset';

  @override
  String get inavPreset => 'Preset';

  @override
  String get inavMixerNotLoaded => 'Mixer not loaded';

  @override
  String get inavLogicConditions => 'Logic conditions';

  @override
  String get inavLogicConditionsNotSupported =>
      'Firmware did not return Logic conditions (or not supported).';

  @override
  String get inavLogicConditionsSimplifiedNote =>
      'Simplified editor: Enabled / Activator / Operation / OperandA/B type+value / Flags. (Operand type UI can be refined later.)';

  @override
  String get inavLoadAndApply => 'Load & Apply';

  @override
  String get inavLoad => 'Load';

  @override
  String get inavTimerOutputsNotRead =>
      'Output mapping not read (or firmware did not return available timers)';

  @override
  String inavTimerLabel(String n) {
    return 'Timer $n';
  }

  @override
  String get inavCopy => 'Copy';

  @override
  String get inavPaste => 'Paste';

  @override
  String get inavClear => 'Clear';

  @override
  String get inavSend => 'Send';

  @override
  String get inavSearch => 'Search';

  @override
  String get inavCliPlaceholder => 'Write your command here';

  @override
  String get inavMissionSafehomeGeozone => 'Safehome / Geozone';

  @override
  String get inavPageNotAvailable =>
      'This page is not available with the current firmware';

  @override
  String get inavSensorConnected => 'Connected';

  @override
  String get inavSensorDisconnected => 'Not connected';

  @override
  String get inavSaveEeprom => 'Save EEPROM';

  @override
  String get inavLoadOsdData => 'Load OSD Data';

  @override
  String get inavOsdLoading => 'Loading OSD data (requires MSP2 OSD API)…';

  @override
  String get inavGpsNavigateToPorts => 'Go to Ports';

  @override
  String get inavGpsStatusHint =>
      'GPS status and position info. Configure port and protocol in Ports page.';

  @override
  String get inavGpsStatusHintWithPorts =>
      'GPS status and position info. Tap \"Go to Ports\" or the Ports menu to configure port and protocol.';

  @override
  String get inavUnsavedChanges => 'Unsaved changes';

  @override
  String get inavSynchronized => 'Synchronized';

  @override
  String get inavError => 'Error';

  @override
  String get inavReadOnlyPrefix => 'Read only';

  @override
  String get inavPortsIdentifier => 'Identifier';

  @override
  String get inavPortsConfiguration => 'Configuration';

  @override
  String get inavPortsTelemetry => 'Telemetry';

  @override
  String get inavPortsSerialRx => 'Serial RX';

  @override
  String get inavPortsSensors => 'Sensors';

  @override
  String get inavPortsPeripherals => 'Peripherals';

  @override
  String get inavPortsFunction => 'Function';

  @override
  String get inavDisabled => 'Disabled';

  @override
  String get inavMspBaud => 'MSP baud';

  @override
  String get inavTelemetryBaud => 'Telemetry baud';

  @override
  String get inavBaud => 'Baud';

  @override
  String get inavAuto => 'AUTO';

  @override
  String get inavPortsHelpLead => 'Note:';

  @override
  String get inavPortsHelpBody =>
      'not all combinations are valid.  When the flight controller firmware detects this the serial port configuration will be reset.';

  @override
  String get inavPortsHelpDanger => '';

  @override
  String get inavPortsNoConfig => 'No port configuration read.';

  @override
  String get inavMspPortWarning => 'MSP Port Warning';

  @override
  String get inavMspPortWarningLead => 'Caution:';

  @override
  String get inavMspPortWarningText =>
      'Putting MSP on more than two UART ports may interfere with USB communication. Consider removing MSP from a port where it is not needed.';

  @override
  String get inavLedStripLoading =>
      'Loading LED Strip data (requires MSP2 LED_STRIP_CONFIG_EX)…';

  @override
  String get inavLoadLedStrip => 'Load LED Strip config';

  @override
  String get inavLedStripNoData => 'Firmware did not return LED strip data.';

  @override
  String get inavLedGrid => 'LED grid (16×16)';

  @override
  String get inavProperties => 'Properties';

  @override
  String get inavLedStripHint =>
      'Grid edit, function, direction/color; save writes to EEPROM, optional reboot.';

  @override
  String get inavBaseFunction => 'Base function';

  @override
  String get inavOverlays => 'Overlays';

  @override
  String get inavDirections => 'Directions';

  @override
  String get inavColorIndex => 'Color index';

  @override
  String get inavParams => 'Params (0..63)';

  @override
  String get inavBlackboxHint =>
      'Storage status, Blackbox config; save writes to EEPROM. Confirm before erasing Dataflash.';

  @override
  String get inavEraseDataflash => 'Erase Dataflash';

  @override
  String get inavDataflash => 'Dataflash';

  @override
  String get inavSdcard => 'SDCard';

  @override
  String get inavBlackboxNotSupported => 'Firmware unsupported or not read';

  @override
  String get inavDevice => 'Device';

  @override
  String get inavRateNum => 'Rate Num';

  @override
  String get inavRateDen => 'Rate Den';

  @override
  String get inavIncludeFlagsHex => 'Include flags (hex)';

  @override
  String get inavResetSettings => 'Restore default settings';

  @override
  String get inavSoftSerialWarning => 'SoftSerial may be timing sensitive';

  @override
  String get inavMsp => 'MSP';

  @override
  String get inavSetupHint =>
      'Check attitude/sensor status and battery/GPS. Reset will reboot the FC; app will auto-reconnect.';

  @override
  String get inavCalibMagTitle => 'Compass calibration';

  @override
  String get inavCalibOpflowTitle => 'Optic Flow Calibration';

  @override
  String get inavProcessing => 'Processing…';

  @override
  String get inavCalibAccStartTitle => 'Accelerometer Calibration';

  @override
  String get inavCalibAccStartContent =>
      'Place flight controller in a position showed in image, then press \"Calibrate\" button again. Repeat for each of 6 position. Keep it stable during calibration.';

  @override
  String get inavCalibAccDoneTitle => 'Calibration finished';

  @override
  String get inavCalibAccDoneContent =>
      'Accelerometer calibration finished, check if values have been saved.';

  @override
  String get inavCalibAccTitle => 'Accelerometer calibration';

  @override
  String get inavCalibAccNote =>
      'Note: If the IMU is mounted in another angle or on the underside of the flight controller. Do the calibration steps with the IMU pointing as shown in the pictures, not the quad (otherwise calibration won´t work).';

  @override
  String get inavCalibAccValues => 'Accelerometer values';

  @override
  String get inavCalibAccCalibrate => 'Calibrate accelerometer';

  @override
  String get inavCalibAccReset => 'Reset Accelerometer Calibration';

  @override
  String get inavCalibMagStart => 'Start compass calibration';

  @override
  String get inavCalibOpflowStart => 'Start optical flow calibration';

  @override
  String get inavCalibMagButton => 'Calibrate compass';

  @override
  String get inavCalibOpflowButton => 'Calibrate Optic Flow Sensor';

  @override
  String get inavCalibMagHint =>
      'After pressing the button you have 30 seconds to hold the model in the air and rotate it so that each side (front, back, left, right, top and bottom) points down towards the earth. Be sure that your compass is not near magnets or electromagnets when installed in the craft or performing the calibration.';

  @override
  String get inavCalibOpflowHint =>
      'After pressing the button you have 30 seconds to hold the model in the air and tilt it to the sides without moving it horizontally. The optic flow sensor needs to observe the surface at all times.';

  @override
  String get inavModesHint =>
      'Configure AUX channel and PWM range for each mode (Box). Save writes to EEPROM without reboot.';

  @override
  String get inavAddRange => 'Add range';

  @override
  String get inavModeId => 'Mode ID';

  @override
  String get inavAuxChannel => 'AUX channel';

  @override
  String get inavRange => 'Range';

  @override
  String get inavFailsafeStage2Title => 'Stage 2 failsafe settings';

  @override
  String get inavNoData => 'No data';

  @override
  String get inavFailsafeStage2Action => 'Stage 2 failsafe action';

  @override
  String get inavFailsafeDelay => 'Failsafe delay (dsec)';

  @override
  String get inavFailsafeThrottle => 'Failsafe throttle (us)';

  @override
  String get inavFailsafeOffDelay => 'Failsafe off delay (dsec)';

  @override
  String get inavMinDistanceLimit => 'Enable min distance limit';

  @override
  String get inavMinDistanceCm => 'Minimum distance (cm)';

  @override
  String get inavMinDistanceProc => 'Minimum distance procedure';

  @override
  String get inavUseStage2 => 'Use Stage 2';

  @override
  String get inavResetAndReboot => 'Reset & Reboot';

  @override
  String get inavConfirmReset => 'Confirm reset settings';

  @override
  String get inavConfirmResetContent =>
      'This will restore defaults and reboot the FC. Config may be lost. Continue?';

  @override
  String get inavCancel => 'Cancel';

  @override
  String get inavClose => 'Close';

  @override
  String get inavArmingChecks => 'Pre-arm checks';

  @override
  String get inavBlockedUavNotLevel => 'UAV level';

  @override
  String get inavBlockedSensorsCalibrating => 'Sensors calibrating';

  @override
  String get inavBlockedSystemOverloaded => 'CPU load';

  @override
  String get inavBlockedNavigationSafety => 'Navigation safety';

  @override
  String get inavBlockedCompassNotCalibrated => 'Compass calibrated';

  @override
  String get inavBlockedAccelerometerNotCalibrated =>
      'Accelerometer calibrated';

  @override
  String get inavBlockedInvalidSetting => 'Settings verified';

  @override
  String get inavBlockedHardwareFailure => 'Hardware OK';

  @override
  String get inavItem => 'Item';

  @override
  String get inavValue => 'Value';

  @override
  String get inavCellCount => 'Cell count';

  @override
  String get inavBatteryVoltage => 'Battery voltage';

  @override
  String get inavBatteryPercent => 'Battery percent';

  @override
  String get inavBatteryRemaining => 'Battery remaining';

  @override
  String get inavBatteryFullWhenPlugged => 'Battery full when plugged';

  @override
  String get inavUseCapacityThresholds => 'Use capacity thresholds';

  @override
  String get inavPowerW => 'Power';

  @override
  String get inavMahDrawn => 'mAh drawn';

  @override
  String get inavWhDrawn => 'Wh drawn';

  @override
  String get inavGpsFixType => 'Fix type';

  @override
  String get inavGpsSatCount => 'Satellites';

  @override
  String get inavGpsLat => 'Latitude';

  @override
  String get inavGpsLon => 'Longitude';

  @override
  String get inavGpsFixNone => 'NONE';

  @override
  String get inavGpsFix2d => '2D';

  @override
  String get inavGpsFix3d => '3D';

  @override
  String get inavGpsStats => 'GPS stats';

  @override
  String get inavMap => 'Map';

  @override
  String get inavGpsWaiting => 'Waiting for GPS data…';

  @override
  String get inavGpsAlt => 'Altitude';

  @override
  String get inavGpsSpeed => 'Speed';

  @override
  String get inavGpsDistanceToHome => 'Distance to home';

  @override
  String get inavGpsHdop => 'HDOP';

  @override
  String get inavGpsEph => 'EPH';

  @override
  String get inavGpsEpv => 'EPV';

  @override
  String inavGpsUnknown(String n) {
    return 'Unknown ($n)';
  }

  @override
  String get inavGpsNotFound => 'GPS not detected or disabled';

  @override
  String get inavGpsNotRead => 'GPS data not read';

  @override
  String get inavWebView2Required => '3D requires WebView2 Runtime (Windows)';

  @override
  String get inavWebView2Hint => 'Install Microsoft Edge WebView2 Runtime.';

  @override
  String get inavSwitchTo2d => 'Switch to 2D';

  @override
  String get inav3dLoadFailed => '3D load failed';

  @override
  String get inavRetry => 'Retry';

  @override
  String get inavInfo => 'Info';

  @override
  String get inavInstruments => 'Instruments';

  @override
  String get inavSwitchTo3d => 'Switch to 3D';

  @override
  String get inavAttitudeNotLoaded =>
      'Attitude not loaded (requires MSP_ATTITUDE)';

  @override
  String get inavAttitudeModel => 'Attitude / Model';

  @override
  String get inavSetupItem => 'Item';

  @override
  String get inavSetupX => 'X';

  @override
  String get inavSetupY => 'Y';

  @override
  String get inavSetupZ => 'Z';

  @override
  String get inavConfigHelpNote =>
      'Configuration tree from INAV Setting API. Tap a group to expand. Save writes to EEPROM and reboots.';

  @override
  String get inavConfigPageHelp =>
      'Configure sensor hardware, features, voltage/current meter, VTX, gimbal, headtracker, etc. Save writes to EEPROM and reboots; app will auto-reconnect.';

  @override
  String get inavReceiverHint =>
      'Receiver type, channel map, RC smoothing. Save writes to EEPROM and reboots. Virtual joystick only when type is MSP.';

  @override
  String get inavRcChannels => 'RC channels';

  @override
  String get inavChannelMap => 'Channel map (RC Map)';

  @override
  String get inavVirtualJoystick => 'Virtual joystick';

  @override
  String get inavVirtualJoystickTitle => 'Virtual joystick';

  @override
  String get inavVirtualJoystickHint =>
      'INAV opens the virtual joystick in a new browser window for testing without a transmitter. This app does not provide a standalone joystick window; please use a real receiver or simulator when connecting.';

  @override
  String get inavOk => 'OK';

  @override
  String inavChannelShort(String number) {
    return 'CH$number';
  }

  @override
  String get inavAxisRoll => 'ROLL';

  @override
  String get inavAxisPitch => 'PITCH';

  @override
  String get inavAxisYaw => 'YAW';

  @override
  String get inavAxisThrottle => 'THROTTLE';

  @override
  String get inavNotRead => 'Not read';

  @override
  String get inavStep => 'Step';

  @override
  String inavStepNumber(Object number) {
    return 'Step $number';
  }

  @override
  String get inavProject => 'Project';

  @override
  String get inavMagCalibrated => 'Compass calibrated';

  @override
  String get inavCfgSensors => 'Sensors';

  @override
  String get inavCfgAccelerometer => 'Accelerometer';

  @override
  String get inavCfgMagnetometer => 'Magnetometer';

  @override
  String get inavCfgBarometer => 'Barometer';

  @override
  String get inavCfgPitot => 'Pitot';

  @override
  String get inavCfgRangefinder => 'Rangefinder';

  @override
  String get inavCfgOpticalFlow => 'Optical flow';

  @override
  String get inavCfgI2cSpeed => 'I2C speed';

  @override
  String get inavCfgI2c400Warning =>
      'Use 800KHZ recommended (some hardware may have I2C errors at 400KHZ).';

  @override
  String get inavCfgI2cLowWarning =>
      'I2C speed too low, may cause sensor communication issues.';

  @override
  String get inavCfgFeatures => 'Features';

  @override
  String get inavCfgVoltageCurrent => 'Voltage / Current sensor';

  @override
  String get inavCfgVoltageMeterType => 'Voltage meter type';

  @override
  String get inavCfgBatteryScale => 'Battery scale (vbatscale)';

  @override
  String get inavCfgBatteryVoltage => 'Battery voltage';

  @override
  String get inavCfgBatteryCurrent => 'Battery current';

  @override
  String get inavCfgVoltageSource => 'Voltage source';

  @override
  String get inavCfgRaw => 'Raw';

  @override
  String get inavCfgSagCompensated => 'Sag compensated';

  @override
  String get inavCfgCurrentMeterType => 'Current meter type';

  @override
  String get inavCfgCurrentScale => 'Current scale';

  @override
  String get inavCfgCurrentOffset => 'Current offset';

  @override
  String get inavCfgCurrentMeterNotRead =>
      'Firmware did not return CURRENT_METER_CONFIG.';

  @override
  String get inavCfgBatterySettings => 'Battery settings';

  @override
  String get inavCfgMiscNotRead => 'MISC config not read.';

  @override
  String get inavCfgCells => 'Cells (bat_cells)';

  @override
  String get inavCfgCellDetectVoltage => 'Cell detect voltage';

  @override
  String get inavCfgMinCellVoltage => 'Min cell voltage';

  @override
  String get inavCfgMaxCellVoltage => 'Max cell voltage';

  @override
  String get inavCfgWarningCellVoltage => 'Warning cell voltage';

  @override
  String get inavCfgCapacityUnit => 'Capacity unit';

  @override
  String get inavCfgMah => 'mAh';

  @override
  String get inavCfgMwh => 'mWh';

  @override
  String get inavCfgCapacity => 'Capacity';

  @override
  String get inavCfgCapacityWarning => 'Capacity warning (%)';

  @override
  String get inavCfgCapacityCritical => 'Capacity critical (%)';

  @override
  String get inavCfgVtx => 'VTX';

  @override
  String get inavCfgVtxNote =>
      'Only fly with a VTX where it is legal to do so. Always consult the VTX user manual and local regulations!';

  @override
  String get inavCfgVtxBand => 'Band';

  @override
  String get inavCfgVtxChannel => 'Channel';

  @override
  String get inavCfgVtxPower => 'Power level';

  @override
  String get inavCfgVtxLowPowerDisarm => 'Switch to low power on disarm';

  @override
  String get inavCfgGimbal => 'Gimbal';

  @override
  String get inavCfgSensitivity => 'Sensitivity';

  @override
  String get inavCfgPanChannel => 'Pan channel';

  @override
  String get inavCfgTiltChannel => 'Tilt channel';

  @override
  String get inavCfgRollChannel => 'Roll channel';

  @override
  String get inavCfgHeadtracker => 'Headtracker';

  @override
  String get inavCfgType => 'Type';

  @override
  String get inavCfgPanRatio => 'Pan ratio';

  @override
  String get inavCfgTiltRatio => 'Tilt ratio';

  @override
  String get inavCfgRollRatio => 'Roll ratio';

  @override
  String get inavCfgNotSupported => 'not supported';

  @override
  String inavCfgLabelNotRead(Object label) {
    return '$label not read';
  }

  @override
  String get inavRcReceiverType => 'Receiver type';

  @override
  String get inavRcSerialRx => 'Serial RX';

  @override
  String get inavRcSerialRxInverted => 'Serial RX inverted';

  @override
  String get inavRcSerialRxHalfduplex => 'Serial RX half-duplex';

  @override
  String get inavRcFrSkyOptions => 'FrSky options';

  @override
  String get inavRcFrskyPitchRoll => 'FrSky pitch/roll';

  @override
  String get inavRcSmartportFuelUnit => 'SmartPort fuel unit';

  @override
  String get inavRcMapNote =>
      'Map ROLL/PITCH/YAW/THROTTLE to RC channels. Save writes MSP_RX_MAP and reboots.';

  @override
  String get inavRcConfigNotRead => 'Receiver config not read';

  @override
  String get inavRcNoData => 'No RC data';

  @override
  String get inavRcMapTo => 'Map to';

  @override
  String get inavRcDeadband => 'RC deadband';

  @override
  String get inavRcDeadbandLabel => 'Remote control deadband';

  @override
  String get inavRcYawDeadband => 'Yaw deadband';

  @override
  String get inavRcRssiSmooth => 'RSSI & RC smoothing';

  @override
  String get inavRcRssiChannel => 'RSSI channel';

  @override
  String get inavRcRssiSource => 'RSSI source';

  @override
  String get inavRcSmoothing => 'RC smoothing';

  @override
  String get inavRcThrottle => 'Throttle';

  @override
  String get inavRcThrottleMid => 'Throttle midpoint';

  @override
  String get inavRcThrottleExpo => 'Throttle expo';

  @override
  String get inavModesHideUnused => 'Hide unused modes';

  @override
  String get inavModesConfig => 'Mode configuration';

  @override
  String get inavModesOther => 'Other';

  @override
  String get inavModesNoData => 'No mode data';

  @override
  String get inavModesNoDataHint => 'Tap refresh or add a mode range';

  @override
  String get inavCfgFeatureGeozone => 'Geozone';

  @override
  String get inavCfgFeatureFwAutotrim => 'FW Autotrim';

  @override
  String get inavCfgFeatureBatProfileAutoswitch => 'Battery profile autoswitch';

  @override
  String get inavCfgFeatureThrVbatComp => 'Throttle VBAT compensation';

  @override
  String get inavCfgFeatureTxProfSel => 'TX profile select';

  @override
  String get inavCfgFeatureFwLaunch => 'FW launch';

  @override
  String get inavCfgFeatureAirmode => 'Airmode';

  @override
  String get inavCfgFeatureOsd => 'OSD';

  @override
  String get inavCfgFeatureSoftspi => 'Soft SPI';

  @override
  String get inavCfgFeaturePwmOutputEnable => 'PWM output enable';

  @override
  String get inavCfgFeatureBlackbox => 'Blackbox';

  @override
  String get inavCfgFeatureDashboard => 'Dashboard';

  @override
  String get inavCfgFeatureLedStrip => 'LED strip';

  @override
  String get inavCfgFeatureRssiAdc => 'RSSI ADC';

  @override
  String get inavCfgFeatureReversibleMotors => 'Reversible motors';

  @override
  String get inavCfgFeatureTelemetry => 'Telemetry';

  @override
  String get inavCfgFeatureGps => 'GPS';

  @override
  String get inavCfgFeatureSoftserial => 'Soft serial';

  @override
  String get inavCfgFeatureVbat => 'VBAT';

  @override
  String get inavCfgFeatureCurrentMeter => 'Current meter';

  @override
  String get inavAdvTuningTitle => 'Advanced tuning';

  @override
  String get inavAdvTuningRefresh => 'Refresh';

  @override
  String get inavAdvTuningRefreshBusy => 'Refreshing…';

  @override
  String get inavAdvTuningSaveReboot => 'Save and reboot';

  @override
  String get inavAdvTuningSaveBusy => 'Saving…';

  @override
  String get inavAdvTuningSubtitleFw => 'Fixed wing tuning';

  @override
  String get inavAdvTuningSubtitleMr => 'Multirotor tuning';

  @override
  String get inavAdvTuningSubtitleGeneric => 'Generic tuning';

  @override
  String get inavAdvTuningHeaderAirplane => 'Airplane advanced tuning';

  @override
  String get inavAdvTuningHeaderMultirotor => 'Multirotor advanced tuning';

  @override
  String get inavAdvTuningHeaderGeneric => 'Advanced tuning: Generic settings';

  @override
  String get inavConfigurationFeatureEnabled => 'Enabled';

  @override
  String get speedNavigationSettings => 'Speed and Navigation';

  @override
  String get cruiseSpeed => 'Cruise Speed';

  @override
  String get cruiseSpeedDescription => 'Target speed in auto mode';

  @override
  String get waypointOvershoot => 'Waypoint Overshoot';

  @override
  String get waypointOvershootDescription =>
      'Maximum distance allowed to pass waypoint';

  @override
  String get navl1Period => 'L1 Period';

  @override
  String get navl1PeriodDescription =>
      'L1 controller period, affects turn smoothness';

  @override
  String get navl1Damping => 'L1 Damping';

  @override
  String get navl1DampingDescription => 'L1 controller damping factor';

  @override
  String get turnRadius => 'Turn Radius';

  @override
  String get turnRadiusDescription =>
      'Vehicle minimum turn radius, 0 for default';

  @override
  String get turnMaxG => 'Max Turn G-Force';

  @override
  String get turnMaxGDescription => 'Maximum lateral acceleration during turns';

  @override
  String get throttleSettings => 'Throttle Settings';

  @override
  String get cruiseThrottle => 'Cruise Throttle';

  @override
  String get cruiseThrottleDescription => 'Cruise throttle in auto mode';

  @override
  String get throttleMin => 'Min Throttle';

  @override
  String get throttleMinDescription => 'Minimum throttle output';

  @override
  String get throttleMax => 'Max Throttle';

  @override
  String get throttleMaxDescription => 'Maximum throttle output';

  @override
  String get auxChannelSettings => 'Aux Channel Settings';

  @override
  String get ch7Option => 'Channel 7 Option';

  @override
  String get ch7OptionDescription => 'RC7/AUX1 channel function option';

  @override
  String get ch8Option => 'Channel 8 Option';

  @override
  String get ch8OptionDescription => 'RC8/AUX2 channel function option';

  @override
  String get ch9Option => 'Channel 9 Option';

  @override
  String get ch9OptionDescription => 'RC9/AUX3 channel function option';

  @override
  String get ch10Option => 'Channel 10 Option';

  @override
  String get ch10OptionDescription => 'RC10/AUX4 channel function option';

  @override
  String get roverPresetTitle => 'Rover/Boat Preset';

  @override
  String get roverPresetSubtitle =>
      'Select vehicle type and size, apply optimized parameters';

  @override
  String get roverPresetSelectType => '1. Select Vehicle Type';

  @override
  String get roverPresetSelectSteering => '2. Select Steering Mode';

  @override
  String get roverPresetSelectDrive => '3. Select Drive Mode';

  @override
  String get roverPresetSelectSize => '4. Select Size';

  @override
  String get roverPresetPreview => 'Parameter Preview';

  @override
  String get roverPresetWiring => 'Wiring Instructions';

  @override
  String get roverPresetApply => 'Apply Parameters';

  @override
  String get roverPresetApplying => 'Applying...';

  @override
  String get roverPresetCancel => 'Cancel';

  @override
  String get roverPresetServo1 => 'SERVO1';

  @override
  String get roverPresetServo2 => 'SERVO2';

  @override
  String get roverPresetServo3 => 'SERVO3';

  @override
  String get roverPresetServo4 => 'SERVO4';

  @override
  String get roverPresetWiringDiagram => 'Servo Wiring Layout';

  @override
  String get roverPresetServoConfig => 'SERVO Channel Configuration';

  @override
  String roverPresetParamCount(Object count) {
    return '$count parameters will be applied';
  }

  @override
  String get missionTemplate => 'Template';

  @override
  String get missionTemplateEditorTitle => 'Template Editor';

  @override
  String get missionTemplateEditorSubtitle =>
      'Configure preset geometry and generate waypoints';

  @override
  String get missionTemplateShapeType => 'Shape';

  @override
  String get missionTemplateShapeParams => 'Parameters';

  @override
  String get missionTemplateReferencePoint => 'Reference Point';

  @override
  String get missionTemplateReferenceHome => 'HOME';

  @override
  String get missionTemplateReferenceMapCenter => 'Map Center';

  @override
  String get missionTemplateReferenceSelectedWaypoint => 'Selected Waypoint';

  @override
  String get missionTemplateBasicSettings => 'Basic Settings';

  @override
  String get missionTemplateWaypointAltitude => 'Waypoint Altitude';

  @override
  String get missionTemplateHorizontalSpeed => 'Horizontal Speed';

  @override
  String get missionTemplateVerticalSpeed => 'Vertical Speed';

  @override
  String get missionTemplateShapeCircle => 'Circle';

  @override
  String get missionTemplateShapeHexagon => 'Hexagon';

  @override
  String get missionTemplateShapeBow => 'Bow';

  @override
  String get missionTemplateShapeStar => 'Star';

  @override
  String get missionTemplateDiameter => 'Circle Diameter';

  @override
  String get missionTemplateSideLength => 'Side Length';

  @override
  String get missionTemplateLength => 'Length';

  @override
  String get missionTemplateWidth => 'Width';

  @override
  String get missionTemplateWaypointCount => 'Waypoint Count';

  @override
  String get missionTemplateDirection => 'Direction';

  @override
  String get missionTemplateClockwise => 'Clockwise';

  @override
  String get missionTemplateCounterClockwise => 'Counterclockwise';

  @override
  String get missionTemplateStartPoint => 'Start Point';

  @override
  String get missionTemplateTop => 'Top';

  @override
  String get missionTemplateRight => 'Right';

  @override
  String get missionTemplateBottom => 'Bottom';

  @override
  String get missionTemplateLeft => 'Left';

  @override
  String get missionTemplateType => 'Type';

  @override
  String get missionTemplateHexFlatTop => 'Flat Top';

  @override
  String get missionTemplateHexPointyTop => 'Pointy Top';

  @override
  String get missionTemplateTopLeft => 'Top Left';

  @override
  String get missionTemplateTopRight => 'Top Right';

  @override
  String get missionTemplateBottomLeft => 'Bottom Left';

  @override
  String get missionTemplateBottomRight => 'Bottom Right';

  @override
  String get missionTemplateGenerateWaypoints => 'Generate Waypoints';

  @override
  String get missionTemplateNeedFinishDrawingArea =>
      'Please finish or cancel area drawing first';

  @override
  String get missionTemplateInvalidParams =>
      'Invalid template parameters, please adjust';

  @override
  String missionTemplateGeneratedCount(int count) {
    return 'Generated $count template waypoints';
  }

  @override
  String get compassCalibrationWarning => 'Calibration Warning';

  @override
  String get compassCalibrationWarningContent =>
      'Please calibrate in an open area away from strong magnetic devices to avoid interference.';

  @override
  String get magneticDeclinationSettings => 'Magnetic Declination';

  @override
  String get autoMagneticDeclination => 'Auto Declination';

  @override
  String get autoMagneticDeclinationDescription =>
      'Automatically calculate declination based on GPS position';

  @override
  String get manualMagneticDeclination => 'Manual Declination';

  @override
  String get manualMagneticDeclinationDescription =>
      'Set declination manually (degrees)';

  @override
  String get compassConfiguration => 'Compass Configuration';

  @override
  String get compassLearningMode => 'Learning Mode';

  @override
  String get compassLearningModeDescription =>
      'Auto-learn magnetometer calibration during flight';

  @override
  String get primaryCompass => 'Primary Compass';

  @override
  String get primaryCompassDescription => 'Select main compass to use';

  @override
  String get compass3 => 'Compass 3';

  @override
  String get calibrationFitness => 'Calibration Fitness';

  @override
  String get calibrationFitnessDescription =>
      'Calibration quality requirement, lower value = stricter';

  @override
  String get fitnessNormal => 'Normal';

  @override
  String get fitnessStrict => 'Strict';

  @override
  String get fitnessRelaxed => 'Relaxed';

  @override
  String get compassList => 'Compass List';

  @override
  String compassDetectedCount(int count) {
    return 'Detected: $count';
  }

  @override
  String get compassTypeInternal => 'Internal';

  @override
  String get compassTypeExternal => 'External';

  @override
  String get compassStatusActive => 'Active';

  @override
  String get compassStatusInactive => 'Inactive';

  @override
  String get compassCalibrationTitle => 'Compass Calibration';

  @override
  String get compassCalibrationDescription =>
      'Calibrate compass sensor for accurate heading data';

  @override
  String get enableKeyboardControl => 'Enable Keyboard Control';

  @override
  String get keyMappingDescription => 'Key Mappings';

  @override
  String get keyUp => 'Ascend';

  @override
  String get keyDown => 'Descend';

  @override
  String get keyLeft => 'Rotate Left';

  @override
  String get keyRight => 'Rotate Right';

  @override
  String get keyForward => 'Forward';

  @override
  String get keyBackward => 'Backward';

  @override
  String get keyMoveLeft => 'Move Left';

  @override
  String get keyMoveRight => 'Move Right';

  @override
  String get keyW => 'W';

  @override
  String get keyS => 'S';

  @override
  String get keyA => 'A';

  @override
  String get keyD => 'D';

  @override
  String get keyUpArrow => '↑';

  @override
  String get keyDownArrow => '↓';

  @override
  String get keyLeftArrow => '←';

  @override
  String get keyRightArrow => '→';

  @override
  String get remoteId => 'Remote ID';

  @override
  String get remoteIdScreenSubtitle =>
      'OpenDroneID: send operator location and aircraft ID to the flight controller over MAVLink (requires onboard Remote ID support).';

  @override
  String get remoteIdSendWhenConnected => 'Send Remote ID data when connected';

  @override
  String get remoteIdRequireArmStatus =>
      'Only send after OPEN_DRONE_ID_ARM_STATUS received (recommended)';

  @override
  String get remoteIdUaGrade => 'UA type';

  @override
  String get remoteIdUasId => 'Aircraft / UAS ID';

  @override
  String get remoteIdSendOperatorId => 'Send operator ID';

  @override
  String get remoteIdOperatorId => 'Operator ID';

  @override
  String get remoteIdSendSelfId => 'Send self ID (purpose)';

  @override
  String get remoteIdSelfId => 'Self ID text';

  @override
  String get remoteIdGroundStationPosition => 'Ground station position';

  @override
  String get remoteIdLatitude => 'Latitude';

  @override
  String get remoteIdLongitude => 'Longitude';

  @override
  String get remoteIdAltitude => 'Altitude (m)';

  @override
  String get remoteIdHeading => 'Heading';

  @override
  String get remoteIdHorizontalAccuracy => 'Horizontal accuracy (m)';

  @override
  String get remoteIdHeadingNA => 'N/A';

  @override
  String get remoteIdLocationLiveGnss => 'Live GNSS (this device)';

  @override
  String get remoteIdLocationFixed => 'Fixed position';

  @override
  String get remoteIdFixedLat => 'Fixed latitude';

  @override
  String get remoteIdFixedLon => 'Fixed longitude';

  @override
  String get remoteIdFixedAlt => 'Fixed altitude (m, WGS84)';

  @override
  String get remoteIdArmStatusTitle => 'Remote ID arm status';

  @override
  String get remoteIdArmGood => 'Good to arm (Remote ID)';

  @override
  String get remoteIdArmBlocked => 'Pre-arm blocked';

  @override
  String get remoteIdArmTooltipOk => 'Remote ID: ready';

  @override
  String get remoteIdArmTooltipPreArm => 'Remote ID: pre-arm / not ready';

  @override
  String get remoteIdArmErrorHintPrefix => 'Hint: ';

  @override
  String get remoteIdArmErrorHintGeneric =>
      'See your Remote ID module docs. Usually: fix phone/tablet GNSS lock, keep sending Remote ID from the GCS, check telemetry uplink, and ensure the aircraft has a valid GPS fix.';

  @override
  String get remoteIdArmErrorTokenLqc =>
      'Location quality class may not meet the module or ASTM requirements (accuracy / GNSS).';

  @override
  String get remoteIdArmErrorTokenLoc =>
      'Aircraft location (OPEN_DRONE_ID_LOCATION) is missing, stale, or failed validation.';

  @override
  String get remoteIdArmErrorTokenOpLoc =>
      'Operator location from the GCS (OPEN_DRONE_ID_SYSTEM) is missing, stale, inaccurate, or not updating in time.';

  @override
  String get remoteIdArmErrBadLocData =>
      'Aircraft location message failed packing/validation. Check latitude/longitude, altitude, speed, timestamp, and that the FC keeps sending LOCATION.';

  @override
  String get remoteIdArmErrBadSysData =>
      'System / operator-area message failed packing/validation. Check OPEN_DRONE_ID_SYSTEM fields and timestamps.';

  @override
  String get remoteIdArmErrBadId =>
      'Basic ID message failed packing/validation. Check UAS ID length and allowed characters.';

  @override
  String get remoteIdArmErrBadSelfId =>
      'Self ID message failed packing/validation. Check description length and characters.';

  @override
  String get remoteIdArmErrBadOpId =>
      'Operator ID message failed packing/validation. Check operator ID length and characters.';

  @override
  String get remoteIdArmErrArmStatusNotAvailable =>
      'No recent ARM_STATUS from the Remote ID transmitter. Check module wiring, power, serial/CAN baud, and DID_* parameters.';

  @override
  String get remoteIdArmErrSystemNotAvailable =>
      'No recent SYSTEM (operator location) data at the module. Ensure the GCS sends OPEN_DRONE_ID_SYSTEM about 1 Hz while connected.';

  @override
  String get remoteIdArmErrOperatorLocation =>
      'Operator location is required but not set. Enable GNSS on the GCS device or use a fixed operator position in Remote ID settings.';

  @override
  String get remoteIdArmErrUaTypeBasicId =>
      'UA type is required in Basic ID. Set aircraft type / Basic ID on the GCS or in FC DID_* parameters.';

  @override
  String get remoteIdArmErrLostTransmitter =>
      'Lost heartbeat from the Remote ID transmitter for several seconds. Check module connection and firmware.';

  @override
  String get remoteIdWaitingArmStatus =>
      'Waiting for OPEN_DRONE_ID_ARM_STATUS from aircraft…';

  @override
  String get remoteIdLocationPermissionHint =>
      'Location permission is required for live GNSS.';

  @override
  String get remoteIdDroneIdBanner =>
      'This page configures onboard DID_* parameters. GCS Remote ID broadcast is in Main menu → Remote ID.';

  @override
  String get remoteIdOpenFullPage => 'Open Remote ID page';

  @override
  String get remoteIdUaTypeNone => 'None / undeclared';

  @override
  String get remoteIdUaTypeAeroplane => 'Aeroplane';

  @override
  String get remoteIdUaTypeMultirotor => 'Helicopter or multirotor';

  @override
  String get remoteIdUaTypeOther => 'Other';

  @override
  String get ridScannerTitle => 'Nearby Remote ID';

  @override
  String get uomRegistrationTitle => 'UOM Registration';

  @override
  String get uomRegistrationFcSerialTitle => 'Flight controller serial';

  @override
  String get uomRegistrationConnectFcToView =>
      'Connect the flight controller to view';

  @override
  String get uomRegistrationCopySerial => 'Copy serial number';

  @override
  String get uomRegistrationSerialCopied => 'Serial number copied to clipboard';

  @override
  String get uomRegistrationSerialCopyNeedConnection =>
      'Connect the flight controller and wait for the FC ID before copying';

  @override
  String get uomRegistrationUomOfficialTitle => 'UOM official website';

  @override
  String get uomRegistrationOpenOfficial => 'Open website';

  @override
  String get uomRegistrationTutorialTitle => 'Real-name registration tutorial';

  @override
  String get uomRegistrationWatchTutorial => 'Watch tutorial';

  @override
  String get uomRegistrationCannotOpenLink =>
      'Could not open the link. Check network or browser.';

  @override
  String get ridScannerSubtitle =>
      'Receive OpenDroneID over BLE and Wi‑Fi (Android).';

  @override
  String get ridScannerStartSearch => 'Start search';

  @override
  String get ridScannerStopSearch => 'Stop search';

  @override
  String get ridScannerNoAircraft => 'No aircraft detected yet.';

  @override
  String get ridScannerSourceBle => 'Bluetooth';

  @override
  String get ridScannerSourceWifi => 'Wi‑Fi';

  @override
  String get ridScannerSourceWifiNan => 'Wi‑Fi NaN';

  @override
  String get ridScannerSetAsMine => 'Set as mine';

  @override
  String get ridScannerDroneId => 'Aircraft ID';

  @override
  String get ridScannerDroneLocation => 'Aircraft location';

  @override
  String get ridScannerOperatorLocation => 'Operator location';

  @override
  String get ridScannerStatus => 'Status';

  @override
  String get ridScannerHeading => 'Heading';

  @override
  String get ridScannerRelativeAlt => 'Relative altitude';

  @override
  String get ridScannerSeaAlt => 'Altitude (WGS84)';

  @override
  String get ridScannerOpLocType => 'Location type';

  @override
  String get ridScannerUnknown => 'Unknown';

  @override
  String get ridScannerNone => 'None';

  @override
  String get ridScannerPermissionHint =>
      'Location is required. On Android 12+ Bluetooth scan and connect are also required.';

  @override
  String get ridScannerNearbyWifiOptional =>
      'Nearby Wi‑Fi device permission not granted: Remote ID over Wi‑Fi may be unavailable; Bluetooth scanning still runs.';

  @override
  String get ridScannerLegacyAndroidBleOnlyNote =>
      'Below Android 13, Wi‑Fi Beacon vendor data is not readable from scans. This app uses Bluetooth plus Wi‑Fi NaN (Aware) if the phone supports it; aircraft must broadcast on NaN for Wi‑Fi on these versions.';

  @override
  String get ridScannerMapOverlayTitle => 'Show on main map';

  @override
  String get ridScannerMapOverlaySubtitle =>
      'When on, scanning starts automatically; keeps running in the background and plots nearby aircraft on the ground station map with a distinct icon. Turn off to save battery.';

  @override
  String get ridScannerHelpTitle => 'Nearby Remote ID';

  @override
  String get ridScannerHelpBody =>
      'Android: Bluetooth plus Wi‑Fi (Beacon / NaN) for nearby OpenDroneID broadcasts.\n\niPhone / iPad: Bluetooth scanning for nearby broadcasts (OS limits which advertisement fields are visible; detection varies by device).\n\nWindows / macOS / Linux desktop: this version does not support hardware scanning for nearby Remote ID; use an Android phone or tablet.\n\nBelow Android 13, Wi‑Fi Beacon vendor data is not readable from system scans; on Android the app uses Bluetooth and, when supported, Wi‑Fi NaN (Aware).\n\nWhen Show on main map is enabled, scanning can continue after you leave this page.';

  @override
  String get ridScannerHelpClose => 'Close';

  @override
  String get ridScannerDeviceAddress => 'Device address';

  @override
  String get ridScannerDetailTitle => 'Details';

  @override
  String get ridScannerEmptyWhenSwitchOff =>
      'Turn on \"Show on main map\" above to start scanning and mark nearby aircraft on the ground station map.';

  @override
  String get ridScannerNonAndroidBleNote =>
      'This device uses Bluetooth scanning. Wi‑Fi (Beacon / NaN) passive reception is only available on Android.';

  @override
  String get ridScannerIosBleOnlyNote =>
      'On iPhone / iPad, nearby Remote ID can be received over Bluetooth. Wi‑Fi (Beacon / NaN) is only available on Android.';

  @override
  String get ridScannerDesktopNoScanNote =>
      'Desktop (Windows / macOS / Linux) does not support Bluetooth or Wi‑Fi hardware scanning for nearby Remote ID in this version. Use an Android phone or tablet.';

  @override
  String get ridScannerScanModeTitle => 'Scan sources';

  @override
  String get ridScannerScanModeSubtitle =>
      'Wi‑Fi needs “Nearby Wi‑Fi devices” on Android 13+. Changing mode clears the list below.';

  @override
  String get ridScannerScanModeBle => 'Bluetooth';

  @override
  String get ridScannerScanModeWifi => 'Wi‑Fi';

  @override
  String get ridScannerScanModeBoth => 'Both';

  @override
  String get ridScannerProximityAlertTitle => 'Proximity alert';

  @override
  String get ridScannerProximityAlertSubtitle =>
      'While scanning is active, if any decoded aircraft with a valid broadcast position is closer than the distance below to this device’s GNSS position, the app repeats a system alert sound until you are outside that radius.';

  @override
  String get ridScannerProximityDistanceLabel => 'Distance (m)';

  @override
  String get ridScannerProximityDistanceHint => '10–10000 meters';

  @override
  String get ardupilotPidTuneAnalysisTitle => 'PID log analysis';

  @override
  String get ardupilotPidTuneMenuEntry => 'PID tune (log)';

  @override
  String get ardupilotPidTuneDisclaimer =>
      'Offline assistant only. Results are not guaranteed optimal and do not replace in-flight AUTOTUNE. Verify on bench before flight.';

  @override
  String get ardupilotPidTuneExportParam => 'Export .param';

  @override
  String get ardupilotPidTuneUseAi => 'Include AI';

  @override
  String get ardupilotPidTuneAiPrivacyHint =>
      'When enabled, summarized metrics and PID names/values are sent to the AI backend. Requires AI to be turned on in Settings.';

  @override
  String get ardupilotPidTuneReanalyze => 'Re-analyze';

  @override
  String get ardupilotPidTuneCurrentValue => 'Current';

  @override
  String get ardupilotPidTuneSuggestedValue => 'Suggested';

  @override
  String get ardupilotPidTuneChangePercent => 'Change %';

  @override
  String get ardupilotPidTuneStartAnalysis => 'Start analysis';

  @override
  String get ardupilotPidTuneSendFullParms => 'Send full PARM to AI';

  @override
  String get ardupilotPidTuneSendExtendedLog =>
      'Send extended log summary to AI';

  @override
  String get ardupilotPidTuneAdvancedAiTitle => 'AI and uploads';

  @override
  String get ardupilotPidTuneFullParmsSubtitle =>
      'Uploads final PARM state (truncated if very large). Sent only after you tap Start analysis.';

  @override
  String get ardupilotPidTuneExtendedLogSubtitle =>
      'Aggregates MODE/VIBE/CTUN. Rescans the log when you tap Start analysis.';

  @override
  String get ardupilotPidTuneResultsTab => 'Results';

  @override
  String get ardupilotPidTuneLogEvalTitle => 'Log & tracking assessment';

  @override
  String get ardupilotPidTuneEvalFootnote =>
      'Heuristic hints from local metrics only—interpret with your flight segment and conditions.';

  @override
  String get ardupilotPidTunePidCompareSection => 'Suggested PID comparison';

  @override
  String get ardupilotPidTuneParseWarningsTitle => 'Parser / data notes';

  @override
  String get ardupilotPidTuneEvalVehicleMulticopter =>
      'Multicopter (copter-style rate log)';

  @override
  String get ardupilotPidTuneEvalVehicleQuadplane =>
      'QuadPlane (dual fixed-wing + Q rate PID tables)';

  @override
  String get ardupilotPidTuneEvalVehiclePlane =>
      'Fixed-wing or other (non-copter rate log)';

  @override
  String ardupilotPidTuneEvalVehicleLine(String vehicle) {
    return 'Vehicle (inferred): $vehicle';
  }

  @override
  String ardupilotPidTuneEvalRateSamples(String count, String hz) {
    return 'RATE samples: $count (~$hz Hz).';
  }

  @override
  String ardupilotPidTuneEvalParmCount(String count) {
    return 'Parameters parsed from log: $count.';
  }

  @override
  String get ardupilotPidTuneEvalLowData =>
      'Very few RATE samples—charts and metrics may be unreliable.';

  @override
  String ardupilotPidTuneEvalAxisWorst(String axis, String rms) {
    return 'Largest RMS tracking error is on $axis ($rms °/s)—check damping, filtering and mechanical play on that axis first.';
  }

  @override
  String ardupilotPidTuneEvalHighFreq(String axis, String pct) {
    return '$axis: high-frequency error share is high ($pct %); check resonance, gyro noise, D-term and filtering.';
  }

  @override
  String ardupilotPidTuneEvalLargeRms(String axis, String rms) {
    return '$axis: RMS rate error is elevated ($rms °/s); possible under-damping, windup or disturbance.';
  }

  @override
  String ardupilotPidTuneEvalVeryLargeRms(String axis, String rms) {
    return '$axis: RMS error is very high ($rms °/s); confirm this segment is under rate control and review gains.';
  }

  @override
  String ardupilotPidTuneEvalPeakSpike(String axis, String peak, String ratio) {
    return '$axis: peak error $peak °/s (~$ratio× RMS); expect mode changes, saturation or short spikes.';
  }

  @override
  String ardupilotPidTuneEvalDominant(String axis, String hz) {
    return '$axis: dominant error frequency ~$hz Hz—compare with prop/motor/mechanical lines in the spectrum.';
  }

  @override
  String ardupilotPidTuneEvalAiConfidence(String value) {
    return 'AI confidence: $value';
  }

  @override
  String get ardupilotPidTuneEvalAiWarningsTitle => 'AI warnings';

  @override
  String get ardupilotPidTuneDataNotes => 'Data notes';

  @override
  String ardupilotPidTuneDataNotesCountTap(int count) {
    return 'Data notes ($count) - Tap for details';
  }

  @override
  String pidWriteSuccessAndSavedToFcStorage(int count) {
    return 'Wrote $count parameters and attempted save to FC storage';
  }

  @override
  String pidWritePartialFailure(
      int okCount, int failedCount, String failedNames) {
    return 'Success $okCount items, failed $failedCount items: $failedNames';
  }

  @override
  String get pidNoData => 'No data';

  @override
  String get pidWriteToFc => 'Write to FC';

  @override
  String get pidMore => 'More';

  @override
  String get pidAiEnableRequiredHint =>
      'Please sign in and enable AI in System Settings -> AI Settings';

  @override
  String get pidAiPreviewHint =>
      'Sign in and enable AI in \"System Settings -> AI Settings\" before using cloud analysis. You can preview switches and notes here.';

  @override
  String pidAxisSummary(String rms, String hz, String ratio) {
    return 'RMS error $rms deg/s | Dominant frequency $hz Hz | High-band energy ratio $ratio%';
  }

  @override
  String get pidCurveApproximationHint =>
      'Curve is approximated from ATT/CTUN angular rates (without RATE), not equivalent to angular-rate loop logs.';

  @override
  String get pidNoTimeDomainData => 'No time-domain data';

  @override
  String get pidErrorPowerSpectrumRelative => 'Error power spectrum (relative)';

  @override
  String get pidNoFrequencyDomainData => 'No frequency-domain data';

  @override
  String get pidHertzUnit => 'Hz';

  @override
  String get pidAiNotes => 'AI notes';

  @override
  String get pidLegendText => 'Legend: blue=target orange=actual green=error';

  @override
  String get pidFixedWingRateLoopTitle =>
      'Fixed wing (rate loop: RLL_RATE / PTCH_RATE / YAW_RATE)';

  @override
  String get pidVtolQModeTitle => 'VTOL / Q mode (Q_A_RAT)';

  @override
  String get pidNoParametersToDisplay => 'No parameters to display';

  @override
  String pidNoParametersToDisplayInSection(String title) {
    return '$title: No parameters to display';
  }

  @override
  String get pidRuleSuggestion => 'Rule suggestion';

  @override
  String get pidFinalSuggestion => 'Final suggestion';

  @override
  String get authLogin => 'Sign in';

  @override
  String get authRegister => 'Register';

  @override
  String get authSkipLogin => 'Skip for now';

  @override
  String get authSnackEnterEmailPhonePassword =>
      'Enter email or phone and password';

  @override
  String get authLoginFailed => 'Sign-in failed';

  @override
  String get authEnterEmail => 'Please enter your email';

  @override
  String get authInvalidEmailFormat => 'Invalid email format';

  @override
  String get authEnterValidPhone => 'Enter a valid phone number';

  @override
  String get authEnterNickname => 'Please enter a nickname';

  @override
  String get authPasswordMinLength6 => 'Password must be at least 6 characters';

  @override
  String get authPasswordMismatch => 'Passwords do not match';

  @override
  String get authEnterVerificationCode => 'Enter the verification code';

  @override
  String get authRegisterFailed => 'Registration failed';

  @override
  String get authLabelEmailOrPhone => 'Email or phone';

  @override
  String get authHintPhoneDigitsOnly => 'Digits only for phone number';

  @override
  String get authLabelPassword => 'Password';

  @override
  String get authForgotPasswordLink => 'Forgot password?';

  @override
  String get authNoAccountGoRegister => 'No account yet? Register';

  @override
  String get authLabelEmail => 'Email';

  @override
  String get authHintEmailForLogin => 'Used to sign in';

  @override
  String get authLabelVerificationCode => 'Verification code';

  @override
  String get authHintVerificationCode6Digits => '6 digits';

  @override
  String get authPleaseEnterEmailFirst => 'Please enter your email first';

  @override
  String get authVerificationSentCheckEmail =>
      'Verification code sent. Check your email.';

  @override
  String get authSendFailed => 'Send failed';

  @override
  String get authGetVerificationCode => 'Get code';

  @override
  String get authLabelPhone => 'Phone';

  @override
  String get authHintPhoneInputDigitsOnly => 'Digits only';

  @override
  String get authLabelNickname => 'Nickname';

  @override
  String get authHintPasswordAtLeast6 => 'At least 6 characters';

  @override
  String get authLabelConfirmPassword => 'Confirm password';

  @override
  String get authRecoverPasswordTitle => 'Reset password';

  @override
  String get authRecoverPasswordIntro =>
      'Enter the email you registered with. We will send a verification code to that address.';

  @override
  String get authHintEmailReceiveCode => 'For receiving the code';

  @override
  String get authLabelNewPassword => 'New password';

  @override
  String get authLabelConfirmNewPassword => 'Confirm new password';

  @override
  String get authButtonResetPassword => 'Reset password';

  @override
  String get authEnterValidEmail => 'Please enter a valid email';

  @override
  String get authPasswordResetSuccess => 'Password updated. Please sign in.';

  @override
  String get authResetFailed => 'Reset failed';

  @override
  String get authWrongCredentials => 'Incorrect email/phone or password';

  @override
  String get authProvideEmailPhonePassword =>
      'Email or phone and password are required';

  @override
  String get authEmailAlreadyRegistered => 'This email is already registered';

  @override
  String get authPhoneAlreadyRegistered =>
      'This phone number is already registered';

  @override
  String get authUsernameAlreadyRegistered =>
      'This username is already registered';

  @override
  String get authNicknameTaken => 'This nickname is already taken';

  @override
  String get authVerificationWrongOrExpired =>
      'Invalid or expired verification code';

  @override
  String get authVerificationExpired => 'Verification code has expired';

  @override
  String get authSendVerificationFailed => 'Failed to send verification code';

  @override
  String get authSendCodeTooFrequent =>
      'Too many requests. Please try again in 60 seconds.';

  @override
  String get authProvidePhoneAndCode =>
      'Phone number and verification code are required';

  @override
  String get authPhoneInvalid => 'Invalid phone number';

  @override
  String get authEmailNotRegistered => 'This email is not registered';

  @override
  String get authInvalidScene => 'Invalid request';

  @override
  String get authSessionExpired => 'Session expired. Please sign in again.';

  @override
  String get authProvideCurrentAndNewPassword =>
      'Current password and new password are required';

  @override
  String get authCurrentPasswordWrong => 'Current password is incorrect';

  @override
  String get authNewPasswordMinLength6 =>
      'New password must be at least 6 characters';

  @override
  String get authProvidePasswordAndNewPhone =>
      'Password and new phone number are required';

  @override
  String get authWrongPassword => 'Incorrect password';

  @override
  String get authEnter11DigitPhone => 'Enter an 11-digit phone number';

  @override
  String get authPhoneUsedByOtherAccount =>
      'This phone number is already used by another account';

  @override
  String get pointsRedeemScreenTitle => 'Points redemption';

  @override
  String get pointsRedeemRewardCoupon50 => '¥50 no-threshold coupon';

  @override
  String get pointsRedeemRewardAet405aWing => 'AET-405A-WING';

  @override
  String get pointsRedeemRewardAetH743Basic => 'AET-H743-BASIC';

  @override
  String get pointsRedeemRewardAetU7 => 'AET-U7 flight controller';

  @override
  String get pointsRedeemConfirmTitle => 'Confirm redemption';

  @override
  String pointsRedeemConfirmMessage(int points, String title) {
    return 'Use $points points to redeem “$title”?\n$points points will be deducted and a redemption code will be generated.';
  }

  @override
  String get pointsRedeemConfirmSubmit => 'Redeem';

  @override
  String get pointsRedeemSuccessSnack =>
      'Redeemed successfully. Copy the code and contact support.';

  @override
  String pointsRedeemFailed(String error) {
    return 'Redemption failed: $error';
  }

  @override
  String get pointsRedeemCopied => 'Copied to clipboard';

  @override
  String pointsRedeemCurrentPoints(int total) {
    return 'Current points: $total';
  }

  @override
  String get pointsRedeemCodeUsageHint =>
      'You can copy the redemption code for customer support.';

  @override
  String pointsRedeemPointsCost(int points) {
    return '$points points';
  }

  @override
  String get pointsRedeemAction => 'Redeem';

  @override
  String get pointsRedeemInsufficient => 'Not enough points';

  @override
  String pointsRedeemLastRedemption(String title) {
    return 'This redemption: $title';
  }

  @override
  String pointsRedeemRedeemedAt(String time) {
    return 'Redeemed at: $time';
  }

  @override
  String get pointsRedeemCopy => 'Copy';

  @override
  String get pointsRedeemHistoryTitle => 'Redemption history';

  @override
  String get pointsRedeemEmptyHistory => 'No redemption history yet';

  @override
  String get pointsRedeemStatusVerified => 'Verified';

  @override
  String pointsRedeemVerifiedAt(String time) {
    return 'Verified at: $time';
  }

  @override
  String get pointsRedeemUnknownReward => 'Redemption';

  @override
  String get fcRouterNotConnectedCannotOpen =>
      'Not connected. Cannot open flight controller settings.';

  @override
  String get fcRouterProbingMsp => 'Detecting MSP…';

  @override
  String get fcRouterDetectingProtocol => 'Detecting protocol…';

  @override
  String get bfTabSetup => 'Setup';

  @override
  String get bfTabPorts => 'Ports';

  @override
  String get bfTabConfiguration => 'Configuration';

  @override
  String get bfTabReceiver => 'Receiver';

  @override
  String get bfTabModes => 'Modes';

  @override
  String get bfTabPidTuning => 'PID Tuning';

  @override
  String get bfTabCli => 'CLI';

  @override
  String get bfPlaceholderMspBody =>
      'Betaflight configurator (MSP) — this page is a placeholder; features will be ported from the betaflight-configurator source tree.';

  @override
  String get bfPlaceholderNotMspBody =>
      'Not connected to an MSP flight controller, or the link is not Betaflight.';

  @override
  String get bfPlaceholderRefNote =>
      'Reference: clone betaflight-configurator and align MSP handling and each tab with its src directory.';

  @override
  String get bfPlaceholderCliNote =>
      'CLI: INAV CLI page logic may be reused (MSP passthrough or EEPROM writes), adapted to Betaflight’s CLI command set.';

  @override
  String get bfPlaceholderRefButtonLabel =>
      'Port from betaflight-configurator (D: drive)';

  @override
  String get inavSettingsLoadCatalog => 'Load catalog';

  @override
  String get inavSettingsSaveEeprom => 'Save EEPROM';

  @override
  String get inavSettingsReboot => 'Reboot';

  @override
  String get inavSettingsSearchHint => 'Search setting name…';

  @override
  String get inavSettingsLoading => 'Loading…';

  @override
  String get inavSettingsEmptyList => 'No settings yet (tap Load catalog)';

  @override
  String get inavSettingsNoSearchMatch => 'No matches (tap Load catalog first)';

  @override
  String inavSettingsRowMeta(String index, String pgId, String type) {
    return 'index=$index  pg=$pgId  type=$type';
  }

  @override
  String inavSettingsEditorMeta(
      String type, String min, String max, String index) {
    return 'type=$type  range=[$min, $max]  index=$index';
  }

  @override
  String get inavSettingsEditorWrite => 'Write';

  @override
  String get inavSettingsEditorSelect => 'Select';

  @override
  String get inavSettingsEditorValue => 'Value';

  @override
  String get inavSettingsEnterValidDecimal => 'Enter a valid decimal number';

  @override
  String get inavSettingsEnterValidInteger => 'Enter a valid integer';

  @override
  String get roverConfigTitle => 'Rover / boat configuration';

  @override
  String get roverConfigSubtitle =>
      'Choose vehicle type and size, then apply tuned parameters';

  @override
  String get roverConfigApplyParams => 'Apply parameters';

  @override
  String get roverConfigTabPreview => 'Parameter preview';

  @override
  String get roverConfigTabWiring => 'Wiring';

  @override
  String get roverConfigStep1ChooseType => '1. Choose vehicle type';

  @override
  String get roverConfigStep2SteeringDrive => '2. Choose steering and drive';

  @override
  String get roverConfigStep2OmniType => '2. Choose omni layout';

  @override
  String get roverConfigChooseBoatSize => 'Choose boat size';

  @override
  String roverConfigChooseSizeNumbered(String step) {
    return '$step. Choose size';
  }

  @override
  String get roverConfigSelectVehicleFirst =>
      'Please select a vehicle configuration';

  @override
  String roverConfigParamsToApply(int count) {
    return '$count parameters will be applied';
  }

  @override
  String roverConfigParamsCountItems(int count) {
    return '$count items';
  }

  @override
  String get roverParamCategoryBase => 'Base';

  @override
  String get roverParamCategorySteeringPid => 'Steering PID';

  @override
  String get roverParamCategoryFilter => 'Filters';

  @override
  String get roverParamCategoryNavigation => 'Navigation';

  @override
  String get roverParamCategoryThrottle => 'Throttle';

  @override
  String get roverParamCategorySpeed => 'Speed limits';

  @override
  String get roverParamCategoryTurn => 'Turning';

  @override
  String get roverParamCategoryServo => 'Servos';

  @override
  String get roverParamCategoryFailsafe => 'Failsafe';

  @override
  String get roverParamCategoryBrake => 'Brakes';

  @override
  String get roverParamCategoryOther => 'Other';

  @override
  String get roverConfigServoLayoutTitle => 'Servo wiring layout';

  @override
  String get roverConfigWiringCaption => 'Wiring notes';

  @override
  String get roverConfigServoChannelTitle => 'SERVO channel map';

  @override
  String get roverConfigServoUnconfigured => 'Unconfigured';

  @override
  String roverConfigServoFunctionN(int n) {
    return 'Function $n';
  }

  @override
  String roverConfigSetParamFailed(String name) {
    return 'Failed to set parameter $name';
  }

  @override
  String get heliConfigTitle => 'Helicopter configuration';

  @override
  String get heliConfigSubtitle =>
      'Choose type and size, then apply tuned parameters';

  @override
  String get heliConfigApplyParams => 'Apply parameters';

  @override
  String get heliConfigStep1MainType => '1. Choose main type';

  @override
  String get heliConfigTraditionalMobileTitle => 'Traditional single rotor';

  @override
  String get heliConfigTraditionalMobileSubtitle => 'Tail rotor control';

  @override
  String get heliConfigDualMobileTitle => 'Dual rotor (no tail)';

  @override
  String get heliConfigDualMobileSubtitle => 'Coaxial / tandem / transverse';

  @override
  String get heliConfigStep2Size => '2. Choose size';

  @override
  String get heliSizeSmall => 'S';

  @override
  String get heliSizeMedium => 'M';

  @override
  String get heliSizeLarge => 'L';

  @override
  String get heliDualModeCoaxial => 'Coaxial';

  @override
  String get heliDualModeTandem => 'Tandem';

  @override
  String get heliDualModeTransverse => 'Transverse';

  @override
  String get heliConfigTraditionalDesktopTitle =>
      'Traditional single rotor with tail';

  @override
  String get heliConfigTraditionalDesktopDesc =>
      'Most common helicopter layout; tail rotor counters main rotor torque.';

  @override
  String get heliConfigDualDesktopTitle => 'Dual rotor (no tail)';

  @override
  String get heliConfigDualDesktopDesc =>
      'Coaxial, tandem or transverse layouts without a tail rotor.';

  @override
  String get heliConfigStep2SizeDesktop => '2. Choose size';

  @override
  String get heliSizeCardSmallTitle => 'Small electric';

  @override
  String get heliSizeCardSmallSub => '450–500 class | 1–2 kg';

  @override
  String get heliSizeCardMediumTitle => 'Medium electric / nitro';

  @override
  String get heliSizeCardMediumSub => '600–700 class | 3–6 kg';

  @override
  String get heliSizeCardLargeTitle => 'Large nitro / turbine';

  @override
  String get heliSizeCardLargeSub => '800+ class | 8 kg+';

  @override
  String get heliConfigStep2DualMode => '2. Choose dual-rotor mode';

  @override
  String get heliDualModeCardCoaxDesc =>
      'Upper and lower rotors, coaxial counter-rotation';

  @override
  String get heliDualModeCardTandemDesc => 'Fore and aft rotors (e.g. Chinook)';

  @override
  String get heliDualModeCardTransverseDesc => 'Left/right rotors (e.g. V-22)';

  @override
  String get heliConfigStep3DualSize => '3. Choose size';

  @override
  String get heliConfigSelectTypeHint =>
      'Choose helicopter type and size to preview parameters';

  @override
  String heliConfigParamsToApply(int count) {
    return '$count parameters will be applied';
  }

  @override
  String heliConfigParamsCountItems(int count) {
    return '$count items';
  }

  @override
  String get heliConfigWiringHint =>
      'Choose helicopter type and size to view wiring';

  @override
  String get heliConfigServoOutputWiring => 'Servo / output wiring';

  @override
  String heliConfigPhysicalConnection(String detail) {
    return 'Physical: $detail';
  }

  @override
  String get heliConfigServoUnused => 'Unused';

  @override
  String get heliConfigWiringTipTraditional =>
      'Traditional single-rotor wiring:\\n• Main motor → SERVO1\\n• Swash servos → SERVO3–5 (three servos)\\n• Tail servo → SERVO6\\n• Match ESC signal wires to FC outputs\\n• Check throws/direction; use SERVOx_REVERSED if needed';

  @override
  String get heliConfigWiringTipDual =>
      'Dual-rotor wiring:\\n• Main motor → SERVO1\\n• Secondary motor → SERVO2\\n• Main swash → SERVO3–5\\n• Secondary swash → SERVO6–8\\n• Coaxial: motors counter-rotate for yaw\\n• Ensure main/secondary rotors oppose torque';

  @override
  String get heliParamCategoryBase => 'Base';

  @override
  String get heliParamCategoryPid => 'PID control';

  @override
  String get heliParamCategoryFilter => 'Filters';

  @override
  String get heliParamCategoryAccel => 'Acceleration limits';

  @override
  String get heliParamCategorySwash => 'Swash / collective';

  @override
  String get heliParamCategoryRsc => 'RSC governor';

  @override
  String get heliParamCategoryThrottleCurve => 'Throttle curve';

  @override
  String get heliParamCategoryGovernor => 'Governor';

  @override
  String get heliParamCategoryTail => 'Tail rotor';

  @override
  String get heliParamCategoryDdfp => 'DDFP tail';

  @override
  String get heliParamCategoryDualRotor => 'Dual rotor';

  @override
  String get heliParamCategoryHover => 'Hover';

  @override
  String get heliParamCategoryOther => 'Other';

  @override
  String get heliParamCategoryVibration => 'Vibration';

  @override
  String heliConfigSetParamFailed(String name) {
    return 'Failed to set parameter $name';
  }

  @override
  String get rtkNtripTitle => 'RTK / NTRIP corrections';

  @override
  String get rtkNtripTargetPrefix => 'MAVLink target (sys/comp)';

  @override
  String get rtkNtripCasterUrl => 'Caster URL';

  @override
  String get rtkNtripUrlHint => 'http://user:pass@host:2101/mount';

  @override
  String get rtkNtripV1 => 'NTRIP 1.0 (HTTP/1.0 GET)';

  @override
  String get rtkNtripGgaSource => 'GGA approximate position';

  @override
  String get rtkNtripGgaMissionHome => 'Mission planning HOME';

  @override
  String get rtkNtripGgaTelemetryHome => 'HOME_POSITION from vehicle';

  @override
  String get rtkNtripGgaManual => 'Manual lat / lon / alt (m)';

  @override
  String get rtkNtripLat => 'Latitude (deg)';

  @override
  String get rtkNtripLon => 'Longitude (deg)';

  @override
  String get rtkNtripAltM => 'Alt (m)';

  @override
  String get rtkNtripStatCaster => 'Bytes from caster: ';

  @override
  String get rtkNtripStatVehicle => 'RTCM payload to FC: ';

  @override
  String get rtkNtripError => 'Error';

  @override
  String get rtkNtripStart => 'Start inject';

  @override
  String get rtkNtripStop => 'Stop';

  @override
  String get rtkNtripMenu => 'RTK';

  @override
  String get rtkTopBarRtk1 => 'RTK1';

  @override
  String get rtkTopBarRtk2 => 'RTK2';

  @override
  String get rtkUnifiedInjectTitle => 'RTK Full Injection';

  @override
  String get rtkSectionSourceInject => 'Source & Injection';

  @override
  String get rtkSectionAutoConfig => 'Auto Configuration';

  @override
  String get rtkSectionStatusMonitor => 'Status Monitor';

  @override
  String get rtkSectionBaseManagement => 'Base Management';

  @override
  String get rtkSectionExecutionFeedback => 'Execution Feedback';

  @override
  String rtkPlatformTarget(String platform, String system, String component) {
    return 'Platform: $platform · Target: $system/$component';
  }

  @override
  String rtkCapabilitySummary(String serial, String autoConfig, String ntrip) {
    return 'Capability limits: Serial=$serial AutoConfig=$autoConfig NTRIP=$ntrip';
  }

  @override
  String get rtkCapabilityAvailable => 'Available';

  @override
  String get rtkCapabilityUnavailable => 'Unavailable';

  @override
  String get rtkFeedbackHasFailures => 'Some commands failed';

  @override
  String get rtkFeedbackAutoConfigSuccess =>
      'Auto configuration completed successfully';

  @override
  String rtkFeedbackSummary(String summary) {
    return 'Summary: $summary';
  }

  @override
  String get rtkFailureCopied => 'Failure details copied to clipboard';

  @override
  String get rtkCopyFailureDetail => 'Copy failure details';

  @override
  String rtkFailureDetailTitle(String count) {
    return 'Failed commands ($count)';
  }

  @override
  String get rtkLabelDataSource => 'Data source';

  @override
  String get rtkLabelInjectMode => 'Injection mode';

  @override
  String get rtkInjectGpsRtcmData => 'GPS_RTCM_DATA';

  @override
  String get rtkInjectGpsInjectData => 'GPS_INJECT_DATA';

  @override
  String rtkSerialPortsAvailable(String ports) {
    return 'Available: $ports';
  }

  @override
  String get rtkSerialPortsUnavailable => 'No serial ports found';

  @override
  String get rtkEnableReceiverAutoConfig =>
      'Enable receiver auto configuration';

  @override
  String get rtkSurveyDurationSec => 'Survey duration';

  @override
  String get rtkSurveyAccuracyM => 'Survey accuracy';

  @override
  String get rtkAckRetry => 'ACK retries';

  @override
  String get rtkAckTimeoutMs => 'ACK timeout';

  @override
  String get rtkApplySurveyInMode => 'Apply Survey-In mode';

  @override
  String get rtkApplyFixedBaseMode => 'Apply fixed base mode';

  @override
  String get rtkMetricInput => 'Input';

  @override
  String get rtkMetricOutput => 'Output';

  @override
  String get rtkMetricTotalIn => 'Total in';

  @override
  String get rtkMetricTotalOut => 'Total out';

  @override
  String rtkRtcmTypes(String types) {
    return 'RTCM types: $types';
  }

  @override
  String get rtkFailureAckTimeout => 'ACK timeout';

  @override
  String get rtkFailureAckNack => 'Device returned NACK';

  @override
  String get rtkFailureWriteError => 'Write failed';

  @override
  String get rtkCurrentBaseNotSet => 'Current base: not set';

  @override
  String rtkCurrentBaseValue(String name, String lat, String lon, String alt) {
    return 'Current base: $name ($lat, $lon, ${alt}m)';
  }

  @override
  String get rtkSaveCurrentBase => 'Save current base';

  @override
  String rtkExportedCount(String count) {
    return 'Exported $count entries to debug clipboard log';
  }

  @override
  String get rtkExportListDebug => 'Export list (debug log)';

  @override
  String get rtkSearchBaseLabel => 'Search bases (name/coordinates)';

  @override
  String get rtkActionUse => 'Use';

  @override
  String get unableToAccessFilePath => 'Unable to access file path';

  @override
  String get pleaseSelectParamFormatFile =>
      'Please select a .param format file';

  @override
  String get rcCalibrationNotConnectedStart =>
      'Not connected, unable to start calibration';

  @override
  String get rcCalibrationChannelInputAbnormalCancelled =>
      'Channel 1 input abnormal, calibration cancelled';

  @override
  String get rcCalibrationNotConnectedSave =>
      'Not connected, cannot save calibration';

  @override
  String rcCalibrationSaveChannelFailed(String channelNum) {
    return 'Failed to save channel $channelNum';
  }

  @override
  String rcCalibrationPartialSaveFailed(int successCount, int failCount) {
    return 'Some channels failed to save (success: $successCount, failed: $failCount)';
  }

  @override
  String rcCalibrationSaveFailed(String error) {
    return 'Failed to save calibration: $error';
  }

  @override
  String get rcCalibrationSaveReverseSettingFailed =>
      'Failed to save reverse setting';

  @override
  String motorTestPercentBelowSpinArmWarning(
      int percent, int motSpinArmPercent) {
    return 'Percent ($percent%) is below MOT_SPIN_ARM ($motSpinArmPercent%), motor may not start. Increase to at least $motSpinArmPercent%.';
  }

  @override
  String waypointInputError(String error) {
    return 'Input error: $error';
  }

  @override
  String get editWaypoint => 'Edit Waypoint';

  @override
  String get commandType => 'Command Type';

  @override
  String get waypointEditNonNavHint =>
      'Note: this type of command executes after the mission reaches the previous item and transitions into it. Trigger timing is determined by mission order, not by the latitude/longitude stored in this item (coordinates are often only for map visualization). If you need to trigger at a specific location, insert a waypoint before this command at that location.';

  @override
  String get waypointCoordFallbackError =>
      'Unable to determine a fallback coordinate: add a waypoint from map or ensure the mission already has a waypoint/home position with coordinates.';

  @override
  String get statusTextPrefixPreArm => 'Pre-arm:';

  @override
  String get statusTextPrefixArm => 'Arm:';

  @override
  String statusTextTrimOkRollPitchYaw(String roll, String pitch, String yaw) {
    return 'Trim OK: roll $roll, pitch $pitch, yaw $yaw';
  }

  @override
  String get statusTextAccelerometerCalibrationCompleted =>
      'Accelerometer calibration completed';

  @override
  String get statusTextBeginningInsCalibrationDoNotMovePlane =>
      'Starting INS calibration, please keep aircraft still';

  @override
  String get statusText3dAccelCalibrationNeeded =>
      '3D Accel calibration needed';

  @override
  String get statusTextAccelsCalibratedRequiresReboot =>
      'Accels calibrated requires reboot';

  @override
  String get statusTextAccelsInconsistent => 'Accels inconsistent';

  @override
  String get statusTextAccelsNotHealthy => 'Accels not healthy';

  @override
  String get statusTextAdsbThreatDetected => 'ADSB threat detected';

  @override
  String get statusTextAhrsNotUsingConfiguredType =>
      'AHRS: not using configured AHRS type';

  @override
  String get statusTextAhrsWaitingForHome => 'AHRS: waiting for home';

  @override
  String get statusTextAhrsNotHealthy => 'AHRS not healthy';

  @override
  String get statusTextAhrsDcmActive => 'AHRS: DCM active';

  @override
  String get statusTextAhrsEkf2Active => 'AHRS: EKF2 active';

  @override
  String get statusTextAhrsEkf3Active => 'AHRS: EKF3 active';

  @override
  String get statusTextMustBeDisarmedForMotorTest =>
      'Must be disarmed for motor test';

  @override
  String statusTextEkf3ImuTiltAlignmentComplete(String imu) {
    return 'EKF3 IMU$imu tilt alignment complete';
  }

  @override
  String statusTextEkf3ImuInitialised(String imu) {
    return 'EKF3 IMU$imu initialised';
  }

  @override
  String statusTextEkf3ImuInitialYawAlignmentComplete(String imu) {
    return 'EKF3 IMU$imu initial yaw alignment complete';
  }

  @override
  String statusTextEkf3ImuOriginSet(String imu) {
    return 'EKF3 IMU$imu origin set';
  }

  @override
  String statusTextEkf3ImuMagInitialYawAlignmentComplete(
      String imu, String mag) {
    return 'EKF3 IMU$imu MAG$mag initial yaw alignment complete';
  }

  @override
  String statusTextEkf3ImuMagInFlightYawAlignmentComplete(
      String imu, String mag) {
    return 'EKF3 IMU$imu MAG$mag in-flight yaw alignment complete';
  }

  @override
  String statusTextEkf2ImuTiltAlignmentComplete(String imu) {
    return 'EKF2 IMU$imu tilt alignment complete';
  }

  @override
  String statusTextEkf2ImuInitialised(String imu) {
    return 'EKF2 IMU$imu initialised';
  }

  @override
  String statusTextEkf2ImuInitialYawAlignmentComplete(String imu) {
    return 'EKF2 IMU$imu initial yaw alignment complete';
  }

  @override
  String statusTextEkf2ImuOriginSet(String imu) {
    return 'EKF2 IMU$imu origin set';
  }

  @override
  String statusTextSensorNotFound(String sensor, String index) {
    return '$sensor[$index]: no sensor found';
  }

  @override
  String statusTextEscBlheliInstalledOnPort(String port) {
    return 'ESC: BLHeli installed on port $port';
  }

  @override
  String statusTextEscMotorsMask(String count, String mask) {
    return 'ESC: $count motors mask=$mask';
  }

  @override
  String statusTextAirspeedInitFailed(String index) {
    return 'Airspeed $index init failed';
  }

  @override
  String statusTextAirspeedNotInitializedCannotCal(String index) {
    return 'Airspeed $index not initialized, cannot cal';
  }

  @override
  String statusTextRcoutOutputBanner(
      String pwmRange, String dshotRange, String neopRange) {
    return ' PWM:$pwmRange DS300:$dshotRange NeoP:$neopRange';
  }

  @override
  String get statusTextArdupilotReady => 'ArduPilot Ready';

  @override
  String get statusTextInitialisingArdupilot => 'Initialising ArduPilot';

  @override
  String get statusTextCalibratingBarometer => 'Calibrating barometer';

  @override
  String get statusTextBaroNoSensorsSkippingCalibration =>
      'Baro: no sensors found, skipping calibration';

  @override
  String get statusTextBaroSkippingCalibrationAfterWdgReset =>
      'Baro: skipping calibration after WDG reset';

  @override
  String get statusTextNoAirspeedSensor => 'No airspeed sensor';

  @override
  String get statusTextAirspeedSkippingCal => 'Airspeed: skipping cal';

  @override
  String get statusTextWarningArmingChecksDisabled =>
      'Warning: Arming Checks Disabled';

  @override
  String get statusTextConfigErrorFixProblemThenReboot =>
      'Config Error: fix problem then reboot';

  @override
  String get statusTextClearingMission => 'Clearing Mission';

  @override
  String get statusTextMissionContinue => 'Mission continue';

  @override
  String get statusTextMissionReturnedToInterruptedWp =>
      'Mission: Returned to interrupted WP';

  @override
  String get statusTextFailedToAllocateWindowForIns =>
      'Failed to allocate window for INS';

  @override
  String get statusTextInsUnableToInitialiseDriver =>
      'INS: unable to initialise driver';

  @override
  String get statusTextSkippingInsCalibration => 'Skipping INS calibration';

  @override
  String get statusTextTcalFinishedAllImus => 'TCAL finished all IMUs';

  @override
  String get statusTextBeginningInsCalibrationDoNotMoveVehicle =>
      'Beginning INS calibration. Do not move vehicle';

  @override
  String get statusTextFlightModeChangeFailed => 'Flight mode change failed';

  @override
  String get statusTextMustBeArmedForTakeoff => 'Must be armed for takeoff';

  @override
  String get statusTextLandComplete => 'Land complete';

  @override
  String get statusTextParachuteReleased => 'Parachute: Released';

  @override
  String get statusTextOdidLostOperatorLocation =>
      'ODID: lost operator location';

  @override
  String get statusTextOdidLostTransmitter => 'ODID: lost transmitter';

  @override
  String get statusTextOdidTransmitterOk => 'ODID: transmitter OK';

  @override
  String get statusTextLandingSequenceStart => 'Landing sequence start';

  @override
  String get statusTextLandingSequenceActive => 'Landing sequence active';

  @override
  String get statusTextTerrainAllocationFailed => 'Terrain: Allocation failed';

  @override
  String get statusTextStartingEscCalibration => 'Starting ESC calibration';

  @override
  String get statusTextTakeoffWaitingForRudderRelease =>
      'Takeoff waiting for rudder release';

  @override
  String get statusTextDisarmRudderDisarmDisabled =>
      'Disarm: rudder disarm disabled';

  @override
  String get statusTextRudderDisarmDisabled => 'Rudder disarm: disabled';

  @override
  String get statusTextFailedToSetFieldElevationArmed =>
      'Failed to Set Field Elevation: Armed';

  @override
  String get statusTextCannotCalibrateWithQTrimPitchSet =>
      'Cannot calibrate with Q_TRIM_PITCH set';

  @override
  String get statusTextGroundStart => 'Ground start';

  @override
  String get statusTextGroundStartWithDelay => 'Ground start with delay';

  @override
  String get statusTextAlreadyFlyingNoTakeoff => 'Already flying - no takeoff';

  @override
  String statusTextAhrsFilterActive(String filter) {
    return 'AHRS: $filter active';
  }

  @override
  String statusTextBarometerCalibrationComplete(String index) {
    return 'Barometer $index calibration complete';
  }

  @override
  String statusTextAirspeedCalibrated(String index) {
    return 'Airspeed $index calibrated';
  }

  @override
  String statusTextAirspeedCalibratedWithOffset(String index, String offset) {
    return 'Airspeed $index calibrated, offset = $offset';
  }

  @override
  String statusTextAirspeedCalibrationStarted(String index) {
    return 'Airspeed $index calibration started';
  }

  @override
  String statusTextAirspeedUnhealthy(String index) {
    return 'Airspeed $index unhealthy';
  }

  @override
  String statusTextEkf3ImuForcedReset(String imu) {
    return 'EKF3 IMU$imu forced reset';
  }

  @override
  String statusTextEkf3ImuYawAligned(String imu) {
    return 'EKF3 IMU$imu yaw aligned';
  }

  @override
  String statusTextEkf3ImuStoppedAiding(String imu) {
    return 'EKF3 IMU$imu stopped aiding';
  }

  @override
  String statusTextEkf3ImuStartedRelativeAiding(String imu) {
    return 'EKF3 IMU$imu started relative aiding';
  }

  @override
  String statusTextEkf3ImuIsUsingGps(String imu) {
    return 'EKF3 IMU$imu is using GPS';
  }

  @override
  String statusTextGpsDetected(String index, String type) {
    return 'GPS $index: detected $type';
  }

  @override
  String statusTextEscBadChannel(String channel) {
    return 'ESC: bad channel $channel';
  }

  @override
  String statusTextEscRunningTestOnChannel(String channel) {
    return 'ESC: Running test on channel $channel';
  }

  @override
  String statusTextEscTestResult(String result) {
    return 'ESC: Test $result';
  }

  @override
  String statusTextFieldElevationSet(String meters) {
    return 'Field Elevation Set: ${meters}m';
  }

  @override
  String get statusTextEnteredVtolMode => 'Entered VTOL mode';

  @override
  String get statusTextExitedVtolMode => 'Exited VTOL mode';

  @override
  String get statusTextInvalidVtolMode => 'Invalid VTOL mode';

  @override
  String get statusTextVtolNotAvailable => 'VTOL not available';

  @override
  String get statusTextVtolTransitionOnlyInAuto =>
      'VTOL transition only in AUTO';

  @override
  String get statusTextTransitionAirspeedWait => 'Transition airspeed wait';

  @override
  String get statusTextTransitionDone => 'Transition done';

  @override
  String get statusTextTransitionFailedExceededTimeLimit =>
      'Transition failed, exceeded time limit';

  @override
  String get statusTextTransitionFwDone => 'Transition FW done';

  @override
  String get statusTextFailedCompleteTakeoffWithinTimeLimit =>
      'Failed to complete takeoff within time limit';

  @override
  String get statusTextFailedCompleteTakeoffExcessiveWind =>
      'Failed to complete takeoff, excessive wind';

  @override
  String get statusTextUserTakeoffOnlyInGuidedMode =>
      'User Takeoff only in GUIDED mode';

  @override
  String get statusTextEngineRunning => 'Engine running';

  @override
  String get statusTextStartingEngine => 'Starting engine';

  @override
  String get statusTextStoppedEngine => 'Stopped engine';

  @override
  String get statusTextEngineAlreadyRunning => 'Engine: already running';

  @override
  String get statusTextEngineAboveRedlineRpm => 'Engine: Above redline RPM';

  @override
  String get statusTextEngineMaxCrankAttemptsReached =>
      'Engine max crank attempts reached';

  @override
  String get statusTextEngineStartControlDisabledByAux =>
      'Engine: start control disabled by aux function';

  @override
  String get statusTextUncommandedEngineStop => 'Uncommanded engine stop';

  @override
  String get statusTextUnknownEfiType => 'Unknown EFI type';

  @override
  String get statusTextSmartRtlDeactivatedInitFailed =>
      'SmartRTL deactivated: init failed';

  @override
  String get statusTextSmartRtlLowOnSpace => 'SmartRTL Low on space!';

  @override
  String get statusTextTerminatingDueToDualLoss =>
      'Terminating due to dual loss';

  @override
  String get statusTextTerminatingDueToFenceBreach =>
      'Terminating due to fence breach';

  @override
  String get statusTextTerminatingDueToRcFailure =>
      'Terminating due to RC failure';

  @override
  String get statusTextUnableToTerminateNotConfigured =>
      'Unable to terminate, termination is not configured';

  @override
  String get statusTextAfsNotEnabledCantTerminate =>
      'AFS not enabled, can\'t terminate the vehicle';

  @override
  String get statusTextAfsStateAfsAuto => 'AFS State: AFS_AUTO';

  @override
  String get statusTextAfsStateAfsAutoGcsOk =>
      'AFS State: AFS_AUTO, GCS now OK';

  @override
  String get statusTextAfsStateAfsAutoGpsOk =>
      'AFS State: AFS_AUTO, GPS now OK';

  @override
  String get statusTextAfsStateDataLinkLoss => 'AFS State: DATA_LINK_LOSS';

  @override
  String get statusTextAfsStateGpsLoss => 'AFS State: GPS_LOSS';

  @override
  String get statusTextAdsbIdent => 'ADSB: IDENT!';

  @override
  String get statusTextAdsbUnableInitializeDriver =>
      'ADSB: Unable to initialize ADSB driver';

  @override
  String get statusTextAdsbUnableInitializeVehicleList =>
      'ADSB: Unable to initialize ADSB vehicle list';

  @override
  String get statusTextLandingAbortSequenceStart =>
      'Landing abort sequence start';

  @override
  String get statusTextLandDescendStarted => 'Land descend started';

  @override
  String get statusTextLandFinalStarted => 'Land final started';

  @override
  String get statusTextLandingConfigErrorInvalidLandType =>
      'Landing configuration error, invalid LAND_TYPE';

  @override
  String get statusTextInLandingSequenceMissionReset =>
      'In landing sequence: mission reset';

  @override
  String get statusTextUnableRestartLandingSequence =>
      'Unable to restart landing sequence';

  @override
  String get statusTextUnableStartLandingSequence =>
      'Unable to start landing sequence';

  @override
  String get statusTextLandingGearDeploy => 'LandingGear: DEPLOY';

  @override
  String get statusTextLandingGearRetract => 'LandingGear: RETRACT';

  @override
  String get statusTextManualRecoveryStarted => 'Manual recovery started';

  @override
  String get statusTextReturnPathActive => 'Return path active';

  @override
  String get statusTextReturnPathStarted => 'Return path started';

  @override
  String get statusTextRejectingRtlCloserLand =>
      'Rejecting RTL: closer land if mis continued';

  @override
  String get statusTextMinAltFenceEnabledAuto =>
      'Min Alt fence enabled (auto enable)';

  @override
  String get statusTextPayloadPlaceAborted => 'Payload place aborted';

  @override
  String get statusTextOutOfMemoryForUpload => 'Out of memory for upload';

  @override
  String get statusTextRestoredWatchdogHome => 'Restored watchdog home';

  @override
  String get statusTextSoaringDisabled => 'Soaring: Disabled.';

  @override
  String get statusTextSoaringEnabledAutomaticModeChanges =>
      'Soaring: Enabled, automatic mode changes.';

  @override
  String get statusTextSoaringEnabledManualModeChanges =>
      'Soaring: Enabled, manual mode changes.';

  @override
  String get statusTextNetInitialized => 'NET: Initialized';

  @override
  String get statusTextNetBackendFailed => 'NET: backend failed';

  @override
  String get statusTextNetBackendInitFailed => 'NET: backend init failed';

  @override
  String get statusTextFlowCalFailedToStart => 'FlowCal: failed to start';

  @override
  String get statusTextFailedToInitializeMavftp =>
      'failed to initialize MAVFTP';

  @override
  String get statusTextFtpDisabled => 'FTP disabled';

  @override
  String statusTextUnsupportedFtpOpcode(String opcode) {
    return 'Unsupported FTP: $opcode';
  }

  @override
  String get statusTextCompassCalRequiresRebootAfterPriorityChange =>
      'Compass cal requires reboot after priority change';

  @override
  String get statusTextCompassCalObjectNotInitialised =>
      'Compass cal object not initialised';

  @override
  String get statusTextCompassCalRequiresGpsLock =>
      'Compass cal requires GPS lock';

  @override
  String get statusTextCompassCalibratorCannotStartThread =>
      'CompassCalibrator: Cannot start compass thread.';

  @override
  String get statusTextCompassCalibrationFailedToStart =>
      'Compass calibration failed to start';

  @override
  String get statusTextDisarmToAllowCompassCalibration =>
      'Disarm to allow compass calibration';

  @override
  String get statusTextMagNoPositionAvailable => 'Mag: no position available';

  @override
  String get statusTextMagWmmTableError => 'Mag: WMM table error';

  @override
  String statusTextAllocationErrorUnableToAllocate(String resource) {
    return 'Unable to allocate $resource';
  }

  @override
  String get statusTextTrimOverMaximumTenDegrees =>
      'trim over maximum of 10 degrees';

  @override
  String get statusTextUnsupportedTrimRotation => 'unsupported trim rotation';

  @override
  String statusTextMissionTwoItems(String index, String item) {
    return 'Mission: $index $item';
  }

  @override
  String statusTextMissionThreeItems(String index, String item, String value) {
    return 'Mission: $index $item $value';
  }

  @override
  String statusTextMissionJump(String index, String current, String total) {
    return 'Mission: $index Jump $current/$total';
  }

  @override
  String get statusTextFlightPlanReceived => 'Flight plan received';

  @override
  String get statusTextFlightPlanUpdateRejected =>
      'Flight plan update rejected';

  @override
  String get statusTextMissionUploadTimeout => 'Mission upload timeout';

  @override
  String get statusTextMissionCompleteChangingModeToRtl =>
      'Mission complete, changing mode to RTL';

  @override
  String get statusTextAutoMissionChangedRestartedCommand =>
      'Auto mission changed, restarted command';

  @override
  String get statusTextAutoMissionChangedFailedRestartCommand =>
      'Auto mission changed but failed to restart command';

  @override
  String get statusTextAutoMissingTakeoffCmd => 'Auto: Missing Takeoff Cmd';

  @override
  String get statusTextAircraftInAutoWithoutRunningMission =>
      'Aircraft in auto without a running mission';

  @override
  String get statusTextTakeoffWaypointRequired => 'Takeoff waypoint required';

  @override
  String get statusTextModeChangeAutoRtlFailedNoLandingSequence =>
      'Mode change to AUTO RTL failed: No landing sequence found';

  @override
  String get statusTextModeChangeAutoRtlFailedNoReturnPath =>
      'Mode change to AUTO RTL failed: No return path found';

  @override
  String get statusTextModeChangeAutoRtlFailedNoReturnPathOrLanding =>
      'Mode change to AUTO RTL failed: No return path or landing sequence found';

  @override
  String statusTextModeChangeDeniedInFenceRecovery(Object mode) {
    return 'Mode change to $mode denied, in fence recovery';
  }

  @override
  String statusTextModeChangeDeniedGcsEntryDisabled(Object mode) {
    return 'Mode change to $mode denied, GCS entry disabled (FLTMODE_GCSBLOCK)';
  }

  @override
  String statusTextModeChangeDeniedWhileInBreach(Object mode) {
    return 'Mode change to $mode denied, while in breach';
  }

  @override
  String statusTextModeChangeDeniedWithReason(Object mode, Object reason) {
    return 'Mode change to $mode denied, $reason';
  }

  @override
  String get statusTextLoiterOrbitsComplete => 'Loiter orbits complete';

  @override
  String get statusTextLoiterTimeComplete => 'Loiter time complete';

  @override
  String get statusTextLoiterToAltComplete => 'Loiter to alt complete';

  @override
  String get statusTextReachedAltitude => 'Reached altitude';

  @override
  String get statusTextNeedMavlink2ForItemTransfer =>
      'Need mavlink2 for item transfer';

  @override
  String get statusTextGotMissionItemUseMissionItemInt =>
      'got MISSION_ITEM; GCS should send MISSION_ITEM_INT';

  @override
  String get statusTextGotMissionRequestUseMissionRequestInt =>
      'got MISSION_REQUEST; use MISSION_REQUEST_INT!';

  @override
  String get statusTextStartingVtolLandApproachPath =>
      'Starting VTOL land approach path';

  @override
  String get statusTextUnableToStartFindLandingAbortSequence =>
      'Unable to start find a landing abort sequence';

  @override
  String get statusTextNavScriptTimeOut => 'NavScript time out';

  @override
  String get statusTextNavScriptTimeTimedOut => 'NavScriptTime timed out';

  @override
  String statusTextReachedWaypoint(String index, String distance) {
    return 'Reached waypoint #$index dist ${distance}m';
  }

  @override
  String statusTextPassedWaypoint(String index, String distance) {
    return 'Passed waypoint #$index dist ${distance}m';
  }

  @override
  String statusTextReachedCommand(String index) {
    return 'Reached command #$index';
  }

  @override
  String statusTextDelayingSeconds(String seconds) {
    return 'Delaying $seconds sec';
  }

  @override
  String statusTextTakeoffCompleteAt(String altitude) {
    return 'Takeoff complete at ${altitude}m';
  }

  @override
  String statusTextTakeoffLevelOffStartingAt(String altitude) {
    return 'Takeoff level-off starting at ${altitude}m';
  }

  @override
  String get statusTextClimbingToTkoffAltThenLoitering =>
      'Climbing to TKOFF alt then loitering';

  @override
  String get statusTextAboveTkoffAltLoitering => 'Above TKOFF alt - loitering';

  @override
  String statusTextTakeoffToAltDistHeading(
      String alt, String dist, String heading) {
    return 'Takeoff to ${alt}m for ${dist}m heading $heading deg';
  }

  @override
  String get statusTextThrottleArmed => 'Throttle armed';

  @override
  String get statusTextThrottleDisarmed => 'Throttle disarmed';

  @override
  String statusTextAutolandDirection(String direction) {
    return 'Autoland direction= $direction';
  }

  @override
  String statusTextTriggeredAutoGpsSpeed(String speed) {
    return 'Triggered AUTO. GPS speed = $speed';
  }

  @override
  String statusTextArmedAutoXaccelWaiting(String accel, String seconds) {
    return 'Armed AUTO, xaccel = $accel m/s/s, waiting $seconds sec';
  }

  @override
  String get statusTextTimeoutAuto => 'Timeout AUTO';

  @override
  String get statusTextBadLaunchAuto => 'Bad launch AUTO';

  @override
  String statusTextTakeoffTimeoutLowSpeed(String speed) {
    return 'Takeoff timeout: $speed m/s speed < 4m/s';
  }

  @override
  String statusTextMissionStartingCircle(String current, String total) {
    return 'Mission: starting circle $current/$total';
  }

  @override
  String statusTextWatchdogResumeWp(String index) {
    return 'Watchdog: resume WP $index';
  }

  @override
  String statusTextLoiterToAltStuckAt(String altitude) {
    return 'Loiter to alt was stuck at $altitude';
  }

  @override
  String statusTextSkippingInvalidCmd(String index) {
    return 'Skipping invalid cmd #$index';
  }

  @override
  String statusTextOnlyItemsSupported(String count) {
    return 'Only $count items are supported';
  }

  @override
  String statusTextHoldingCourse(
      String course, String speed, String remaining) {
    return 'Holding course $course at ${speed}m/s ($remaining)';
  }

  @override
  String statusTextReachedDescentRate(String rate) {
    return 'Reached descent rate $rate m/s';
  }

  @override
  String statusTextSetAirspeed(String speed) {
    return 'Set airspeed $speed m/s';
  }

  @override
  String statusTextSetGroundspeed(String speed) {
    return 'Set groundspeed $speed';
  }

  @override
  String statusTextSetInverted(String value) {
    return 'Set inverted $value';
  }

  @override
  String statusTextSetThrottle(String value) {
    return 'Set throttle $value';
  }

  @override
  String statusTextSelectedApproachPath(String distance) {
    return 'Selected an approach path of $distance';
  }

  @override
  String statusTextEkf2ImuForcedReset(String imu) {
    return 'EKF2 IMU$imu forced reset';
  }

  @override
  String statusTextEkf2ImuStoppedAiding(String imu) {
    return 'EKF2 IMU$imu has stopped aiding';
  }

  @override
  String statusTextEkf2ImuIsUsingGps(String imu) {
    return 'EKF2 IMU$imu is using GPS';
  }

  @override
  String statusTextEkf2ImuIsUsingExternalNav(String imu) {
    return 'EKF2 IMU$imu is using external nav data';
  }

  @override
  String statusTextEkf3ImuEmergencyYawReset(String imu) {
    return 'EKF3 IMU$imu emergency yaw reset';
  }

  @override
  String statusTextEkf3ImuGsfNotEnoughMemory(String imu) {
    return 'EKF3 IMU$imu GSF: not enough memory';
  }

  @override
  String statusTextEkf3ImuIsUsingExternalNav(String imu) {
    return 'EKF3 IMU$imu is using external nav data';
  }

  @override
  String statusTextEkf3ImuIsUsingRangeBeacons(String imu) {
    return 'EKF3 IMU$imu is using range beacons';
  }

  @override
  String statusTextEkf3ImuMagGroundMagAnomaly(String imu, String mag) {
    return 'EKF3 IMU$imu MAG$mag ground mag anomaly, yaw re-aligned';
  }

  @override
  String statusTextBatteryStatus(
      String index, String state, String voltage, String mah) {
    return 'Battery $index is $state ${voltage}V used $mah mAh';
  }

  @override
  String statusTextAdsbFoundTransceiverOnChannel(String channel) {
    return 'ADSB: Found transceiver on channel $channel';
  }

  @override
  String statusTextAbortingTerminationDueTo(String reason) {
    return 'Aborting termination due to $reason';
  }

  @override
  String statusTextMagCompassDevidRemoved(String index, String devid) {
    return 'Mag: Compass #$index with DEVID $devid removed';
  }

  @override
  String statusTextMagCompassDevidReplaced(String index, String devid) {
    return 'Mag: Compass #$index with DEVID $devid replaced';
  }

  @override
  String statusTextCanBusMessage(String bus, String message) {
    return 'CAN[$bus] $message';
  }

  @override
  String get statusTextAirspeed1NotHealthy => 'Airspeed 1 not healthy';

  @override
  String get statusTextAltDisparity => 'Alt disparity';

  @override
  String get statusTextAltitudeDisparity => 'Altitude disparity';

  @override
  String get statusTextAutoModeNotArmable => 'AUTO mode not armable';

  @override
  String get statusTextBatteryBelowMinArmingCapacity =>
      'Battery below minimum arming capacity';

  @override
  String get statusTextBatteryBelowMinArmingVoltage =>
      'Battery below minimum arming voltage';

  @override
  String get statusTextBatteryUnhealthy => 'Battery unhealthy';

  @override
  String get statusTextBatteryFailsafe => 'Battery failsafe';

  @override
  String get statusTextBatteryLowVoltageFailsafe =>
      'Battery low voltage failsafe';

  @override
  String get statusTextBatteryCriticalVoltageFailsafe =>
      'Battery critical voltage failsafe';

  @override
  String get statusTextBatteryLowCapacityFailsafe =>
      'Battery low capacity failsafe';

  @override
  String get statusTextBatteryCriticalCapacityFailsafe =>
      'Battery critical capacity failsafe';

  @override
  String get statusTextBatteryFailsafeMisconfiguration =>
      'Battery failsafe misconfiguration';

  @override
  String get statusTextBatteryCapacityFailsafeCriticalGteLow =>
      'Battery capacity failsafe critical >= low';

  @override
  String get statusTextBatteryVoltageFailsafeCriticalGteLow =>
      'Battery voltage failsafe critical >= low';

  @override
  String get statusTextCompassNotCalibrated => 'Compass not calibrated';

  @override
  String get statusTextCompassCalibratedRequiresReboot =>
      'Compass calibrated requires reboot';

  @override
  String get statusTextCompassCalibrationRunning =>
      'Compass calibration running';

  @override
  String get statusTextCompassOffsetsTooHigh => 'Compass offsets too high';

  @override
  String get statusTextCompassesInconsistent => 'Compasses inconsistent';

  @override
  String get statusTextCheckMagField => 'Check mag field';

  @override
  String get statusTextEkfAttitudeBad => 'EKF attitude is bad';

  @override
  String get statusTextEkfPositionVariance => 'EKF position variance';

  @override
  String get statusTextEkfVelocityVariance => 'EKF velocity variance';

  @override
  String get statusTextEkfCompassVariance => 'EKF compass variance';

  @override
  String get statusTextEkfHeightVariance => 'EKF height variance';

  @override
  String get statusTextFenceRequiresPosition => 'Fence requires position';

  @override
  String get statusTextFenceEnabledNeedPositionEstimate =>
      'Fence enabled, need position estimate';

  @override
  String get statusTextGpsGlitch => 'GPS Glitch';

  @override
  String get statusTextGpsBlendingUnhealthy => 'GPS blending unhealthy';

  @override
  String get statusTextGpsGlitching => 'GPS glitching';

  @override
  String get statusTextHighGpsHdop => 'High GPS HDOP';

  @override
  String get statusTextHomeTooFarFromEkfOrigin =>
      'Home too far from EKF origin';

  @override
  String get statusTextGyrosInconsistent => 'Gyros inconsistent';

  @override
  String get statusTextGyrosNotCalibrated => 'Gyros not calibrated';

  @override
  String get statusTextGyrosNotHealthy => 'Gyros not healthy';

  @override
  String get statusTextNeedAltEstimate => 'Need Alt Estimate';

  @override
  String get statusTextNeedPositionEstimate => 'Need Position Estimate';

  @override
  String get statusTextNeed3dFix => 'Need 3D Fix';

  @override
  String get statusTextRcNotCalibrated => 'RC not calibrated';

  @override
  String get statusTextRcNotFound => 'RC not found';

  @override
  String get statusTextRcCalibrating => 'RC calibrating';

  @override
  String get statusTextRtlModeNotArmable => 'RTL mode not armable';

  @override
  String get statusTextSafetySwitch => 'Safety Switch';

  @override
  String get statusTextWaitingForRc => 'Waiting for RC';

  @override
  String get statusTextThrottleFailsafe => 'Throttle failsafe';

  @override
  String get statusTextThrottleBelowFailsafe => 'Throttle below failsafe';

  @override
  String get statusTextVehicleTooFarFromEkfOrigin =>
      'Vehicle too far from EKF origin';

  @override
  String get statusTextWinchUnhealthy => 'winch unhealthy';

  @override
  String get statusTextCheckBoardVoltage => 'Check Board Voltage';

  @override
  String statusTextModeNotArmable(String mode) {
    return '$mode mode not armable';
  }

  @override
  String statusTextGpsBadFix(String index) {
    return 'GPS $index: Bad fix';
  }

  @override
  String statusTextGpsNoFix(String index) {
    return 'GPS $index: No fix';
  }

  @override
  String statusTextGpsNotHealthy(String index) {
    return 'GPS $index: not healthy';
  }

  @override
  String statusTextGpsNotFound(String index) {
    return 'GPS $index: was not found';
  }

  @override
  String statusTextCompassNotHealthy(String index) {
    return 'Compass $index not healthy';
  }

  @override
  String statusTextGpsAltError(String meters) {
    return 'GPS alt error ${meters}m';
  }

  @override
  String statusTextGpsAhrsDifferBy(String meters) {
    return 'GPS and AHRS differ by ${meters}m';
  }

  @override
  String statusTextGpsPositionsDifferBy(String meters) {
    return 'GPS positions differ by ${meters}m';
  }

  @override
  String statusTextEkf3YawInconsistentBy(String deg) {
    return 'EKF3 Yaw inconsistent by $deg degs';
  }

  @override
  String statusTextEkf3RollPitchInconsistentBy(String deg) {
    return 'EKF3 Roll/Pitch inconsistent by $deg degs';
  }

  @override
  String statusTextGyroRateBelowLoopRate(
      String index, String rateHz, String loopRateHz) {
    return 'Gyro $index rate ${rateHz}Hz < loop rate ${loopRateHz}Hz';
  }

  @override
  String statusTextRcChannelMaxBelow(String axis, String value) {
    return 'RC $axis channel max below $value';
  }

  @override
  String statusTextRcChannelMinAbove(String axis, String value) {
    return 'RC $axis channel min above $value';
  }

  @override
  String statusTextRcStickNotNeutral(String axis) {
    return '$axis (RCx) is not neutral';
  }

  @override
  String get statusTextRcxMaxLessThanTrim => 'RCx_MAX is less than RCx_TRIM';

  @override
  String get statusTextRcxMinGreaterThanTrim =>
      'RCx_MIN is greater than RCx_TRIM';

  @override
  String statusTextSameNodeIdForMultipleGps(String nodeId) {
    return 'Same Node Id $nodeId set for multiple GPS';
  }

  @override
  String get statusTextTokenFailsafe => 'failsafe';

  @override
  String get statusTextTokenMisconfiguration => 'misconfiguration';

  @override
  String get statusTextTokenNotHealthy => 'not healthy';

  @override
  String get statusTextTokenNotCalibrated => 'not calibrated';

  @override
  String get statusTextTokenCalibrationRunning => 'calibration running';

  @override
  String get statusTextTokenRequiresReboot => 'requires reboot';

  @override
  String get statusTextTokenInconsistent => 'inconsistent';

  @override
  String get statusTextTokenCritical => 'critical';

  @override
  String get statusTextTokenLow => 'low';

  @override
  String get statusTextTokenBattery => 'battery';

  @override
  String get statusTextTokenCompass => 'compass';

  @override
  String get statusTextTokenAirspeed => 'airspeed';

  @override
  String get statusTextTokenBarometer => 'barometer';

  @override
  String get statusTextTokenGyro => 'gyro';

  @override
  String get statusTextTokenAccel => 'accel';

  @override
  String get statusTextTokenFence => 'fence';

  @override
  String get statusTextTokenPositionEstimate => 'position estimate';

  @override
  String get statusTextTokenNotFound => 'not found';

  @override
  String get statusTextTokenWaitingForHome => 'waiting for home';

  @override
  String get statusTextTokenNotUsingConfigured => 'not using configured';

  @override
  String statusTextImuPrefix(String index) {
    return 'IMU$index:';
  }

  @override
  String get statusTextNormalSampling => 'normal sampling';

  @override
  String get statusTextFastSampling => 'fast sampling';

  @override
  String get statusTextRcoutPrefix => 'RCOuT:';

  @override
  String get statusTextChibiosPrefix => 'ChibiOS:';

  @override
  String get statusTextAxisRoll => 'Roll';

  @override
  String get statusTextAxisPitch => 'Pitch';

  @override
  String get statusTextAxisYaw => 'Yaw';

  @override
  String get statusTextAxisThrottle => 'Throttle';

  @override
  String get statusTextHardwareSafetySwitch => 'Hardware safety switch';

  @override
  String get statusTextSystemNotInitialized => 'System not Initialized';

  @override
  String get statusTextNoSdCard => 'No SD card';

  @override
  String get statusTextLoggingFailed => 'Logging failed';

  @override
  String get statusTextLoggingNotStarted => 'Logging not started';

  @override
  String get statusTextCheckFence => 'Check fence';

  @override
  String get statusTextFencesInvalid => 'Fences invalid';

  @override
  String get statusTextFencesEnabledButNoneSelected =>
      'Fences enabled, but none selected';

  @override
  String get statusTextTerrainDisabled => 'terrain disabled';

  @override
  String get statusTextTerrainRequiredButDisabled =>
      'terrain required but disabled';

  @override
  String get statusTextTerrainDataExpiredPossibleErrors =>
      'terrain data expired, possible errors';

  @override
  String get statusTextWaitingForTerrainData => 'waiting for terrain data';

  @override
  String get statusTextModeRequiresMission => 'Mode requires mission';

  @override
  String get statusTextModeNotQmode => 'Mode not QMODE';

  @override
  String get statusTextInLandingSequence => 'In landing sequence';

  @override
  String get statusTextQAssistSpeedNotSet => 'Q_ASSIST_SPEED is not set';

  @override
  String get statusTextQuadplaneEnabledButNotRunning =>
      'Quadplane enabled but not running';

  @override
  String statusTextQuadplaneInitialisedFrame(String frame) {
    return 'QuadPlane initialised, $frame';
  }

  @override
  String get statusTextQEnableZero => 'Q_ENABLE 0';

  @override
  String get statusTextHalQuadplaneEnabledZero => 'HAL_QUADPLANE_ENABLED=0';

  @override
  String get statusTextNotEnoughMemoryForQuadplane =>
      'Not enough memory for quadplane';

  @override
  String statusTextUnsupportedQFrameClass(String classId) {
    return 'Unsupported Q_FRAME_CLASS $classId';
  }

  @override
  String get statusTextQuadplaneNeedsSchedLoopRate =>
      'quadplane needs SCHED_LOOP_RATE >= 100';

  @override
  String get statusTextSetQFwdThrUseToZero => 'set Q_FWD_THR_USE to 0';

  @override
  String get statusTextSetTailsitOrTiltEnableZero =>
      'set TAILSIT_ENABLE 0 or TILT_ENABLE 0';

  @override
  String get statusTextTailsitterSetupNotCompleteReboot =>
      'tailsitter setup not complete, reboot';

  @override
  String get statusTextTiltrotorSetupNotCompleteReboot =>
      'tiltrotor setup not complete, reboot';

  @override
  String get statusTextUnsetRtlAutolandOrQRtlMode =>
      'unset one of RTL_AUTOLAND or Q_RTL_MODE';

  @override
  String get statusTextFsGcsEnableRemovedSeeFsOptions =>
      'FS_GCS_ENABLE=2 removed, see FS_OPTIONS';

  @override
  String get statusTextGcsFailsafeOn => 'GCS failsafe on';

  @override
  String get statusTextRadioFailsafeOn => 'Radio failsafe on';

  @override
  String get statusTextMotorsEmergencyStopped => 'Motors Emergency Stopped';

  @override
  String get statusTextMotorInterlockEnabled => 'Motor Interlock Enabled';

  @override
  String get statusTextMotorInterlockNotConfigured =>
      'Motor Interlock not configured';

  @override
  String get statusTextMotorsCheckFrameClassAndType =>
      'Motors: Check frame class and type';

  @override
  String get statusTextMotorsCheckMotPwmRange =>
      'Motors: Check MOT_PWM_MIN and MOT_PWM_MAX';

  @override
  String get statusTextMotorsSpinArmGreaterThanSpinMin =>
      'Motors: MOT_SPIN_ARM > MOT_SPIN_MIN';

  @override
  String get statusTextMotorsNoServoFunctionSetToMotor =>
      'Motors: no SERVOx_FUNCTION set to MotorX';

  @override
  String get statusTextInvalidMulticopterFrameClass =>
      'Invalid MultiCopter FRAME_CLASS';

  @override
  String get statusTextInvertedFlightOptionNotSupported =>
      'Inverted flight option not supported';

  @override
  String get statusTextLeaning => 'Leaning';

  @override
  String get statusTextInterlockEstopConflictTradHeliOnly =>
      'Interlock/E-Stop Conflict (TradHeli only)';

  @override
  String get statusTextCollectiveBelowFailsafeTradHeliOnly =>
      'Collective below failsafe (TradHeli only)';

  @override
  String get statusTextOpenDroneIdArmStatusNotAvailable =>
      'OpenDroneID: ARM_STATUS not available';

  @override
  String get statusTextOpenDroneIdSystemNotAvailable =>
      'OpenDroneID: SYSTEM not available';

  @override
  String get statusTextOpenDroneIdOperatorLocationMustBeSet =>
      'OpenDroneID: operator location must be set';

  @override
  String get statusTextOpenDroneIdUaTypeRequiredInBasicId =>
      'OpenDroneID: UA_TYPE required in BasicID';

  @override
  String get statusTextRtlAltTypeAboveTerrainNoRangefinder =>
      'RTL_ALT_TYPE is above-terrain but no rangefinder';

  @override
  String get statusTextRtlAltTypeAboveTerrainNoTerrainData =>
      'RTL_ALT_TYPE is above-terrain but no terrain data';

  @override
  String get statusTextRtlAltTypeAboveTerrainAltExceedsRangefinder =>
      'RTL_ALT_TYPE is above-terrain but RTL_ALT>RNGFND_MAX';

  @override
  String get statusTextCheckAcroBalRollPitch => 'Check ACRO_BAL_ROLL/PITCH';

  @override
  String get statusTextCheckAngleMax => 'Check ANGLE_MAX';

  @override
  String get statusTextCheckFsThrValue => 'Check FS_THR_VALUE';

  @override
  String get statusTextCheckPilotSpeedUp => 'Check PILOT_SPEED_UP';

  @override
  String get statusTextCheckQAngleMax => 'Check Q_ANGLE_MAX';

  @override
  String get statusTextModeNotArmableGeneric => 'Mode not armable';

  @override
  String get statusTextInvalidThrFsValueForReversedThrottle =>
      'Invalid THR_FS_VALUE for reversed throttle input';

  @override
  String get statusTextVtolFwdThrottleIsNotZero =>
      'VTOL Fwd Throttle iz not zero';

  @override
  String get statusTextOaRequiresReboot => 'OA requires reboot';

  @override
  String get statusTextApRelayNotAvailable => 'AP_Relay not available';

  @override
  String get statusTextAuxiliaryAuthorisationRefused =>
      'Auxiliary authorisation refused';

  @override
  String get statusTextTooManyAuxiliaryAuthorisers =>
      'Too many auxiliary authorisers';

  @override
  String get statusTextMemoryLowForAuxiliaryAuthorisation =>
      'memory low for auxiliary authorisation';

  @override
  String get statusTextDisarmSwitchOn => 'Disarm Switch on';

  @override
  String get statusTextDownloadingLogs => 'Downloading logs';

  @override
  String get statusTextMountCheckType => 'Mount: check TYPE';

  @override
  String get statusTextMountNotHealthy => 'Mount: not healthy';

  @override
  String get statusTextParamStorageFailed => 'Param storage failed';

  @override
  String get statusTextParameterStorageFull => 'parameter storage full';

  @override
  String get statusTextTerrainOutOfMemory => 'Terrain out of memory';

  @override
  String get statusTextVehicleOutsideFence => 'vehicle outside fence';

  @override
  String get statusTextFenceBreachCleared => 'Fence breach cleared';

  @override
  String get statusTextFenceTypeMaxAlt => 'Max Alt';

  @override
  String get statusTextFenceTypeCircle => 'Circle';

  @override
  String get statusTextFenceTypePolygon => 'Polygon';

  @override
  String get statusTextFenceTypeMinAlt => 'Min Alt';

  @override
  String statusTextFenceBreachedDynamic(Object types, Object fenceWord) {
    return '$types $fenceWord breached';
  }

  @override
  String statusTextFenceActiveDynamic(Object types, Object fenceWord) {
    return '$types $fenceWord active';
  }

  @override
  String statusTextFenceAutoEnabledDynamic(Object types, Object fenceWord) {
    return '$types $fenceWord auto-enabled';
  }

  @override
  String statusTextFenceAutoDisabledDynamic(Object types, Object fenceWord) {
    return '$types $fenceWord auto-disabled';
  }

  @override
  String statusTextFenceClearedMarginBreachDynamic(
      Object types, Object fenceWord) {
    return '$types $fenceWord cleared margin breach';
  }

  @override
  String statusTextFenceMarginNearDynamic(
      Object types, Object fenceWord, Object distance) {
    return '$types $fenceWord in ${distance}m';
  }

  @override
  String get statusTextVisOdomNotHealthy => 'VisOdom: not healthy';

  @override
  String get statusTextVisOdomOutOfMemory => 'VisOdom: out of memory';

  @override
  String get statusTextNoCloseRallyPointLocated =>
      'No sufficiently close rally point located';

  @override
  String get statusTextNoMissionLibraryPresent => 'No mission library present';

  @override
  String get statusTextNoRallyLibraryPresent => 'No rally library present';

  @override
  String get statusTextChuteHasNoChannel => 'Chute has no channel';

  @override
  String get statusTextChuteHasNoRelay => 'Chute has no relay';

  @override
  String get statusTextChuteIsReleased => 'Chute is released';

  @override
  String get statusTextCannotCheckRallyWithoutPosition =>
      'Can\'t check rally without position';

  @override
  String get statusTextAdsbOutOfMemory => 'ADSB out of memory';

  @override
  String get statusTextBatchSamplingRequiresReboot =>
      'Batch sampling requires reboot';

  @override
  String get statusTextBendyRulerOaRequiresReboot =>
      'BendyRuler OA requires reboot';

  @override
  String get statusTextCrashDumpDataDetected => 'CrashDump data detected';

  @override
  String get statusTextDijkstraOaRequiresReboot =>
      'Dijkstra OA requires reboot';

  @override
  String get statusTextDroneCanFailedAccessStorage =>
      'DroneCAN: Failed to access storage!';

  @override
  String get statusTextDuplicateAuxSwitchOptions =>
      'Duplicate Aux Switch Options';

  @override
  String get statusTextEkf3WaitingForGpsConfigData =>
      'EKF3 waiting for GPS config data';

  @override
  String get statusTextFailedToOpenMissionStg => 'Failed to open mission.stg';

  @override
  String get statusTextFenceMarginLessThanFenceRadius =>
      'FENCE_MARGIN is less than FENCE_RADIUS';

  @override
  String get statusTextFenceMarginTooBig => 'FENCE_MARGIN too big';

  @override
  String get statusTextEscChangeToMspMode => 'ESC: Change to MSP mode';

  @override
  String get statusTextEscChangeToBlheliMode => 'ESC: Change to BLHeli mode';

  @override
  String get statusTextFettecInvalidMotorMask => 'FETtec: Invalid motor mask';

  @override
  String get statusTextFettecNoUart => 'FETtec: No uart';

  @override
  String get statusTextFettecNotInitialised => 'FETtec: Not initialised';

  @override
  String get statusTextFftCalibratingNoise => 'FFT calibrating noise';

  @override
  String get statusTextFftSelfTestFailedMaxErrorHz =>
      'FFT self-test failed, max error Hz';

  @override
  String get statusTextFftStillAnalyzing => 'FFT still analyzing';

  @override
  String get statusTextGeneratorNotHealthy => 'Generator: Not healthy';

  @override
  String get statusTextGeneratorNoBackendDriver =>
      'Generator: No backend driver';

  @override
  String get statusTextInOsdMenu => 'In OSD menu';

  @override
  String get statusTextMarginLessThanInclusionCircleRadius =>
      'Margin is less than inclusion circle radius';

  @override
  String get statusTextMultipleSerialPortsForRcInput =>
      'Multiple SERIAL ports configured for RC input';

  @override
  String get statusTextSameRangefinderOnDifferentCanPorts =>
      'Same rfnd on different CAN ports';

  @override
  String get statusTextTemperatureCalRunning => 'temperature cal running';

  @override
  String statusTextFlightModeRestored(String mode) {
    return 'Flight mode $mode restored';
  }

  @override
  String statusTextBoardVoltageOutOfRange(
      String voltageText, String minV, String maxV) {
    return 'Board ($voltageText) out of range $minV-${maxV}v';
  }

  @override
  String statusTextServoVoltageTooLow(String voltageText, String minV) {
    return 'Servo voltage too low ($voltageText < ${minV}v)';
  }

  @override
  String statusTextScriptingFailedToStart(String name) {
    return 'Scripting: $name failed to start';
  }

  @override
  String statusTextScriptingOutOfMemory(String name) {
    return 'Scripting: $name out of memory';
  }

  @override
  String statusTextFailedCreateLogDirectory(String path, String errorCode) {
    return 'Failed to create log directory $path: $errorCode';
  }

  @override
  String statusTextInvalidFenceValue(String fenceParam) {
    return 'Invalid $fenceParam value';
  }

  @override
  String statusTextFenceValueLessThan(String left, String right) {
    return '$left < $right';
  }

  @override
  String statusTextDronecanDuplicateNode(String nodeA, String nodeB) {
    return 'DroneCAN: Duplicate Node $nodeA/$nodeB!';
  }

  @override
  String statusTextDronecanFailedAddNode(String node) {
    return 'DroneCAN: Failed to add Node $node!';
  }

  @override
  String statusTextDronecanNodeUnhealthy(String node) {
    return 'DroneCAN: Node $node unhealthy!';
  }

  @override
  String statusTextEkf3VelError(String ekfIndex, String errorValue) {
    return 'EKF$ekfIndex vel error $errorValue';
  }

  @override
  String statusTextScriptingCrcIncorrect(String phase, String crc) {
    return 'Scripting: $phase CRC incorrect want: $crc';
  }

  @override
  String statusTextPinAssignmentInvalid(
      String module, String pin, String value) {
    return '${module}_PIN$pin=$value invalid';
  }

  @override
  String statusTextPinConflictSetServoFunction(
      String module, String pin, String value, String servo) {
    return '${module}_PIN$pin=$value, set SERVO${servo}_FUNCTION=-1';
  }

  @override
  String statusTextRangefinderPinNotSet(String index) {
    return 'RNGFND${index}_PIN not set';
  }

  @override
  String statusTextRpmPinNotSet(String index) {
    return 'RPM${index}_PIN not set';
  }

  @override
  String statusTextGpsStillConfiguring(String index) {
    return 'GPS $index still configuring this GPS';
  }

  @override
  String statusTextGpsPrimaryButTypeZero(String index) {
    return 'GPS $index: primary but TYPE 0';
  }

  @override
  String statusTextGpsYawNotAvailable(String index) {
    return 'GPS$index yaw not available';
  }

  @override
  String statusTextGpsNodeNotSetAsInstance(String node, String instance) {
    return 'GPS Node $node not set as instance $instance';
  }

  @override
  String statusTextGpsAltErrorSeeBaroAlterrMax(String meters) {
    return 'GPS alt error ${meters}m (see BARO_ALTERR_MAX)';
  }

  @override
  String statusTextHeaterTempLow(String temp, String threshold) {
    return 'heater temp low ($temp < $threshold)';
  }

  @override
  String statusTextInternalErrors(String code, String line, String extra) {
    return 'Internal errors $code l:$line $extra';
  }

  @override
  String statusTextMainLoopSlow(String currentHz, String targetHz) {
    return 'Main loop slow (${currentHz}Hz < ${targetHz}Hz)';
  }

  @override
  String statusTextRequestedRateForMessageTooFastIncreaseSchedLoopRate(
      String messageId) {
    return 'Requested rate for message ID $messageId too fast. Increase SCHED_LOOP_RATE';
  }

  @override
  String get statusTextRequestedRateTooFastIncreaseSchedLoopRate =>
      'Requested rate too fast. Increase SCHED_LOOP_RATE';

  @override
  String get statusTextIncreaseSchedLoopRate => 'Increase SCHED_LOOP_RATE';

  @override
  String statusTextNoApMessageForMavlinkId(String messageId) {
    return 'No ap_message for mavlink id $messageId';
  }

  @override
  String statusTextUnknownApMessageForMavlinkId(String messageId) {
    return 'Unknown ap_message for mavlink id $messageId';
  }

  @override
  String get statusTextModeChannelAndRcxOptionConflict =>
      'Mode channel and RCx_OPTION conflict';

  @override
  String get statusTextOsdType2NotCompatibleWithFirstOsd =>
      'OSD_TYPE2 not compatible with first OSD';

  @override
  String statusTextPiccoloCanServoNotDetected(String servo) {
    return 'PiccoloCAN: Servo $servo not detected';
  }

  @override
  String statusTextPinDisabledIsrFlood(String pin) {
    return 'Pin $pin disabled (ISR flood)';
  }

  @override
  String statusTextPrxNoData(String index) {
    return 'PRX$index: No Data';
  }

  @override
  String statusTextPrxNotConnected(String index) {
    return 'PRX$index: Not Connected';
  }

  @override
  String statusTextRangefinderNotConnected(String index) {
    return 'Rangefinder $index: Not Connected';
  }

  @override
  String statusTextServoxFunctionOnDisabledChannel(String value) {
    return 'SERVOx_FUNCTION=$value on disabled channel';
  }

  @override
  String get statusTextServoxMaxLessThanTrim =>
      'SERVOx_MAX is less than SERVOx_TRIM';

  @override
  String get statusTextServoxMinGreaterThanTrim =>
      'SERVOx_MIN is greater than SERVOx_TRIM';

  @override
  String statusTextAirspeedMinTooLow(String value) {
    return 'AIRSPEED_MIN too low $value m/s';
  }

  @override
  String statusTextRollLimitDegTooSmall(String value) {
    return 'ROLL_LIMIT_DEG too small $value';
  }

  @override
  String statusTextPtchLimMaxDegTooSmall(String value) {
    return 'PTCH_LIM_MAX_DEG too small $value';
  }

  @override
  String statusTextPtchLimMinDegTooLarge(String value) {
    return 'PTCH_LIM_MIN_DEG too large $value';
  }

  @override
  String statusTextThrottleTrimNotNearCenterStick(String value) {
    return 'Throttle trim not near center stick $value';
  }

  @override
  String get alertSeverityEmergency => 'Emergency';

  @override
  String get alertSeverityAlert => 'Alert';

  @override
  String get alertSeverityCritical => 'Critical';

  @override
  String get alertSeverityError => 'Error';

  @override
  String get alertSeverityWarning => 'Warning';

  @override
  String get alertSeverityNotice => 'Notice';

  @override
  String get alertSeverityInfo => 'Info';

  @override
  String get alertHistoryTitle => 'Alert History';

  @override
  String get alertHistoryEmpty => 'No alert history';

  @override
  String get alertHistoryClearTooltip => 'Clear alert history';

  @override
  String get alertHistoryTooltip => 'Alert history';

  @override
  String get telemetryHudMetricModeLabel => 'MODE';

  @override
  String get telemetryHudMetricAutoMission => 'AUTO';

  @override
  String statusTextFettecInvalidPoleCount(String value) {
    return 'FETtec: Invalid pole count $value';
  }

  @override
  String statusTextFettecEscNotRunning(String running, String total) {
    return 'FETtec: $running of $total ESCs are not running';
  }

  @override
  String statusTextFettecEscNotSendingTelem(String count, String total) {
    return 'FETtec: $count of $total ESCs are not sending telem';
  }

  @override
  String statusTextFftConfigMaxHz(String maxHz, String limitHz) {
    return 'FFT config MAXHZ ${maxHz}Hz > ${limitHz}Hz';
  }

  @override
  String statusTextFftCalibratedTriple(String hz1, String hz2, String hz3) {
    return 'FFT: calibrated ${hz1}Hz/${hz2}Hz/${hz3}Hz';
  }

  @override
  String statusTextFftResolutionIncreaseLength(String hz) {
    return 'FFT: resolution is ${hz}Hz, increase length';
  }

  @override
  String statusTextBadParameterMustBeGreaterThanZero(String param) {
    return 'Bad parameter: $param must be > 0';
  }

  @override
  String statusTextRadioMaxTooLow(String axis) {
    return '$axis radio max too low';
  }

  @override
  String statusTextRadioMinTooHigh(String axis) {
    return '$axis radio min too high';
  }

  @override
  String statusTextMissingMissionItem(String item) {
    return 'Missing mission item: $item';
  }

  @override
  String get statusTextMotorsSpinMinTooHigh => 'Motors: MOT_SPIN_MIN too high';

  @override
  String statusTextProximityTooClose(
      String deg, String meters, String wantMeters) {
    return 'Proximity $deg deg, ${meters}m (want > ${wantMeters}m)';
  }

  @override
  String get statusTextL10nGenTestKey => 'l10n gen test';

  @override
  String get analyzeToolsTitle => 'Analyze Tools';

  @override
  String get analyzeToolsDescription =>
      'MAVLink message inspector and vibration monitoring.';

  @override
  String get analyzeToolsRequiresConnection =>
      'Connect to a vehicle to use analyze tools.';

  @override
  String get mavlinkInspectorTitle => 'MAVLink Inspector';

  @override
  String get vibrationAnalyzeTitle => 'Vibration';

  @override
  String get vibrationNoData => 'No vibration data received yet.';

  @override
  String get vibrationClipCount => 'Clip count';

  @override
  String get vibrationAccel1 => 'Accel 1';

  @override
  String get vibrationAccel2 => 'Accel 2';

  @override
  String get vibrationAccel3 => 'Accel 3';

  @override
  String get mavlinkInspectorChart1 => 'Chart 1';

  @override
  String get mavlinkInspectorChart2 => 'Chart 2';

  @override
  String get mavlinkInspectorMessages => 'Messages';

  @override
  String get mavlinkInspectorFields => 'Fields';

  @override
  String get mavlinkInspectorCharts => 'Charts';

  @override
  String get mavlinkInspectorNoMessages => 'No MAVLink messages received yet.';

  @override
  String get mavlinkInspectorSelectMessage => 'Select a message from the list.';

  @override
  String get mavlinkInspectorMessage => 'Message';

  @override
  String get mavlinkInspectorCount => 'Count';

  @override
  String get mavlinkInspectorActualRate => 'Actual rate';

  @override
  String get mavlinkInspectorSetRate => 'Set rate';

  @override
  String get mavlinkInspectorRateDefault => 'Default';

  @override
  String get mavlinkInspectorFieldName => 'Name';

  @override
  String get mavlinkInspectorFieldValue => 'Value';

  @override
  String get mavlinkInspectorFieldType => 'Type';

  @override
  String get mavlinkInspectorPlot1 => 'Plot 1';

  @override
  String get mavlinkInspectorPlot2 => 'Plot 2';

  @override
  String get fcPx4ArmingSubtitle =>
      'PX4 pre-flight checks and circuit breakers (not ArduPilot ARMING_CHECK bitmask).';

  @override
  String get fcPx4PreflightChecks => 'Pre-flight checks';

  @override
  String get fcPx4CircuitBreakers => 'Circuit breakers';

  @override
  String get fcPx4ParamsNotLoaded =>
      'Parameters not loaded. Refresh parameters from the toolbar.';

  @override
  String get fcPx4FailsafeSubtitle =>
      'PX4 failsafe, RTL, and geofence parameters.';

  @override
  String get fcPx4FailsafeActions => 'Failsafe actions';

  @override
  String get fcPx4RtlSettings => 'Return to launch';

  @override
  String get fcPx4Geofence => 'Geofence';

  @override
  String get fcPx4AirframeSelection => 'Airframe (SYS_AUTOSTART)';

  @override
  String get fcPx4AutostartDescription =>
      'Select the airframe autostart ID. Reboot may be required after change.';

  @override
  String get fcPx4Airframe4001 => 'Generic Quadrotor';

  @override
  String get fcPx4Airframe4011 => 'Generic Hexarotor';

  @override
  String get fcPx4Airframe4500 => 'Generic Plane';

  @override
  String get fcPx4Airframe4600 => 'Generic VTOL Quad';

  @override
  String get fcPx4Airframe4901 => 'Generic Rover';

  @override
  String get fcPx4Airframe5001 => 'Generic Boat';

  @override
  String get fcPx4Airframe6001 => 'Generic Underwater Rover';

  @override
  String get fcPx4Airframe6002 => 'Generic Submarine';

  @override
  String get fcPx4Airframe7001 => 'Generic Helicopter';

  @override
  String get fcPx4Airframe8001 => 'Generic Airship';

  @override
  String fcPx4AirframeGeneric(int id) {
    return 'Airframe $id';
  }

  @override
  String get fcPx4SafetyLowBattery => 'Low battery';

  @override
  String get fcPx4SafetyRcLoss => 'RC loss';

  @override
  String get fcPx4SafetyDataLink => 'Data link loss';

  @override
  String get fcPx4SerialSubtitle =>
      'Physical serial baud rates and MAVLink instance routing (MAV_0/1/2).';

  @override
  String get fcPx4SerialPhysical => 'Physical ports (SER_*)';

  @override
  String get fcPx4SerialMav0 => 'MAVLink instance 0';

  @override
  String get fcPx4SerialMav1 => 'MAVLink instance 1';

  @override
  String get fcPx4SerialMav2 => 'MAVLink instance 2';

  @override
  String get fcPx4CbrkCheckEnabled => 'Checks enabled';

  @override
  String get fcPx4CbrkCheckDisabled => 'Breaker (disabled)';

  @override
  String get fcPx4CbrkCurrentValue => 'Current value';

  @override
  String get fcPx4RcMapTitle => 'RC channel mapping';

  @override
  String get fcPx4ModeRcMapHint =>
      'PX4 uses RC_MAP_* parameters instead of RCn_OPTION. Configure mapping in Radio setup or here read-only.';

  @override
  String get parameterNoLocalDocumentationPx4 =>
      'No description in the bundled PX4 metadata. See the PX4 user guide or QGroundControl parameter editor.';

  @override
  String get fcPx4CalibrationTitle => 'PX4 sensor calibration';

  @override
  String get fcPx4CalibrationHint =>
      'Follow on-screen [cal] messages on the vehicle. Reboot if prompted.';

  @override
  String get fcPx4CalGyro => 'Gyroscope';

  @override
  String get fcPx4CalAccel => 'Accelerometer';

  @override
  String get fcPx4CalMag => 'Magnetometer';

  @override
  String get fcPx4CalLevel => 'Level horizon';

  @override
  String get statusTextHighLatencyEnabled => 'High latency enabled';

  @override
  String get statusTextHighLatencyDisabled => 'High latency disabled';

  @override
  String statusTextHlFailurePrefix(String flags) {
    return 'High latency link failure: $flags';
  }

  @override
  String get hlFailureFlagGps => 'GPS';

  @override
  String get hlFailureFlagDiffPress => 'Differential pressure';

  @override
  String get hlFailureFlagAbsPress => 'Absolute pressure';

  @override
  String get hlFailureFlag3dAccel => '3-axis accelerometer';

  @override
  String get hlFailureFlag3dGyro => '3-axis gyro';

  @override
  String get hlFailureFlag3dMag => '3-axis magnetometer';

  @override
  String get hlFailureFlagTerrain => 'Terrain';

  @override
  String get hlFailureFlagBattery => 'Battery';

  @override
  String get hlFailureFlagRc => 'RC receiver';

  @override
  String get hlFailureFlagOffboard => 'Offboard link';

  @override
  String get hlFailureFlagEngine => 'Engine';

  @override
  String get hlFailureFlagGeofence => 'Geofence';

  @override
  String get hlFailureFlagEstimator => 'Estimator';

  @override
  String get hlFailureFlagMission => 'Mission';

  @override
  String get navForum => 'Forum';

  @override
  String get forumSearch => 'Search';

  @override
  String get forumSearchHint => 'Search posts…';

  @override
  String get forumCreatePost => 'New post';

  @override
  String get forumPublish => 'Publish';

  @override
  String get forumCategory => 'Category';

  @override
  String get forumPostTitle => 'Title';

  @override
  String get forumPostBody => 'Body';

  @override
  String get forumAddImages => 'Add images';

  @override
  String get forumSelectCategory => 'Please select a category';

  @override
  String get forumTitleBodyRequired => 'Title and body are required';

  @override
  String get forumPostCreated => 'Post published';

  @override
  String get forumPostFailed => 'Failed to publish';

  @override
  String get forumLoginToPost => 'Sign in to create posts';

  @override
  String get forumLoginToReply => 'Sign in to reply';

  @override
  String get forumLoginToLike => 'Sign in to like';

  @override
  String get forumLoginToReport => 'Sign in to report';

  @override
  String get forumLoadFailed => 'Failed to load';

  @override
  String get forumEmpty => 'No posts yet';

  @override
  String get forumEmptyHint => 'Be the first to post';

  @override
  String get forumAllCategories => 'All';

  @override
  String get forumPostDetail => 'Post';

  @override
  String get forumNotFound => 'Post not found';

  @override
  String get forumComments => 'Comments';

  @override
  String get forumReplyHint => 'Write a reply…';

  @override
  String get forumReplyFailed => 'Reply failed';

  @override
  String get forumReport => 'Report';

  @override
  String get forumReportReason => 'Reason (optional)';

  @override
  String get forumReportSubmitted => 'Report submitted';

  @override
  String get forumNoResults => 'No matching posts';

  @override
  String get forumConfigShare => 'Config share';

  @override
  String get forumConfigImport => 'Import config';

  @override
  String get forumConfigEmpty => 'No shared configs';

  @override
  String get forumConfigLoadFailed => 'Failed to load configs';

  @override
  String get forumDelete => 'Delete';

  @override
  String get forumDeleteConfirm => 'Delete this post? This cannot be undone.';

  @override
  String get forumDeleteSuccess => 'Post deleted';

  @override
  String get forumDeleteFailed => 'Delete failed';

  @override
  String get hubCommonTools => 'Common tools';

  @override
  String get hubDevicesSection => 'Devices & accessories';

  @override
  String get hubComplianceSection => 'Compliance';

  @override
  String get hubMissionPrepSection => 'Mission prep';

  @override
  String get hubSupportSection => 'Support';

  @override
  String get hubFindAircraft => 'Find aircraft';

  @override
  String get hubFindAircraftSubtitle =>
      'Pick position source and navigate to aircraft';

  @override
  String get hubAm32Configurator => 'AM32 ESC tuning';

  @override
  String get hubAm32ConfiguratorSubtitle =>
      'USB direct, or via FC Bluetooth passthrough';

  @override
  String get am32LogErrorPrefix => 'ERR: ';

  @override
  String get am32ConnectionApPassthroughUsb => 'USB · ArduPilot passthrough';

  @override
  String get am32ConnectionApPassthroughBluetooth =>
      'Bluetooth · ArduPilot passthrough';

  @override
  String get am32ConnectionDirectUsb => 'USB · direct ESC';

  @override
  String get am32ConnectionModeLabel => 'Connection';

  @override
  String get am32PreflightTitle => 'Preflight';

  @override
  String get am32PreflightAcknowledgeRisk => 'I understand the risks, continue';

  @override
  String get am32ReadFromEsc => 'Read from ESC';

  @override
  String get am32Reading => 'Reading…';

  @override
  String get am32WriteToEsc => 'Write to ESC';

  @override
  String get am32Saving => 'Saving…';

  @override
  String get am32EscSectionTitle => 'ESC';

  @override
  String get am32TabBase => 'Base';

  @override
  String get am32TabTune => 'Tune';

  @override
  String get am32LogTitle => 'Log';

  @override
  String get am32EmptyTitle => 'No ESC settings loaded';

  @override
  String get am32EmptyMessageCanRead =>
      'Tap Read from ESC to load EEPROM, then select an ESC to edit.';

  @override
  String get am32EmptyMessageBlocked =>
      'Resolve preflight items or acknowledge risks before reading.';

  @override
  String get am32SyncSectionTitle => 'Sync';

  @override
  String get am32SyncAllEscsTitle => 'Apply changes to all ESCs';

  @override
  String get am32SyncAllEscsSubtitle =>
      'Align Tune parameters across multiple ESCs';

  @override
  String am32FirmwareSubtitle(String version) {
    return 'Firmware $version';
  }

  @override
  String get am32ErrSerialWriteFailed => 'Serial write failed';

  @override
  String get am32ErrSerialTimeout => 'Timed out waiting for ESC response';

  @override
  String get am32ErrNotConnected => 'Not connected';

  @override
  String get am32ErrNoDataStream => 'No data stream';

  @override
  String am32ErrInitFlashFailed(int esc) {
    return 'ESC #$esc: InitFlash failed';
  }

  @override
  String get am32ErrReadEepromFailed => 'Failed to read EEPROM';

  @override
  String get am32ErrSettingsLengthMismatch =>
      'Settings length does not match EEPROM layout';

  @override
  String am32ErrWriteFailed(int esc) {
    return 'Failed to write ESC #$esc';
  }

  @override
  String am32ErrFourWayAck(int ack, int cmd) {
    return 'Four-way protocol error (ack=$ack, cmd=$cmd)';
  }

  @override
  String get am32ErrDirectInitWriteFailed => 'Direct init write failed';

  @override
  String get am32ErrDirectInitNoResponse => 'Direct init: no response';

  @override
  String get am32ErrDirectInitShortResponse =>
      'Direct init: response too short';

  @override
  String get am32ErrDirectSetAddressFailed => 'Direct read: set address failed';

  @override
  String get am32ErrDirectReadFailed => 'Direct read failed';

  @override
  String get am32ErrDirectSetAddressWriteFailed =>
      'Direct write: set address failed';

  @override
  String get am32ErrDirectSendBufferFailed =>
      'Direct write: send buffer failed';

  @override
  String am32ErrUnknownMcu(String signature) {
    return 'Unknown MCU signature $signature';
  }

  @override
  String am32ErrEscSlot(int esc, String detail) {
    return 'ESC #$esc: $detail';
  }

  @override
  String am32ErrGeneric(String detail) {
    return '$detail';
  }

  @override
  String am32LogExpectedEscCount(int count) {
    return 'Expected ESC count: $count';
  }

  @override
  String am32LogMspPassthroughEscCount(int count) {
    return 'MSP passthrough: $count ESC(s)';
  }

  @override
  String am32LogNoChanges(int esc) {
    return 'No changes for ESC #$esc';
  }

  @override
  String am32LogWroteSettings(int esc) {
    return 'Wrote settings to ESC #$esc';
  }

  @override
  String get am32PreflightNotConnected => 'Not connected';

  @override
  String get am32PreflightDirectNeedsUsb =>
      'Direct ESC requires a USB serial connection';

  @override
  String get am32PreflightDirectHint =>
      'Direct mode: connect the ESC programming port, not the flight controller MAVLink port';

  @override
  String get am32PreflightUsbPassthroughNeedsUsb =>
      'USB passthrough requires a USB connection';

  @override
  String get am32PreflightBtNeedsBluetooth =>
      'Bluetooth passthrough requires a Bluetooth link to the flight controller';

  @override
  String get am32PreflightBtUnstable =>
      'Bluetooth passthrough may be unstable; use USB if it fails';

  @override
  String get am32PreflightNotArdupilot =>
      'Firmware is not ArduPilot; passthrough may not work';

  @override
  String get am32PreflightSuggestDshot =>
      'Set motor/throttle outputs to DShot before passthrough (MOT_PWM_TYPE or SERVO_BLH_OTYPE)';

  @override
  String get am32PreflightBlhOtype =>
      'SERVO_BLH_OTYPE is not set for AM32/BLHeli';

  @override
  String am32PreflightBlhMask(String channels) {
    return 'For fixed-wing, set SERVO_BLH_MASK to include throttle channel(s) S$channels';
  }

  @override
  String get am32PreflightSafety =>
      'Remove props, power ESCs, keep USB connected';

  @override
  String get am32PreflightBlhAuto =>
      'Enable SERVO_BLH_AUTO, or set SERVO_BLH_MASK for motor/throttle outputs';

  @override
  String get am32PrepTitle => 'AM32 / BLHeli passthrough prep';

  @override
  String get am32PrepSubtitle =>
      'Set DShot and passthrough channels, reboot, then open Hub → AM32 tuning';

  @override
  String get am32PrepReady => 'Ready';

  @override
  String get am32PrepNotReady => 'Not ready';

  @override
  String get am32PrepCheckDshot => 'Output protocol is DShot';

  @override
  String get am32PrepCheckMask =>
      'SERVO_BLH_MASK covers motor/throttle channels';

  @override
  String get am32PrepCheckAutoOn => 'SERVO_BLH_AUTO is enabled';

  @override
  String get am32PrepDetectedChannels => 'Detected channels';

  @override
  String get am32PrepDshotTarget => 'Target DShot';

  @override
  String get am32PrepOneClick => 'Apply & remind to reboot';

  @override
  String get am32PrepBlhAuto => 'SERVO_BLH_AUTO (auto passthrough motors)';

  @override
  String get am32PrepBlhAutoHint =>
      'Recommended for multicopter / rover; fixed-wing should use MASK chips below';

  @override
  String get am32PrepMaskChannels => 'SERVO_BLH_MASK channels';

  @override
  String get am32PrepAppliedNeedReboot =>
      'Parameters written — reboot the flight controller before AM32 tuning';

  @override
  String get hubFlightSimulation => 'Flight simulation';

  @override
  String get hubFlightSimulationSubtitle => 'Waypoints & SITL simulation';

  @override
  String get hubTrackerFirmwareSubtitle => 'Tracker & firmware';

  @override
  String get hubDtu4gSubtitle => 'Cloud track & remote assist';

  @override
  String get hubRtkSubtitle => 'RTK / NTRIP inject';

  @override
  String get hubRemoteIdSubtitle => 'GCS Remote ID broadcast';

  @override
  String get hubRidScannerSubtitle => 'BLE / Wi‑Fi receive';

  @override
  String get hubUomSubtitle => 'Registration & reporting';

  @override
  String get hubOfflineMapSubtitle => 'Prefetch mission area';

  @override
  String get hubFcManualSubtitle => 'Manuals by model';

  @override
  String get hubWiringDiagram => 'Wiring diagram';

  @override
  String get hubWiringDiagramSubtitle => 'By flight controller';

  @override
  String get hubFeedback => 'Feedback';

  @override
  String get hubFeedbackSubtitle => 'Bugs, products & service';

  @override
  String get hubAfterSalesSubtitle => 'Submit & track repairs';

  @override
  String get hubSelectFcModel => 'Flight controller model';

  @override
  String get hubConnectQuick => 'Connect';

  @override
  String get hubImportConfig => 'Import Config';

  @override
  String get hubAiLogAnalysis => 'AI Log Analysis';

  @override
  String get hubMissionControl => 'Mission Control';

  @override
  String get hubEnterMissionConsole => 'Enter map mission console';

  @override
  String get hubAgcGroundControl => 'AGC GROUND CONTROL';

  @override
  String get hubMissionTagline => 'Routes · Live video · One-tap takeoff';

  @override
  String get hubWelcomeTitle => 'Welcome to AGC';

  @override
  String get hubWelcomeBody =>
      'Connect a flight controller to start tuning or flying';

  @override
  String get hubOpenMap => 'Open map';

  @override
  String get hubConnectFlightController => 'Connect FC';

  @override
  String get tutorialInAppSection => 'In-app tutorials';

  @override
  String get tutorialArdupilotWingTitle =>
      'AGC + ArduPilot Fixed-wing Tutorial';

  @override
  String get tutorialArdupilotWingSubtitle => 'In-app graphic tutorial';

  @override
  String get tutorialUomAuthTitle => 'Real-name authentication tutorial';

  @override
  String get tutorialUomAuthSubtitle => 'UOM drone registration';

  @override
  String tutorialChapterCount(int count) {
    return '$count chapters';
  }

  @override
  String get tutorialOpenFullBook => 'Open full book';

  @override
  String get tutorialCategoryAgcFc => 'AGC Flight Control Manuals';

  @override
  String get tutorialCategoryFcHardware => 'Flight Control Hardware Docs';

  @override
  String get tutorialCategorySensorAccessory => 'Sensors & Accessories';

  @override
  String get tutorialCategoryOther => 'Other';

  @override
  String get broadcastLabelUrgent => 'Urgent';

  @override
  String get broadcastLabelWarning => 'Notice';

  @override
  String get broadcastLabelInfo => 'Announcement';

  @override
  String get wiringDiagramTitle => 'Wiring diagram';

  @override
  String get wiringDiagramPx4Message =>
      'For PX4 wiring diagrams, see firmware docs or QGC. This entry is for ArduPilot only.';

  @override
  String get fcManualSelectHint =>
      'Select a flight controller model to view details';

  @override
  String get fcManual405Description => 'Entry-level fixed-wing FC';

  @override
  String get fcManual743BasicDescription => 'H7 high-performance FC (basic)';

  @override
  String get fcManualU7Description => 'Flagship U7 FC';

  @override
  String get fcManual743AirDescription => 'H7 high-performance FC (aviation)';

  @override
  String get docTranslating => 'Translating document…';

  @override
  String get docTranslationFailed =>
      'Translation unavailable. Showing original Chinese content.';

  @override
  String get telemetryHudRemainingDistance => 'Remaining distance';

  @override
  String get telemetryHudEstimatedTime => 'ETA';

  @override
  String get telemetryHudTotalDistance => 'Total distance';

  @override
  String get telemetryHudMaxAltitude => 'Max altitude';

  @override
  String get telemetryHudMaxSpeed => 'Max speed';

  @override
  String get telemetryHudVideoSignal => 'Video link';

  @override
  String get telemetryHudRcSignal => 'RC link';

  @override
  String get telemetryHudLinkQuality => 'Link quality';

  @override
  String get telemetryHudGpsEph => 'GPS EPH';

  @override
  String get telemetryHudArmLabel => 'ARM';

  @override
  String get telemetryHudDisarmLabel => 'DISARM';

  @override
  String get telemetryHudDtuTrackingTab => '4G tracking';

  @override
  String get telemetryHudCollapse => 'Collapse';

  @override
  String get telemetryHudExpandFlightPanel => 'Flight status panel';

  @override
  String get telemetryHudMetricAirSpeed => 'Air speed';

  @override
  String get telemetryHudMetricHeading => 'Heading';

  @override
  String get telemetryHudMetricGpsSatellite => 'GPS';

  @override
  String get telemetryHudCurrent => 'Current';

  @override
  String get findAircraftSignInFor4g => 'Sign in to use 4G module positioning';

  @override
  String get findAircraftNoBinding =>
      'No 4G module bound yet. Bind an IMEI first.';

  @override
  String get findAircraftBindSelectFirst => 'Bind and select a 4G module first';

  @override
  String get findAircraftFromSessionCache => 'From active 4G session cache';

  @override
  String get findAircraftCloudPosition => '4G module cloud position';

  @override
  String get findAircraftLbsPosition => 'Cell tower (LBS) approximate position';

  @override
  String get findAircraftConnectFirst => 'Connect to the aircraft first';

  @override
  String get findAircraftNoGpsData => 'No valid in-flight GPS data';

  @override
  String get findAircraftTelemetryPosition => 'Current flight telemetry';

  @override
  String get findAircraftWeakGpsPosition => 'Flight position (weak GPS fix)';

  @override
  String get findAircraftInvalidCoords => 'Enter valid latitude and longitude';

  @override
  String get findAircraftInvalidCoordsWgs84 =>
      'Enter valid latitude and longitude (WGS84)';

  @override
  String get findAircraftNoCloudGps =>
      'No valid GPS from cloud for this module';

  @override
  String get findAircraftOfflineStale =>
      '4G position (device offline, data may be stale)';

  @override
  String get findAircraftManualCoords => 'Manually entered coordinates';

  @override
  String get findAircraftLocationLabel => 'Aircraft location';

  @override
  String get findAircraftRefreshFirst => 'Refresh position first';

  @override
  String get findAircraftCoordsCopied => 'Coordinates copied';

  @override
  String get findAircraftPositionSource => 'Position source';

  @override
  String get findAircraft4gModule => '4G module';

  @override
  String get findAircraft4gModuleSubtitle =>
      'Cloud GPS from bound 4G DTU/locator';

  @override
  String get findAircraftCurrentFlight => 'Current flight';

  @override
  String get findAircraftCurrentFlightSubtitle =>
      'Live telemetry GPS while connected';

  @override
  String get findAircraftManualInput => 'Manual input';

  @override
  String get findAircraftManualInputSubtitle =>
      'Enter WGS84 latitude/longitude (degrees)';

  @override
  String get findAircraft4gModuleSection => '4G module';

  @override
  String get findAircraftBindImei => 'Bind IMEI';

  @override
  String get findAircraftBoundModule => 'Bound module';

  @override
  String get findAircraftManageBindings => 'Manage bindings';

  @override
  String get findAircraftCoordsSection => 'Coordinates';

  @override
  String get findAircraftLatitudeWgs84 => 'Latitude (WGS84)';

  @override
  String get findAircraftLongitudeWgs84 => 'Longitude (WGS84)';

  @override
  String get findAircraftResolvedPosition => 'Resolved position';

  @override
  String get findAircraftRefreshPosition => 'Refresh position';

  @override
  String get findAircraftRefreshPositionTooltip =>
      'Fetch latest position from selected source';

  @override
  String get findAircraftNoCoordsYet =>
      'No coordinates yet. Refresh above, or tap Navigate to resolve automatically.';

  @override
  String get findAircraftCopyCoords => 'Copy';

  @override
  String get findAircraftNavigate => 'Navigate';

  @override
  String get findAircraftLatitudeShort => 'Latitude';

  @override
  String get findAircraftLongitudeShort => 'Longitude';

  @override
  String get findAircraftUpdatedAt => 'Updated';

  @override
  String get feedbackTitle => 'Feedback';

  @override
  String get feedbackSubmitTab => 'Submit';

  @override
  String get feedbackMyTab => 'My feedback';

  @override
  String get feedbackSignInToSubmit => 'Sign in to submit feedback';

  @override
  String get feedbackCategory => 'Category';

  @override
  String get feedbackDescription => 'Description';

  @override
  String get feedbackDescriptionHint =>
      'Describe the issue, steps to reproduce, and expected behavior…';

  @override
  String get feedbackScreenshotsOptional => 'Screenshots (optional, max 4)';

  @override
  String get feedbackAddScreenshot => 'Add screenshot';

  @override
  String get feedbackSubmit => 'Submit';

  @override
  String get feedbackSignInToView => 'Sign in to view your feedback';

  @override
  String get feedbackEmpty => 'No feedback yet';

  @override
  String get feedbackMaxImages => 'Max 4 images';

  @override
  String get feedbackDescribeRequired => 'Please describe the issue';

  @override
  String get feedbackSubmitSuccess => 'Submitted';

  @override
  String get feedbackSubmitFailed => 'Submit failed';

  @override
  String get feedbackCategorySoftwareBug => 'Software bug';

  @override
  String get feedbackCategoryProductIssue => 'Product issue';

  @override
  String get feedbackCategoryServiceAttitude => 'Service attitude';

  @override
  String get feedbackCategoryOther => 'Other';

  @override
  String get feedbackStatusOpen => 'Open';

  @override
  String get feedbackStatusReplied => 'Replied';

  @override
  String get feedbackStatusClosed => 'Closed';

  @override
  String get feedbackDetailTitle => 'Feedback detail';

  @override
  String get feedbackStaffLabel => 'Support';

  @override
  String get feedbackSendFailed => 'Send failed';

  @override
  String get feedbackAddDetailsHint => 'Add details…';

  @override
  String get forumCategoryGeneral => 'General discussion';

  @override
  String get forumCategoryHardware => 'Hardware & builds';

  @override
  String get forumCategoryFirmware => 'Firmware & tuning';

  @override
  String get forumCategoryHelp => 'Help & feedback';

  @override
  String get forumDeleteComment => 'Delete comment';

  @override
  String get forumReply => 'Reply';

  @override
  String get forumDefaultUser => 'User';

  @override
  String get videoThermalRtspUrlHint => 'Thermal RTSP URL (optional)';

  @override
  String get videoThermalPipEnable => 'Enable thermal picture-in-picture (PIP)';

  @override
  String get videoRtspAutoTelemetry =>
      'Auto-connect UDP telemetry (Aggregate V4)';

  @override
  String get videoRtspAutoTelemetryOffHint =>
      'When off, RTSP shows video only and will not auto-connect UDP 8888 telemetry.';

  @override
  String get videoThermalPip => 'Thermal PIP';

  @override
  String get videoSwapMainThermal => 'Swap main/thermal';

  @override
  String get paramConfigCategoryServo => 'Servo parameters';

  @override
  String get paramConfigCategorySerial => 'Serial port configuration';

  @override
  String get paramConfigCategoryNavigation => 'Navigation parameters';

  @override
  String get paramConfigCategoryBattery => 'Battery management';

  @override
  String get paramConfigCategoryRc => 'Remote control';

  @override
  String get paramConfigCategoryOther => 'Other parameters';

  @override
  String get hubAetDatalinkSubtitle =>
      'ground USB: status, pairing, LoRa & peers';

  @override
  String get aetDatalinkTabTitle => 'Feidan Datalink';

  @override
  String get aetDatalinkRequiresConnection =>
      'Connect the ground datalink over USB (or WiFi) first.';

  @override
  String get aetDatalinkFooterBrand => 'AET-DL数传';

  @override
  String get aetDatalinkConnection => 'Connection';

  @override
  String get aetDatalinkConnected => 'Connected';

  @override
  String get aetDatalinkNotConnected => 'Not connected';

  @override
  String get aetDatalinkWifiSsid => 'WiFi';

  @override
  String get aetDatalinkStatus => 'Local status';

  @override
  String get aetDatalinkNoStatus =>
      'No status yet. Tap refresh or check the link.';

  @override
  String get aetDatalinkFieldVersion => 'Version';

  @override
  String get aetDatalinkFieldLora => 'LoRa profile';

  @override
  String get aetDatalinkFieldMode => 'Mode';

  @override
  String get aetDatalinkFieldNid => 'Network ID';

  @override
  String get aetDatalinkFieldFreq => 'Frequency';

  @override
  String get aetDatalinkFieldSlot => 'Slot';

  @override
  String get aetDatalinkFieldFrames => 'Frame counters';

  @override
  String get aetDatalinkFieldUsb => 'USB';

  @override
  String get aetDatalinkUsbDisconnected => 'USB not connected';

  @override
  String get aetDatalinkSlotActive => 'Slot active';

  @override
  String get aetDatalinkSlotIdle => 'Slot inactive';

  @override
  String get aetDatalinkRoleLabel => 'Role';

  @override
  String aetDatalinkFramesTxRx(String tx, String rx) {
    return 'TX $tx · RX $rx';
  }

  @override
  String aetDatalinkUsbStats(String ok, String drop) {
    return 'OK $ok B · dropped $drop';
  }

  @override
  String aetDatalinkFreqMhz(String freq) {
    return '$freq MHz';
  }

  @override
  String get aetDatalinkPairing => 'Pairing';

  @override
  String get aetDatalinkPairingHint =>
      'See the dial/pairing doc; for P2M send WORK after host pairing completes.';

  @override
  String get aetDatalinkPairStart => 'Start pairing';

  @override
  String get aetDatalinkClearNet => 'Clear network';

  @override
  String get aetDatalinkWork => 'Finish mesh';

  @override
  String get aetDatalinkLoraTitle => 'RF profile';

  @override
  String get aetDatalinkLoraFast => 'FAST';

  @override
  String get aetDatalinkLoraBalanced => 'BALANCED';

  @override
  String get aetDatalinkLoraLong => 'LONG';

  @override
  String get aetDatalinkLoraLongWarning =>
      'LONG extends range but throughput drops sharply; both ends must negotiate.';

  @override
  String get aetDatalinkPeers => 'Mesh peers';

  @override
  String get aetDatalinkPeersEmpty => 'Tap refresh to fetch PEERS.';

  @override
  String get aetDatalinkRefreshPeers => 'Refresh peers';

  @override
  String get aetDatalinkAdvanced => 'Advanced';

  @override
  String get aetDatalinkMute => 'MUTE';

  @override
  String get aetDatalinkUnmute => 'UNMUTE';

  @override
  String get aetDatalinkPing => 'PING';

  @override
  String get aetDatalinkRefreshStatus => 'Refresh status';

  @override
  String get aetDatalinkErrorTimeout =>
      'Command timed out or send failed. Retry.';

  @override
  String get aetDatalinkMsgPairStarted => 'Pairing started';

  @override
  String get aetDatalinkMsgClrOk => 'Network cleared';

  @override
  String get aetDatalinkMsgMuteOk => 'Telemetry passthrough muted';

  @override
  String get aetDatalinkMsgUnmuteOk => 'Telemetry passthrough restored';

  @override
  String get aetDatalinkMsgWorkIgnored =>
      'Finish mesh not applicable in current mode';

  @override
  String get aetDatalinkPeersKindP2p => 'Point-to-point';

  @override
  String get aetDatalinkPeersKindP2m => 'One-to-many';

  @override
  String get aetDatalinkPeersKindNone => 'Not meshed';

  @override
  String aetDatalinkLoraSwitchFailed(String detail) {
    return 'LoRa profile switch failed: $detail';
  }

  @override
  String get inavLoggingErrorWebUnsupported =>
      'Saving a log file is not supported on the web build';

  @override
  String get inavLoggingErrorWriteFailed =>
      'Failed to write the log file, check the path and permissions';

  @override
  String get inavSearchPlaceholder => 'Search settings...';

  @override
  String get inavSearchTypeHint =>
      'Type at least 3 characters to search pages and settings';

  @override
  String get inavSearchResultsEmpty => 'No matching page or setting';

  @override
  String get inavTabLanding => 'Welcome';

  @override
  String get inavTabOptions => 'Options';

  @override
  String get inavTabSitl => 'SITL';

  @override
  String get inavTabJavaScriptProgramming => 'JS Programming';

  @override
  String get inavTabFirmwareFlasher => 'Firmware Flasher';

  @override
  String get inavGpsMessageRate => 'Update time';

  @override
  String get inavGpsTotalMessages => 'Total messages';

  @override
  String get inavGpsErrors => 'Errors';

  @override
  String get inavGpsTimeouts => 'Timeouts';

  @override
  String get inavRcSerialRxHelp =>
      'Serial receiver: configure the corresponding port on the Ports tab before use.';

  @override
  String get inavSticksWarning1 =>
      'These sticks allow INAV to be armed and tested without a transmitter or receiver being present. However, this feature is not intended for flight and propellers must not be attached.';

  @override
  String get inavSticksWarning2 =>
      'This feature does not guarantee reliable control of your craft. Serious injury is likely to result if propellers are left on.';

  @override
  String get inavSticksEnable => 'Enable controls';

  @override
  String get inavSticksActive => 'Controls enabled — propellers must be off';

  @override
  String get inavSticksLinkLost => 'MSP link lost, controls disabled.';

  @override
  String get inavAlways => 'Always';

  @override
  String get inavNoServoConfigured =>
      'No servo is configured by the mixer rules yet. Add a servo mix rule first, then its output can be tuned here.';

  @override
  String inavLogicConditionLabel(int n) {
    return 'Logic Condition $n';
  }

  @override
  String get inavRcSmoothingFactor => 'Automatic smoothing factor';

  @override
  String get inavCfgVtxNoBand => 'None';

  @override
  String get inavCfgVtxNoBandHelp =>
      'The VTX frequency was set manually. Selecting a band will override the currently configured frequency.';

  @override
  String get inavCfgVtxLowPower0 => 'Disabled';

  @override
  String get inavCfgVtxLowPower1 => 'Always';

  @override
  String get inavCfgVtxLowPower2 => 'Until first arm';

  @override
  String get inavLogicOperandA => 'Operand A';

  @override
  String get inavLogicOperandB => 'Operand B';

  @override
  String get inavLogicStatus => 'Status';

  @override
  String get inavProgPidEnabled => 'Enabled';

  @override
  String get inavProgPidMeasurement => 'Measurement';

  @override
  String get inavProgGainP => 'P-gain';

  @override
  String get inavProgGainI => 'I-gain';

  @override
  String get inavProgGainD => 'D-gain';

  @override
  String get inavProgGainFF => 'FF-gain';

  @override
  String get inavSetupPwmDisabled =>
      'PWM output is disabled. Motors and servos cannot work; enable PWM output on the Outputs tab.';

  @override
  String get inavSetupMixerNotConfigured =>
      'Mixer is not configured. Set it up on the Mixer tab.';

  @override
  String inavSetupResetZaxis(String value) {
    return 'Reset Z axis, offset: $value deg';
  }
}
